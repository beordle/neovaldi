#include "valdi_glass/frame_plan.hpp"

#include <gtest/gtest.h>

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
    set_glass_flags(g, 0, GlassSurfaceMode::Frosted, /*nested=*/false, 0);
    return g;
}

// `g` with its flags stated again, as a scene builder states them.
GlassInstance stated(GlassInstance g, uint32_t materialFlags, GlassSurfaceMode mode = GlassSurfaceMode::Frosted, bool nested = false) {
    set_glass_flags(g, materialFlags, mode, nested, 0);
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

// One step as a line of text, so a plan can be compared with what it should read.
std::string describe(const GlassScene& scene, const FramePlanStep& s) {
    std::ostringstream out;
    switch (static_cast<FrameStepKind>(s.kind)) {
        case FrameStepKind::ClearScene:
            out << "clear";
            break;
        case FrameStepKind::RestoreBackground:
            out << "restore " << pyramidName(s.pyramid) << " " << rectText(s);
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
                case BatchKind::Quad: out << "quad #" << b.offset << "x" << b.count; break;
                case BatchKind::MonoSprite: out << "sprite #" << b.offset << "x" << b.count; break;
                case BatchKind::VariableBlur: out << "varblur #" << b.offset << "x" << b.count; break;
                default: out << "batch " << s.batch; break;
            }
            out << " reads " << pyramidName(s.pyramid);
            break;
        }
        case FrameStepKind::BuildJfaField:
            out << "field " << s.slot << " of jfa #" << s.batch;
            break;
        case FrameStepKind::DrawJfaGlass:
            out << "jfa #" << s.batch << " field " << s.slot << " reads " << pyramidName(s.pyramid);
            break;
        case FrameStepKind::CopyToPyramid:
            out << "copy " << targetName(s.src) << ">" << pyramidName(s.pyramid) << "." << s.level << " " << rectText(s);
            break;
        case FrameStepKind::BlurDown:
        case FrameStepKind::BlurUp:
            out << (static_cast<FrameStepKind>(s.kind) == FrameStepKind::BlurDown ? "down " : "up ")
                << targetName(s.src) << ">" << targetName(s.dst) << " " << s.blur_offset << " " << rectText(s);
            break;
        case FrameStepKind::Present:
            out << "present";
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
    EXPECT_EQ(planOf(planner, scene, {0, kFrameLostPyramids})[0], "clear");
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
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 300, 100, 100));

    const Lines plan = planOf(scene);
    // [60,260 240,440] points is [120,520 480,880] pixels, grown by 16.
    EXPECT_EQ(countOf(plan, "copy Scene>Local.0 [104,504 496,896]"), 1u);
}

TEST(FramePlan, TheCapturedRegionStopsAtTheScreenEdges) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Overlay;
    // Off the left and the bottom edge: what it reads on screen is [0,720 130,800].
    pushGlassCard(scene, glassAt(-10, 760, 100, 100));

    const Lines plan = planOf(scene);
    const Lines capture(plan.begin() + 10, plan.begin() + 19);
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

TEST(FramePlan, AnOverlayGlassOffScreenCapturesNothing) {
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 900, 100, 100)); // parked below the screen

    const Lines plan = planOf(scene);
    EXPECT_EQ(countOf(plan, "copy Scene>Local"), 0u);
    EXPECT_EQ(countOf(plan, "glass BgRim #0x1 +interior reads Background"), 1u);
}

TEST(FramePlan, ARegionOverMostOfTheScreenIsCapturedWhole) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(20, 100, 360, 600)); // reads [0,60 400,740]: 85% of the screen

    const Lines plan = planOf(scene);
    const Lines capture(plan.begin() + 10, plan.begin() + 19);
    EXPECT_EQ(capture, wholeCapture("Local"));
}

TEST(FramePlan, VibrantOverlayTextIsCapturedUnderItselfOnly) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_mono_sprite(spriteAt(100, 300, 20, 30, kSpriteVibrancyAdaptive));

    const Lines plan = planOf(scene);
    // No pad in points: [100,300 120,330], grown by 16 pixels.
    EXPECT_EQ(countOf(plan, "copy Scene>Local.0 [84,284 136,346]"), 1u);
    EXPECT_EQ(plan[plan.size() - 2], "sprite #0x1 reads Local");
}

TEST(FramePlan, RotatedVibrantTextIsCapturedOverItsWholeSweep) {
    GlassScene scene = emptyScene();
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

TEST(FramePlan, OverlayGlassesOverOneAnotherShareTheOverlayCapture) {
    GlassScene scene = emptyScene();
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
    scene.active_layer = CompositorLayer::Overlay;
    pushGlassCard(scene, glassAt(100, 100, 100, 100)); // glass 0
    scene.active_layer = CompositorLayer::Content;
    pushGlassCard(scene, glassAt(100, 500, 100, 100)); // glass 1, apart from it
    scene.push_quad(quadAt(0, 700, 50, 50));

    EXPECT_EQ(only(planOf(scene), {"glass", "quad", "copy Scene>"}), (Lines{
        "quad #0x1 reads Background",
        "copy Scene>Background.0 [0,0 400,800]",
        "copy Scene>Local.0 [44,44 256,256]",
        "glass BgRim #0x1 +interior reads Local", "quad #1x1 reads Local", "glass FgSingle #0x1 reads Local",
        "glass BgRim #1x1 +interior reads Background", "quad #2x1 reads Background",
        "glass FgSingle #1x1 reads Background", "quad #3x1 reads Background",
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
        // For glass 0 alone: the later overlay glasses get a capture of their own.
        "copy Scene>Local.0 [44,44 256,256]",
        "glass BgRim #0x1 +interior reads Local", "quad #1x1 reads Local", "glass FgSingle #0x1 reads Local",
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
        "copy Scene>Local.0 [194,544 400,756]",
        "glass BgRim #0x1 +interior reads Local",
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

TEST(FramePlanDownOnly, EachPassReadsOnlyWhatThePassBeforeItRendered) {
    // Reach of a pass into its source, in texels of the source: 3, 3 and 4 (frame_plan.hpp).
    GlassScene scene = emptyScene();
    pushWallpaper(scene);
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

    const Lines plan = planOf(scene);
    const Lines draws(plan.begin() + 10, plan.end() - 1);
    EXPECT_EQ(draws, (Lines{
        "glass BgRim #0x1 +interior reads Background", "glass FgSingle #0x1 reads Background",
        "glass BgSingle #1x1 +interior reads Background", "glass FgSingle #1x1 reads Background",
        "glass BgSingle #2x1 reads Background", "glass FgSingle #2x1 reads Background",
        "glass BgSingle #3x1 +interior reads Background", "glass Fg #3x1 reads Background",
        "glass BgSingle #4x1 +interior reads Background", "glass Fg #4x1 reads Background",
        "glass BgSingle #5x1 +interior reads Background", "glass FgSingle #5x1 reads Background",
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
    EXPECT_EQ(countOf(planOf(planner, scene, {0, kFrameLostJfaFields}), "field"), 2u);
}

TEST(FramePlanJfa, AGlyphFieldBelongsToItsPlaceInOnePackingOfTheAtlas) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    scene.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.1f));
    scene.push_jfa_glass(jfaAt(110, kJfaShapeGlyphMask, 0.5f));
    scene.push_jfa_glass(jfaAt(210, kJfaShapeStar));

    FramePlanner planner;
    EXPECT_EQ(countOf(planOf(planner, scene, {/*atlas_epoch=*/1, 0}), "field"), 3u);
    EXPECT_EQ(countOf(planOf(planner, scene, {1, 0}), "field"), 0u);
    // The atlas was packed anew: the glyph fields are stale, the star is not.
    const Lines repacked = planOf(planner, scene, {2, 0});
    EXPECT_EQ(countOf(repacked, "field"), 2u);
    EXPECT_EQ(countOf(repacked, "jfa #2 field 2"), 1u);
}

TEST(FramePlanJfa, TheLeastRecentlyUsedFieldGivesWay) {
    FramePlanner planner;
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Content;
    for (uint32_t i = 0; i < kJfaFieldSlots; ++i) {
        scene.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.1f * static_cast<float>(i)));
    }
    EXPECT_EQ(countOf(planOf(planner, scene, {1, 0}), "field"), kJfaFieldSlots);

    // Glyph 0 is used again, then a new glyph comes: glyph 1 is now the oldest, in slot 1.
    GlassScene next = emptyScene();
    next.active_layer = CompositorLayer::Content;
    next.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.0f));
    next.push_jfa_glass(jfaAt(10, kJfaShapeGlyphMask, 0.95f));
    EXPECT_EQ(planOf(planner, next, {1, 0}), (Lines{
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

    const Lines first = only(planOf(planner, scene, {1, 0}), {"field"});
    EXPECT_EQ(first, (Lines{
        "field 0 of jfa #0", "field 1 of jfa #1", "field 2 of jfa #2", "field 3 of jfa #3", "field 4 of jfa #4",
        "field 5 of jfa #5", "field 6 of jfa #6", "field 7 of jfa #7",
        "field 0 of jfa #8", // Over the first field of the plan, which has been drawn by now.
    }));

    for (int frame = 2; frame <= 3; ++frame) {
        const Lines next = only(planOf(planner, scene, {1, 0}), {"field", "jfa"});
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
    EXPECT_EQ(only(planOf(planner, fewer, {1, 0}), {"field"}), (Lines{"field 0 of jfa #0"}));
    EXPECT_EQ(countOf(planOf(planner, fewer, {1, 0}), "field"), 0u);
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
    planOf(planner, scene, {1, 0});

    EXPECT_EQ(only(planOf(planner, scene, {1, 0}), {"field"}), (Lines{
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

} // namespace
} // namespace valdi_glass
