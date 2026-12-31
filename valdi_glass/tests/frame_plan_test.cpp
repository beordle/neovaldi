#include "valdi_glass/frame_plan.hpp"

#include <gtest/gtest.h>

#include <cmath>
#include <functional>
#include <algorithm>
#include <array>
#include <random>
#include <sstream>
#include <string>
#include <vector>

namespace valdi_glass {
namespace {

// A 400 x 800 point screen at one pixel a point: the scene target is 400 x 800, Half and Blur1
// 200 x 400, Quarter and Blur2 100 x 200, Eighth 50 x 100.
GlassScene emptyScene(float scale = 1.0f) {
    GlassScene scene;
    scene.reset(400.0f, 800.0f, scale);
    return scene;
}

// A standard Liquid glass, frosted and on no other glass.
GlassInstance glassAt(float x, float y, float w, float h, uint32_t mergeGroup = 0) {
    GlassInstance g{};
    g.x = x;
    g.y = y;
    g.w = w;
    g.h = h;
    g.blur_lod = 1.0f;
    g.edr_specular_gain = 1.0f;
    g.merge_group = mergeGroup;
    set_glass_flags(g, 0, GlassSurfaceMode::Frosted, /*nested=*/false);
    return g;
}

// `g` with its flags stated again, as a scene builder states them.
GlassInstance stated(GlassInstance g, uint32_t materialFlags, GlassSurfaceMode mode = GlassSurfaceMode::Frosted, bool nested = false) {
    set_glass_flags(g, materialFlags, mode, nested);
    return g;
}

QuadInstance quadAt(float x, float y, float w, float h) {
    QuadInstance q{};
    q.x = x;
    q.y = y;
    q.w = w;
    q.h = h;
    return q;
}

MonoSpriteInstance spriteAt(float x, float y, float w, float h, uint32_t vibrancy) {
    MonoSpriteInstance sp{};
    sp.x = x;
    sp.y = y;
    sp.w = w;
    sp.h = h;
    sp.vibrancy = vibrancy;
    return sp;
}

JfaGlassInstance jfaAt(float x, uint32_t shapeKind, float u0 = 0.0f) {
    JfaGlassInstance jg{};
    jg.x = x;
    jg.y = 100.0f;
    jg.w = 40.0f;
    jg.h = 40.0f;
    jg.shape_kind = shapeKind;
    jg.u0 = u0;
    jg.u1 = u0 + 0.1f;
    jg.v1 = 0.1f;
    return jg;
}

// Wallpaper: one quad over the whole screen, on the Background layer.
void pushWallpaper(GlassScene& scene, float fill = 0.5f) {
    scene.active_layer = CompositorLayer::Background;
    QuadInstance q = quadAt(0, 0, scene.viewport_w, scene.viewport_h);
    q.fill_r = fill;
    scene.push_quad(q);
}

// A wallpaper nothing shows through.
void pushOpaqueWallpaper(GlassScene& scene, float fill = 0.5f) {
    pushWallpaper(scene, fill);
    scene.quads.back().fill_a = scene.quads.back().fill2_a = 1.0f;
}

// Something of the Content layer, in the bottom right corner and far from everything a test
// looks at: with it the target is no longer the bare background, so what reads a backdrop above
// it has a capture taken (FramePlan.AnOverlayOverTheBareBackgroundReadsTheBackgroundPyramid).
void pushContentDot(GlassScene& scene) {
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(scene.viewport_w - 6, scene.viewport_h - 6, 4, 4));
}

// A glass with a quad inside it: GlassBg, Quad, GlassFg.
void pushGlassCard(GlassScene& scene, const GlassInstance& g) {
    const uint32_t index = scene.push_glass_bg(g);
    scene.push_quad(quadAt(g.x + 4, g.y + 4, 8, 8));
    scene.push_glass_fg(index);
}

const char* targetName(uint32_t target) {
    switch (static_cast<FrameTarget>(target)) {
        case FrameTarget::Scene: return "Scene";
        case FrameTarget::Half: return "Half";
        case FrameTarget::Quarter: return "Quarter";
        case FrameTarget::Eighth: return "Eighth";
        case FrameTarget::Blur2: return "Blur2";
        case FrameTarget::Blur1: return "Blur1";
        case FrameTarget::Content: return "Content";
        case FrameTarget::Composite: return "Composite";
        case FrameTarget::Groups: return "Groups";
        case FrameTarget::Groups2: return "Groups2";
        case FrameTarget::Groups3: return "Groups3";
        case FrameTarget::Groups4: return "Groups4";
        case FrameTarget::Groups5: return "Groups5";
        case FrameTarget::Groups6: return "Groups6";
        case FrameTarget::Groups7: return "Groups7";
        case FrameTarget::Groups8: return "Groups8";
        case FrameTarget::GroupUnder: return "GroupUnder";
        case FrameTarget::PyramidLevel1: return "Level1";
        case FrameTarget::PyramidLevel2: return "Level2";
        case FrameTarget::PyramidLevel3: return "Level3";
        case FrameTarget::Sixteenth: return "Sixteenth";
        case FrameTarget::PyramidLevel4: return "Level4";
        case FrameTarget::Blur4: return "Blur4";
    }
    return "?";
}

const char* pyramidName(uint32_t pyramid) {
    return static_cast<FramePyramid>(pyramid) == FramePyramid::Background ? "Background" : "Local";
}

const char* variantName(uint32_t variant) {
    switch (static_cast<GlassVariant>(variant)) {
        case GlassVariant::Bg: return "Bg";
        case GlassVariant::BgSingle: return "BgSingle";
        case GlassVariant::BgRim: return "BgRim";
        case GlassVariant::Fg: return "Fg";
        case GlassVariant::FgSingle: return "FgSingle";
    }
    return "?";
}

std::string rectText(const FramePlanStep& s) {
    std::ostringstream out;
    out << "[" << s.x0 << "," << s.y0 << " " << s.x1 << "," << s.y1 << "]";
    return out.str();
}

// Where a step draws when that is not all of the scene target: " into Content in [rect]".
std::string intoText(const FramePlanStep& s, bool withRect) {
    std::ostringstream out;
    if (static_cast<FrameTarget>(s.dst) != FrameTarget::Scene) out << " into " << targetName(s.dst);
    if (withRect && (s.x0 | s.y0 | s.x1 | s.y1) != 0u) out << " in " << rectText(s);
    return out.str();
}

// One step as a line of text, so a plan can be compared with what it should read.
std::string describe(const GlassScene& scene, const FramePlanStep& s) {
    std::ostringstream out;
    switch (static_cast<FrameStepKind>(s.kind)) {
        case FrameStepKind::ClearScene:
            out << "clear" << intoText(s, false);
            break;
        case FrameStepKind::RestoreBackground:
            out << "restore " << pyramidName(s.pyramid) << " " << rectText(s) << intoText(s, false);
            break;
        case FrameStepKind::DrawBatch: {
            const DrawBatch& b = scene.batches[s.batch];
            switch (b.kind) {
                case BatchKind::GlassBg:
                case BatchKind::GlassFg:
                    out << "glass " << variantName(s.variant) << " #" << b.offset << "x" << b.count;
                    if (s.merged) out << " merged";
                    if (s.interior) out << " +interior";
                    break;
                case BatchKind::Quad:
                    out << (static_cast<QuadVariant>(s.variant) == QuadVariant::Simple ? "simple quad #" : "quad #") << b.offset << "x" << b.count;
                    break;
                case BatchKind::MonoSprite: out << "sprite #" << b.offset << "x" << b.count; break;
                case BatchKind::VariableBlur: out << "varblur #" << b.offset << "x" << b.count; break;
                case BatchKind::Shadow: out << "shadow #" << b.offset << "x" << b.count; break;
                case BatchKind::PolySprite: out << "poly #" << b.offset << "x" << b.count; break;
                default: out << "batch " << s.batch; break;
            }
            out << " reads " << pyramidName(s.pyramid) << intoText(s, true);
            break;
        }
        case FrameStepKind::BuildJfaField:
            out << "field " << s.slot << " of jfa #" << s.batch;
            break;
        case FrameStepKind::DrawJfaGlass:
            out << "jfa #" << s.batch << " field " << s.slot << " reads " << pyramidName(s.pyramid) << intoText(s, true);
            break;
        case FrameStepKind::CopyToPyramid:
            out << "copy " << targetName(s.src) << ">" << pyramidName(s.pyramid) << "." << s.level << " " << rectText(s);
            break;
        case FrameStepKind::BlurDown:
        case FrameStepKind::BlurUp:
        {
            out << (static_cast<FrameStepKind>(s.kind) == FrameStepKind::BlurDown ? "down " : "up ");
            // A pyramid level is named with its pyramid: "Local.Level1".
            const auto name = [&s](uint32_t target) {
                const bool level = std::string(targetName(target)).rfind("Level", 0) == 0;
                return (level ? std::string(pyramidName(s.pyramid)) + "." : std::string()) + targetName(target);
            };
            out << name(s.src) << ">" << name(s.dst);
            out << " " << s.blur_offset << " " << rectText(s);
            break;
        }
        case FrameStepKind::Present:
            out << "present";
            if (static_cast<FrameTarget>(s.src) != FrameTarget::Scene) out << " " << targetName(s.src);
            break;
        case FrameStepKind::CopyTarget:
            out << "copy " << targetName(s.src) << ">" << targetName(s.dst) << " " << rectText(s);
            break;
        case FrameStepKind::Damage:
            out << "damage " << rectText(s);
            break;
        case FrameStepKind::ClearGroups:
            out << "clear" << intoText(s, true);
            break;
        case FrameStepKind::DrawGroup:
            out << "draw " << targetName(s.src) << " " << rectText(s) << " of group " << s.slot + 1;
            if (s.blur_offset > 0.0f) out << " blurred by " << s.blur_offset;
            out << intoText(s, false);
            break;
        case FrameStepKind::DrawBatchQuarterRes:
            out << "batch " << s.batch << " at quarter resolution in " << targetName(s.src) << intoText(s, false);
            break;
    }
    return out.str();
}

using Lines = std::vector<std::string>;

Lines planOf(FramePlanner& planner, const GlassScene& scene, const FramePlanInputs& inputs = {}) {
    Lines lines;
    for (const FramePlanStep& step : planner.plan(scene, inputs)) lines.push_back(describe(scene, step));
    return lines;
}

Lines planOf(const GlassScene& scene) {
    FramePlanner planner;
    return planOf(planner, scene);
}

Lines joined(std::initializer_list<Lines> parts) {
    Lines all;
    for (const Lines& part : parts) all.insert(all.end(), part.begin(), part.end());
    return all;
}

// The capture of the whole 400 x 800 screen into a pyramid.
Lines wholeCapture(const std::string& pyramid) {
    return {
        "copy Scene>" + pyramid + ".0 [0,0 400,800]",
        "down Scene>Half 1.5 [0,0 200,400]",
        "down Half>Quarter 2.2 [0,0 100,200]",
        "down Quarter>Eighth 2.5 [0,0 50,100]",
        "up Eighth>Blur2 2.2 [0,0 100,200]",
        "up Blur2>Blur1 1.4 [0,0 200,400]",
        "copy Blur1>" + pyramid + ".1 [0,0 200,400]",
        "copy Blur2>" + pyramid + ".2 [0,0 100,200]",
        "copy Eighth>" + pyramid + ".3 [0,0 50,100]",
    };
}

size_t countOf(const Lines& lines, const std::string& prefix) {
    size_t n = 0;
    for (const std::string& line : lines) n += line.rfind(prefix, 0) == 0 ? 1 : 0;
    return n;
}

TEST(FramePlanTarget, IsTheViewportInPixelsRoundedToNearest) {
    GlassScene scene;
    scene.reset(393.0f, 852.0f, 1.5f); // 589.5 x 1278
    const FrameTargetSize size = FramePlanner::target_size(scene);
    EXPECT_EQ(size.w, 590u);
    EXPECT_EQ(size.h, 1278u);

    scene.reset(0.0f, 0.0f, 0.5f); // Never smaller than a pixel, never scaled below 1.
    EXPECT_EQ(FramePlanner::target_size(scene).w, 1u);
    EXPECT_EQ(FramePlanner::target_size(scene).h, 1u);
}

TEST(FramePlan, WithoutGlassTheSceneIsDrawnAndPresented) {
    GlassScene scene = emptyScene();
    scene.push_quad(quadAt(0, 0, 400, 800));
    scene.push_quad(quadAt(10, 10, 50, 50));

    // Nothing reads a backdrop, so nothing is captured.
    EXPECT_EQ(planOf(scene), (Lines{"clear", "quad #0x2 reads Background", "present"}));
}

TEST(FramePlan, AnEmptySceneIsClearedAndPresented) {
    EXPECT_EQ(planOf(emptyScene()), (Lines{"clear", "present"}));
}

TEST(FramePlan, TheBackgroundIsCapturedWholeBeforeTheFirstBatchAboveIt) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 300, 200, 200));

    EXPECT_EQ(planOf(scene), joined({
        {"clear", "quad #0x1 reads Background"},
        wholeCapture("Background"),
        {"glass BgRim #0x1 +interior reads Background", "quad #1x1 reads Background",
         "glass FgSingle #0x1 reads Background", "present"},
    }));
}

TEST(FramePlan, AnUnchangedBackgroundIsRestoredInsteadOfDrawnAndCaptured) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 300, 200, 200));

    FramePlanner planner;
    EXPECT_EQ(planOf(planner, scene)[0], "clear");

    // The content moves; the wallpaper does not.
    scene.glasses[0].y = 320.0f;
    EXPECT_EQ(planOf(planner, scene), (Lines{
        "restore Background [0,0 400,800]",
        "glass BgRim #0x1 +interior reads Background", "quad #1x1 reads Background",
        "glass FgSingle #0x1 reads Background", "present",
    }));
}

// Ice over a wallpaper: a glass that is itself of the background reads the wallpaper under it, and
// then the two are kept as one background, which is not drawn again while neither changes.
TEST(FramePlan, AGlassOfTheBackgroundReadsWhatIsUnderItAndIsKeptWithIt) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Background;
    scene.push_quad(quadAt(0, 0, 400, 800));
    GlassInstance ice = stated(glassAt(0, 0, 400, 800), make_glass_material_flags(GlassProfile::Ice));
    ice.roughness = 1.0f;
    scene.push_glass_fg(scene.push_glass_bg(ice));
    scene.active_layer = CompositorLayer::Content;
    scene.push_glass_fg(scene.push_glass_bg(glassAt(20, 600, 300, 100)));

    ASSERT_NE(scene.background_hash(), 0u);
    FramePlanner planner;
    const Lines first = planOf(planner, scene);
    EXPECT_EQ(countOf(first, "glass BgSingle #0x1 +interior reads Local"), 1u);
    EXPECT_EQ(countOf(first, "copy Scene>Background.0"), 1u);
    const Lines second = planOf(planner, scene);
    EXPECT_EQ(second.front(), "restore Background [0,0 400,800]");
    EXPECT_EQ(countOf(second, "glass BgSingle #0x1 +interior reads Local"), 0u);

    scene.glasses[0].roughness = 0.5f;
    EXPECT_EQ(countOf(planOf(planner, scene), "glass BgSingle #0x1 +interior reads Local"), 1u);
}

TEST(FramePlan, AChangedBackgroundIsDrawnAndCapturedAgain) {
    FramePlanner planner;
    for (float fill : {0.5f, 0.6f}) {
        GlassScene scene = emptyScene();
        pushWallpaper(scene, fill);
        scene.active_layer = CompositorLayer::Content;
        pushGlassCard(scene, glassAt(100, 300, 200, 200));
        const Lines plan = planOf(planner, scene);
        EXPECT_EQ(plan[0], "clear") << fill;
        EXPECT_EQ(countOf(plan, "copy Scene>Background.0"), 1u) << fill;
    }
}

TEST(FramePlan, ABackgroundTheRendererLostIsDrawnAgain) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 300, 200, 200));

    FramePlanner planner;
    planOf(planner, scene);
    EXPECT_EQ(planOf(planner, scene, {kFrameLostPyramids})[0], "clear");
    // And is held again after that.
    EXPECT_EQ(planOf(planner, scene)[0], "restore Background [0,0 400,800]");
}

TEST(FramePlan, ABackgroundThatWasNeverCapturedIsNotRestored) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);

    FramePlanner planner;
    EXPECT_EQ(planOf(planner, scene), (Lines{"clear", "quad #0x1 reads Background", "present"}));
    EXPECT_EQ(planOf(planner, scene), (Lines{"clear", "quad #0x1 reads Background", "present"}));
}

TEST(FramePlan, ABackgroundThatCannotBeHashedIsNeverRestored) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Background;
    PolySpriteInstance photo{};
    photo.w = 400.0f;
    photo.h = 800.0f;
    scene.push_poly_sprite(photo, /*external_tex_id=*/7);
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 300, 200, 200));
    ASSERT_EQ(scene.background_hash(), 0u);

    FramePlanner planner;
    EXPECT_EQ(planOf(planner, scene)[0], "clear");
    EXPECT_EQ(planOf(planner, scene)[0], "clear");
}

TEST(FramePlan, AnOverlayThatReadsNoBackdropCapturesNothing) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(20, 20, 100, 100));
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_quad(quadAt(40, 700, 300, 60));
    scene.push_mono_sprite(spriteAt(60, 720, 20, 20, kSpriteVibrancyNone));

    EXPECT_EQ(planOf(scene), joined({
        {"clear", "quad #0x1 reads Background"},
        wholeCapture("Background"),
        {"quad #1x1 reads Background", "quad #2x1 reads Background", "sprite #0x1 reads Background", "present"},
    }));
}

TEST(FramePlan, AnOverlayGlassReadsACaptureOfTheContentAroundIt) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(20, 20, 100, 100));
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));

    // The glass reads 40 points around itself: [60,260 240,440]. Each pass covers that region
    // at its own level, grown by its pad (16, 50, 23, 9, 6, 2 texels) and cut to its target.
    EXPECT_EQ(planOf(scene), joined({
        {"clear", "quad #0x1 reads Background"},
        wholeCapture("Background"),
        {
            "quad #1x1 reads Background",
            "copy Scene>Local.0 [44,244 256,456]",
            "down Scene>Half 1.5 [0,80 170,270]",
            "down Half>Quarter 2.2 [0,42 83,133]",
            "down Quarter>Eighth 2.5 [0,23 39,64]",
            "up Eighth>Blur2 2.2 [9,59 66,116]",
            "up Blur2>Blur1 1.4 [28,128 122,222]",
            "copy Blur1>Local.1 [28,128 122,222]",
            "copy Blur2>Local.2 [9,59 66,116]",
            "copy Eighth>Local.3 [0,23 39,64]",
            "glass BgRim #0x1 +interior reads Local", "quad #2x1 reads Local",
            "glass FgSingle #0x1 reads Local", "present",
        },
    }));
}

TEST(FramePlan, TheCapturedRegionIsInPixels) {
    GlassScene scene = emptyScene(2.0f);
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));

    const Lines plan = planOf(scene);
    // [60,260 240,440] points is [120,520 480,880] pixels, grown by 16.
    EXPECT_EQ(countOf(plan, "copy Scene>Local.0 [104,504 496,896]"), 1u);
}

TEST(FramePlan, TheCapturedRegionStopsAtTheScreenEdges) {
    GlassScene scene = emptyScene();
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    // Off the left and the bottom edge: what it reads on screen is [0,720 130,800].
    pushGlassCard(scene, glassAt(-10, 760, 100, 100));

    const Lines plan = planOf(scene);
    ASSERT_GE(plan.size(), 20u);
    const Lines capture(plan.begin() + 11, plan.begin() + 20);
    EXPECT_EQ(capture, (Lines{
        "copy Scene>Local.0 [0,704 146,800]",
        "down Scene>Half 1.5 [0,310 115,400]",
        "down Half>Quarter 2.2 [0,157 56,200]",
        "down Quarter>Eighth 2.5 [0,81 26,100]",
        "up Eighth>Blur2 2.2 [0,174 39,200]",
        "up Blur2>Blur1 1.4 [0,358 67,400]",
        "copy Blur1>Local.1 [0,358 67,400]",
        "copy Blur2>Local.2 [0,174 39,200]",
        "copy Eighth>Local.3 [0,81 26,100]",
    }));
}

TEST(FramePlan, AnOverlayGlassOffScreenCapturesNothingAndIsNotDrawn) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 900, 100, 100)); // parked below the screen

    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "copy Scene>Local"), 0u);
    EXPECT_EQ(countOf(plan, "glass"), 0u);
}

TEST(FramePlan, ARegionOverMostOfTheScreenIsCapturedWhole) {
    GlassScene scene = emptyScene();
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(20, 100, 360, 600)); // reads [0,60 400,740]: 85% of the screen

    const Lines plan = planOf(scene);
    ASSERT_GE(plan.size(), 20u);
    const Lines capture(plan.begin() + 11, plan.begin() + 20);
    EXPECT_EQ(capture, wholeCapture("Local"));
}

TEST(FramePlan, VibrantOverlayTextIsCapturedUnderItselfOnly) {
    GlassScene scene = emptyScene();
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_mono_sprite(spriteAt(100, 300, 20, 30, kSpriteVibrancyAdaptive));

    const Lines plan = planOf(scene);
    // No pad in points: [100,300 120,330], grown by 16 pixels.
    EXPECT_EQ(countOf(plan, "copy Scene>Local.0 [84,284 136,346]"), 1u);
    EXPECT_EQ(plan[plan.size() - 2], "sprite #0x1 reads Local");
}

TEST(FramePlan, RotatedVibrantTextIsCapturedOverItsWholeSweep) {
    GlassScene scene = emptyScene();
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    MonoSpriteInstance sp = spriteAt(100, 300, 30, 40, kSpriteVibrancyAdaptive);
    sp.rotation = 0.5f;
    scene.push_mono_sprite(sp);

    // Half the diagonal of 30 x 40 is 25: [75,275 155,365], grown by 16 pixels.
    EXPECT_EQ(countOf(planOf(scene), "copy Scene>Local.0 [59,259 171,381]"), 1u);
}

TEST(FramePlan, AContentGlassOverAnEarlierOneReadsItsOwnCaptureUntilItsForeground) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(50, 100, 300, 200));  // glass 0
    pushGlassCard(scene, glassAt(100, 150, 100, 100)); // glass 1, over glass 0
    pushGlassCard(scene, glassAt(50, 500, 300, 200));  // glass 2, apart from both

    const Lines plan = planOf(scene);
    EXPECT_EQ(plan, joined({
        {"clear", "quad #0x1 reads Background"},
        wholeCapture("Background"),
        {
            "glass BgRim #0x1 +interior reads Background", "quad #1x1 reads Background",
            "glass FgSingle #0x1 reads Background",
            // Glass 1 must see glass 0: what is drawn so far is captured where glass 1 reads
            // it, [60,110 240,290].
            "copy Scene>Local.0 [44,94 256,306]",
            "down Scene>Half 1.5 [0,5 170,195]",
            "down Half>Quarter 2.2 [0,4 83,96]",
            "down Quarter>Eighth 2.5 [0,4 39,46]",
            "up Eighth>Blur2 2.2 [9,21 66,79]",
            "up Blur2>Blur1 1.4 [28,53 122,147]",
            "copy Blur1>Local.1 [28,53 122,147]",
            "copy Blur2>Local.2 [9,21 66,79]",
            "copy Eighth>Local.3 [0,4 39,46]",
            "glass BgRim #1x1 +interior reads Local", "quad #2x1 reads Local",
            "glass FgSingle #1x1 reads Local",
            // Glass 2 is back on the layer's backdrop.
            "glass BgRim #2x1 +interior reads Background", "quad #3x1 reads Background",
            "glass FgSingle #2x1 reads Background", "present",
        },
    }));
}

TEST(FramePlan, ANestedGlassStaysInTheSpanOfTheOverlappingGlassAroundIt) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(50, 100, 300, 300));
    const uint32_t outer = scene.push_glass_bg(glassAt(100, 150, 200, 200));
    const uint32_t nested = scene.push_glass_bg(
        stated(glassAt(120, 170, 100, 100), 0, GlassSurfaceMode::Platter, /*nested=*/true));
    scene.push_glass_fg(nested);
    scene.push_glass_fg(outer);
    scene.push_quad(quadAt(0, 700, 10, 10));

    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "copy Scene>Local.0"), 1u);
    const Lines tail(plan.end() - 6, plan.end());
    EXPECT_EQ(tail, (Lines{
        "glass BgRim #1x1 +interior reads Local",
        "glass BgRim #2x1 +interior reads Local",
        "glass FgSingle #2x1 reads Local",
        "glass FgSingle #1x1 reads Local",
        "quad #1x1 reads Background",
        "present",
    }));
}

TEST(FramePlan, AGlassOverAnEffectSeesItAndOneBesideItDoesNot) {
    const auto readsOf = [](float x) {
        GlassScene scene = emptyScene();
        pushWallpaper(scene);
        scene.active_layer = CompositorLayer::Content;
        EffectInstance e{};
        e.x = 20; e.y = 20; e.w = 100; e.h = 100;
        scene.push_effect(e);
        pushGlassCard(scene, glassAt(x, 40, 50, 50));
        return countOf(planOf(scene), "copy Scene>Local.0");
    };
    EXPECT_EQ(readsOf(40), 1u);
    EXPECT_EQ(readsOf(250), 0u);
}

TEST(FramePlan, OverlayGlassesOverOneAnotherShareTheOverlayCapture) {
    GlassScene scene = emptyScene();
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(50, 600, 300, 100));
    pushGlassCard(scene, glassAt(100, 610, 80, 80));

    // One capture, of the content, where either glass reads it.
    EXPECT_EQ(countOf(planOf(scene), "copy Scene>Local.0"), 1u);
}

// The lines of a plan that start with one of `prefixes`, in order.
Lines only(const Lines& lines, std::initializer_list<std::string> prefixes) {
    Lines kept;
    for (const std::string& line : lines) {
        for (const std::string& prefix : prefixes) {
            if (line.rfind(prefix, 0) == 0) {
                kept.push_back(line);
                break;
            }
        }
    }
    return kept;
}

// A scene that does not draw its layers in order. The backdrop is the layer's, whatever was
// drawn before: content after an overlay does not read the capture taken for the overlay.
TEST(FramePlan, AContentGlassAfterAnOverlayReadsTheBackground) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 100, 100, 100)); // glass 0
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 500, 100, 100)); // glass 1, apart from it
    scene.push_quad(quadAt(0, 700, 50, 50));

    EXPECT_EQ(only(planOf(scene), {"glass", "quad", "copy Scene>"}), (Lines{
        "quad #0x1 reads Background",
        "copy Scene>Background.0 [0,0 400,800]",
        "quad #1x1 reads Background",
        "copy Scene>Local.0 [44,44 256,256]",
        "glass BgRim #0x1 +interior reads Local", "quad #2x1 reads Local", "glass FgSingle #0x1 reads Local",
        "glass BgRim #1x1 +interior reads Background", "quad #3x1 reads Background",
        "glass FgSingle #1x1 reads Background", "quad #4x1 reads Background",
    }));
}

// An overlay that comes back after more content sees that content: it is captured for again,
// where the overlay batches up to the next content read it.
TEST(FramePlan, AnOverlayAfterMoreContentIsCapturedForAgain) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 100, 100, 100)); // glass 0
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(0, 400, 400, 400));
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 500, 100, 100)); // glass 1
    pushGlassCard(scene, glassAt(100, 520, 50, 50));   // glass 2, in the same run: no third capture

    EXPECT_EQ(only(planOf(scene), {"glass", "quad", "copy Scene>"}), (Lines{
        "quad #0x1 reads Background",
        "copy Scene>Background.0 [0,0 400,800]",
        // Glass 0 lies on the bare background and reads that; the later overlay glasses, with
        // content under them, get a capture.
        "glass BgRim #0x1 +interior reads Background", "quad #1x1 reads Background", "glass FgSingle #0x1 reads Background",
        "quad #2x1 reads Background",
        "copy Scene>Local.0 [44,444 256,656]",
        "glass BgRim #1x1 +interior reads Local", "quad #3x1 reads Local", "glass FgSingle #1x1 reads Local",
        "glass BgSingle #2x1 +interior reads Local", "quad #4x1 reads Local", "glass FgSingle #2x1 reads Local",
    }));
}

// The capture a content glass takes to see the glass under it goes into the same pyramid as the
// overlay's, so an overlay drawn after it cannot go on reading what it captured before.
TEST(FramePlan, AnOverlayAfterAContentCaptureIsCapturedForAgain) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(250, 600, 100, 100)); // glass 0
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(20, 20, 200, 200)); // glass 1
    pushGlassCard(scene, glassAt(40, 40, 100, 100)); // glass 2, over glass 1
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_glass_fg(scene.push_glass_bg(glassAt(250, 600, 100, 100))); // glass 3

    const Lines plan = only(planOf(scene), {"glass Bg", "copy Scene>Local"});
    EXPECT_EQ(plan, (Lines{
        // Nothing lies under glass 0 but the background.
        "glass BgRim #0x1 +interior reads Background",
        "glass BgRim #1x1 +interior reads Background",
        "copy Scene>Local.0 [0,0 196,196]",
        "glass BgRim #2x1 +interior reads Local",
        "copy Scene>Local.0 [194,544 400,756]",
        "glass BgRim #3x1 +interior reads Local",
    }));
}

// An overlay run with nothing that reads a backdrop captures nothing, also after one that did.
TEST(FramePlan, AnOverlayRunThatReadsNoBackdropCapturesNothing) {
    GlassScene scene = emptyScene();
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 100, 100, 100));
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(0, 400, 400, 400));
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_quad(quadAt(0, 500, 50, 50));

    EXPECT_EQ(countOf(planOf(scene), "copy Scene>Local.0"), 1u);
}

FramePlanInputs downOnly(uint32_t lost = 0) {
    FramePlanInputs in;
    in.lost = lost;
    in.down_only_pyramid = true;
    return in;
}

TEST(FramePlanDownOnly, ACaptureIsThreeDownsamplingPassesWhoseTargetsAreTheLevels) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));

    FramePlanner planner;
    EXPECT_EQ(planOf(planner, scene, downOnly()), (Lines{
        "clear", "quad #0x1 reads Background",
        "copy Scene>Background.0 [0,0 400,800]",
        "down Scene>Half 1.5 [0,0 200,400]",
        "down Half>Quarter 2.2 [0,0 100,200]",
        "down Quarter>Eighth 2.5 [0,0 50,100]",
        "copy Half>Background.1 [0,0 200,400]",
        "copy Quarter>Background.2 [0,0 100,200]",
        "copy Eighth>Background.3 [0,0 50,100]",
        "glass BgRim #0x1 +interior reads Background", "quad #1x1 reads Background",
        "glass FgSingle #0x1 reads Background", "present",
    }));
}

TEST(FramePlanDownOnly, ARegionIsGrownByWhatTheShorterChainReaches) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(20, 20, 100, 100));
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));

    // The region is [60,260 240,440], as with the full chain; the pads are 16, 22, 9, 2.
    FramePlanner planner;
    const Lines lines = planOf(planner, scene, downOnly());
    const Lines local(lines.begin() + 10, lines.begin() + 17);
    EXPECT_EQ(local, (Lines{
        "copy Scene>Local.0 [44,244 256,456]",
        "down Scene>Half 1.5 [8,108 142,242]",
        "down Half>Quarter 2.2 [6,56 69,119]",
        "down Quarter>Eighth 2.5 [5,30 32,57]",
        "copy Half>Local.1 [8,108 142,242]",
        "copy Quarter>Local.2 [6,56 69,119]",
        "copy Eighth>Local.3 [5,30 32,57]",
    }));
    EXPECT_EQ(countOf(lines, "up "), 0u);
}

TEST(FramePlanDownOnly, AGlassThatBlursFurtherMakesTheCapturesALevelDeeper) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(20, 20, 100, 100));
    scene.active_layer = CompositorLayer::Overlay;
    GlassInstance g = glassAt(100, 300, 100, 100);
    g.blur_lod = 4.0f;
    pushGlassCard(scene, g);

    // The pads are 16, 90, 43, 19, 7 and 2.
    FramePlanner planner;
    const Lines lines = planOf(planner, scene, downOnly());
    Lines local;
    for (const std::string& line : lines) {
        if (line.find(">Local") != std::string::npos || line.rfind("down ", 0) == 0 || line.rfind("up ", 0) == 0) local.push_back(line);
    }
    ASSERT_EQ(local.size(), 15u);
    EXPECT_EQ(Lines(local.begin() + 5, local.end()), (Lines{
        "copy Scene>Local.0 [44,244 256,456]",
        "down Scene>Half 1.5 [0,40 200,310]",
        "down Half>Quarter 2.2 [0,22 100,153]",
        "down Quarter>Eighth 2.5 [0,13 49,74]",
        "down Eighth>Sixteenth 2.5 [0,9 22,35]",
        "up Sixteenth>Blur4 1.8 [1,14 17,30]",
        "copy Half>Local.1 [0,40 200,310]",
        "copy Quarter>Local.2 [0,22 100,153]",
        "copy Eighth>Local.3 [0,13 49,74]",
        "copy Blur4>Local.4 [1,14 17,30]",
    }));

    // What was captured without that level is no capture for a glass that reads it.
    scene.glasses[0].blur_lod = 3.0f;
    EXPECT_EQ(countOf(planOf(planner, scene, downOnly()), "down Eighth>Sixteenth"), 0u);
    scene.glasses[0].blur_lod = 3.5f;
    const Lines again = planOf(planner, scene, downOnly());
    EXPECT_EQ(countOf(again, "restore"), 0u);
    EXPECT_EQ(countOf(again, "copy Blur4>Background.4"), 1u);
}

TEST(FramePlanDownOnly, EachPassReadsOnlyWhatThePassBeforeItRendered) {
    // Reach of a pass into its source, in texels of the source: 3, 3 and 4 (frame_plan.hpp).
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(133, 301, 71, 67));
    FramePlanner planner;
    const std::vector<FramePlanStep> steps = planner.plan(scene, downOnly());
    const FramePlanStep* half = nullptr;
    const FramePlanStep* quarter = nullptr;
    const FramePlanStep* eighth = nullptr;
    for (const FramePlanStep& s : steps) {
        if (static_cast<FrameStepKind>(s.kind) != FrameStepKind::BlurDown) continue;
        if (static_cast<FrameTarget>(s.dst) == FrameTarget::Half) half = &s;
        if (static_cast<FrameTarget>(s.dst) == FrameTarget::Quarter) quarter = &s;
        if (static_cast<FrameTarget>(s.dst) == FrameTarget::Eighth) eighth = &s;
    }
    ASSERT_TRUE(half && quarter && eighth);
    // The last Half texels the Quarter pass reads lie inside what the Half pass rendered, and
    // so on down; the first ones are cut at 0 in this scene only where the target ends.
    EXPECT_GE(half->x1, quarter->x1 * 2 + 3);
    EXPECT_GE(half->y1, quarter->y1 * 2 + 3);
    EXPECT_LE(half->x0 + 3, quarter->x0 * 2);
    EXPECT_LE(half->y0 + 3, quarter->y0 * 2);
    EXPECT_GE(quarter->x1, eighth->x1 * 2 + 4);
    EXPECT_GE(quarter->y1, eighth->y1 * 2 + 4);
    EXPECT_LE(quarter->x0 + 4, eighth->x0 * 2);
    EXPECT_LE(quarter->y0 + 4, eighth->y0 * 2);
}

TEST(FramePlanDownOnly, ABackgroundKeptWithTheOtherChainIsDrawnAgain) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));
    FramePlanner planner;
    planOf(planner, scene);
    EXPECT_EQ(planOf(planner, scene).front(), "restore Background [0,0 400,800]");
    EXPECT_EQ(planOf(planner, scene, downOnly()).front(), "clear");
    EXPECT_EQ(planOf(planner, scene, downOnly()).front(), "restore Background [0,0 400,800]");
    EXPECT_EQ(planOf(planner, scene).front(), "clear");
}

TEST(FramePlanVariant, AGlassBatchUsesTheLeastVariantThatDrawsAllOfIt) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    // Large, standard Liquid: rim variant, bodies drawn as interiors.
    scene.push_glass_fg(scene.push_glass_bg(glassAt(0, 0, 100, 100)));
    // Too small for the rim variant, large enough for an interior.
    scene.push_glass_fg(scene.push_glass_bg(glassAt(200, 0, 40, 40)));
    // A lens: no blurred body, so no interior.
    scene.push_glass_fg(scene.push_glass_bg(stated(glassAt(0, 200, 100, 100), 0, GlassSurfaceMode::Lens)));
    // Another profile needs the full foreground.
    scene.push_glass_fg(scene.push_glass_bg(
        stated(glassAt(200, 200, 100, 100), make_glass_material_flags(GlassProfile::Crystal))));
    // So does a pressed glass, past the gain where its bloom starts.
    GlassInstance pressed = glassAt(0, 400, 100, 100);
    pressed.edr_specular_gain = 2.5f;
    scene.push_glass_fg(scene.push_glass_bg(stated(pressed, 0)));
    // Frost grain is not in the rim variant.
    scene.push_glass_fg(scene.push_glass_bg(
        stated(glassAt(200, 400, 100, 100), make_glass_material_flags(GlassProfile::Liquid, 3))));
    // Nor is ground glass.
    GlassInstance ground = glassAt(0, 600, 100, 100);
    ground.roughness = 0.5f;
    scene.push_glass_fg(scene.push_glass_bg(stated(ground, 0)));

    const Lines plan = planOf(scene);
    const Lines draws(plan.begin() + 10, plan.end() - 1);
    EXPECT_EQ(draws, (Lines{
        "glass BgRim #0x1 +interior reads Background", "glass FgSingle #0x1 reads Background",
        "glass BgSingle #1x1 +interior reads Background", "glass FgSingle #1x1 reads Background",
        "glass BgSingle #2x1 reads Background", "glass FgSingle #2x1 reads Background",
        "glass BgSingle #3x1 +interior reads Background", "glass Fg #3x1 reads Background",
        "glass BgSingle #4x1 +interior reads Background", "glass Fg #4x1 reads Background",
        "glass BgSingle #5x1 +interior reads Background", "glass FgSingle #5x1 reads Background",
        "glass BgSingle #6x1 +interior reads Background", "glass FgSingle #6x1 reads Background",
    }));
}

// The planner reads what the builder stated. A blur, a gain or a size that would have meant
// another mode under the old thresholds changes nothing once the flags say otherwise.
TEST(FramePlanVariant, TheFlagsDecideNotTheMagnitudes) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    // Stated frosted, with no blur at all: it keeps its body and its interior.
    GlassInstance sharp = glassAt(0, 0, 100, 100);
    sharp.blur_lod = 0.0f;
    scene.push_glass_fg(scene.push_glass_bg(stated(sharp, 0, GlassSurfaceMode::Frosted)));
    // Stated a lens, heavily blurred: still no interior.
    GlassInstance blurredLens = glassAt(200, 0, 100, 100);
    blurredLens.blur_lod = 2.0f;
    scene.push_glass_fg(scene.push_glass_bg(stated(blurredLens, 0, GlassSurfaceMode::Lens)));
    // A gain and a size changed after the flags were stated do not reach the planner.
    GlassInstance stale = glassAt(0, 200, 100, 100);
    stale.edr_specular_gain = 3.0f;
    stale.w = 40.0f;
    scene.push_glass_fg(scene.push_glass_bg(stale));

    const Lines plan = planOf(scene);
    const Lines draws(plan.begin() + 10, plan.end() - 1);
    EXPECT_EQ(draws, (Lines{
        "glass BgRim #0x1 +interior reads Background", "glass FgSingle #0x1 reads Background",
        "glass BgSingle #1x1 reads Background", "glass FgSingle #1x1 reads Background",
        "glass BgRim #2x1 +interior reads Background", "glass FgSingle #2x1 reads Background",
    }));
}

// The two limits, at the values where float and double used to land on opposite sides. The
// builder compares in float; the planner then agrees with the shader for every value.
TEST(FramePlanVariant, ABoundaryValueGetsTheVariantItsFlagsName) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    // Blur exactly at the legacy lens limit, no glassMode: frosted, so it has an interior.
    GlassInstance thumb = glassAt(0, 0, 100, 100);
    thumb.blur_lod = kLegacyLensBlurLimit;
    scene.push_glass_fg(scene.push_glass_bg(
        stated(thumb, 0, place_glass_surface(legacy_glass_is_lens(thumb.blur_lod), false))));
    // Gain exactly at the press bloom onset: no bloom, so the single foreground variant.
    GlassInstance atOnset = glassAt(200, 0, 100, 100);
    atOnset.edr_specular_gain = kPressBloomOnsetGain;
    scene.push_glass_fg(scene.push_glass_bg(stated(atOnset, 0)));
    // The shorter side exactly at the compact limit: compact, so not the rim variant.
    scene.push_glass_fg(scene.push_glass_bg(glassAt(0, 200, kCompactGlassMaxSide, 200)));

    const Lines plan = planOf(scene);
    const Lines draws(plan.begin() + 10, plan.end() - 1);
    EXPECT_EQ(draws, (Lines{
        "glass BgRim #0x1 +interior reads Background", "glass FgSingle #0x1 reads Background",
        "glass BgRim #1x1 +interior reads Background", "glass FgSingle #1x1 reads Background",
        "glass BgSingle #2x1 +interior reads Background", "glass FgSingle #2x1 reads Background",
    }));
}

TEST(FramePlanVariant, OneGlassOutOfTheOrdinaryDecidesForItsBatch) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    scene.push_glass_bg(glassAt(0, 0, 100, 100));
    scene.push_glass_bg(glassAt(200, 0, 40, 40));
    ASSERT_EQ(scene.batches.size(), 1u);

    EXPECT_EQ(countOf(planOf(scene), "glass BgSingle #0x2 +interior"), 1u);
}

TEST(FramePlanVariant, AMergedGroupIsDrawnAsOneShapeWithEverythingOn) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    const uint32_t first = scene.push_glass_bg(glassAt(0, 0, 100, 60, 7));
    scene.push_glass_bg(glassAt(90, 0, 60, 60, 7));
    scene.push_glass_fg(first, 2);

    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "glass Bg #0x2 merged reads Background"), 1u);
    EXPECT_EQ(countOf(plan, "glass Fg #0x2 merged reads Background"), 1u);
}

TEST(FramePlanJfa, AFieldIsBuiltOnceAndKept) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    scene.push_jfa_glass(jfaAt(10, kJfaShapeStar));
    scene.push_jfa_glass(jfaAt(110, kJfaShapeHeart));
    scene.push_jfa_glass(jfaAt(210, kJfaShapeStar));

    FramePlanner planner;
    const Lines first = planOf(planner, scene);
    const Lines draws(first.begin() + 10, first.end() - 1);
    EXPECT_EQ(draws, (Lines{
        "field 0 of jfa #0", "jfa #0 field 0 reads Background",
        "field 1 of jfa #1", "jfa #1 field 1 reads Background",
        "jfa #2 field 0 reads Background",
    }));

    const Lines second = planOf(planner, scene);
    EXPECT_EQ(countOf(second, "field"), 0u);
    EXPECT_EQ(countOf(second, "jfa #2 field 0"), 1u);

    // A renderer that lost its fields has them built again.
    EXPECT_EQ(countOf(planOf(planner, scene, {kFrameLostJfaFields}), "field"), 2u);
}

TEST(FramePlanJfa, AGlyphFieldBelongsToTheGlyphNotToItsPlaceInTheAtlas) {
    const auto scene = [](uint32_t firstGlyph) {
        GlassScene s = emptyScene();
        s.active_layer = CompositorLayer::Content;
        JfaGlassInstance first = jfaAt(10, kJfaShapeGlyphMask, 0.1f);
        first.atlas_serial = firstGlyph;
        s.push_jfa_glass(first);
        JfaGlassInstance second = jfaAt(110, kJfaShapeGlyphMask, 0.5f);
        second.atlas_serial = 8;
        s.push_jfa_glass(second);
        s.push_jfa_glass(jfaAt(210, kJfaShapeStar));
        return s;
    };
    FramePlanner planner;
    EXPECT_EQ(countOf(planOf(planner, scene(7)), "field"), 3u);
    EXPECT_EQ(countOf(planOf(planner, scene(7)), "field"), 0u);
    // Another glyph has taken the first one's place: its field is stale, the others are not.
    EXPECT_EQ(countOf(planOf(planner, scene(9)), "field"), 1u);
    EXPECT_EQ(countOf(planOf(planner, scene(9)), "field"), 0u);
}

TEST(FramePlanJfa, TheLeastRecentlyUsedFieldGivesWay) {
    FramePlanner planner;
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    for (uint32_t i = 0; i < kJfaFieldSlots; ++i) {
        scene.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.1f * static_cast<float>(i)));
    }
    EXPECT_EQ(countOf(planOf(planner, scene), "field"), kJfaFieldSlots);

    // Glyph 0 is used again, then a new glyph comes: glyph 1 is now the oldest, in slot 1.
    GlassScene next = emptyScene();
    next.active_layer = CompositorLayer::Content;
    next.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.0f));
    next.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.95f));
    EXPECT_EQ(planOf(planner, next), (Lines{
        "restore Background [0,0 400,800]", // Neither scene draws a background: it is the same.
        "jfa #0 field 0 reads Background",
        "field 1 of jfa #1", "jfa #1 field 1 reads Background",
        "present",
    }));
}

// One field more than there are slots, in every frame. The planner used to give each new field
// the slot of the least recently used one, which here is always a field the same frame needs:
// every frame built all nine. Now the ninth is built over the first and neither is held, so
// the next frame builds those two and finds the other seven.
TEST(FramePlanJfa, MoreFieldsThanSlotsRebuildOnlyTheOnesThatDoNotFit) {
    FramePlanner planner;
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    for (uint32_t i = 0; i < kJfaFieldSlots + 1; ++i) {
        scene.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.1f * static_cast<float>(i)));
    }
    ASSERT_EQ(kJfaFieldSlots, 8u);

    const Lines first = only(planOf(planner, scene), {"field"});
    EXPECT_EQ(first, (Lines{
        "field 0 of jfa #0", "field 1 of jfa #1", "field 2 of jfa #2", "field 3 of jfa #3", "field 4 of jfa #4",
        "field 5 of jfa #5", "field 6 of jfa #6", "field 7 of jfa #7",
        "field 0 of jfa #8", // Over the first field of the plan, which has been drawn by now.
    }));

    for (int frame = 2; frame <= 3; ++frame) {
        const Lines next = only(planOf(planner, scene), {"field", "jfa"});
        EXPECT_EQ(next, (Lines{
            "field 0 of jfa #0", "jfa #0 field 0 reads Background",
            "jfa #1 field 1 reads Background", "jfa #2 field 2 reads Background", "jfa #3 field 3 reads Background",
            "jfa #4 field 4 reads Background", "jfa #5 field 5 reads Background", "jfa #6 field 6 reads Background",
            "jfa #7 field 7 reads Background",
            "field 0 of jfa #8", "jfa #8 field 0 reads Background",
        })) << "frame " << frame;
    }

    // With the extra field gone, the slot it took is free again and nothing else is disturbed.
    GlassScene fewer = emptyScene();
    fewer.active_layer = CompositorLayer::Content;
    for (uint32_t i = 0; i < kJfaFieldSlots; ++i) {
        fewer.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.1f * static_cast<float>(i)));
    }
    EXPECT_EQ(only(planOf(planner, fewer), {"field"}), (Lines{"field 0 of jfa #0"}));
    EXPECT_EQ(countOf(planOf(planner, fewer), "field"), 0u);
}

// Every field that does not fit goes through the one slot, and one drawn twice running is
// built once.
TEST(FramePlanJfa, TheFieldsThatDoNotFitShareOneSlot) {
    FramePlanner planner;
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    for (uint32_t i = 0; i < kJfaFieldSlots + 2; ++i) {
        scene.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.1f * static_cast<float>(i)));
    }
    scene.push_jfa_glass(jfaAt(60, kJfaShapeGlyphMask, 0.1f * static_cast<float>(kJfaFieldSlots + 1)));
    planOf(planner, scene);

    EXPECT_EQ(only(planOf(planner, scene), {"field"}), (Lines{
        "field 0 of jfa #0", "field 0 of jfa #8", "field 0 of jfa #9",
    }));
}

TEST(FramePlan, EveryPlanEndsWithPresentAndNamesOnlyBatchesOfTheScene) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(50, 100, 300, 200));
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(50, 700, 300, 60));

    FramePlanner planner;
    const auto& steps = planner.plan(scene);
    ASSERT_FALSE(steps.empty());
    EXPECT_EQ(static_cast<FrameStepKind>(steps.back().kind), FrameStepKind::Present);
    uint32_t next_batch = 0;
    for (const FramePlanStep& step : steps) {
        if (static_cast<FrameStepKind>(step.kind) != FrameStepKind::DrawBatch) continue;
        // Painter's order: each batch once, in the order of the scene.
        EXPECT_EQ(step.batch, next_batch++);
    }
    EXPECT_EQ(next_batch, scene.batches.size());
}

// ---------------------------------------------------------------------------------------------
// Retained layers (FramePlanInputs::retained_layers).
// ---------------------------------------------------------------------------------------------

// What a renderer that keeps the Content and Composite targets tells the planner.
FramePlanInputs keeping(uint32_t lost = 0, bool downOnly = false) {
    FramePlanInputs in;
    in.lost = lost;
    in.down_only_pyramid = downOnly;
    in.retained_layers = true;
    return in;
}

// A plan without the passes that build a capture's blurred levels: the level 0 copy stands
// for the capture.
Lines brief(const Lines& lines) {
    Lines kept;
    for (const std::string& line : lines) {
        const bool blur = line.rfind("down ", 0) == 0 || line.rfind("up ", 0) == 0;
        const bool level = line.rfind("copy ", 0) == 0 && (line.find(".1 ") != std::string::npos || line.find(".2 ") != std::string::npos ||
                                                          line.find(".3 ") != std::string::npos);
        if (!blur && !level) kept.push_back(line);
    }
    return kept;
}

struct Page {
    float firstFill = 0.2f;   // of the quad at 20,20
    float secondFill = 0.2f;  // of the quad at 300,300
    float barY = 700.0f;      // of the overlay glass; negative for no overlay
    float wallpaperFill = 0.5f;
    float extraQuadY = -1.0f; // a third content quad, 40 x 10 at x = 180, when not negative
};

// Wallpaper; two quads far apart in the Content layer, one batch; a glass bar with a quad in it
// in the Overlay. On the 400 x 800 screen at one pixel a point:
//   the quads can draw in [17,17 63,63] and [297,297 343,343] (1.5 pt beyond themselves, and a pixel);
//   the bar at y = 700 can draw in [31,675 369,785] (a frosted glass: 18 pt to the sides, 24 above and below)
//   and reads the backdrop in [10,660 390,800].
GlassScene pageUnderBar(const Page& page = {}) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene, page.wallpaperFill);
    scene.active_layer = CompositorLayer::Content;
    QuadInstance first = quadAt(20, 20, 40, 40);
    first.fill_r = first.fill2_r = page.firstFill;
    scene.push_quad(first);
    QuadInstance second = quadAt(300, 300, 40, 40);
    second.fill_r = second.fill2_r = page.secondFill;
    scene.push_quad(second);
    if (page.extraQuadY >= 0.0f) scene.push_quad(quadAt(180, page.extraQuadY, 40, 10));
    if (page.barY >= 0.0f) {
        scene.active_layer = CompositorLayer::Overlay;
        pushGlassCard(scene, glassAt(50, page.barY, 300, 60));
    }
    return scene;
}

Page pageWith(float firstFill, float barY = 700.0f) {
    Page page;
    page.firstFill = firstFill;
    page.barY = barY;
    return page;
}

TEST(FramePlanRetained, WithoutTheCapabilityNothingOfItIsInThePlan) {
    const GlassScene scene = pageUnderBar();
    FramePlanner planner;
    for (int frame = 0; frame < 2; ++frame) {
        for (const FramePlanStep& step : planner.plan(scene)) {
            const FrameStepKind kind = static_cast<FrameStepKind>(step.kind);
            EXPECT_NE(kind, FrameStepKind::CopyTarget);
            EXPECT_NE(kind, FrameStepKind::Damage);
            EXPECT_NE(static_cast<FrameTarget>(step.src), FrameTarget::Content);
            EXPECT_LT(step.dst, static_cast<uint32_t>(FrameTarget::Content));
            if (kind == FrameStepKind::DrawBatch || kind == FrameStepKind::Present) {
                EXPECT_EQ(step.x0 | step.y0 | step.x1 | step.y1 | step.dst | step.src, 0u);
            }
        }
    }
}

TEST(FramePlanRetained, TheFirstFrameDrawsEachLayerWholeIntoItsTarget) {
    const GlassScene scene = pageUnderBar();
    FramePlanner planner;
    EXPECT_EQ(brief(planOf(planner, scene, keeping(kFrameLostPyramids | kFrameLostJfaFields | kFrameLostLayers))), (Lines{
        "clear into Content",
        "quad #0x1 reads Background into Content",
        "copy Content>Background.0 [0,0 400,800]",
        "quad #1x2 reads Background into Content",
        // Where the bar reads its backdrop, 16 pixels more for level 0.
        "copy Content>Local.0 [0,644 400,800]",
        "copy Content>Composite [0,0 400,800]",
        // The overlay is held to what it can reach.
        "glass BgSingle #0x1 +interior reads Local into Composite in [31,675 369,785]",
        "quad #3x1 reads Local into Composite in [31,675 369,785]",
        "glass FgSingle #0x1 reads Local into Composite in [31,675 369,785]",
        "damage [0,0 400,800]",
        "present Composite",
    }));
}

TEST(FramePlanRetained, ACaptureReadsTheTargetTheLayersAreIn) {
    const GlassScene scene = pageUnderBar();
    FramePlanner planner;
    const Lines plan = planOf(planner, scene, keeping());
    EXPECT_EQ(countOf(plan, "down Content>Half"), 2u); // The background's and the overlay's.
    for (const std::string& line : plan) EXPECT_EQ(line.find("Scene"), std::string::npos) << line;
}

TEST(FramePlanRetained, ASceneThatDidNotChangeIsPresentedAndNothingElse) {
    const GlassScene scene = pageUnderBar();
    FramePlanner planner;
    planOf(planner, scene, keeping());
    EXPECT_EQ(planOf(planner, scene, keeping()), (Lines{"present Composite"}));
    EXPECT_EQ(planOf(planner, pageUnderBar(), keeping()), (Lines{"present Composite"}));

    // Without an overlay the content is what is presented.
    const GlassScene page = pageUnderBar(pageWith(0.2f, -1.0f));
    FramePlanner pagePlanner;
    planOf(pagePlanner, page, keeping());
    EXPECT_EQ(planOf(pagePlanner, page, keeping()), (Lines{"present Content"}));
}

TEST(FramePlanRetained, WhenOnlyTheOverlayChangesTheContentIsKept) {
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    // The bar moves up 100 points. Where it was and where it is are one rectangle.
    const Lines plan = brief(planOf(planner, pageUnderBar(pageWith(0.2f, 600.0f)), keeping()));
    EXPECT_EQ(plan, (Lines{
        // It reads beyond what was captured for it, so its region is captured: from Content.
        "copy Content>Local.0 [0,544 400,716]",
        "copy Content>Composite [31,575 369,785]",
        "glass BgSingle #0x1 +interior reads Local into Composite in [31,575 369,785]",
        "quad #3x1 reads Local into Composite in [31,575 369,785]",
        "glass FgSingle #0x1 reads Local into Composite in [31,575 369,785]",
        "damage [31,575 369,785]",
        "present Composite",
    }));
}

TEST(FramePlanRetained, AnOverlayThatMovesWithinItsCaptureTakesNoOther) {
    // A plain quad in the overlay beside the bar moves; the bar and its capture stay.
    const auto scene = [](float quadX) {
        GlassScene s = pageUnderBar();
        s.push_quad(quadAt(quadX, 100, 20, 20));
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(100), keeping());
    EXPECT_EQ(planOf(planner, scene(110), keeping()), (Lines{
        "copy Content>Composite [97,97 133,123]",
        "quad #4x1 reads Local into Composite in [97,97 133,123]",
        "damage [97,97 133,123]",
        "present Composite",
    }));
}

TEST(FramePlanRetained, ContentThatChangesFarFromTheOverlayIsRedrawnWhereItChanged) {
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    EXPECT_EQ(planOf(planner, pageUnderBar(pageWith(0.9f)), keeping()), (Lines{
        // That part starts again from the background, and every content batch that reaches it
        // is drawn into it; then it is copied under the overlay, none of which reaches it.
        "restore Background [17,17 63,63] into Content",
        "quad #1x2 reads Background into Content in [17,17 63,63]",
        "copy Content>Composite [17,17 63,63]",
        "damage [17,17 63,63]",
        "present Composite",
    }));
}

// The fault the native renderer's own damage had (tools/native_golden, j_seq_content_changes):
// content changed under a frosted overlay glass, only the changed rectangle was redrawn, and
// the glass kept the old blur everywhere else.
TEST(FramePlanRetained, ContentThatChangesWithinReachOfAnOverlayGlassRedrawsTheWholeGlass) {
    // A quad 40 x 10 at y = 500: 200 points above the bar at y = 700, outside its rectangle
    // and outside the 40 points it reads around itself, but a capture carries a pixel 108
    // pixels (FramePlanner::capture_reach_px), so what the bar reads at y = 660 changes.
    ASSERT_EQ(FramePlanner::capture_reach_px(false), 108u);
    Page with;
    with.extraQuadY = 545.0f; // Can draw in [177,542 223,558]; felt to y = 666.
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    EXPECT_EQ(brief(planOf(planner, pageUnderBar(with), keeping())), (Lines{
        "restore Background [177,542 223,558] into Content",
        "quad #1x3 reads Background into Content in [177,542 223,558]",
        // The capture again, where it is stale: the change and its reach, inside what the bar reads.
        "copy Content>Local.0 [53,644 347,682]",
        // The new quad is copied under the overlay; the bar is drawn again, all of it.
        "copy Content>Composite [177,542 223,558]",
        "copy Content>Composite [31,675 369,785]",
        "glass BgSingle #0x1 +interior reads Local into Composite in [31,675 369,785]",
        "quad #4x1 reads Local into Composite in [31,675 369,785]",
        "glass FgSingle #0x1 reads Local into Composite in [31,675 369,785]",
        "damage [177,542 223,558]",
        "damage [31,675 369,785]",
        "present Composite",
    }));
}

TEST(FramePlanRetained, ContentThatChangesBeyondThatReachLeavesTheGlassAlone) {
    Page with;
    with.extraQuadY = 500.0f; // Can draw in [177,497 223,513]; felt to y = 621, short of 659.
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    EXPECT_EQ(planOf(planner, pageUnderBar(with), keeping()), (Lines{
        "restore Background [177,497 223,513] into Content",
        "quad #1x3 reads Background into Content in [177,497 223,513]",
        "copy Content>Composite [177,497 223,513]",
        "damage [177,497 223,513]",
        "present Composite",
    }));
}

TEST(FramePlanRetained, AShorterBlurChainReachesLessFar) {
    ASSERT_EQ(FramePlanner::capture_reach_px(true), 52u);
    Page with;
    with.extraQuadY = 545.0f; // Felt to y = 610 by the down-only chain: the bar does not read there.
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping(0, /*downOnly=*/true));
    const Lines plan = planOf(planner, pageUnderBar(with), keeping(0, /*downOnly=*/true));
    EXPECT_EQ(countOf(plan, "glass"), 0u);
    EXPECT_EQ(countOf(plan, "copy Content>Local"), 0u);
    EXPECT_EQ(only(plan, {"damage"}), (Lines{"damage [177,542 223,558]"}));
}

TEST(FramePlanRetained, ContentUnderAnOverlayThatReadsNothingIsOnlyCopied) {
    const auto scene = [](float fill) {
        GlassScene s = pageUnderBar(pageWith(fill, -1.0f));
        s.active_layer = CompositorLayer::Overlay;
        s.push_quad(quadAt(10, 10, 100, 100)); // Over the first content quad.
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0.2f), keeping());
    EXPECT_EQ(planOf(planner, scene(0.9f), keeping()), (Lines{
        "restore Background [17,17 63,63] into Content",
        "quad #1x2 reads Background into Content in [17,17 63,63]",
        "copy Content>Composite [17,17 63,63]",
        "quad #3x1 reads Background into Composite in [17,17 63,63]",
        "damage [17,17 63,63]",
        "present Composite",
    }));
}

TEST(FramePlanRetained, ABackgroundThatChangedAllOverIsDrawnThroughToTheOverlay) {
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    Page dark;
    dark.wallpaperFill = 0.1f;
    // Nothing reads the background itself, so it is not captured; and there is one target.
    const Lines through = {
        "clear into Content",
        "quad #0x1 reads Background into Content",
        "quad #1x2 reads Background into Content",
        "copy Content>Local.0 [0,644 400,800]",
        "glass BgSingle #0x1 +interior reads Local into Content in [31,675 369,785]",
        "quad #3x1 reads Local into Content in [31,675 369,785]",
        "glass FgSingle #0x1 reads Local into Content in [31,675 369,785]",
        "damage [0,0 400,800]",
        "present Content",
    };
    EXPECT_EQ(brief(planOf(planner, pageUnderBar(dark), keeping())), through);
    EXPECT_EQ(planOf(planner, pageUnderBar(dark), keeping()), (Lines{"present Content"}));
    // As long as it goes on changing.
    dark.wallpaperFill = 0.2f;
    EXPECT_EQ(brief(planOf(planner, pageUnderBar(dark), keeping())), through);
    // Once less of it changes each layer is drawn whole and kept, and from then on in part.
    dark.barY = 690.0f;
    const Lines settled = brief(planOf(planner, pageUnderBar(dark), keeping()));
    EXPECT_EQ(settled[0], "clear into Content");
    EXPECT_EQ(countOf(settled, "copy Content>Background.0 [0,0 400,800]"), 1u);
    EXPECT_EQ(settled.back(), "present Composite");
    dark.firstFill = 0.9f;
    EXPECT_EQ(brief(planOf(planner, pageUnderBar(dark), keeping()))[0], "restore Background [17,17 63,63] into Content");
}

// Most of a page is of the Background layer: all that comes before its first glass.
TEST(FramePlanRetained, WhatChangesInTheBackgroundLayerIsRedrawnWhereItIs) {
    const auto scene = [](float fill) {
        GlassScene s = emptyScene();
        pushOpaqueWallpaper(s);
        QuadInstance q = quadAt(20, 20, 40, 40);
        q.fill_r = q.fill2_r = fill;
        s.push_quad(q);
        s.active_layer = CompositorLayer::Overlay;
        pushGlassCard(s, glassAt(50, 700, 300, 60));
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0.2f), keeping());
    // The wallpaper hides what was there, so there is nothing to clear; and nothing the bar reads
    // is within reach.
    EXPECT_EQ(planOf(planner, scene(0.4f), keeping()), (Lines{
        "quad #0x2 reads Background into Content in [17,17 63,63]",
        "copy Content>Composite [17,17 63,63]",
        "damage [17,17 63,63]",
        "present Composite",
    }));
}

// PLAN.md A2 #7: the native renderer's own key left the clip out and kept the old wallpaper.
TEST(FramePlanRetained, ABackgroundClipThatMovedRedrawsEverything) {
    const auto scene = [](float clipX) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        const uint32_t clip = s.push_clip({clipX, 200.0f, 140.0f, 240.0f});
        s.active_layer = CompositorLayer::Background;
        QuadInstance band = quadAt(0, 180, 400, 280);
        band.clip_id = clip;
        s.push_quad(band);
        s.active_layer = CompositorLayer::Content;
        s.push_quad(quadAt(20, 20, 40, 40));
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(40), keeping());
    EXPECT_EQ(planOf(planner, scene(40), keeping()), (Lines{"present Content"}));
    const Lines plan = planOf(planner, scene(180), keeping());
    EXPECT_EQ(plan[0], "clear into Content");
    EXPECT_EQ(only(plan, {"damage"}), (Lines{"damage [0,0 400,800]"}));
}

TEST(FramePlanRetained, LayersThatWereLostAreDrawnAgainOverTheKeptBackground) {
    const GlassScene scene = pageUnderBar();
    FramePlanner planner;
    planOf(planner, scene, keeping());
    EXPECT_EQ(brief(planOf(planner, scene, keeping(kFrameLostLayers))), (Lines{
        "restore Background [0,0 400,800] into Content",
        "quad #1x2 reads Background into Content",
        "copy Content>Local.0 [0,644 400,800]",
        "copy Content>Composite [0,0 400,800]",
        "glass BgSingle #0x1 +interior reads Local into Composite in [31,675 369,785]",
        "quad #3x1 reads Local into Composite in [31,675 369,785]",
        "glass FgSingle #0x1 reads Local into Composite in [31,675 369,785]",
        "damage [0,0 400,800]",
        "present Composite",
    }));
}

TEST(FramePlanRetained, LostPyramidsTakeTheLayersWithThem) {
    const GlassScene scene = pageUnderBar();
    FramePlanner planner;
    planOf(planner, scene, keeping());
    const Lines plan = brief(planOf(planner, scene, keeping(kFrameLostPyramids)));
    EXPECT_EQ(plan[0], "clear into Content");
    EXPECT_EQ(countOf(plan, "copy Content>Background.0"), 1u);
    EXPECT_EQ(countOf(plan, "copy Content>Local.0"), 1u);
    EXPECT_EQ(only(plan, {"damage"}), (Lines{"damage [0,0 400,800]"}));
}

TEST(FramePlanRetained, AnotherTargetSizeKeepsNoLayer) {
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    EXPECT_EQ(planOf(planner, pageUnderBar(), keeping()), (Lines{"present Composite"}));

    GlassScene larger = pageUnderBar();
    larger.viewport_w = 500.0f;
    const Lines plan = planOf(planner, larger, keeping());
    EXPECT_EQ(plan[0], "clear into Content");
    EXPECT_EQ(only(plan, {"damage"}), (Lines{"damage [0,0 500,800]"}));
}

// An atlas place that changes hands between two frames: the instance is the same but for its
// serial. Only where it is drawn is redrawn, whichever kind of sprite it is.
TEST(FramePlanRetained, AnotherPictureInTheSameAtlasPlaceIsDrawnAgain) {
    const auto scene = [](uint32_t glyph, uint32_t picture) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        MonoSpriteInstance text = spriteAt(20, 20, 20, 30, kSpriteVibrancyNone);
        text.atlas_serial = glyph;
        s.push_mono_sprite(text);
        PolySpriteInstance emoji{};
        emoji.x = 200; emoji.y = 200; emoji.w = 30; emoji.h = 30;
        emoji.atlas_serial = picture;
        s.push_poly_sprite(emoji);
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(1, 2), keeping());
    EXPECT_EQ(planOf(planner, scene(1, 2), keeping()), (Lines{"present Content"}));
    const Lines glyph = planOf(planner, scene(3, 2), keeping());
    EXPECT_EQ(countOf(glyph, "damage"), 1u);
    EXPECT_EQ(only(glyph, {"damage"}), (Lines{"damage [19,19 41,51]"}));
    const Lines picture = planOf(planner, scene(3, 4), keeping());
    EXPECT_EQ(only(picture, {"damage"}), (Lines{"damage [199,199 231,231]"}));
}

TEST(FramePlanRetained, AChangeOfCapabilityKeepsNoLayer) {
    const GlassScene scene = pageUnderBar();
    FramePlanner planner;
    planOf(planner, scene, keeping());
    // A plan without retained layers draws into the scene target, which may be the texture of a
    // kept layer.
    EXPECT_EQ(planOf(planner, scene).back(), "present");
    const Lines plan = planOf(planner, scene, keeping());
    EXPECT_EQ(only(plan, {"damage"}), (Lines{"damage [0,0 400,800]"}));
    EXPECT_EQ(countOf(plan, "glass"), 2u);

    planOf(planner, scene, keeping(0, /*downOnly=*/true));
    EXPECT_EQ(planOf(planner, scene, keeping(0, true)), (Lines{"present Composite"}));
    EXPECT_EQ(only(planOf(planner, scene, keeping(0, false)), {"damage"}), (Lines{"damage [0,0 400,800]"}));
}

TEST(FramePlanRetained, ThePointerRedrawsGlassAndNothingElse) {
    GlassScene scene = pageUnderBar();
    FramePlanner planner;
    planOf(planner, scene, keeping());
    scene.pointer_x = 0.9f;
    EXPECT_EQ(planOf(planner, scene, keeping()), (Lines{
        "copy Content>Composite [31,675 369,785]",
        "glass BgSingle #0x1 +interior reads Local into Composite in [31,675 369,785]",
        "quad #3x1 reads Local into Composite in [31,675 369,785]",
        "glass FgSingle #0x1 reads Local into Composite in [31,675 369,785]",
        "damage [31,675 369,785]",
        "present Composite",
    }));

    // No glass, no light to move.
    GlassScene page = pageUnderBar(pageWith(0.2f, -1.0f));
    FramePlanner pagePlanner;
    planOf(pagePlanner, page, keeping());
    page.pointer_y = 0.9f;
    EXPECT_EQ(planOf(pagePlanner, page, keeping()), (Lines{"present Content"}));
}

TEST(FramePlanRetained, AnInstanceThatCameOrWentIsAllTheDamage) {
    // Three content quads in a row, then one more between the first two, then gone again.
    const auto scene = [](bool withMiddle) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        s.push_quad(quadAt(20, 20, 40, 40));
        if (withMiddle) s.push_quad(quadAt(180, 400, 40, 40));
        s.push_quad(quadAt(300, 20, 40, 40));
        s.push_quad(quadAt(300, 700, 40, 40));
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(false), keeping());
    EXPECT_EQ(only(planOf(planner, scene(true), keeping()), {"restore", "damage"}),
              (Lines{"restore Background [177,397 223,443] into Content", "damage [177,397 223,443]"}));
    EXPECT_EQ(only(planOf(planner, scene(false), keeping()), {"restore", "damage"}),
              (Lines{"restore Background [177,397 223,443] into Content", "damage [177,397 223,443]"}));
}

TEST(FramePlanRetained, InstancesThatChangePlacesInPaintOrderAreBothDamage) {
    // The same two overlapping quads, drawn in the other order.
    const auto scene = [](bool swapped) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        QuadInstance a = quadAt(100, 100, 100, 100), b = quadAt(150, 150, 100, 100);
        b.fill_r = b.fill2_r = 1.0f;
        s.push_quad(swapped ? b : a);
        s.push_quad(swapped ? a : b);
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(false), keeping());
    EXPECT_EQ(only(planOf(planner, scene(true), keeping()), {"damage"}), (Lines{"damage [97,97 253,253]"}));
}

TEST(FramePlanRetained, DamageIsAtMostFourRectanglesAndTheWholeWhenItIsMostOfTheScreen) {
    // A grid of small quads far apart; `changed` says which of them are bright.
    const auto scene = [](uint32_t changed, float sheetFill = 0.0f) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        QuadInstance sheet = quadAt(10, 10, 380, 700); // More than three quarters of the screen.
        sheet.fill_r = sheet.fill2_r = sheetFill;
        s.push_quad(sheet);
        for (uint32_t i = 0; i < 8; ++i) {
            QuadInstance q = quadAt(20.0f + static_cast<float>(i % 2) * 300.0f, 20.0f + static_cast<float>(i / 2) * 200.0f, 20, 20);
            q.fill_r = q.fill2_r = (changed >> i) & 1u ? 1.0f : 0.0f;
            s.push_quad(q);
        }
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0), keeping());
    // Two change: two rectangles.
    EXPECT_EQ(only(planOf(planner, scene(0b00000011), keeping()), {"damage"}),
              (Lines{"damage [17,17 43,43]", "damage [317,17 343,43]"}));
    // Six change: joined until four are left, the cheapest unions first.
    EXPECT_EQ(countOf(planOf(planner, scene(0b11111100), keeping()), "damage"), 4u);
    // The sheet under them: most of the screen, so the layer is drawn whole.
    EXPECT_EQ(only(planOf(planner, scene(0b11111100, 1.0f), keeping()), {"restore", "damage"}),
              (Lines{"restore Background [0,0 400,800] into Content", "damage [0,0 400,800]"}));
}

TEST(FramePlanRetained, RectanglesNearEachOtherAreRedrawnAsOne) {
    // Two quads 20 points apart (less than kDamageMergeGapPts) and one far away.
    const auto scene = [](float fill) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        for (const float x : {20.0f, 60.0f, 300.0f}) {
            QuadInstance q = quadAt(x, 20, 20, 20);
            q.fill_r = q.fill2_r = fill;
            s.push_quad(q);
        }
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0.0f), keeping());
    EXPECT_EQ(only(planOf(planner, scene(1.0f), keeping()), {"damage"}), (Lines{"damage [17,17 83,43]", "damage [297,17 323,43]"}));
}

TEST(FramePlanRetained, AnInstanceIsDamagedAsFarAsItsShaderDraws) {
    // One content instance that changes colour: the damage is where it can draw.
    const auto damageOf = [](const std::function<void(GlassScene&, float)>& push) {
        const auto scene = [&](float tone) {
            GlassScene s = emptyScene();
            pushWallpaper(s);
            s.active_layer = CompositorLayer::Content;
            push(s, tone);
            return s;
        };
        FramePlanner planner;
        planOf(planner, scene(0.1f), keeping());
        return only(planOf(planner, scene(0.9f), keeping()), {"damage"});
    };
    // A shadow: its rectangle moved by its offset, grown by 2.5 times its blur and 4 points.
    EXPECT_EQ(damageOf([](GlassScene& s, float tone) {
        ShadowInstance sh{};
        sh.x = 100; sh.y = 100; sh.w = 100; sh.h = 100;
        sh.blur = 20; sh.offset_y = 10;
        sh.color_a = tone;
        s.push_shadow(sh);
    }), (Lines{"damage [45,55 255,265]"}));
    // A glow of 10 points: 12 points beyond its quad.
    EXPECT_EQ(damageOf([](GlassScene& s, float tone) {
        QuadInstance q = quadAt(100, 100, 100, 100);
        set_quad_mode(q, QuadMode::Glow);
        q.edge_width = 10.0f;
        q.edge_a = tone;
        s.push_quad(q);
    }), (Lines{"damage [87,87 213,213]"}));
    // A beam that fades out 10 points from its line: 12 points beyond the line.
    EXPECT_EQ(damageOf([](GlassScene& s, float tone) {
        QuadInstance q = quadAt(100, 100, 100, 0);
        set_quad_mode(q, QuadMode::Beam);
        q.edge_width = 10.0f;
        q.fill_r = tone;
        s.push_quad(q);
    }), (Lines{"damage [87,87 213,113]"}));
    // A border is inside the quad: a Fill with one reaches no further than a Fill without.
    EXPECT_EQ(damageOf([](GlassScene& s, float tone) {
        QuadInstance q = quadAt(100, 100, 100, 100);
        q.edge_width = 10.0f;
        q.edge_a = tone;
        s.push_quad(q);
    }), (Lines{"damage [97,97 203,203]"}));
    // A quad turned about its centre: the square of its diagonal (100 x 0 -> 100 x 100), and
    // the 1.5 points every Fill has.
    EXPECT_EQ(damageOf([](GlassScene& s, float tone) {
        QuadInstance q = quadAt(100, 150, 100, 0);
        q.rotation = 0.5f;
        q.fill_r = q.fill2_r = tone;
        s.push_quad(q);
    }), (Lines{"damage [97,97 203,203]"}));
    // A sprite turned about its centre: the square of its diagonal (100 x 0 -> 100 x 100).
    EXPECT_EQ(damageOf([](GlassScene& s, float tone) {
        MonoSpriteInstance sp = spriteAt(100, 150, 100, 0, kSpriteVibrancyNone);
        sp.rotation = 0.5f;
        sp.color_r = tone;
        s.push_mono_sprite(sp);
    }), (Lines{"damage [99,99 201,201]"}));
    // A frosted glass and its shadow: 18 points to the sides, 24 above and below; its
    // foreground batch is the same glass.
    EXPECT_EQ(damageOf([](GlassScene& s, float tone) {
        GlassInstance g = glassAt(100, 100, 100, 100);
        g.tint_a = tone;
        s.push_glass_fg(s.push_glass_bg(g));
    }), (Lines{"damage [81,75 219,225]"}));
    // A JFA glass: 32 points all round.
    EXPECT_EQ(damageOf([](GlassScene& s, float tone) {
        JfaGlassInstance jg = jfaAt(100, kJfaShapeGlyphMask);
        jg.tint_a = tone;
        s.push_jfa_glass(jg);
    }), (Lines{"damage [67,67 173,173]"}));
}

TEST(FramePlanRetained, AQuadBatchThatChangesPipelineIsRedrawnWhole) {
    // Two quads in one batch. When one becomes a gradient the batch is no longer one the
    // simple quad pipeline draws, so the other quad is drawn by another pipeline too.
    const auto scene = [](float secondEnd) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        s.push_quad(quadAt(20, 20, 40, 40));
        QuadInstance second = quadAt(300, 600, 40, 40);
        second.fill2_r = secondEnd;
        s.push_quad(second);
        return s;
    };
    ASSERT_EQ(scene(0.0f).batches.size(), 2u);
    EXPECT_TRUE(FramePlanner::quad_batch_is_simple(scene(0.0f), scene(0.0f).batches[1]));
    EXPECT_FALSE(FramePlanner::quad_batch_is_simple(scene(1.0f), scene(1.0f).batches[1]));
    FramePlanInputs twoPipelines = keeping();
    twoPipelines.simple_quad_pipeline = true;
    FramePlanner planner;
    planOf(planner, scene(0.0f), twoPipelines);
    EXPECT_EQ(only(planOf(planner, scene(1.0f), twoPipelines), {"damage"}), (Lines{"damage [17,17 63,63]", "damage [297,597 343,643]"}));
    // A gradient that changes while the batch stays on the full pipeline: that quad alone.
    EXPECT_EQ(only(planOf(planner, scene(0.5f), twoPipelines), {"damage"}), (Lines{"damage [297,597 343,643]"}));

    // A renderer with the one pipeline draws the other quad as it did.
    FramePlanner onePipeline;
    planOf(onePipeline, scene(0.0f), keeping());
    EXPECT_EQ(only(planOf(onePipeline, scene(1.0f), keeping()), {"damage"}), (Lines{"damage [297,597 343,643]"}));
}

TEST(FramePlanRetained, AnEffectThatMovesOnIsRedrawnWhereItIs) {
    const auto scene = [](float time) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        EffectInstance e{};
        e.x = 20.0f; e.y = 20.0f; e.w = 40.0f; e.h = 40.0f;
        e.effect = 7;
        e.time_sec = time;
        s.push_effect(e);
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0.0f), keeping());
    EXPECT_EQ(only(planOf(planner, scene(0.0f), keeping()), {"damage"}), (Lines{}));
    EXPECT_EQ(only(planOf(planner, scene(0.1f), keeping()), {"damage"}), (Lines{"damage [17,17 63,63]"}));
}

TEST(FramePlanRetained, AnEffectOnATiltedPlaneIsRedrawnWhereItIsSeen) {
    const auto damageAt = [](float tilt) {
        const auto scene = [tilt](float time) {
            GlassScene s = emptyScene();
            pushWallpaper(s);
            s.active_layer = CompositorLayer::Content;
            EffectInstance e{};
            e.x = 20.0f; e.y = 20.0f; e.w = 40.0f; e.h = 40.0f;
            e.clip_id = s.push_plane(0, {0, 0, s.viewport_w, s.viewport_h}, 0.0f, tilt);
            e.time_sec = time;
            s.push_effect(e);
            return s;
        };
        FramePlanner planner;
        planOf(planner, scene(0.0f), keeping());
        return only(planOf(planner, scene(0.1f), keeping()), {"damage"});
    };
    EXPECT_EQ(damageAt(0.0f), (Lines{"damage [17,17 63,63]"}));
    ASSERT_EQ(damageAt(0.5f).size(), 1u);
    EXPECT_NE(damageAt(0.5f), damageAt(0.0f));
}

TEST(FramePlanRetained, AGlassBatchIsOneThingToRedraw) {
    // Two glasses in one merged batch; one changes, both are drawn again.
    const auto scene = [](float tint) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        GlassInstance a = glassAt(40, 100, 100, 60, /*mergeGroup=*/1), b = glassAt(40, 400, 100, 60, 1);
        b.tint_a = tint;
        const uint32_t first = s.push_glass_bg(a);
        s.push_glass_bg(b);
        s.push_glass_fg(first, 2);
        return s;
    };
    ASSERT_EQ(scene(0.1f).batches.size(), 3u); // Wallpaper, GlassBg x2, GlassFg x2.
    FramePlanner planner;
    planOf(planner, scene(0.1f), keeping());
    EXPECT_EQ(only(planOf(planner, scene(0.2f), keeping()), {"damage"}), (Lines{"damage [21,75 159,485]"}));
}

TEST(FramePlanRetained, AnExternalTextureIsDamageEveryFrame) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(20, 20, 40, 40));
    PolySpriteInstance video{};
    video.x = 100; video.y = 300; video.w = 200; video.h = 100;
    scene.push_poly_sprite(video, /*external_tex_id=*/7);
    ASSERT_EQ(scene.content_layer_hash(), 0u);

    FramePlanner planner;
    planOf(planner, scene, keeping());
    for (int frame = 0; frame < 2; ++frame) {
        EXPECT_EQ(planOf(planner, scene, keeping()), (Lines{
            "restore Background [99,299 301,401] into Content",
            "poly #0x1 reads Background into Content in [99,299 301,401]",
            "damage [99,299 301,401]",
            "present Content",
        }));
    }
}

// The picture an image texture holds never changes, so unlike a video it is kept, and drawn
// again only where it is given another one.
TEST(FramePlanRetained, AnImageWithATextureOfItsOwnIsKept) {
    const auto scene = [](uint32_t texture, CompositorLayer layer = CompositorLayer::Content) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = layer;
        PolySpriteInstance photo{};
        photo.x = 100; photo.y = 300; photo.w = 200; photo.h = 100;
        s.push_image_sprite(photo, texture);
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(5), keeping());
    EXPECT_EQ(planOf(planner, scene(5), keeping()), (Lines{"present Content"}));
    EXPECT_EQ(only(planOf(planner, scene(6), keeping()), {"damage"}), (Lines{"damage [99,299 301,401]"}));

    // In the background too.
    EXPECT_NE(scene(5, CompositorLayer::Background).background_hash(), 0u);
    EXPECT_NE(scene(5, CompositorLayer::Background).background_hash(), scene(6, CompositorLayer::Background).background_hash());
}

TEST(FramePlanRetained, OverlappingContentGlassesAreDrawnWholeWhenTheContentChanges) {
    // The second glass reads a capture of the content under it, which cannot be taken from a
    // target that already holds what is drawn over it.
    const auto scene = [](float tint) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        GlassInstance lower = glassAt(50, 100, 200, 200);
        lower.tint_a = tint;
        pushGlassCard(s, lower);
        pushGlassCard(s, glassAt(150, 250, 200, 200));
        s.active_layer = CompositorLayer::Overlay;
        pushGlassCard(s, glassAt(50, 700, 300, 60));
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0.1f), keeping());
    EXPECT_EQ(planOf(planner, scene(0.1f), keeping()), (Lines{"present Composite"}));
    const Lines plan = brief(planOf(planner, scene(0.2f), keeping()));
    EXPECT_EQ(plan[0], "restore Background [0,0 400,800] into Content");
    // The overlapping glass's capture, then the overlay's, which the first one wrote over.
    EXPECT_EQ(countOf(plan, "copy Content>Local.0"), 2u);
    EXPECT_EQ(only(plan, {"copy Content>Composite", "damage"}), (Lines{"copy Content>Composite [0,0 400,800]", "damage [0,0 400,800]"}));
    for (const std::string& line : only(plan, {"glass", "quad"})) {
        if (line.find("into Content") != std::string::npos) {
            EXPECT_EQ(line.find(" in ["), std::string::npos) << line;
        }
    }
}

TEST(FramePlanRetained, AGlassOfADisplaySceneShowsWhatLiesUnderIt) {
    // A bar, a card below it, and a bar over the card.
    const auto scene = [](ColorModel model, float cardY) {
        GlassScene s = emptyScene();
        s.color_model = model;
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        pushGlassCard(s, glassAt(50, 100, 300, 60));
        s.push_quad(quadAt(20, cardY, 360, 200));
        pushGlassCard(s, glassAt(50, 500, 300, 60));
        return s;
    };
    const auto captures = [](const GlassScene& s) {
        FramePlanner planner;
        return countOf(brief(planOf(planner, s, keeping())), "copy Content>Local.0");
    };
    EXPECT_EQ(captures(scene(ColorModel::Display, 450)), 1u);
    // Nothing is under it, so nothing is captured for it.
    EXPECT_EQ(captures(scene(ColorModel::Display, 200)), 0u);
    // In the other kind of scene a content glass shows the background.
    EXPECT_EQ(captures(scene(ColorModel::Light, 450)), 0u);
}

VariableBlurInstance blurAt(float x, float y, float w, float h) {
    VariableBlurInstance vb{};
    vb.x = x;
    vb.y = y;
    vb.w = w;
    vb.h = h;
    vb.max_blur_lod = 3.0f;
    return vb;
}

// The words of a page under the blur of a bar are blurred, not covered with the blurred background: whether some glass was
// drawn before them, which puts them on the Content layer, or not.
TEST(FramePlanRetained, ABlurOfADisplaySceneShowsWhatLiesUnderIt) {
    const auto scene = [](ColorModel model, bool hasGlass, float wordsY) {
        GlassScene s = emptyScene();
        s.color_model = model;
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Auto;
        if (hasGlass) pushGlassCard(s, glassAt(50, 600, 300, 60));
        s.push_quad(quadAt(20, wordsY, 200, 20));
        s.push_variable_blur(blurAt(0, 0, 400, 54));
        return s;
    };
    const auto plan = [](const GlassScene& s) {
        FramePlanner planner;
        return planOf(planner, s, keeping());
    };
    const Lines covered = plan(scene(ColorModel::Display, true, 10));
    const auto words = std::find_if(covered.begin(), covered.end(), [](const std::string& l) { return l.rfind("quad #2x1", 0) == 0; });
    const auto copy = std::find_if(covered.begin(), covered.end(), [](const std::string& l) { return l.rfind("copy Content>Local.0", 0) == 0; });
    const auto blur = std::find_if(covered.begin(), covered.end(), [](const std::string& l) { return l.rfind("varblur #0x1 reads Local", 0) == 0; });
    EXPECT_TRUE(words < copy && copy < blur && blur != covered.end());
    // Without a glass the words are of the background, and with none under it there is nothing else to show.
    for (const auto& s : {scene(ColorModel::Display, false, 10), scene(ColorModel::Display, true, 300), scene(ColorModel::Light, true, 10)}) {
        const Lines lines = plan(s);
        EXPECT_EQ(countOf(lines, "copy Content>Local.0"), 0u);
        EXPECT_EQ(countOf(lines, "varblur #0x1 reads Background"), 1u);
    }
}

// In a pane of glass, whose foreground comes after all that is in it, the blur does not read what the pane does.
TEST(FramePlan, ABlurInAGlassReadsWhatIsInTheGlass) {
    GlassScene s = emptyScene();
    s.color_model = ColorModel::Display;
    pushWallpaper(s);
    s.active_layer = CompositorLayer::Content;
    s.push_quad(quadAt(0, 0, 400, 800));
    const uint32_t pane = s.push_glass_bg(glassAt(20, 20, 300, 700));
    s.push_quad(quadAt(40, 30, 200, 20));
    s.push_variable_blur(blurAt(20, 20, 300, 54));
    s.push_glass_fg(pane);
    const Lines lines = planOf(s);
    EXPECT_EQ(countOf(lines, "copy Scene>Local.0"), 2u);
    EXPECT_EQ(countOf(lines, "varblur #0x1 reads Local"), 1u);
}

TEST(FramePlanRetained, AnOverlayThatGoesAndComesBackLeavesTheContentAlone) {
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    // Gone: the content is presented, all of it new to the screen, and nothing is drawn.
    EXPECT_EQ(planOf(planner, pageUnderBar(pageWith(0.2f, -1.0f)), keeping()), (Lines{"damage [0,0 400,800]", "present Content"}));
    EXPECT_EQ(planOf(planner, pageUnderBar(pageWith(0.2f, -1.0f)), keeping()), (Lines{"present Content"}));
    // Back: the composite is made again; the capture of the content, which did not change, is still good.
    EXPECT_EQ(planOf(planner, pageUnderBar(), keeping()), (Lines{
        "copy Content>Composite [0,0 400,800]",
        "glass BgSingle #0x1 +interior reads Local into Composite in [31,675 369,785]",
        "quad #3x1 reads Local into Composite in [31,675 369,785]",
        "glass FgSingle #0x1 reads Local into Composite in [31,675 369,785]",
        "damage [0,0 400,800]",
        "present Composite",
    }));
}

TEST(FramePlanRetained, ContentThatChangedWhileNoOverlayReadItIsCapturedAgain) {
    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    planOf(planner, pageUnderBar(pageWith(0.9f, -1.0f)), keeping());
    EXPECT_EQ(countOf(planOf(planner, pageUnderBar(pageWith(0.9f)), keeping()), "copy Content>Local.0"), 1u);
}

TEST(FramePlanRetained, AnOverlayOverABareBackgroundCapturesTheBackgroundFromContent) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    FramePlanner planner;
    EXPECT_EQ(planOf(planner, scene, keeping()), (Lines{"clear into Content", "quad #0x1 reads Background into Content", "damage [0,0 400,800]", "present Content"}));
    EXPECT_EQ(planOf(planner, scene, keeping()), (Lines{"present Content"}));
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(50, 700, 300, 60));
    const Lines plan = brief(planOf(planner, scene, keeping()));
    EXPECT_EQ(plan[0], "copy Content>Background.0 [0,0 400,800]");
    // The Content target is the background: no capture of it for the overlay.
    EXPECT_EQ(countOf(plan, "copy Content>Local"), 0u);
    EXPECT_EQ(countOf(plan, "copy Content>Composite [0,0 400,800]"), 1u);
    EXPECT_EQ(countOf(plan, "restore"), 0u);
    EXPECT_EQ(planOf(planner, scene, keeping()), (Lines{"present Composite"}));
}

TEST(FramePlanRetained, ASceneOutOfLayerOrderIsPlannedWithoutKeptLayers) {
    GlassScene interleaved = emptyScene();
    pushWallpaper(interleaved);
    interleaved.active_layer = CompositorLayer::Overlay;
    interleaved.push_quad(quadAt(60, 240, 160, 160));
    interleaved.active_layer = CompositorLayer::Content;
    interleaved.push_quad(quadAt(140, 280, 160, 160));

    FramePlanner planner;
    planOf(planner, pageUnderBar(), keeping());
    // The same as a planner that was never asked to keep layers; both hold this background.
    FramePlanner plain;
    planOf(plain, pageUnderBar());
    const Lines plan = planOf(planner, interleaved, keeping());
    EXPECT_EQ(plan, planOf(plain, interleaved));
    EXPECT_EQ(plan, (Lines{"restore Background [0,0 400,800]", "quad #1x1 reads Background", "quad #2x1 reads Background", "present"}));
    // The scene target may be a kept layer's texture: the next frame in order starts over.
    EXPECT_EQ(only(planOf(planner, pageUnderBar(), keeping()), {"damage"}), (Lines{"damage [0,0 400,800]"}));
}

TEST(FramePlanRetained, AJfaGlassOutsideTheDamageIsNotDrawnAndItsFieldNotBuilt) {
    const auto scene = [](float fill) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        s.push_jfa_glass(jfaAt(40, kJfaShapeGlyphMask, 0.0f));
        s.push_jfa_glass(jfaAt(300, kJfaShapeGlyphMask, 0.5f));
        QuadInstance q = quadAt(20, 600, 40, 40);
        q.fill_r = q.fill2_r = fill;
        s.push_quad(q);
        return s;
    };
    FramePlanner planner;
    EXPECT_EQ(countOf(planOf(planner, scene(0.1f), keeping(kFrameLostJfaFields)), "field"), 2u);
    Lines plan = planOf(planner, scene(0.9f), keeping());
    EXPECT_EQ(countOf(plan, "jfa"), 0u);
    EXPECT_EQ(countOf(plan, "field"), 0u);
    // The first glass changes: it alone is drawn, with the field it has.
    GlassScene moved = scene(0.9f);
    moved.jfa_glasses[0].tint_a = 0.5f;
    plan = planOf(planner, moved, keeping());
    EXPECT_EQ(only(plan, {"jfa", "field"}), (Lines{"jfa #0 field 0 reads Background into Content in [7,67 113,173]"}));
}

TEST(FramePlanRetained, EveryRectangleIsInsideTheTargetAndEveryPlanEndsWithPresent) {
    FramePlanner planner;
    const Page pages[] = {pageWith(0.2f), pageWith(0.9f), pageWith(0.9f, 40.0f), pageWith(0.1f, 780.0f), pageWith(0.1f, -1.0f), pageWith(0.4f, 300.0f)};
    for (const Page& page : pages) {
        const GlassScene scene = pageUnderBar(page);
        const auto& steps = planner.plan(scene, keeping());
        ASSERT_FALSE(steps.empty());
        EXPECT_EQ(static_cast<FrameStepKind>(steps.back().kind), FrameStepKind::Present);
        for (const FramePlanStep& step : steps) {
            const FrameStepKind kind = static_cast<FrameStepKind>(step.kind);
            if (kind == FrameStepKind::BlurDown || kind == FrameStepKind::BlurUp || kind == FrameStepKind::CopyToPyramid) continue;
            EXPECT_LE(step.x0, step.x1);
            EXPECT_LE(step.y0, step.y1);
            EXPECT_LE(step.x1, 400u);
            EXPECT_LE(step.y1, 800u);
            if (kind == FrameStepKind::Damage || kind == FrameStepKind::CopyTarget) {
                EXPECT_LT(step.x0, step.x1);
                EXPECT_LT(step.y0, step.y1);
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// What the layer hashes take in (GlassScene::content_layer_hash, overlay_layer_hash).
// ---------------------------------------------------------------------------------------------

TEST(LayerHash, ALayerIsHashedByWhatItDrawsAlone) {
    const GlassScene base = pageUnderBar();
    // Another layer's instances and the background's colour are not in it.
    EXPECT_EQ(pageUnderBar(pageWith(0.2f, 600.0f)).content_layer_hash(), base.content_layer_hash());
    EXPECT_NE(pageUnderBar(pageWith(0.2f, 600.0f)).overlay_layer_hash(), base.overlay_layer_hash());
    EXPECT_NE(pageUnderBar(pageWith(0.9f)).content_layer_hash(), base.content_layer_hash());
    EXPECT_EQ(pageUnderBar(pageWith(0.9f)).overlay_layer_hash(), base.overlay_layer_hash());
    Page dark;
    dark.wallpaperFill = 0.1f;
    EXPECT_EQ(pageUnderBar(dark).content_layer_hash(), base.content_layer_hash());
    EXPECT_NE(pageUnderBar(dark).background_hash(), base.background_hash());
    // The size of the screen is.
    GlassScene scaled = pageUnderBar();
    scaled.scale_factor = 2.0f;
    EXPECT_NE(scaled.content_layer_hash(), base.content_layer_hash());
    EXPECT_NE(base.content_layer_hash(), 0u);
    EXPECT_NE(base.overlay_layer_hash(), base.content_layer_hash());
}

TEST(LayerHash, ThePointerCountsOnlyWhereThereIsGlass) {
    GlassScene scene = pageUnderBar();
    const uint64_t content = scene.content_layer_hash(), overlay = scene.overlay_layer_hash();
    scene.pointer_x = 0.9f;
    EXPECT_EQ(scene.content_layer_hash(), content);
    EXPECT_NE(scene.overlay_layer_hash(), overlay);
}

TEST(LayerHash, ClipsCountByValueAndOnlyWhereTheLayerIsDrawnThroughThem) {
    // A content quad through a clip; the overlay adds a clip of its own before or after it.
    const auto scene = [](float clipX, bool overlayClipFirst) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        uint32_t other = 0;
        if (overlayClipFirst) other = s.push_clip({0.0f, 0.0f, 50.0f, 50.0f});
        const uint32_t clip = s.push_clip({clipX, 100.0f, 200.0f, 200.0f});
        if (!overlayClipFirst) other = s.push_clip({0.0f, 0.0f, 50.0f, 50.0f});
        s.active_layer = CompositorLayer::Content;
        QuadInstance q = quadAt(100, 100, 200, 200);
        q.clip_id = clip;
        s.push_quad(q);
        s.active_layer = CompositorLayer::Overlay;
        QuadInstance o = quadAt(0, 0, 50, 50);
        o.clip_id = other;
        s.push_quad(o);
        return s;
    };
    // The clip table in another order: the ids differ, the clips do not.
    ASSERT_NE(scene(100, false).quads[1].clip_id, scene(100, true).quads[1].clip_id);
    EXPECT_EQ(scene(100, false).content_layer_hash(), scene(100, true).content_layer_hash());
    EXPECT_EQ(scene(100, false).overlay_layer_hash(), scene(100, true).overlay_layer_hash());
    // The content's clip moves: the content's hash alone.
    EXPECT_NE(scene(120, false).content_layer_hash(), scene(100, false).content_layer_hash());
    EXPECT_EQ(scene(120, false).overlay_layer_hash(), scene(100, false).overlay_layer_hash());

    // And a planner keeps the content when only the table was reordered.
    FramePlanner planner;
    planOf(planner, scene(100, false), keeping());
    EXPECT_EQ(planOf(planner, scene(100, true), keeping()), (Lines{"present Composite"}));
    EXPECT_EQ(only(planOf(planner, scene(120, true), keeping()), {"damage"}), (Lines{"damage [97,97 303,303]"}));
}

TEST(LayerHash, AGlassIsHashedWithItsClipByValue) {
    const auto scene = [](float clipX) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        const uint32_t clip = s.push_clip({clipX, 100.0f, 200.0f, 200.0f});
        s.active_layer = CompositorLayer::Content;
        GlassInstance g = glassAt(100, 100, 200, 200);
        g.clip_id = clip;
        s.push_glass_fg(s.push_glass_bg(g));
        return s;
    };
    EXPECT_EQ(scene(100).content_layer_hash(), scene(100).content_layer_hash());
    EXPECT_NE(scene(120).content_layer_hash(), scene(100).content_layer_hash());
}

// A JFA glass is clipped like every other instance, so its clip is part of what it is drawn
// from: by value, since a clip's id is only its place among the scene's clips.
TEST(LayerHash, AJfaGlassIsHashedWithItsClipByValue) {
    const auto scene = [](float clipX, int clipsBefore) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        for (int i = 0; i < clipsBefore; ++i) s.push_clip({0.0f, 0.0f, 10.0f, 10.0f});
        const uint32_t clip = s.push_clip({clipX, 0.0f, 200.0f, 800.0f});
        s.active_layer = CompositorLayer::Content;
        JfaGlassInstance jg = jfaAt(100, kJfaShapeStar);
        jg.clip_id = clip;
        s.push_jfa_glass(jg);
        return s;
    };
    EXPECT_EQ(scene(100, 0).content_layer_hash(), scene(100, 0).content_layer_hash());
    EXPECT_NE(scene(120, 0).content_layer_hash(), scene(100, 0).content_layer_hash());
    // Another layer's clips move the id and nothing else.
    EXPECT_EQ(scene(100, 3).content_layer_hash(), scene(100, 0).content_layer_hash());
    // Retained: a clip that moves across the glass redraws it.
    FramePlanner planner;
    planOf(planner, scene(100, 0), keeping());
    EXPECT_EQ(planOf(planner, scene(100, 3), keeping()), (Lines{"present Content"}));
    EXPECT_FALSE(only(planOf(planner, scene(120, 0), keeping()), {"jfa"}).empty());
}

// A scene can hold more clips than 16 bits count. A glass in the 70000th is drawn through that
// one: the id is a whole word on every instance, so there is nothing to wrap.
TEST(LayerHash, AGlassClipIdIsAWholeWord) {
    const auto scene = [](float lastClipX) {
        GlassScene s = emptyScene();
        uint32_t clip = 0;
        for (int i = 0; i < 70000; ++i) clip = s.push_clip({i == 69999 ? lastClipX : 0.0f, 0.0f, 200.0f, 800.0f});
        s.active_layer = CompositorLayer::Content;
        GlassInstance g = glassAt(100, 100, 200, 200);
        g.clip_id = clip;
        s.push_glass_fg(s.push_glass_bg(g));
        JfaGlassInstance jg = jfaAt(100, kJfaShapeStar);
        jg.clip_id = clip;
        s.push_jfa_glass(jg);
        return s;
    };
    const GlassScene a = scene(100.0f);
    ASSERT_EQ(a.glasses[0].clip_id, 70000u);
    EXPECT_EQ(a.clip_bounds(a.glasses[0].clip_id).x, 100.0f);
    // Clip 70000 - 65536 = 4464 is another clip; moving the real one is what changes the hash.
    EXPECT_NE(scene(120.0f).content_layer_hash(), a.content_layer_hash());
    EXPECT_NE(scene(120.0f).instance_hash(BatchKind::JfaGlass, 0), a.instance_hash(BatchKind::JfaGlass, 0));
}

TEST(LayerHash, PaintOrderAndBatchesCount) {
    const auto scene = [](bool swapped) {
        GlassScene s = emptyScene();
        s.active_layer = CompositorLayer::Content;
        QuadInstance a = quadAt(100, 100, 100, 100), b = quadAt(150, 150, 100, 100);
        b.fill_r = 1.0f;
        s.push_quad(swapped ? b : a);
        s.push_quad(swapped ? a : b);
        return s;
    };
    EXPECT_NE(scene(true).content_layer_hash(), scene(false).content_layer_hash());
    // An empty layer has a hash too, and it is not "cannot tell".
    EXPECT_NE(emptyScene().content_layer_hash(), 0u);
    EXPECT_EQ(scene(false).instance_hash(BatchKind::Quad, 2), 0u); // No such instance.
    EXPECT_NE(scene(false).instance_hash(BatchKind::Quad, 0), scene(false).instance_hash(BatchKind::Quad, 1));
}

TEST(LayerHash, AnExternalTextureCannotBeToldUnchanged) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Overlay;
    PolySpriteInstance video{};
    video.w = 100.0f;
    video.h = 100.0f;
    scene.push_poly_sprite(video, /*external_tex_id=*/7);
    EXPECT_EQ(scene.overlay_layer_hash(), 0u);
    EXPECT_NE(scene.content_layer_hash(), 0u);
}

// ---------------------------------------------------------------------------------------------
// What cannot draw is not planned.
// ---------------------------------------------------------------------------------------------

MeshGradientInstance meshOver(float x, float y, float w, float h) {
    MeshGradientInstance mg{};
    mg.x = x;
    mg.y = y;
    mg.w = w;
    mg.h = h;
    return mg;
}

ShadowInstance shadowAt(float x, float y, float w, float h, float blur) {
    ShadowInstance sh{};
    sh.x = x;
    sh.y = y;
    sh.w = w;
    sh.h = h;
    sh.blur = blur;
    return sh;
}

TEST(FramePlanCull, ABatchOffTheTargetHasNoStep) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(20, 20, 40, 40));
    scene.push_shadow(shadowAt(20, 900, 40, 40, 2.0f)); // below the screen
    scene.push_quad(quadAt(20, 1000, 40, 40));          // further below
    scene.push_shadow(shadowAt(20, 100, 40, 40, 2.0f));

    EXPECT_EQ(only(planOf(scene), {"quad", "shadow"}), (Lines{
        "quad #0x1 reads Background",
        "quad #1x1 reads Background",
        "shadow #1x1 reads Background",
    }));
}

TEST(FramePlanCull, ABatchWithOneInstanceOnTheTargetIsDrawnWhole) {
    GlassScene scene = emptyScene();
    scene.push_quad(quadAt(20, 1000, 40, 40));
    scene.push_quad(quadAt(20, 2000, 40, 40));
    scene.push_quad(quadAt(20, 790, 40, 40)); // 10 points of it on screen
    ASSERT_EQ(scene.batches.size(), 1u);
    EXPECT_EQ(planOf(scene), (Lines{"clear", "quad #0x3 reads Background", "present"}));
}

TEST(FramePlanCull, AnInstanceIsOnTheTargetAsFarAsItsShaderDraws) {
    // What each kind draws beyond its rectangle (FramePlanner::k*DrawPad*): 1.5 points for a
    // quad, 2.5 times its blur and 4 for a shadow, nothing
    // for a sprite or a mesh gradient, 18 by 24 for a glass, 32 for a JFA glass.
    const auto drawn = [](const std::function<void(GlassScene&)>& push) {
        GlassScene scene = emptyScene();
        push(scene);
        const Lines plan = planOf(scene);
        return plan.size() > 2; // More than the clear and the present.
    };
    // 1 point left of the screen, and 3: a quad draws 1.5 beyond itself (and a pixel is allowed
    // for rounding).
    EXPECT_TRUE(drawn([](GlassScene& s) { s.push_quad(quadAt(-41, 100, 40, 40)); }));
    EXPECT_FALSE(drawn([](GlassScene& s) { s.push_quad(quadAt(-43, 100, 40, 40)); }));
    // A border is inside the quad, which is off the screen.
    EXPECT_FALSE(drawn([](GlassScene& s) {
        QuadInstance q = quadAt(-60, 100, 40, 40);
        q.edge_width = 20.0f;
        s.push_quad(q);
    }));
    // A shadow 100 points off the screen with a blur of 50 reaches 129: the native renderer's
    // own culling allowed every shadow 64 and dropped this one.
    EXPECT_TRUE(drawn([](GlassScene& s) { s.push_shadow(shadowAt(-140, 100, 40, 40, 50.0f)); }));
    // One 10 points off it without blur reaches 4: that culling drew this one.
    EXPECT_FALSE(drawn([](GlassScene& s) { s.push_shadow(shadowAt(-50, 100, 40, 40, 0.0f)); }));
    // A shadow is where it is cast, not where its caster is.
    EXPECT_TRUE(drawn([](GlassScene& s) {
        ShadowInstance sh = shadowAt(-100, 100, 40, 40, 0.0f);
        sh.offset_x = 70.0f;
        s.push_shadow(sh);
    }));
    EXPECT_FALSE(drawn([](GlassScene& s) { s.push_mono_sprite(spriteAt(-42, 100, 40, 40, kSpriteVibrancyNone)); }));
    EXPECT_TRUE(drawn([](GlassScene& s) { s.push_mono_sprite(spriteAt(-39, 100, 40, 40, kSpriteVibrancyNone)); }));
    // A sprite turned about its centre is as wide as its diagonal.
    EXPECT_TRUE(drawn([](GlassScene& s) {
        MonoSpriteInstance sp = spriteAt(-45, 100, 40, 40, kSpriteVibrancyNone);
        sp.rotation = 0.7f;
        s.push_mono_sprite(sp);
    }));
    EXPECT_FALSE(drawn([](GlassScene& s) { s.push_mesh_gradient(meshOver(0, 802, 400, 100)); }));
    // A glass and its shadow: 18 points to the side, 24 below.
    EXPECT_TRUE(drawn([](GlassScene& s) { s.push_glass_fg(s.push_glass_bg(glassAt(-116, 100, 100, 100))); }));
    EXPECT_FALSE(drawn([](GlassScene& s) { s.push_glass_fg(s.push_glass_bg(glassAt(-121, 100, 100, 100))); }));
    EXPECT_TRUE(drawn([](GlassScene& s) { s.push_glass_fg(s.push_glass_bg(glassAt(100, -122, 100, 100))); }));
    EXPECT_FALSE(drawn([](GlassScene& s) { s.push_glass_fg(s.push_glass_bg(glassAt(100, -127, 100, 100))); }));
    // A rectangle that is not a number may be anywhere, and one of a size below zero is a
    // rectangle all the same.
    EXPECT_TRUE(drawn([](GlassScene& s) { s.push_quad(quadAt(std::nanf(""), 100, 40, 40)); }));
    EXPECT_TRUE(drawn([](GlassScene& s) { s.push_quad(quadAt(60, 100, -40, 40)); }));
}

TEST(FramePlanCull, AJfaGlassOffTheTargetHasNoDrawAndNoField) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    scene.push_jfa_glass(jfaAt(100, kJfaShapeGlyphMask, 0.1f));
    scene.push_jfa_glass(jfaAt(-80, kJfaShapeGlyphMask, 0.3f)); // 40 wide: 40 points off, it draws 32 beyond itself
    scene.push_jfa_glass(jfaAt(-71, kJfaShapeGlyphMask, 0.5f)); // 31 points off

    const Lines plan = only(planOf(scene), {"field", "jfa"});
    EXPECT_EQ(plan, (Lines{
        "field 0 of jfa #0", "jfa #0 field 0 reads Background",
        "field 1 of jfa #2", "jfa #2 field 1 reads Background",
    }));
}

TEST(FramePlanCull, NothingIsCapturedForWhatIsNotDrawn) {
    // An overlay glass parked 30 points below the screen: it reads the backdrop 40 points
    // around itself, which is on screen, but draws only 24 below... above itself 18.
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    pushContentDot(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 830, 100, 100));
    scene.push_quad(quadAt(10, 10, 20, 20));

    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "copy Scene>Local"), 0u);
    EXPECT_EQ(countOf(plan, "glass"), 0u);
    EXPECT_EQ(plan[plan.size() - 2], "quad #3x1 reads Background");
}

TEST(FramePlanCull, TheBackgroundIsCapturedBeforeTheFirstBatchThatIsDrawnOverIt) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(20, 1000, 40, 40)); // off screen
    FramePlanner planner;
    // Nothing is drawn over the background: it is not captured, and so not kept either.
    EXPECT_EQ(planOf(planner, scene), (Lines{"clear", "quad #0x1 reads Background", "present"}));
    EXPECT_EQ(planOf(planner, scene), (Lines{"clear", "quad #0x1 reads Background", "present"}));

    scene.push_shadow(shadowAt(20, 100, 40, 40, 2.0f));
    EXPECT_EQ(planOf(planner, scene), joined({
        {"clear", "quad #0x1 reads Background"},
        wholeCapture("Background"),
        {"shadow #0x1 reads Background", "present"},
    }));
}

// A batch that is not drawn decides what it decided before: the frame is the same picture.
TEST(FramePlanCull, AGlassOffTheTargetStillCountsAsAnEarlierGlass) {
    const auto scene = [](float firstX) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        s.push_quad(quadAt(200, 20, 40, 40));
        pushGlassCard(s, glassAt(firstX, 300, 150, 100)); // glass 0
        pushGlassCard(s, glassAt(-60, 320, 200, 60));     // glass 1, over where glass 0 is
        return s;
    };
    // Glass 0 on screen: glass 1 reads a capture that has glass 0 in it.
    const Lines on = only(planOf(scene(-100)), {"glass Bg", "copy Scene>Local.0"});
    ASSERT_EQ(on.size(), 3u);
    EXPECT_EQ(on[0], "glass BgRim #0x1 +interior reads Background");
    EXPECT_EQ(on[2], "glass BgSingle #1x1 +interior reads Local");
    // Glass 0 moved off it: not drawn, and glass 1 reads the same capture as before, of what
    // is drawn under it.
    const Lines off = only(planOf(scene(-200)), {"glass Bg", "copy Scene>Local.0"});
    EXPECT_EQ(off, (Lines{on[1], on[2]}));
}

TEST(FramePlanCull, AnOverlayRunGoesOnAcrossContentThatIsNotDrawnAsItDidWhenItWas) {
    // Overlay, content, overlay: the second overlay run is captured for again, whether or not
    // the content between them can draw.
    const auto captures = [](float contentY) {
        GlassScene s = emptyScene();
        pushContentDot(s);
        s.active_layer = CompositorLayer::Overlay;
        pushGlassCard(s, glassAt(100, 100, 100, 100));
        s.active_layer = CompositorLayer::Content;
        s.push_quad(quadAt(0, contentY, 40, 40));
        s.active_layer = CompositorLayer::Overlay;
        pushGlassCard(s, glassAt(100, 500, 100, 100));
        return countOf(planOf(s), "copy Scene>Local.0");
    };
    EXPECT_EQ(captures(400), 2u);
    EXPECT_EQ(captures(4000), 2u);
}

TEST(FramePlanCull, WithRetainedLayersWhatIsOffTheTargetIsNotDrawnEither) {
    GlassScene scene = pageUnderBar();
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_quad(quadAt(20, 1000, 40, 40));
    scene.active_layer = CompositorLayer::Content;
    FramePlanner planner;
    const Lines plan = planOf(planner, scene, keeping());
    // Quads 0 (wallpaper), 1 and 2 (the page), 3 (in the bar); quad 4 is off the target.
    EXPECT_EQ(countOf(plan, "quad #4"), 0u);
    EXPECT_EQ(countOf(plan, "quad #"), 3u);
}

// ---------------------------------------------------------------------------------------------
// What a renderer says it can do (FramePlanInputs), and the step variants that follow from it.
// ---------------------------------------------------------------------------------------------

TEST(FramePlanCapability, AQuadBatchSaysWhichPipelineDrawsItOnlyToARendererWithTwo) {
    GlassScene scene = emptyScene();
    scene.push_quad(quadAt(20, 20, 40, 40));
    scene.active_layer = CompositorLayer::Content;
    QuadInstance gradient = quadAt(100, 100, 40, 40);
    gradient.fill2_a = 1.0f; // A gradient of alpha alone.
    scene.push_quad(gradient);
    ASSERT_EQ(scene.batches.size(), 2u);

    FramePlanInputs two;
    two.simple_quad_pipeline = true;
    FramePlanner planner;
    EXPECT_EQ(only(planOf(planner, scene, two), {"quad", "simple quad"}), (Lines{"simple quad #0x1 reads Background", "quad #1x1 reads Background"}));
    // The Web compositor has the one pipeline: its plans name no variant.
    EXPECT_EQ(only(planOf(scene), {"quad", "simple quad"}), (Lines{"quad #0x1 reads Background", "quad #1x1 reads Background"}));
    FramePlanner one;
    for (const FramePlanStep& step : one.plan(scene)) EXPECT_EQ(step.variant, 0u);
}

// Which pipeline can draw a quad follows from its flags and its two fills. No width, curvature
// or radius says anything about it.
TEST(FramePlanCapability, AQuadIsSimpleByItsFlagsAndItsFills) {
    const auto simple = [](const auto& change) {
        GlassScene scene = emptyScene();
        QuadInstance q = quadAt(20, 20, 40, 40);
        change(q);
        scene.push_quad(q);
        return FramePlanner::quad_batch_is_simple(scene, scene.batches[0]);
    };
    EXPECT_TRUE(simple([](QuadInstance&) {}));
    EXPECT_FALSE(simple([](QuadInstance& q) { set_quad_mode(q, QuadMode::Glow); }));
    EXPECT_FALSE(simple([](QuadInstance& q) { set_quad_mode(q, QuadMode::Beam); }));
    EXPECT_FALSE(simple([](QuadInstance& q) { q.flags |= kQuadKeycapBit; }));
    EXPECT_FALSE(simple([](QuadInstance& q) { q.fill2_g = 1.0f; }));
    // The direction of a gradient that is not there changes nothing, and a border is drawn by
    // both pipelines.
    EXPECT_TRUE(simple([](QuadInstance& q) { q.flags |= kQuadDiagonalGradientBit; }));
    EXPECT_TRUE(simple([](QuadInstance& q) { q.edge_width = 2.0f; q.edge_a = 1.0f; }));
    // What used to say "keycap" and "turned" in a number says nothing now.
    EXPECT_TRUE(simple([](QuadInstance& q) { q.squircle_n = 4.5f; }));
    EXPECT_TRUE(simple([](QuadInstance& q) { q.radius = 12.0f; q.rotation = 0.0f; }));
}

FramePlanInputs quarterRes() {
    FramePlanInputs in;
    in.quarter_res_wallpaper = true;
    return in;
}

TEST(FramePlanCapability, AWallpaperStartsTheFrameAtQuarterResolution) {
    GlassScene scene = emptyScene();
    scene.push_mesh_gradient(meshOver(0, 0, 400, 800));
    scene.push_quad(quadAt(20, 20, 40, 40));
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));

    FramePlanner planner;
    const Lines plan = brief(planOf(planner, scene, quarterRes()));
    EXPECT_EQ(plan, (Lines{
        // In place of "clear", "batch 0 reads Background".
        "batch 0 at quarter resolution in Quarter",
        "quad #0x1 reads Background",
        "copy Scene>Background.0 [0,0 400,800]",
        "glass BgRim #0x1 +interior reads Background", "quad #1x1 reads Background",
        "glass FgSingle #0x1 reads Background", "present",
    }));
    // A background that is kept is restored, whatever it was drawn by.
    EXPECT_EQ(planOf(planner, scene, quarterRes()).front(), "restore Background [0,0 400,800]");
    // Without the capability it is drawn in full, and what was kept is not that picture.
    EXPECT_EQ(only(planOf(planner, scene), {"clear", "batch", "restore"}), (Lines{"clear", "batch 0 reads Background"}));
    EXPECT_EQ(planOf(planner, scene, quarterRes()).front(), "batch 0 at quarter resolution in Quarter");
}

TEST(FramePlanCapability, OnlyAWallpaperIsDrawnAtQuarterResolution) {
    const auto first = [](const std::function<void(GlassScene&)>& push) {
        GlassScene scene = emptyScene();
        push(scene);
        FramePlanner planner;
        return planOf(planner, scene, quarterRes()).front();
    };
    EXPECT_EQ(first([](GlassScene& s) { s.push_mesh_gradient(meshOver(0, 0, 400, 800)); }), "batch 0 at quarter resolution in Quarter");
    // Not over the whole screen, with rounded corners, two of them, not of the Background
    // layer, or not the first thing drawn: detail a quarter of the resolution would lose.
    EXPECT_EQ(first([](GlassScene& s) { s.push_mesh_gradient(meshOver(0, 0, 400, 700)); }), "clear");
    EXPECT_EQ(first([](GlassScene& s) {
        MeshGradientInstance mg = meshOver(0, 0, 400, 800);
        mg.radius = 12.0f;
        s.push_mesh_gradient(mg);
    }), "clear");
    EXPECT_EQ(first([](GlassScene& s) {
        s.push_mesh_gradient(meshOver(0, 0, 400, 800));
        s.push_mesh_gradient(meshOver(0, 0, 400, 800));
    }), "clear");
    EXPECT_EQ(first([](GlassScene& s) {
        s.active_layer = CompositorLayer::Content;
        s.push_mesh_gradient(meshOver(0, 0, 400, 800));
    }), "clear");
    EXPECT_EQ(first([](GlassScene& s) {
        s.push_quad(quadAt(20, 20, 40, 40));
        s.push_mesh_gradient(meshOver(0, 0, 400, 800));
    }), "clear");
    // A batch before it that is not drawn does not count.
    EXPECT_EQ(first([](GlassScene& s) {
        s.push_quad(quadAt(20, 2000, 40, 40));
        s.push_mesh_gradient(meshOver(0, 0, 400, 800));
    }), "batch 1 at quarter resolution in Quarter");
}

TEST(FramePlanCapability, AWallpaperAtQuarterResolutionStartsTheContentTargetToo) {
    GlassScene scene = emptyScene();
    scene.push_mesh_gradient(meshOver(0, 0, 400, 800));
    FramePlanInputs in = keeping();
    in.quarter_res_wallpaper = true;
    FramePlanner planner;
    EXPECT_EQ(planOf(planner, scene, in), (Lines{"batch 0 at quarter resolution in Quarter into Content", "damage [0,0 400,800]", "present Content"}));
}

TEST(FramePlanCapability, BlurPassesRenderIntoThePyramidLevelsOfARendererThatCan) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    scene.push_quad(quadAt(20, 20, 100, 100));
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));

    FramePlanInputs in = downOnly();
    in.pyramid_levels_are_targets = true;
    FramePlanner planner;
    const Lines plan = only(planOf(planner, scene, in), {"copy", "down", "up"});
    EXPECT_EQ(plan, (Lines{
        "copy Scene>Background.0 [0,0 400,800]",
        "down Scene>Background.Level1 1.5 [0,0 200,400]",
        "down Background.Level1>Background.Level2 2.2 [0,0 100,200]",
        "down Background.Level2>Background.Level3 2.5 [0,0 50,100]",
        // The rectangles of FramePlanDownOnly.ARegionIsGrownByWhatTheShorterChainReaches, and
        // no copy out of Half, Quarter and Eighth.
        "copy Scene>Local.0 [44,244 256,456]",
        "down Scene>Local.Level1 1.5 [8,108 142,242]",
        "down Local.Level1>Local.Level2 2.2 [6,56 69,119]",
        "down Local.Level2>Local.Level3 2.5 [5,30 32,57]",
    }));
    // The capability means nothing with the full chain, whose passes need targets of their own.
    FramePlanInputs fullChain;
    fullChain.pyramid_levels_are_targets = true;
    FramePlanner full;
    EXPECT_EQ(planOf(full, scene, fullChain), planOf(scene));
}

TEST(FramePlanCapability, AChangeOfCapabilityKeepsNothing) {
    GlassScene scene = pageUnderBar();
    const auto changed = [&](const std::function<void(FramePlanInputs&)>& change) {
        FramePlanner planner;
        planOf(planner, scene, keeping());
        EXPECT_EQ(planOf(planner, scene, keeping()), (Lines{"present Composite"}));
        FramePlanInputs in = keeping();
        change(in);
        return planOf(planner, scene, in).front();
    };
    EXPECT_EQ(changed([](FramePlanInputs& in) { in.simple_quad_pipeline = true; }), "clear into Content");
    EXPECT_EQ(changed([](FramePlanInputs& in) { in.quarter_res_wallpaper = true; }), "clear into Content");
    EXPECT_EQ(changed([](FramePlanInputs& in) { in.down_only_pyramid = true; }), "clear into Content");
    // Meaningless without down_only_pyramid, and how damage is rounded changes nothing kept.
    EXPECT_EQ(changed([](FramePlanInputs& in) { in.pyramid_levels_are_targets = true; }), "present Composite");
    EXPECT_EQ(changed([](FramePlanInputs& in) { in.damage_tile_px = 16; }), "present Composite");
}

// ---------------------------------------------------------------------------------------------
// What a kept picture was drawn from besides the scene.
// ---------------------------------------------------------------------------------------------

TEST(FramePlanAtlas, ABackgroundWithAGlyphIsOfThatGlyphNotOfItsPlaceInTheAtlas) {
    const auto scene = [](uint32_t glyph) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        MonoSpriteInstance text = spriteAt(20, 20, 20, 30, kSpriteVibrancyNone);
        text.atlas_serial = glyph;
        s.push_mono_sprite(text);
        s.active_layer = CompositorLayer::Content;
        s.push_quad(quadAt(100, 100, 40, 40));
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(1));
    EXPECT_EQ(planOf(planner, scene(1)).front(), "restore Background [0,0 400,800]");
    EXPECT_EQ(planOf(planner, scene(2)).front(), "clear");
    EXPECT_EQ(planOf(planner, scene(2)).front(), "restore Background [0,0 400,800]");
}

// ---------------------------------------------------------------------------------------------
// Damage in whole tiles (FramePlanInputs::damage_tile_px).
// ---------------------------------------------------------------------------------------------

TEST(FramePlanDamageTiles, DamageIsGrownOutToWholeTilesWhenARendererAsksForThem) {
    const auto plan = [](uint32_t tile) {
        FramePlanner planner;
        FramePlanInputs in = keeping();
        in.damage_tile_px = tile;
        planOf(planner, pageUnderBar(), in);
        return planOf(planner, pageUnderBar(pageWith(0.9f)), in);
    };
    // As FramePlanRetained.ContentThatChangesFarFromTheOverlayIsRedrawnWhereItChanged.
    const Lines exact = {
        "restore Background [17,17 63,63] into Content",
        "quad #1x2 reads Background into Content in [17,17 63,63]",
        "copy Content>Composite [17,17 63,63]",
        "damage [17,17 63,63]",
        "present Composite",
    };
    EXPECT_EQ(plan(0), exact);
    EXPECT_EQ(plan(1), exact);
    EXPECT_EQ(plan(16), (Lines{
        "restore Background [16,16 64,64] into Content",
        "quad #1x2 reads Background into Content in [16,16 64,64]",
        "copy Content>Composite [16,16 64,64]",
        "damage [16,16 64,64]",
        "present Composite",
    }));
    EXPECT_EQ(only(plan(24), {"damage"}), (Lines{"damage [0,0 72,72]"}));
}

TEST(FramePlanDamageTiles, ATileStopsAtTheEdgeOfTheTarget) {
    // 400 x 800 is not a multiple of 96.
    const auto scene = [](float fill) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        QuadInstance q = quadAt(370, 772, 20, 20);
        q.fill_r = q.fill2_r = fill;
        s.push_quad(q);
        return s;
    };
    FramePlanner planner;
    FramePlanInputs in = keeping();
    in.damage_tile_px = 96;
    planOf(planner, scene(0.1f), in);
    EXPECT_EQ(only(planOf(planner, scene(0.9f), in), {"damage"}), (Lines{"damage [288,768 400,800]"}));
}

// ---------------------------------------------------------------------------------------------
// The target is the bare background until something is drawn over it.
// ---------------------------------------------------------------------------------------------

TEST(FramePlan, AnOverlayOverTheBareBackgroundReadsTheBackgroundPyramid) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));

    // A capture of the target for the overlay would be the Background pyramid over again.
    EXPECT_EQ(planOf(scene), joined({
        {"clear", "quad #0x1 reads Background"},
        wholeCapture("Background"),
        {"glass BgRim #0x1 +interior reads Background", "quad #1x1 reads Background", "glass FgSingle #0x1 reads Background", "present"},
    }));

    // With anything drawn between the two it is captured for.
    GlassScene under = emptyScene();
    pushWallpaper(under);
    pushContentDot(under);
    under.active_layer = CompositorLayer::Overlay;
    pushGlassCard(under, glassAt(100, 300, 100, 100));
    EXPECT_EQ(countOf(planOf(under), "copy Scene>Local.0"), 1u);
    // Content that cannot draw is nothing drawn.
    GlassScene parked = emptyScene();
    pushWallpaper(parked);
    parked.active_layer = CompositorLayer::Content;
    parked.push_quad(quadAt(0, 2000, 40, 40));
    parked.active_layer = CompositorLayer::Overlay;
    pushGlassCard(parked, glassAt(100, 300, 100, 100));
    EXPECT_EQ(countOf(planOf(parked), "copy Scene>Local.0"), 0u);
    EXPECT_EQ(countOf(planOf(parked), "glass BgRim #0x1 +interior reads Background"), 1u);
}

TEST(FramePlanRetained, AnOverlayOverABareBackgroundKeepsReadingItWhenContentComesAndGoes) {
    const auto scene = [](bool withContent) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        if (withContent) s.push_quad(quadAt(20, 20, 40, 40));
        s.active_layer = CompositorLayer::Overlay;
        s.push_glass_fg(s.push_glass_bg(glassAt(50, 700, 300, 60)));
        return s;
    };
    FramePlanner planner;
    const Lines bare = planOf(planner, scene(false), keeping());
    EXPECT_EQ(countOf(bare, "copy Content>Local"), 0u);
    EXPECT_EQ(countOf(bare, "glass BgSingle #0x1 +interior reads Background into Composite"), 1u);
    // Content arrives: now there is something to capture, where the glass reads it.
    const Lines with = planOf(planner, scene(true), keeping());
    EXPECT_EQ(countOf(with, "copy Content>Local.0 [0,644 400,800]"), 1u);
    // It is far from the glass, which is left as it was drawn: reading the background there.
    EXPECT_EQ(countOf(with, "glass"), 0u);
    // And goes: the content target is the background again.
    const Lines gone = planOf(planner, scene(false), keeping());
    EXPECT_EQ(countOf(gone, "copy Content>Local"), 0u);
    EXPECT_EQ(only(gone, {"restore", "damage"}), (Lines{"restore Background [17,17 63,63] into Content", "damage [17,17 63,63]"}));
}

// ---------------------------------------------------------------------------------------------
// Damage of very many rectangles.
// ---------------------------------------------------------------------------------------------

TEST(FramePlanRetained, AThousandMovedInstancesAreMergedInOnePassOverThem) {
    // A list scrolled by a row: 1000 small quads all over the screen, each moved, which is
    // 2000 rectangles of damage (where each was and where it is).
    const auto scene = [](float dy) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        for (int i = 0; i < 1000; ++i) {
            s.push_quad(quadAt(static_cast<float>(i % 25) * 16.0f, static_cast<float>(i / 25) * 20.0f + dy, 8, 8));
        }
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0), keeping());
    const Lines plan = planOf(planner, scene(7), keeping());
    // Most of the screen: drawn whole.
    EXPECT_EQ(only(plan, {"restore", "damage"}), (Lines{"restore Background [0,0 400,800] into Content", "damage [0,0 400,800]"}));
    // Pair by pair over 2000 rectangles would be millions of comparisons; they are gathered
    // into kMaxDamageRectsToMerge first.
    const size_t n = FramePlanner::kMaxDamageRectsToMerge;
    EXPECT_LE(planner.damage_comparisons(), n * n);
    EXPECT_GT(planner.damage_comparisons(), 0u);
}

TEST(FramePlanRetained, MergingDamageIsBoundedWhenNothingIsNearAnythingElse) {
    // The most work merging can be: one small quad in each cell of the grid, each too far from
    // the next to be merged with it for nearness, so they are merged two at a time by cost.
    const auto scene = [](float fill) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        for (int i = 0; i < 64 * 3; ++i) {
            // Three in each cell of 50 x 100 points, on top of one another.
            QuadInstance q = quadAt(23.0f + static_cast<float>((i / 3) % 8) * 50.0f, 48.0f + static_cast<float>((i / 3) / 8) * 100.0f, 4, 4);
            q.fill_r = q.fill2_r = fill + static_cast<float>(i % 3) * 0.01f;
            s.push_quad(q);
        }
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0.1f), keeping());
    const Lines plan = planOf(planner, scene(0.9f), keeping());
    EXPECT_LE(countOf(plan, "damage"), FramePlanner::kMaxDamageRects);
    const size_t n = FramePlanner::kMaxDamageRectsToMerge;
    // n rectangles after the grid; each of at most n merges looks at every pair at most twice.
    EXPECT_GT(planner.damage_comparisons(), n * n);
    EXPECT_LE(planner.damage_comparisons(), n * n * n);
}

TEST(FramePlanRetained, ManyRectanglesInOnePlaceAreStillRedrawnInPart) {
    // 200 quads that change inside one corner are not the whole screen.
    const auto scene = [](float fill) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        for (int i = 0; i < 200; ++i) {
            QuadInstance q = quadAt(10.0f + static_cast<float>(i % 20) * 6.0f, 10.0f + static_cast<float>(i / 20) * 6.0f, 4, 4);
            q.fill_r = q.fill2_r = fill;
            s.push_quad(q);
        }
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(0.1f), keeping());
    EXPECT_EQ(only(planOf(planner, scene(0.9f), keeping()), {"damage"}), (Lines{"damage [7,7 131,71]"}));
}

// ---------------------------------------------------------------------------------------------
// How far a capture and a glass reach.
// ---------------------------------------------------------------------------------------------

TEST(FramePlanReach, ThePadsCoverWhatEachBlurPassReads) {
    // In whole texels of the source, from the centre of a rendered texel (frame_plan.hpp).
    EXPECT_EQ(FramePlanner::blur_down_reach(FramePlanner::kBlurOffsetHalf), 3u);    // 13 taps, the far ones 1.95 away
    EXPECT_EQ(FramePlanner::blur_down_reach(FramePlanner::kBlurOffsetQuarter), 3u); // 5 taps, 2.2 away
    EXPECT_EQ(FramePlanner::blur_down_reach(FramePlanner::kBlurOffsetEighth), 4u);  // 5 taps, 2.5 away
    EXPECT_EQ(FramePlanner::blur_down_source_pad(FramePlanner::kPadEighth, FramePlanner::kBlurOffsetEighth), 22u);
    EXPECT_EQ(FramePlanner::blur_down_source_pad(FramePlanner::kPadQuarter, FramePlanner::kBlurOffsetQuarter), 49u);
    EXPECT_EQ(FramePlanner::blur_up_source_pad(FramePlanner::kPadBlur2, FramePlanner::kBlurOffsetBlur2), 9u);
    EXPECT_EQ(FramePlanner::blur_up_source_pad(FramePlanner::kPadBlur1, FramePlanner::kBlurOffsetBlur1), 5u);
    // The Blur2 pass has no texel to spare: a wider kernel needs a wider Eighth (the
    // static_asserts under FramePlanner refuse to compile it).
    EXPECT_GT(FramePlanner::blur_up_source_pad(FramePlanner::kPadBlur2, 2.6), FramePlanner::kPadEighth);
    EXPECT_GT(FramePlanner::blur_down_source_pad(FramePlanner::kPadEighth, 4.6), FramePlanner::kPadQuarter);
}

TEST(FramePlanReach, AGlassReadsAsFarAsItRefracts) {
    GlassInstance g = glassAt(100, 300, 100, 100);
    // What a scene builder states today: nowhere near the least pad.
    g.refract_strength = 10.0f;
    EXPECT_EQ(FramePlanner::backdrop_read_pad(g), FramePlanner::kBackdropReadPadPts);
    g.refract_strength = 25.0f;
    EXPECT_EQ(FramePlanner::backdrop_read_pad(g), FramePlanner::kBackdropReadPadPts);
    // 60 * 1.22 * 1.15 * 1.08 = 90.9, and one point.
    g.refract_strength = 60.0f;
    EXPECT_NEAR(FramePlanner::backdrop_read_pad(g), 91.9, 0.05);
    g.refract_strength = -60.0f;
    EXPECT_NEAR(FramePlanner::backdrop_read_pad(g), 91.9, 0.05);
    JfaGlassInstance jg = jfaAt(100, kJfaShapeGlyphMask);
    jg.refract_strength = 60.0f;
    EXPECT_NEAR(FramePlanner::backdrop_read_pad(jg), 67.6, 0.05);
}

TEST(FramePlanReach, ACaptureIsAsWideAsTheStrongestRefractionReads) {
    const auto capture = [](float strength) {
        GlassScene scene = emptyScene();
        pushContentDot(scene);
        scene.active_layer = CompositorLayer::Overlay;
        GlassInstance g = glassAt(150, 300, 100, 100);
        g.refract_strength = strength;
        pushGlassCard(scene, g);
        return only(planOf(scene), {"copy Scene>Local.0"});
    };
    // [110,260 290,440] grown by 16 pixels, as for every glass until now.
    EXPECT_EQ(capture(0.0f), (Lines{"copy Scene>Local.0 [94,244 306,456]"}));
    EXPECT_EQ(capture(10.0f), capture(0.0f));
    EXPECT_EQ(capture(25.0f), capture(0.0f));
    // 60: 91.9 points around the glass, [58.1,208.1 341.9,491.9], grown by 16 pixels. A
    // capture 40 points around it would end 52 points short of what the rim reads.
    EXPECT_EQ(capture(60.0f), (Lines{"copy Scene>Local.0 [42,192 358,508]"}));
}

TEST(FramePlanReach, ContentWithinReachOfAStronglyRefractingGlassRedrawsIt) {
    // A quad 70 points above the bar changes: beyond the 40 points and the blur's reach
    // (108 pixels) of FramePlanRetained.ContentThatChangesBeyondThatReachLeavesTheGlassAlone
    // taken together it would not be, but this bar bends light from 92 points away.
    const auto scene = [](float fill, float strength) {
        GlassScene s = emptyScene();
        pushWallpaper(s);
        s.active_layer = CompositorLayer::Content;
        QuadInstance q = quadAt(180, 480, 40, 10);
        q.fill_r = q.fill2_r = fill;
        s.push_quad(q);
        s.active_layer = CompositorLayer::Overlay;
        GlassInstance bar = glassAt(50, 700, 300, 60);
        bar.refract_strength = strength;
        s.push_glass_fg(s.push_glass_bg(bar));
        return s;
    };
    const auto redrawsGlass = [&](float strength) {
        FramePlanner planner;
        planOf(planner, scene(0.1f, strength), keeping());
        return countOf(planOf(planner, scene(0.9f, strength), keeping()), "glass") != 0;
    };
    // The quad's damage ends at y = 493; grown by 108 it ends at 601. The bar reads from 660
    // with the least pad, from 608.1 (607 in pixels, less one) at strength 60.
    EXPECT_FALSE(redrawsGlass(10.0f));
    EXPECT_FALSE(redrawsGlass(60.0f));
    EXPECT_TRUE(redrawsGlass(70.0f)); // 107.2 points: from 592.8
}

// Two quads, one over the other, that fade as one.
void pushFadedCard(GlassScene& scene, float x, float y, float opacity, float blur = 0.0f) {
    scene.begin_group(opacity, blur);
    scene.push_quad(quadAt(x, y, 100, 50));
    scene.push_shadow(ShadowInstance{x + 10, y + 10, 20, 20});
    scene.end_group();
}

// What fades as one is drawn apart, at full strength, and then over the target. Groups that do not
// meet share one trip to the other target.
TEST(FramePlan, WhatFadesAsOneIsDrawnApartAndThenFaded) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Content;
    pushFadedCard(scene, 10, 10, 0.5f);
    scene.push_quad(quadAt(200, 700, 10, 10));
    pushFadedCard(scene, 10, 200, 0.25f);

    const Lines plan = planOf(scene);
    const Lines drawn(plan.end() - 9, plan.end());
    EXPECT_EQ(drawn, (Lines{
        "clear into Groups in [7,7 113,253]",
        "quad #1x1 reads Background into Groups in [7,7 113,253]",
        "shadow #0x1 reads Background into Groups in [7,7 113,253]",
        "quad #3x1 reads Background into Groups in [7,7 113,253]",
        "shadow #1x1 reads Background into Groups in [7,7 113,253]",
        "draw Groups [7,7 113,63] of group 1",
        "quad #2x1 reads Background",
        "draw Groups [7,197 113,253] of group 2",
        "present",
    }));
}

TEST(FramePlan, AGroupThatMeetsAnotherIsDrawnApartAfterIt) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    pushFadedCard(scene, 10, 10, 0.5f);
    pushFadedCard(scene, 50, 30, 0.5f);

    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "clear into Groups"), 2u);
    EXPECT_EQ(countOf(plan, "draw Groups"), 2u);
}

// A blurred picture lands around itself, so two that would not meet sharp do.
TEST(FramePlan, ABlurredGroupIsDrawnAsFarAsItSpreads) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    pushFadedCard(scene, 20, 20, 1.0f, 4.0f);
    pushFadedCard(scene, 20, 82, 1.0f, 4.0f);

    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "clear into Groups"), 2u);
    EXPECT_EQ(countOf(plan, "draw Groups [9,9 131,81] of group 1 blurred by 4"), 1u);
}

// Its clip cuts it where it lands, and not what is drawn of it to be blurred.
TEST(FramePlan, ABlurredGroupIsCutAfterItsBlur) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    GroupLook look = kPlainGroupLook;
    look.blur = 4.0f;
    look.clip_id = scene.push_clip({0, 0, 60, 60});
    scene.begin_group(look);
    scene.push_quad(quadAt(20, 20, 100, 50));
    scene.end_group();
    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "draw Groups [9,9 60,60] of group 1 blurred by 4"), 1u);
    EXPECT_EQ(countOf(plan, "clear into Groups in [1,1 68,68]"), 1u);
}

// Where the picture of one is put reads around itself, and must not find the other's there.
TEST(FramePlan, BlurredGroupsThatWouldReadEachOtherAreDrawnApart) {
    for (const auto& [y, clears] : {std::pair<float, uint32_t>{89.0f, 2u}, {110.0f, 1u}}) {
        GlassScene scene = emptyScene();
        scene.active_layer = CompositorLayer::Content;
        pushFadedCard(scene, 20, 20, 1.0f, 4.0f);
        pushFadedCard(scene, 20, y, 1.0f, 4.0f);
        EXPECT_EQ(countOf(planOf(scene), "clear into Groups"), clears) << y;
    }
}

// The more a picture spreads the smaller it is made, so that the last blur is a small one; and all of them
// together are the one that was asked for.
TEST(FramePlan, ALargeBlurIsMadeOfASmallerPicture) {
    uint32_t last = 0;
    for (double spread = 0.5; spread < 200; spread *= 1.1) {
        const auto blur = FramePlanner::GroupBlur::of(spread);
        EXPECT_GE(blur.levels, last);
        last = blur.levels;
        if (blur.levels < FramePlanner::GroupBlur::kMostLevels) EXPECT_LE(blur.radius, FramePlanner::GroupBlur::kMostRadius);
        double variance = 0, texel = 1;
        for (uint32_t l = 0; l < blur.levels; ++l, texel *= 2) variance += 2.0 * texel * texel;
        variance += blur.radius * blur.radius / 4 * texel * texel;
        EXPECT_NEAR(variance, spread * spread / 4, 1e-6 * spread * spread);
    }
    EXPECT_EQ(4u, last);
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    pushFadedCard(scene, 100, 100, 1.0f, 8.0f);
    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "down Groups>Half"), 1u);
    EXPECT_EQ(countOf(plan, "draw Half"), 1u);
}

// With kept layers a change inside a blurred group shows as far as the blur carries it, and what is
// put apart reaches as far again, since the pixels at the edge of the damage read that far.
TEST(FramePlan, TheDamageOfABlurredGroupReachesAsFarAsItsBlur) {
    FramePlanInputs inputs;
    inputs.retained_layers = true;
    FramePlanner planner;
    const auto sceneWith = [](float alpha) {
        GlassScene scene = emptyScene();
        pushWallpaper(scene);
        scene.active_layer = CompositorLayer::Content;
        scene.begin_group(1.0f, 4.0f);
        scene.push_quad(quadAt(20, 20, 300, 300));
        QuadInstance small = quadAt(100, 100, 20, 20);
        small.fill_a = small.fill2_a = alpha;
        scene.push_quad(small);
        scene.end_group();
        return scene;
    };
    planOf(planner, sceneWith(1.0f), inputs);
    const Lines plan = planOf(planner, sceneWith(0.5f), inputs);
    EXPECT_EQ(countOf(plan, "draw Groups [89,89 131,131] of group 1 blurred by 4 into Content"), 1u);
    EXPECT_EQ(countOf(plan, "clear into Groups in [81,81 139,139]"), 1u);
}

// With kept layers a group is redrawn where it changed, and only there.
TEST(FramePlan, AFadingGroupIsRedrawnWhereItIs) {
    FramePlanInputs inputs;
    inputs.retained_layers = true;
    FramePlanner planner;
    const auto sceneAt = [](float opacity) {
        GlassScene scene = emptyScene();
        pushWallpaper(scene);
        scene.active_layer = CompositorLayer::Content;
        scene.push_quad(quadAt(200, 700, 10, 10));
        pushFadedCard(scene, 10, 10, opacity);
        return scene;
    };
    planOf(planner, sceneAt(0.5f), inputs);
    EXPECT_EQ(planOf(planner, sceneAt(0.5f), inputs), (Lines{"present Content"}));
    EXPECT_EQ(planOf(planner, sceneAt(0.25f), inputs), (Lines{
        "restore Background [7,7 113,63] into Content",
        "clear into Groups in [7,7 113,63]",
        "quad #2x1 reads Background into Groups in [7,7 113,63]",
        "shadow #0x1 reads Background into Groups in [7,7 113,63]",
        "draw Groups [7,7 113,63] of group 1 into Content",
        "damage [7,7 113,63]",
        "present Content",
    }));
}

// Laid out beside the screen, text of a plane that turns toward it is seen on it.
TEST(FramePlan, WhatIsTiltedDrawsWhereItIsSeen) {
    const auto linesAt = [](float tilt) {
        GlassScene scene = emptyScene();
        pushWallpaper(scene);
        scene.active_layer = CompositorLayer::Content;
        const uint32_t plane = scene.push_plane(0, {-300, 0, scene.viewport_w + 600, scene.viewport_h}, 0.0f, tilt);
        MonoSpriteInstance sp = spriteAt(-60, 100, 10, 10, kSpriteVibrancyNone);
        sp.clip_id = plane;
        scene.push_mono_sprite(sp);
        FramePlanner planner;
        return planOf(planner, scene, {});
    };
    const auto draws = [](const Lines& lines) {
        return std::any_of(lines.begin(), lines.end(), [](const std::string& line) { return line.find("sprite") != std::string::npos; });
    };
    EXPECT_FALSE(draws(linesAt(0.0f)));
    EXPECT_TRUE(draws(linesAt(0.8f)));
}

// Glass bends the backdrop from where it is seen: one laid out off the screen that is seen on it
// is drawn.
TEST(FramePlan, ATiltedGlassReadsTheBackdropWhereItIsSeen) {
    const auto linesAt = [](float x, float tilt) {
        GlassScene scene = emptyScene();
        pushWallpaper(scene);
        scene.active_layer = CompositorLayer::Content;
        GlassInstance g = glassAt(x, 100, 40, 40);
        g.clip_id = scene.push_plane(0, {-300, 0, scene.viewport_w + 600, scene.viewport_h}, 0.0f, tilt);
        pushGlassCard(scene, g);
        FramePlanner planner;
        return planOf(planner, scene, {});
    };
    const auto drawsGlass = [](const Lines& lines) {
        return std::any_of(lines.begin(), lines.end(), [](const std::string& line) { return line.rfind("glass Bg", 0) == 0; });
    };
    EXPECT_FALSE(drawsGlass(linesAt(-110, 0.0f)));
    EXPECT_TRUE(drawsGlass(linesAt(-110, 0.8f)));
}

TEST(FramePlan, GlassesSideBySideOnATiltedWallShareOneCapture) {
    const auto captures = [](float gap) {
        GlassScene scene = emptyScene();
        pushWallpaper(scene);
        scene.active_layer = CompositorLayer::Content;
        const uint32_t wall = scene.push_plane(0, {0, 0, scene.viewport_w, scene.viewport_h}, 0.45f, -0.4f);
        for (int i = 0; i < 4; ++i) {
            GlassInstance g = glassAt(40 + (i % 2) * (100 + gap), 60 + (i / 2) * (100 + gap), 100, 100);
            g.clip_id = wall;
            pushGlassCard(scene, g);
        }
        FramePlanner planner;
        const Lines lines = planOf(planner, scene, {});
        return std::count_if(lines.begin(), lines.end(), [](const std::string& line) { return line.rfind("copy", 0) == 0; });
    };
    // The upright boxes around them meet; they do not.
    EXPECT_GT(captures(-20), captures(8));
    EXPECT_EQ(captures(8), captures(60));
}

TEST(FramePlan, ExtendedOpticalFlagsRouteToExtendedPipelines) {
    // 1. Glass with NoBleed, ConicSpecular, Raindrop, or Frost must not take the BgRim/FgSingle standard-Liquid shortcut.
    const auto glassVariantFor = [](uint32_t extra_flags, GlassProfile profile) {
        GlassScene scene = emptyScene();
        pushWallpaper(scene);
        scene.active_layer = CompositorLayer::Content;
        GlassInstance g = glassAt(20, 20, 200, 120);
        g.flags = pack_glass_flags(make_glass_material_flags(profile, 0u, false), GlassSurfaceMode::Frosted, false) | extra_flags;
        pushGlassCard(scene, g);
        FramePlanner planner;
        return planOf(planner, scene, {});
    };
    const auto usesBgSingle = [](const Lines& lines) {
        return std::any_of(lines.begin(), lines.end(), [](const std::string& l) { return l.find("glass BgSingle") != std::string::npos; });
    };
    EXPECT_TRUE(usesBgSingle(glassVariantFor(kGlassNoBleedBit, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(kGlassConicSpecularBit, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(kGlassMotionBlurBit, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(16u << kGlassRippleShift, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(1u << kGlassBloomGloomShift, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(3u << kGlassDistortShift, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(2u << kGlassMosaicShift, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(kGlassZoomBlurBit, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(kGlassChromaticRimBit, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(kGlassFlutedBit, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(kGlassThermalBit, GlassProfile::Liquid)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(0u, GlassProfile::Raindrop)));
    EXPECT_TRUE(usesBgSingle(glassVariantFor(0u, GlassProfile::Frost)));

    // 2. Quads with CoreUI SDF effects, Group A/B/C effects, or EdgeLight must stay on QuadVariant::Full (never QuadVariant::Simple).
    const auto quadIsSimple = [](uint32_t flags) {
        GlassScene scene = emptyScene();
        QuadInstance q{};
        q.x = 10; q.y = 10; q.w = 80; q.h = 40;
        q.fill_r = 0.5f; q.fill_g = 0.5f; q.fill_b = 0.5f; q.fill_a = 1.0f;
        q.fill2_r = 0.5f; q.fill2_g = 0.5f; q.fill2_b = 0.5f; q.fill2_a = 1.0f;
        q.flags = flags;
        scene.push_quad(q);
        return FramePlanner::quad_batch_is_simple(scene, scene.batches.back());
    };
    EXPECT_TRUE(quadIsSimple(0u));
    EXPECT_FALSE(quadIsSimple(kQuadInnerShadowBit));
    EXPECT_FALSE(quadIsSimple(kQuadInnerGlowBit));
    EXPECT_FALSE(quadIsSimple(kQuadBevelEmbossBit));
    EXPECT_FALSE(quadIsSimple(kQuadSmoothEmbossBit));
    EXPECT_FALSE(quadIsSimple(kQuadInnerBevelEmbossBit));
    EXPECT_FALSE(quadIsSimple(kQuadEmbossColorizeBit));
    EXPECT_FALSE(quadIsSimple(kQuadBrushedMetalBit));
    EXPECT_FALSE(quadIsSimple(kQuadConicGradientBit));
    EXPECT_FALSE(quadIsSimple(kQuadLensFlareBit));
    EXPECT_FALSE(quadIsSimple(kQuadSpotVignetteBit));
    EXPECT_FALSE(quadIsSimple(kQuadAtmosphereBit));
    EXPECT_FALSE(quadIsSimple(7u << kQuadDissolveShift));
    EXPECT_FALSE(quadIsSimple(1u << kQuadPageFoldShift));
    EXPECT_FALSE(quadIsSimple(kQuadSunbeamsBit));
    EXPECT_FALSE(quadIsSimple(1u << kQuadSurfaceMaterialShift));
    EXPECT_FALSE(quadIsSimple(15u << kQuadSurfaceMaterialShift));
    EXPECT_FALSE(quadIsSimple(31u << kQuadSurfaceMaterialShift));
    EXPECT_FALSE(quadIsSimple(kQuadFilmHalationBit));
    EXPECT_FALSE(quadIsSimple(kQuadCrtScanlineBit));
    EXPECT_FALSE(quadIsSimple(kQuadHalftoneDotsBit));
    EXPECT_FALSE(quadIsSimple(kQuadGlitchChromaBit));
    EXPECT_FALSE(quadIsSimple(kQuadGoldLeafBit));
    EXPECT_FALSE(quadIsSimple(static_cast<uint32_t>(QuadMode::Glow) << kQuadModeShift));
    EXPECT_FALSE(quadIsSimple(static_cast<uint32_t>(QuadMode::EdgeLight) << kQuadModeShift));
}

} // namespace

// ---------------------------------------------------------------------------------------------
// Plans executed on pictures whose pixels are hashes of all that made them: a pixel is the same in
// two pictures only when the same things were drawn there, in the same order, over the same
// backdrop. A plan that keeps layers must leave the picture that one from nothing does.
// ---------------------------------------------------------------------------------------------

struct Picture {
    int w = 1, h = 1;
    std::vector<uint64_t> px;
    explicit Picture(int width = 1, int height = 1, uint64_t fill = 0) : w(width), h(height), px(static_cast<size_t>(width) * height, fill) {}
    uint64_t at(int x, int y) const { return px[static_cast<size_t>(std::clamp(y, 0, h - 1)) * w + std::clamp(x, 0, w - 1)]; }
    uint64_t& ref(int x, int y) { return px[static_cast<size_t>(y) * w + x]; }
};

uint64_t blend(uint64_t a, uint64_t b) {
    uint64_t v = (a ^ (b + 0x9E3779B97F4A7C15ull + (a << 6) + (a >> 2))) * 0xBF58476D1CE4E5B9ull;
    return v ^ (v >> 29);
}

class PlanRunner {
public:
    PlanRunner(int w, int h) : _w(w), _h(h) {
        const uint64_t junk = 0xDEAD;
        for (uint32_t t = 0; t < 23; ++t) {
            const auto id = static_cast<FrameTarget>(t);
            const int shift = id == FrameTarget::Half || id == FrameTarget::Blur1 ? 1
                              : id == FrameTarget::Quarter || id == FrameTarget::Blur2 ? 2
                              : id == FrameTarget::Eighth ? 3
                              : id == FrameTarget::Sixteenth || id == FrameTarget::Blur4 ? 4 : 0;
            _targets.emplace_back(std::max(1, w >> shift), std::max(1, h >> shift), junk + t);
        }
        for (auto& pyramid : _pyramids) {
            for (int l = 0; l < 5; ++l) pyramid.emplace_back(std::max(1, w >> l), std::max(1, h >> l), junk + 100 + l);
        }
    }

    const Picture& run(const GlassScene& scene, const std::vector<FramePlanStep>& steps) {
        for (size_t i = 0; i < steps.size(); ++i) {
            const FramePlanStep& s = steps[i];
            const bool pass_goes_on = i > 0 && goes_on_with_pass(steps[i - 1], s);
            Picture& dst = _targets[s.dst];
            Picture& src = _targets[s.src];
            const int x0 = static_cast<int>(s.x0), y0 = static_cast<int>(s.y0), x1 = static_cast<int>(s.x1), y1 = static_cast<int>(s.y1);
            const auto copy = [&](const Picture& from, Picture& to) {
                for (int y = y0; y < y1; ++y) for (int x = x0; x < x1; ++x) to.ref(x, y) = from.at(x, y);
            };
            switch (static_cast<FrameStepKind>(s.kind)) {
                case FrameStepKind::ClearScene: std::fill(dst.px.begin(), dst.px.end(), 1u); break;
                case FrameStepKind::RestoreBackground: copy(_pyramids[s.pyramid][0], dst); break;
                case FrameStepKind::CopyTarget: copy(src, dst); break;
                case FrameStepKind::CopyToPyramid: copy(src, _pyramids[s.pyramid][s.level]); break;
                case FrameStepKind::BlurDown:
                case FrameStepKind::BlurUp: {
                    const bool down = static_cast<FrameStepKind>(s.kind) == FrameStepKind::BlurDown;
                    const Picture from = src;
                    if (s.blur_offset == FramePlanner::GroupBlur::kDownOffset) {
                        if (!pass_goes_on) std::fill(dst.px.begin(), dst.px.end(), kNothing);
                        for (int y = y0; y < y1; ++y) for (int x = x0; x < x1; ++x) dst.ref(x, y) = halved(from, x, y);
                        break;
                    }
                    const bool level = from.w == dst.w; // Smoothed at its own size.
                    if (!pass_goes_on) std::fill(dst.px.begin(), dst.px.end(), 7u);
                    const int reach = down ? (s.blur_offset > 2.4f ? 3 : 2) : 4;
                    for (int y = y0; y < y1; ++y) {
                        for (int x = x0; x < x1; ++x) {
                            const int cx = down ? x * 2 : level ? x : x / 2, cy = down ? y * 2 : level ? y : y / 2;
                            uint64_t v = 3;
                            for (const int dx : {-reach, 0, reach + (down ? 1 : 0)}) {
                                for (const int dy : {-reach, 0, reach + (down ? 1 : 0)}) v = blend(v, from.at(cx + dx, cy + dy));
                            }
                            dst.ref(x, y) = v;
                        }
                    }
                    break;
                }
                case FrameStepKind::DrawBatch: draw(scene, s, dst); break;
                case FrameStepKind::ClearGroups:
                    for (int y = y0; y < y1; ++y) for (int x = x0; x < x1; ++x) dst.ref(x, y) = kNothing;
                    break;
                case FrameStepKind::DrawGroup: {
                    const GroupLook look = scene.group_look(s.slot + 1);
                    if (look.blend != static_cast<uint32_t>(BlendMode::Normal)) {
                        // It is told what is beneath.
                        const Picture& under = _targets[static_cast<uint32_t>(FrameTarget::GroupUnder)];
                        for (int y = y0; y < y1; ++y) for (int x = x0; x < x1; ++x) EXPECT_EQ(under.at(x, y), dst.at(x, y));
                    }
                    for (int y = y0; y < y1; ++y) for (int x = x0; x < x1; ++x) dst.ref(x, y) = put(look, dst.at(x, y), blurred(src, x, y, _w, s.blur_offset));
                    break;
                }
                case FrameStepKind::Present: return src;
                case FrameStepKind::Damage: break;
                default: ADD_FAILURE() << "a step this does not run: " << s.kind; break;
            }
        }
        return _targets[0];
    }

    // What a pixel makes of the picture of a group, which may be a smaller one.
    static uint64_t blurred(const Picture& src, int x, int y, int w, double radius) {
        if (radius < 0.5) return src.at(x, y);
        int shift = 0;
        while (std::max(1, w >> shift) != src.w) ++shift;
        const int reach = static_cast<int>(1.5 * radius);
        uint64_t v = 5;
        bool something = false;
        for (const int dx : {-reach, 0, reach}) {
            for (const int dy : {-reach, 0, reach}) {
                const uint64_t read = src.at((x >> shift) + dx, (y >> shift) + dy);
                something = something || read != kNothing;
                v = blend(v, read);
            }
        }
        return something ? v : kNothing;
    }
    // A picture half as large, of one that is nothing outside of what was drawn.
    static uint64_t halved(const Picture& from, int x, int y) {
        uint64_t v = 3;
        bool something = false;
        for (const int dx : {-2, 0, 3}) {
            for (const int dy : {-2, 0, 3}) {
                const uint64_t read = from.at(x * 2 + dx, y * 2 + dy);
                something = something || read != kNothing;
                v = blend(v, read);
            }
        }
        return something ? v : kNothing;
    }

    // A pixel of a group on the one beneath it.
    static constexpr uint64_t kNothing = 0;
    static uint64_t put(const GroupLook& look, uint64_t under, uint64_t over) {
        const bool mask = look.blend == static_cast<uint32_t>(BlendMode::DestinationIn);
        if (over == kNothing) return mask ? kNothing : under;
        if (under == kNothing && look.blend != static_cast<uint32_t>(BlendMode::Normal)) return mask ? kNothing : over;
        return blend(blend(under, over), look.blend * 16u + static_cast<uint64_t>(look.opacity * 8.0f));
    }

private:
    void draw(const GlassScene& scene, const FramePlanStep& s, Picture& dst) {
        const DrawBatch& b = scene.batches[s.batch];
        const bool held = s.x1 > s.x0 && s.y1 > s.y0;
        const auto& backdrop = _pyramids[s.pyramid];
        for (uint32_t k = b.offset; k < b.offset + b.count; ++k) {
            const bool blur = b.kind == BatchKind::VariableBlur, glass = b.kind != BatchKind::Quad && !blur;
            const Rect at = blur    ? Rect{scene.var_blurs[k].x, scene.var_blurs[k].y, scene.var_blurs[k].w, scene.var_blurs[k].h}
                            : glass ? Rect{scene.glasses[k].x - 18, scene.glasses[k].y - 24, scene.glasses[k].w + 36, scene.glasses[k].h + 48}
                                    : Rect{scene.quads[k].x, scene.quads[k].y, scene.quads[k].w, scene.quads[k].h};
            const float x = at.x, y = at.y, w = at.w, h = at.h;
            const bool opaque = !glass && !blur && scene.quads[k].fill_a >= 1.0f;
            const uint64_t key = scene.instance_hash(b.kind, k);
            for (int py = std::max(0, static_cast<int>(y)); py < std::min(_h, static_cast<int>(y + h)); ++py) {
                for (int px = std::max(0, static_cast<int>(x)); px < std::min(_w, static_cast<int>(x + w)); ++px) {
                    if (held && (px < static_cast<int>(s.x0) || py < static_cast<int>(s.y0) || px >= static_cast<int>(s.x1) || py >= static_cast<int>(s.y1))) continue;
                    uint64_t v = opaque ? key : blend(dst.at(px, py), key);
                    if (glass) {
                        const int levels = scene.glasses[k].blur_lod > FramePlanner::kUsualBlurLod ? 5 : 4;
                        for (int l = 0; l < levels; ++l) {
                            for (const int d : {-15, 0, 15}) v = blend(v, backdrop[l].at((px + d) >> l, (py + d) >> l));
                        }
                    } else if (blur) {
                        for (int l = 0; l < 4; ++l) v = blend(v, backdrop[l].at(px >> l, py >> l));
                    }
                    dst.ref(px, py) = v;
                }
            }
        }
    }

    int _w, _h;
    std::vector<Picture> _targets;
    std::vector<Picture> _pyramids[2];
};

// Groups in groups, some with a blend mode or a mask, drawn by a plan that keeps layers, by one from nothing, and here
// one by one, each into a picture of its own.
TEST(FramePlanPicture, GroupsInGroupsAreDrawnAsEachByItself) {
    constexpr int kW = 120, kH = 160;
    struct Node {
        float x = 0, y = 0, w = 0, h = 0, fill = 0;
        BlendMode blend = BlendMode::Normal;
        float blur = 0;
        bool cut = false; // A blurred group, by the place it has.
        std::vector<Node> inside; // Of a group; a quad has none.
    };
    size_t deep = 0, masks = 0, cut = 0, inPart = 0;
    for (uint32_t seed = 1; seed <= 40; ++seed) {
        std::mt19937 random(seed);
        const auto upTo = [&random](int n) { return static_cast<int>(random() % static_cast<uint32_t>(n)); };
        const std::function<Node(uint32_t, bool)> grown = [&](uint32_t level, bool mayMask) {
            Node n{static_cast<float>(upTo(kW) - 10), static_cast<float>(upTo(kH) - 10), 6.0f + upTo(50), 6.0f + upTo(50), 0.1f + 0.001f * upTo(800), BlendMode::Normal, 0, false, {}};
            if (level > 4 || upTo(5) > 2) return n;
            const int kind = upTo(4);
            n.blur = upTo(3) == 0 ? static_cast<float>(3 + upTo(12)) : 0.0f;
            n.blend = kind == 0 ? BlendMode::Multiply : kind == 1 && mayMask ? BlendMode::DestinationIn : BlendMode::Normal;
            n.cut = n.blend == BlendMode::Normal && n.blur > 0 && upTo(2) == 0;
            for (int i = 1 + upTo(3); i > 0; --i) n.inside.push_back(grown(level + 1, true));
            return n;
        };
        std::vector<Node> scenery;
        for (int i = 0; i < 6; ++i) scenery.push_back(grown(0, false));
        const auto build = [&]() {
            GlassScene s = emptyScene();
            s.viewport_w = kW;
            s.viewport_h = kH;
            s.scale_factor = 1.0f;
            pushOpaqueWallpaper(s, 0.5f);
            s.active_layer = CompositorLayer::Content;
            const std::function<void(const Node&)> push = [&](const Node& n) {
                if (n.inside.empty()) {
                    QuadInstance q = quadAt(n.x, n.y, n.w, n.h);
                    q.fill_r = q.fill2_r = n.fill;
                    q.fill_a = q.fill2_a = 0.5f;
                    return s.push_quad(q);
                }
                GroupLook look = kPlainGroupLook;
                look.opacity = n.fill;
                look.blend = static_cast<uint32_t>(n.blend);
                look.blur = n.blur;
                if (n.cut) look.clip_id = s.push_clip({n.x, n.y, n.w * 2, n.h * 2});
                cut += look.clip_id != 0;
                const bool begun = s.begin_group(look);
                ASSERT_TRUE(begun);
                deep += s.group_look(s.open_group).level > 1;
                masks += n.blend == BlendMode::DestinationIn;
                for (const Node& inner : n.inside) push(inner);
                s.end_group();
            };
            for (const Node& n : scenery) push(n);
            return s;
        };
        const auto oneByOne = [&](const GlassScene& s) {
            size_t batch = 0;
            uint32_t pushed = 0;
            const std::function<void(uint32_t, Picture&)> draw = [&](uint32_t group, Picture& into) {
                const uint32_t level = group == 0 ? 0u : s.group_look(group).level + 1u;
                while (batch < s.batches.size()) {
                    const DrawBatch& b = s.batches[batch];
                    if (group != 0 && s.group_at(b.group, level - 1) != group) return;
                    if (const uint32_t inner = s.group_at(b.group, level); inner != 0) {
                        Picture apart(kW, kH, PlanRunner::kNothing);
                        draw(inner, apart);
                        const GroupLook look = s.group_look(inner);
                        const auto blur = FramePlanner::GroupBlur::of(look.blur);
                        for (uint32_t l = 1; l <= blur.levels; ++l) {
                            Picture half(std::max(1, kW >> l), std::max(1, kH >> l));
                            for (int y = 0; y < half.h; ++y) for (int x = 0; x < half.w; ++x) half.ref(x, y) = PlanRunner::halved(apart, x, y);
                            apart = half;
                        }
                        const Rect seen = s.clip_bounds(look.clip_id);
                        for (int y = 0; y < kH; ++y) {
                            for (int x = 0; x < kW; ++x) {
                                if (look.clip_id != 0 && (x < seen.x || y < seen.y || x >= seen.x + seen.w || y >= seen.y + seen.h)) continue;
                                into.ref(x, y) = PlanRunner::put(look, into.at(x, y), PlanRunner::blurred(apart, x, y, kW, blur.radius));
                            }
                        }
                        continue;
                    }
                    for (uint32_t k = b.offset; k < b.offset + b.count; ++k, ++pushed) {
                        const QuadInstance& q = s.quads[k];
                        for (int y = std::max(0, static_cast<int>(q.y)); y < std::min(kH, static_cast<int>(q.y + q.h)); ++y) {
                            for (int x = std::max(0, static_cast<int>(q.x)); x < std::min(kW, static_cast<int>(q.x + q.w)); ++x) {
                                const uint64_t key = s.instance_hash(b.kind, k);
                                into.ref(x, y) = q.fill_a >= 1.0f ? key : blend(into.at(x, y), key);
                            }
                        }
                    }
                    ++batch;
                }
            };
            Picture all(kW, kH, 1u);
            draw(0, all);
            EXPECT_EQ(pushed, s.quads.size());
            return all;
        };
        FramePlanner planner;
        PlanRunner kept(kW, kH);
        for (int frame = 0; frame < 12; ++frame) {
            Node* n = &scenery[upTo(static_cast<int>(scenery.size()))];
            while (!n->inside.empty() && upTo(4) != 0) n = &n->inside[upTo(static_cast<int>(n->inside.size()))];
            switch (upTo(4)) {
                case 0: n->fill = 0.1f + 0.001f * upTo(800); break;
                case 1: if (n->inside.size() > 1) n->inside.pop_back(); break;
                case 2: if (!n->inside.empty()) n->inside.push_back(grown(5, false)); break;
                default: n->x += 3; break;
            }
            const GlassScene scene = build();
            const auto& steps = planner.plan(scene, keeping(frame == 0 ? 7u : 0u, false));
            inPart += steps.front().kind == static_cast<uint32_t>(FrameStepKind::RestoreBackground);
            const Picture got = kept.run(scene, steps);
            FramePlanner fresh;
            PlanRunner once(kW, kH);
            const Picture whole = once.run(scene, fresh.plan(scene, [&] { auto in = keeping(7u, false); in.retained_layers = false; return in; }()));
            const Picture want = oneByOne(scene);
            size_t wrong = 0, wrongWhole = 0;
            for (size_t i = 0; i < want.px.size(); ++i) {
                wrong += got.px[i] != want.px[i];
                wrongWhole += whole.px[i] != want.px[i];
            }
            ASSERT_EQ(wrongWhole, 0u) << "seed " << seed << " frame " << frame;
            ASSERT_EQ(wrong, 0u) << "seed " << seed << " frame " << frame;
        }
    }
    EXPECT_GT(deep, 100u);
    EXPECT_GT(masks, 100u);
    EXPECT_GT(cut, 50u);
    EXPECT_GT(inPart, 50u);
}

TEST(FramePlanPicture, WhatIsKeptIsWhatWouldBeDrawnFromNothing) {
    size_t inPart = 0, through = 0, whole = 0, recaptured = 0;
    for (uint32_t seed = 1; seed <= 10; ++seed) {
        // On a small screen a blur reaches everywhere and most changes redraw it all; on a large
        // one, with one small glass in the content, what is under the glass is captured in part.
        const bool large = seed > 6;
        const int kW = large ? 400 : 160, kH = large ? 900 : 320;
        std::mt19937 random(seed);
        const auto upTo = [&random](int n) { return static_cast<int>(random() % static_cast<uint32_t>(n)); };
        struct Thing { float x, y, w, h, fill; };
        const auto thing = [&]() {
            return Thing{static_cast<float>(upTo(kW)), static_cast<float>(upTo(kH)), 4.0f + upTo(50), 4.0f + upTo(50), 0.1f + 0.001f * upTo(800)};
        };
        float wallpaper = 0.5f;
        bool wideGlass = false, wideBar = false;
        std::vector<Thing> under, over, glasses, bars;
        for (int i = 0; i < 6; ++i) under.push_back(thing());
        bars.push_back(thing());
        if (large) {
            glasses.push_back({180, 400, 10, 10, 0});
            under.push_back({190, 405, 30, 30, 0.3f});
            over.push_back({150, 380, 90, 20, 0.6f});
        }
        const auto build = [&]() {
            GlassScene s = emptyScene();
            s.viewport_w = kW;
            s.viewport_h = kH;
            s.scale_factor = 1.0f;
            pushOpaqueWallpaper(s, wallpaper);
            const auto quads = [&s](const std::vector<Thing>& things) {
                for (const Thing& t : things) {
                    QuadInstance q = quadAt(t.x, t.y, t.w, t.h);
                    q.fill_r = q.fill2_r = t.fill;
                    q.fill_a = q.fill2_a = 0.5f;
                    s.push_quad(q);
                }
            };
            quads(under);
            s.active_layer = CompositorLayer::Content;
            const auto cards = [&s](const std::vector<Thing>& things, bool wide) {
                for (const Thing& g : things) {
                    GlassInstance glass = glassAt(g.x, g.y, g.w + 20, g.h + 20);
                    if (wide) glass.blur_lod = 4.0f;
                    pushGlassCard(s, glass);
                }
            };
            cards(glasses, wideGlass);
            quads(over);
            s.active_layer = CompositorLayer::Overlay;
            cards(bars, wideBar);
            return s;
        };
        FramePlanner planner;
        PlanRunner kept(kW, kH);
        for (int frame = 0; frame < (large ? 14 : 30); ++frame) {
            if (large && frame > 0) {
                under.back().x += 1 + upTo(3);
                if (upTo(3) == 0) over.back().y += 2;
            }
            if (seed % 2 == 0 && upTo(4) == 0) (upTo(2) == 0 ? wideGlass : wideBar) ^= true;
            auto& list = large ? under : *std::array<std::vector<Thing>*, 4>{&under, &over, &glasses, &bars}[upTo(4)];
            const size_t most = &list == &glasses || &list == &bars ? 2 : 8;
            switch (large ? 6 : upTo(7)) {
                case 0: if (list.size() < most) list.push_back(thing()); break;
                case 1: if (!list.empty()) list.erase(list.begin() + upTo(static_cast<int>(list.size()))); break;
                case 2: wallpaper = 0.001f * upTo(1000); break;
                case 3: for (Thing& t : under) t.y += 5; break;
                case 4: break; // The same scene again.
                default: if (!list.empty()) list[upTo(static_cast<int>(list.size()))].x += 3; break;
            }
            const GlassScene scene = build();
            const auto& steps = planner.plan(scene, keeping(frame == 0 ? 7u : 0u, seed % 3 == 0));
            const bool clears = !steps.empty() && steps.front().kind == static_cast<uint32_t>(FrameStepKind::ClearScene);
            const bool shows = steps.back().src == static_cast<uint32_t>(FrameTarget::Content) && !bars.empty();
            ++(shows ? through : clears ? whole : inPart);
            if (large && !clears) {
                for (const FramePlanStep& step : steps) {
                    recaptured += step.kind == static_cast<uint32_t>(FrameStepKind::CopyToPyramid) && step.level == 0 &&
                                  step.pyramid == static_cast<uint32_t>(FramePyramid::Background);
                }
            }
            const Picture got = kept.run(scene, steps);
            FramePlanner fresh;
            PlanRunner once(kW, kH);
            const Picture want = once.run(scene, fresh.plan(scene, [&] { auto in = keeping(7u, seed % 3 == 0); in.retained_layers = false; return in; }()));
            size_t wrong = 0;
            for (size_t i = 0; i < want.px.size(); ++i) wrong += got.px[i] != want.px[i];
            ASSERT_EQ(wrong, 0u) << "seed " << seed << " frame " << frame;
        }
    }
    // All the ways were taken.
    EXPECT_GT(inPart, 60u);
    EXPECT_GT(through, 5u);
    EXPECT_GT(whole, 10u);
    EXPECT_GT(recaptured, 20u);
}

// What lies under something opaque is not drawn, and what reads it is not captured for. The truth is the plan of a scene
// whose opaque things do not say that they are: the pictures are made of the same instances.
TEST(FramePlanPicture, WhatIsHiddenIsNotMissed) {
    size_t fewer = 0, inPart = 0, together = 0;
    for (uint32_t seed = 1; seed <= 24; ++seed) {
        const int kW = seed % 4 == 0 ? 400 : 200, kH = seed % 4 == 0 ? 900 : 400;
        std::mt19937 random(seed);
        const auto upTo = [&random](int n) { return static_cast<int>(random() % static_cast<uint32_t>(n)); };
        struct Thing { int kind; float x, y, w, h, fill; };
        const auto thing = [&]() {
            const int kind = upTo(8);
            const bool cover = kind == 0;
            const float w = cover ? kW * (0.4f + 0.1f * upTo(7)) : 4.0f + upTo(50), h = cover ? kH * (0.4f + 0.1f * upTo(7)) : 4.0f + upTo(50);
            return Thing{kind, static_cast<float>(upTo(kW)) - w * 0.3f, static_cast<float>(upTo(kH)) - h * 0.3f, w, h, 0.1f + 0.001f * upTo(800)};
        };
        std::vector<Thing> under, content, bars;
        for (int i = 0; i < 4; ++i) under.push_back(thing());
        for (int i = 0; i < 9; ++i) content.push_back(thing());
        if (seed % 2 == 0) bars.push_back(thing());
        const auto build = [&](bool says) {
            GlassScene s = emptyScene();
            s.viewport_w = kW;
            s.viewport_h = kH;
            s.scale_factor = 1.0f;
            s.color_model = seed % 3 == 0 ? ColorModel::Light : ColorModel::Display;
            const auto push = [&](const Thing& t, bool glasses) {
                if (glasses && t.kind == 5) return s.push_variable_blur(blurAt(t.x, t.y, t.w + 20, t.h + 20));
                if (glasses && t.kind >= 6) {
                    GlassInstance g = glassAt(t.x, t.y, t.w + 20, t.h + 20);
                    if (seed % 5 == 0 && t.w > 30) g.blur_lod = 4.0f;
                    pushGlassCard(s, g);
                    return;
                }
                QuadInstance q = quadAt(t.x, t.y, t.w, t.h);
                q.fill_r = q.fill2_r = t.fill;
                q.fill_a = q.fill2_a = t.kind <= 1 ? 1.0f : 0.5f;
                if (!says) q.edge_width = 1e-3f;
                s.push_quad(q);
            };
            pushOpaqueWallpaper(s, 0.5f);
            for (const Thing& t : under) push(t, false);
            s.active_layer = CompositorLayer::Content;
            for (const Thing& t : content) push(t, true);
            s.active_layer = CompositorLayer::Overlay;
            for (const Thing& t : bars) push(t, true);
            return s;
        };
        const auto draws = [](const std::vector<FramePlanStep>& steps) {
            return std::count_if(steps.begin(), steps.end(), [](const FramePlanStep& s) { return s.kind == static_cast<uint32_t>(FrameStepKind::DrawBatch); });
        };
        FramePlanner planner;
        PlanRunner kept(kW, kH);
        for (int frame = 0; frame < 16; ++frame) {
            auto& list = upTo(5) == 0 ? under : content;
            Thing& one = list[upTo(static_cast<int>(list.size()))];
            switch (upTo(5)) {
                case 0: one = thing(); break;
                case 1: for (Thing& t : content) t.y += 7; break;
                case 2: one.fill = 0.1f + 0.001f * upTo(800); break;
                default: one.x += 5; one.y -= 9; break;
            }
            const GlassScene scene = build(true), silent = build(false);
            ASSERT_EQ(scene.batches.size(), silent.batches.size());
            const auto& steps = planner.plan(scene, keeping(frame == 0 ? 7u : 0u, seed % 7 == 0));
            inPart += steps.front().kind != static_cast<uint32_t>(FrameStepKind::ClearScene);
            const Picture got = kept.run(scene, steps);
            FramePlanInputs plain = keeping(7u, seed % 7 == 0);
            plain.retained_layers = false;
            FramePlanner all, fresh;
            PlanRunner once(kW, kH), again(kW, kH);
            const auto& everything = all.plan(silent, plain);
            const auto& seen = fresh.plan(scene, plain);
            ++together;
            fewer += draws(seen) < draws(everything);
            const Picture want = once.run(scene, everything), whole = again.run(scene, seen);
            size_t wrong = 0, wrongWhole = 0;
            for (size_t i = 0; i < want.px.size(); ++i) {
                wrong += got.px[i] != want.px[i];
                wrongWhole += whole.px[i] != want.px[i];
            }
            ASSERT_EQ(wrongWhole, 0u) << "seed " << seed << " frame " << frame;
            ASSERT_EQ(wrong, 0u) << "seed " << seed << " frame " << frame;
        }
    }
    EXPECT_GT(fewer, together / 4);
    EXPECT_GT(inPart, together / 4);
}

// A page with glass at its top and at its bottom, and maybe a sheet over nearly all of it.
GlassScene pageWithBars(float sheetRadius, float sheetAlpha, bool hasSheet = true) {
    GlassScene s = emptyScene();
    pushOpaqueWallpaper(s);
    s.active_layer = CompositorLayer::Content;
    pushGlassCard(s, glassAt(20, 60, 60, 44));
    pushGlassCard(s, glassAt(40, 700, 320, 62));
    if (!hasSheet) return s;
    s.push_quad(quadAt(0, 0, 400, 800)); // The page is dimmed.
    s.quads.back().fill_a = s.quads.back().fill2_a = 0.4f;
    QuadInstance sheet = quadAt(0, 10, 400, 840);
    sheet.radius = sheetRadius;
    sheet.squircle_n = 4.0f;
    sheet.fill_a = sheet.fill2_a = sheetAlpha;
    s.push_quad(sheet);
    return s;
}

TEST(FramePlan, ThePageBehindASheetIsNotDrawn) {
    const GlassScene open = pageWithBars(38.0f, 0.99f), covered = pageWithBars(38.0f, 1.0f);
    ASSERT_EQ(open.batches.size(), covered.batches.size());
    const auto all = planOf(open), seen = planOf(covered);
    const auto glass = [](const Lines& lines) {
        return std::count_if(lines.begin(), lines.end(), [](const std::string& l) { return l.find("Glass") != std::string::npos || l.find("Bg") != std::string::npos; });
    };
    EXPECT_LT(seen.size(), all.size());
    EXPECT_LT(glass(seen), glass(all));
    // Where a corner of the sheet leaves the glass in sight, it is drawn.
    EXPECT_EQ(planOf(pageWithBars(200.0f, 1.0f)).size(), all.size());
}

// What lies under the side of a cover that fades is seen through it.
TEST(FramePlan, ACoverHidesNothingWhereItFades) {
    const auto draws = [](float fade) {
        GlassScene s = emptyScene();
        s.active_layer = CompositorLayer::Content;
        s.push_quad(quadAt(20, 120, 100, 30));
        s.push_shadow({}); // Another batch, or one step would draw both.
        QuadInstance cover = quadAt(0, 0, s.viewport_w, s.viewport_h);
        cover.fill_a = cover.fill2_a = 1.0f;
        cover.clip_id = s.push_child_clip(0, {0, 100, s.viewport_w, s.viewport_h - 100}, {}, 4.0f, 0.0f, {0, fade, 0, 0});
        s.push_quad(cover);
        FramePlanner planner;
        const auto& steps = planner.plan(s, {});
        return std::count_if(steps.begin(), steps.end(), [&s](const FramePlanStep& step) {
            return step.kind == static_cast<uint32_t>(FrameStepKind::DrawBatch) && s.batches[step.batch].kind == BatchKind::Quad;
        });
    };
    EXPECT_EQ(draws(0), 1);
    EXPECT_EQ(draws(10), 1);
    EXPECT_EQ(draws(40), 2);
}

// Glass at the top and at the bottom do not make what is between them be captured.
TEST(FramePlan, GlassFarApartIsCapturedForApart) {
    const auto captured = [](const GlassScene& s, FramePlanner& planner) {
        uint64_t area = 0;
        for (const FramePlanStep& step : planner.plan(s, keeping())) {
            if (step.kind == static_cast<uint32_t>(FrameStepKind::CopyToPyramid) && step.level == 0) area += static_cast<uint64_t>(step.x1 - step.x0) * (step.y1 - step.y0);
        }
        return area;
    };
    FramePlanner planner;
    GlassScene page = pageWithBars(0, 0, false);
    EXPECT_EQ(captured(page, planner), 400u * 800u); // Kept whole, in case it stays.
    // It scrolls: only what the two read.
    for (int frame = 1; frame < 4; ++frame) {
        page.quads[0].fill_r += 0.01f;
        const uint64_t area = captured(page, planner);
        EXPECT_GT(area, 60u * 44u + 320u * 62u);
        EXPECT_LT(area, 400u * 800u / 3u);
    }
}

// A glass that moves far from another does not make what the other reads be captured again.
TEST(FramePlanRetained, AGlassThatMovesIsCapturedForAlone) {
    const auto scene = [](float lensY) {
        GlassScene s = pageUnderBar(); // Its bar is at the bottom.
        s.push_glass_bg(glassAt(160, lensY, 80, 80));
        return s;
    };
    FramePlanner planner;
    planOf(planner, scene(60), keeping());
    const Lines plan = planOf(planner, scene(220), keeping());
    EXPECT_EQ(countOf(plan, "copy Content>Local.0"), 1u);
    EXPECT_EQ(countOf(plan, "down Content>Half"), 1u);
}

} // namespace valdi_glass
