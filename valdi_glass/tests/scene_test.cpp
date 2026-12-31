#include "valdi_glass/device_tilt.hpp"
#include "valdi_glass/frame_plan.hpp"
#include "valdi_glass/layer_space.hpp"
#include "valdi_glass/tilt.hpp"
#include "valdi_glass/scene.hpp"

#include "snap_drawing/cpp/Layers/SkipGlassOptical.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <fstream>
#include <regex>
#include <sstream>
#include <string>

namespace valdi_glass {
namespace {

GlassInstance glassAt(float x, float y, float w, float h, uint32_t mergeGroup = 0) {
    GlassInstance g{};
    g.x = x;
    g.y = y;
    g.w = w;
    g.h = h;
    g.merge_group = mergeGroup;
    return g;
}

GlassScene emptyScene() {
    GlassScene scene;
    scene.reset(400.0f, 800.0f, 1.0f);
    return scene;
}

TEST(GlassSceneBatching, DisjointGlassesShareABatch) {
    GlassScene scene = emptyScene();
    scene.push_glass_bg(glassAt(0, 0, 100, 100));
    scene.push_glass_bg(glassAt(120, 0, 100, 100));

    ASSERT_EQ(scene.batches.size(), 1u);
    EXPECT_EQ(scene.batches[0].kind, BatchKind::GlassBg);
    EXPECT_EQ(scene.batches[0].count, 2u);
}

// A batch is drawn as every rim and then every body. A glass lying over an earlier one in the
// same batch would have its rim painted over by that glass's body.
TEST(GlassSceneBatching, AGlassOverAnotherStartsItsOwnBatch) {
    GlassScene scene = emptyScene();
    scene.push_glass_bg(glassAt(0, 0, 300, 200));
    scene.push_glass_bg(glassAt(20, 20, 100, 60));

    ASSERT_EQ(scene.batches.size(), 2u);
    EXPECT_EQ(scene.batches[0].count, 1u);
    EXPECT_EQ(scene.batches[1].offset, 1u);
    EXPECT_EQ(scene.batches[1].count, 1u);
}

TEST(GlassSceneBatching, AGlassOverAnyGlassOfTheBatchStartsItsOwnBatch) {
    GlassScene scene = emptyScene();
    scene.push_glass_bg(glassAt(0, 0, 100, 100));
    scene.push_glass_bg(glassAt(120, 0, 100, 100));
    scene.push_glass_bg(glassAt(50, 50, 20, 20));

    ASSERT_EQ(scene.batches.size(), 2u);
    EXPECT_EQ(scene.batches[0].count, 2u);
    EXPECT_EQ(scene.batches[1].count, 1u);
}

// Merged glasses are drawn as one fused shape, so overlapping is how they join.
TEST(GlassSceneBatching, MergedGlassesShareABatchEvenWhenTheyOverlap) {
    GlassScene scene = emptyScene();
    scene.push_glass_bg(glassAt(0, 0, 100, 60, 7));
    scene.push_glass_bg(glassAt(90, 0, 60, 60, 7));

    ASSERT_EQ(scene.batches.size(), 1u);
    EXPECT_EQ(scene.batches[0].count, 2u);
}

TEST(GlassSceneBatching, DifferentMergeGroupsDoNotShareABatch) {
    GlassScene scene = emptyScene();
    scene.push_glass_bg(glassAt(0, 0, 100, 60, 7));
    scene.push_glass_bg(glassAt(200, 0, 60, 60, 8));

    EXPECT_EQ(scene.batches.size(), 2u);
}

TEST(GlassSceneBatching, ContentBetweenGlassesKeepsPainterOrder) {
    GlassScene scene = emptyScene();
    scene.push_glass_bg(glassAt(0, 0, 100, 100));
    scene.push_quad(QuadInstance{});
    scene.push_glass_bg(glassAt(120, 0, 100, 100));

    ASSERT_EQ(scene.batches.size(), 3u);
    EXPECT_EQ(scene.batches[0].kind, BatchKind::GlassBg);
    EXPECT_EQ(scene.batches[1].kind, BatchKind::Quad);
    EXPECT_EQ(scene.batches[2].kind, BatchKind::GlassBg);
}

// Until a glass appears, content is wallpaper; from the first glass on it is drawn above it.
TEST(GlassSceneLayers, ContentBeforeTheFirstGlassIsBackground) {
    GlassScene scene = emptyScene();
    scene.push_quad(QuadInstance{});
    scene.push_glass_bg(glassAt(0, 0, 100, 100));
    scene.push_quad(QuadInstance{});

    ASSERT_EQ(scene.batches.size(), 3u);
    EXPECT_EQ(scene.batches[0].layer, CompositorLayer::Background);
    EXPECT_EQ(scene.batches[1].layer, CompositorLayer::Content);
    EXPECT_EQ(scene.batches[2].layer, CompositorLayer::Content);
}

TEST(GlassSceneHash, EqualScenesHashEqual) {
    GlassScene a = emptyScene();
    GlassScene b = emptyScene();
    for (GlassScene* scene : {&a, &b}) {
        scene->push_quad(QuadInstance{});
        scene->push_glass_bg(glassAt(10, 20, 100, 60));
        scene->push_glass_fg(0);
    }
    EXPECT_EQ(a.content_hash(), b.content_hash());
}

TEST(GlassSceneHash, AnyDrawnValueChangesTheHash) {
    GlassScene base = emptyScene();
    base.push_glass_bg(glassAt(10, 20, 100, 60));

    GlassScene moved = emptyScene();
    moved.push_glass_bg(glassAt(11, 20, 100, 60));
    EXPECT_NE(base.content_hash(), moved.content_hash());

    GlassScene pointed = emptyScene();
    pointed.push_glass_bg(glassAt(10, 20, 100, 60));
    pointed.pointer_x = 0.9f;
    EXPECT_NE(base.content_hash(), pointed.content_hash());

    GlassScene resized;
    resized.reset(401.0f, 800.0f, 1.0f);
    resized.push_glass_bg(glassAt(10, 20, 100, 60));
    EXPECT_NE(base.content_hash(), resized.content_hash());
}

// The same instances in a different painter order are a different picture.
TEST(GlassSceneHash, DrawOrderChangesTheHash) {
    GlassScene a = emptyScene();
    a.push_glass_bg(glassAt(0, 0, 100, 100));
    a.push_quad(QuadInstance{});

    GlassScene b = emptyScene();
    b.push_quad(QuadInstance{});
    b.push_glass_bg(glassAt(0, 0, 100, 100));

    EXPECT_NE(a.content_hash(), b.content_hash());
}

namespace {

EffectInstance effectAt(float x, float y, float w, float h, uint32_t effect) {
    EffectInstance e{};
    e.x = x; e.y = y; e.w = w; e.h = h;
    e.effect = effect;
    return e;
}

}  // namespace

TEST(GlassSceneEffects, OnlyInstancesOfOneEffectShareABatch) {
    GlassScene scene = emptyScene();
    scene.push_effect(effectAt(0, 0, 10, 10, 7));
    scene.push_effect(effectAt(20, 0, 10, 10, 7));
    scene.push_effect(effectAt(40, 0, 10, 10, 8));
    ASSERT_EQ(scene.batches.size(), 2u);
    scene.coalesce_disjoint_batches();
    ASSERT_EQ(scene.batches.size(), 2u);
    EXPECT_EQ(scene.batches[0].count, 2u);
    EXPECT_EQ(scene.batches[1].offset, 2u);
}

TEST(GlassSceneEffects, OnlyInstancesThatReadTheSameTexturesShareABatch) {
    GlassScene scene;
    scene.push_effect(effectAt(0, 0, 10, 10, 7), {3, 4});
    scene.push_effect(effectAt(20, 0, 10, 10, 7), {3, 4});
    scene.push_effect(effectAt(40, 0, 10, 10, 7), {3, 5});
    scene.push_effect(effectAt(60, 0, 10, 10, 7), {6, 5});
    scene.coalesce_disjoint_batches();
    ASSERT_EQ(scene.batches.size(), 3u);
    EXPECT_EQ(scene.batches[0].count, 2u);
    EXPECT_EQ(scene.batches[0].image_texture, 3u);
    EXPECT_EQ(scene.batches[0].image2_texture, 4u);
    EXPECT_EQ(scene.batches[1].image2_texture, 5u);
    EXPECT_EQ(scene.batches[2].image_texture, 6u);
}

TEST(GlassSceneEffects, EveryHashFollowsTheTimeAndTheParameters) {
    GlassScene still = emptyScene();
    still.push_effect(effectAt(0, 0, 10, 10, 7));
    EffectInstance later = effectAt(0, 0, 10, 10, 7);
    later.time_sec = 0.016f;
    EffectInstance other = effectAt(0, 0, 10, 10, 7);
    other.params[7][3] = 1.0f;
    EffectInstance picture = effectAt(0, 0, 10, 10, 7);
    picture.image2_serial = 9;
    for (const EffectInstance& e : {later, other, picture}) {
        GlassScene scene = emptyScene();
        scene.push_effect(e);
        EXPECT_NE(scene.content_hash(), still.content_hash());
        EXPECT_NE(scene.background_hash(), still.background_hash());
        EXPECT_NE(scene.instance_hash(BatchKind::Effect, 0), still.instance_hash(BatchKind::Effect, 0));
    }
}

TEST(GlassSceneEffects, FadesWithItsGroup) {
    GlassScene scene = emptyScene();
    scene.begin_group(0.5f);
    scene.push_effect(effectAt(0, 0, 10, 10, 7));
    scene.dissolve_groups(false);
    EXPECT_FLOAT_EQ(scene.effects[0].opacity, 0.5f);
    EXPECT_EQ(scene.batches[0].group, 0u);
}

TEST(GlassSceneBackgroundHash, IgnoresWhatIsDrawnAboveTheBackground) {
    GlassScene a = emptyScene();
    a.push_mesh_gradient(MeshGradientInstance{});
    a.push_glass_bg(glassAt(10, 20, 100, 60));

    GlassScene b = emptyScene();
    b.push_mesh_gradient(MeshGradientInstance{});
    b.push_glass_bg(glassAt(40, 90, 100, 60));
    b.push_quad(QuadInstance{});

    EXPECT_NE(a.background_hash(), 0u);
    EXPECT_EQ(a.background_hash(), b.background_hash());
}

TEST(GlassSceneBackgroundHash, FollowsTheBackground) {
    GlassScene a = emptyScene();
    a.push_mesh_gradient(MeshGradientInstance{});

    GlassScene b = emptyScene();
    MeshGradientInstance other{};
    other.w = 12.0f;
    b.push_mesh_gradient(other);

    EXPECT_NE(a.background_hash(), b.background_hash());
}

TEST(GlassSceneBackgroundHash, ABackgroundDrawnAfterOtherLayersIsNotReusable) {
    GlassScene scene = emptyScene();
    scene.push_glass_bg(glassAt(10, 20, 100, 60));
    scene.active_layer = CompositorLayer::Background;
    scene.push_quad(QuadInstance{});

    EXPECT_EQ(scene.background_hash(), 0u);
}

// A mesh gradient over the whole surface with one colour at every point: any point of it is that colour.
MeshGradientInstance flatWallpaper(const GlassScene& scene, Vec4 linear) {
    MeshGradientInstance mg{};
    mg.w = scene.viewport_w;
    mg.h = scene.viewport_h;
    for (auto& c : mg.colors) {
        c[0] = linear.r;
        c[1] = linear.g;
        c[2] = linear.b;
        c[3] = 1.0f;
    }
    return mg;
}

QuadInstance plainQuad(float x, float y, float w, float h, Vec4 linear) {
    QuadInstance q{};
    q.x = x;
    q.y = y;
    q.w = w;
    q.h = h;
    q.fill_r = q.fill2_r = linear.r;
    q.fill_g = q.fill2_g = linear.g;
    q.fill_b = q.fill2_b = linear.b;
    q.fill_a = q.fill2_a = linear.a;
    return q;
}

void expectSrgb(Vec4 color, float r, float g, float b) {
    EXPECT_NEAR(color.r * 255.0f, r, 0.6f);
    EXPECT_NEAR(color.g * 255.0f, g, 0.6f);
    EXPECT_NEAR(color.b * 255.0f, b, 0.6f);
}

TEST(GlassSceneEdgeColors, AnEmptySceneShowsItsClearColour) {
    GlassScene scene;
    scene.reset(400.0f, 800.0f, 1.0f, hex_to_linear(0x204060));

    const SurfaceEdgeColors edges = scene.edge_colors();
    expectSrgb(edges.top, 0x20, 0x40, 0x60);
    expectSrgb(edges.bottom, 0x20, 0x40, 0x60);
}

TEST(GlassSceneEdgeColors, TheWallpaperIsPresentedInSrgb) {
    GlassScene scene = emptyScene();
    scene.push_mesh_gradient(flatWallpaper(scene, hex_to_linear(0x7C3AED)));

    const SurfaceEdgeColors edges = scene.edge_colors();
    expectSrgb(edges.top, 0x7C, 0x3A, 0xED);
    expectSrgb(edges.bottom, 0x7C, 0x3A, 0xED);
}

// The two rows of a mesh differ, so do the two edges; each is near the mean of its row.
TEST(GlassSceneEdgeColors, EachEdgeHasItsOwnColour) {
    GlassScene scene = emptyScene();
    MeshGradientInstance mg = flatWallpaper(scene, hex_to_linear(0x808080));
    for (int i = 6; i < 9; ++i) {
        mg.colors[i][0] = mg.colors[i][1] = mg.colors[i][2] = 0.0f;
    }
    scene.push_mesh_gradient(mg);

    const SurfaceEdgeColors edges = scene.edge_colors();
    expectSrgb(edges.top, 0x80, 0x80, 0x80);
    EXPECT_LT(edges.bottom.r * 255.0f, 24.0f);
}

// A scrim over the whole surface dims its edges: blended in linear light, as the renderer does.
TEST(GlassSceneEdgeColors, AScrimOverTheWholeSurfaceCounts) {
    GlassScene scene = emptyScene();
    scene.push_mesh_gradient(flatWallpaper(scene, {0.5f, 0.5f, 0.5f, 1.0f}));
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_quad(plainQuad(0.0f, 0.0f, 400.0f, 800.0f, {0.0f, 0.0f, 0.0f, 0.5f}));

    // Linear 0.25 is sRGB 137.
    expectSrgb(scene.edge_colors().top, 137.0f, 137.0f, 137.0f);
    expectSrgb(scene.edge_colors().bottom, 137.0f, 137.0f, 137.0f);
}

// An app's scene is in Display P3 and blends the values a display is sent: half black over a grey
// halves its value, a white is a full white, and a colour is told to the page in sRGB.
TEST(GlassSceneEdgeColors, ADisplaySceneBlendsWhatIsShown) {
    GlassScene scene = emptyScene();
    scene.color_model = ColorModel::Display;
    scene.push_mesh_gradient(flatWallpaper(scene, hex_to_linear(0x808080)));
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_quad(plainQuad(0.0f, 0.0f, 400.0f, 800.0f, {0.0f, 0.0f, 0.0f, 0.5f}));
    expectSrgb(scene.edge_colors().top, 64.0f, 64.0f, 64.0f);

    GlassScene white = emptyScene();
    white.color_model = ColorModel::Display;
    white.push_mesh_gradient(flatWallpaper(white, {1.0f, 1.0f, 1.0f, 1.0f}));
    expectSrgb(white.edge_colors().top, 255.0f, 255.0f, 255.0f);

    GlassScene red = emptyScene();
    red.color_model = ColorModel::Display;
    red.push_mesh_gradient(flatWallpaper(red, hex_to_linear(0xEA3323)));
    expectSrgb(red.edge_colors().top, 255.0f, 0.0f, 0.0f);
}

// What its layers start from is encoded too, and the two models are never taken for one another.
TEST(GlassScene, TheColourModelReachesTheClearColourAndTheHashes) {
    GlassScene scene = emptyScene();
    scene.clear_color = {0.2158605f, 0.2158605f, 0.2158605f, 1.0f};
    const uint64_t light = scene.content_hash();
    const uint64_t lightBackground = scene.background_hash();
    EXPECT_FLOAT_EQ(scene.clear_layer_color().r, 0.2158605f);
    scene.color_model = ColorModel::Display;
    EXPECT_NEAR(scene.clear_layer_color().r, 128.0f / 255.0f, 0.001f);
    EXPECT_NE(scene.content_hash(), light);
    EXPECT_NE(scene.background_hash(), lightBackground);
}

// What is clipped away from an edge does not change the colour beside the surface.
TEST(GlassSceneEdgeColors, WhatIsClippedAwayDoesNotCount) {
    GlassScene scene = emptyScene();
    scene.push_mesh_gradient(flatWallpaper(scene, hex_to_linear(0x7C3AED)));
    scene.active_layer = CompositorLayer::Overlay;
    const uint32_t clip = scene.push_clip({0.0f, 100.0f, 400.0f, 600.0f});
    QuadInstance clipped = plainQuad(0.0f, 0.0f, 400.0f, 800.0f, {0.0f, 0.0f, 0.0f, 1.0f});
    clipped.clip_id = clip;
    scene.push_quad(clipped);
    GlassInstance clippedGlass = glassAt(0.0f, 0.0f, 400.0f, 800.0f);
    clippedGlass.tint_a = 1.0f;
    set_glass_flags(clippedGlass, 0, GlassSurfaceMode::Frosted, false);
    clippedGlass.clip_id = clip;
    scene.push_glass_bg(clippedGlass);

    expectSrgb(scene.edge_colors().top, 0x7C, 0x3A, 0xED);
    expectSrgb(scene.edge_colors().bottom, 0x7C, 0x3A, 0xED);
}

// A sheet of glass through the bottom edge, with a margin on each side: the edge shows the
// glass's body where the sheet is, which is the wallpaper under the tint, and the top edge still
// shows the wallpaper.
TEST(GlassSceneEdgeColors, AGlassOverAnEdgeShowsItsTintedBody) {
    GlassScene scene = emptyScene();
    scene.push_mesh_gradient(flatWallpaper(scene, {0.04f, 0.04f, 0.04f, 1.0f}));
    scene.active_layer = CompositorLayer::Overlay;
    GlassInstance sheet = glassAt(16.0f, 500.0f, 368.0f, 340.0f);
    sheet.radius = 32.0f;
    sheet.saturation = 1.0f;
    sheet.tint_r = sheet.tint_g = sheet.tint_b = 0.9f;
    sheet.tint_a = 0.8f;
    scene.push_glass_bg(sheet);
    scene.push_glass_fg(static_cast<uint32_t>(scene.glasses.size() - 1), 1);

    const SurfaceEdgeColors edges = scene.edge_colors();
    // Linear 0.04 is sRGB 56.
    expectSrgb(edges.top, 56.0f, 56.0f, 56.0f);
    // The tint of a liquid glass is laid over it in display values: 0.9 is sRGB 243.4, so
    // 56.4 * 0.2 + 243.4 * 0.8 = 206. The sheet covers fourteen of the sixteen places.
    const float mean = (14.0f * 206.0f + 2.0f * 56.0f) / 16.0f;
    expectSrgb(edges.bottom, mean, mean, mean);
}

// The same sheet in the Content layer is a card that scrolls past the edge: it does not count.
TEST(GlassSceneEdgeColors, ACardPassingAnEdgeDoesNotCount) {
    GlassScene scene = emptyScene();
    scene.push_mesh_gradient(flatWallpaper(scene, {0.04f, 0.04f, 0.04f, 1.0f}));
    scene.active_layer = CompositorLayer::Content;
    GlassInstance card = glassAt(16.0f, 500.0f, 368.0f, 340.0f);
    card.tint_r = card.tint_g = card.tint_b = 0.9f;
    card.tint_a = 0.8f;
    scene.push_glass_bg(card);
    scene.push_quad(plainQuad(16.0f, 500.0f, 368.0f, 340.0f, {1.0f, 1.0f, 1.0f, 1.0f}));

    expectSrgb(scene.edge_colors().bottom, 56.0f, 56.0f, 56.0f);
}

// A rounded rectangle over the whole surface covers its edges but for the corners.
TEST(GlassSceneEdgeColors, ARoundedRectangleCountsWhereItCovers) {
    GlassScene scene = emptyScene();
    scene.push_mesh_gradient(flatWallpaper(scene, {1.0f, 1.0f, 1.0f, 1.0f}));
    QuadInstance rounded = plainQuad(0.0f, 0.0f, 400.0f, 800.0f, {0.0f, 0.0f, 0.0f, 1.0f});
    rounded.radius = 24.0f;
    scene.push_quad(rounded);

    // Two of the sixteen places along the line are in a corner.
    const float top = scene.edge_colors().top.r * 255.0f;
    EXPECT_GT(top, 0.0f);
    EXPECT_LT(top, 255.0f * 3.0f / 16.0f);
}

// Layers are drawn in their order, not in the order of the tree.
TEST(GlassSceneEdgeColors, ABackgroundPushedLateIsStillBehind) {
    GlassScene scene = emptyScene();
    scene.active_layer = CompositorLayer::Overlay;
    scene.push_quad(plainQuad(0.0f, 0.0f, 400.0f, 800.0f, {0.0f, 0.0f, 0.0f, 1.0f}));
    scene.active_layer = CompositorLayer::Background;
    scene.push_mesh_gradient(flatWallpaper(scene, hex_to_linear(0x7C3AED)));

    expectSrgb(scene.edge_colors().top, 0.0f, 0.0f, 0.0f);
}

// Light above the knee of the SDR present pass is compressed, not clipped.
TEST(GlassSceneEdgeColors, BrightLightGoesThroughThePresentKnee) {
    GlassScene scene;
    scene.reset(400.0f, 800.0f, 1.0f, {1.0f, 1.0f, 1.0f, 1.0f});

    // 0.88 + (0.12 / (1 + 0.12 * 2.2)) * 0.24 = 0.9028 linear, sRGB 244.
    expectSrgb(scene.edge_colors().top, 244.0f, 244.0f, 244.0f);
}

TEST(GlassFlags, PackKeepsEachFieldInItsBits) {
    const uint32_t material = make_glass_material_flags(GlassProfile::Vinyl, 6, true);
    const uint32_t flags = pack_glass_flags(material, GlassSurfaceMode::Platter, true);

    EXPECT_EQ(flags & 1u, 1u);
    EXPECT_EQ((flags >> 1u) & 7u, 4u);
    EXPECT_EQ((flags >> 4u) & 15u, 6u);
    EXPECT_EQ((flags >> 8u) & 1u, 1u);
    EXPECT_EQ((flags >> 9u) & 3u, static_cast<uint32_t>(GlassSurfaceMode::Platter));
    // Nothing else lives in the word: a glass's clip is its clip_id member.
    EXPECT_EQ(flags >> 13u, 0u);
    EXPECT_EQ(pack_glass_flags(material, GlassSurfaceMode::Frosted, false) & 1u, 0u);
}

// `materialFlags` is what a glass is made of. It cannot state a mode or a magnitude bit: those
// are the builder's to decide.
TEST(GlassFlags, MaterialFlagsCannotStateTheModeOrAMagnitude) {
    const uint32_t everything = 0xFFFFFFFFu;
    const uint32_t flags = pack_glass_flags(everything, GlassSurfaceMode::Frosted, false);

    EXPECT_EQ(flags, kGlassMaterialMask);
    EXPECT_EQ(flags & ((kGlassSurfaceModeMask << kGlassSurfaceModeShift) | kGlassPressBloomBit | kGlassCompactBit), 0u);
}

TEST(GlassSurface, ALensStaysALensAndFrostedGlassOnGlassIsAPlatter) {
    EXPECT_EQ(place_glass_surface(/*lens=*/false, /*nested=*/false), GlassSurfaceMode::Frosted);
    EXPECT_EQ(place_glass_surface(/*lens=*/true, /*nested=*/false), GlassSurfaceMode::Lens);
    EXPECT_EQ(place_glass_surface(/*lens=*/false, /*nested=*/true), GlassSurfaceMode::Platter);
    EXPECT_EQ(place_glass_surface(/*lens=*/true, /*nested=*/true), GlassSurfaceMode::Lens);
}

// The legacy default, at its limit. 0.45f is the kit's slider thumb, which is frosted; the
// planner used to compare in double, where 0.45f is below 0.45, and call the same glass a lens.
TEST(GlassSurface, TheLegacyDefaultPutsTheLimitItselfOnTheFrostedSide) {
    EXPECT_FALSE(legacy_glass_is_lens(0.45f));
    EXPECT_TRUE(legacy_glass_is_lens(std::nextafter(0.45f, 0.0f)));
    EXPECT_FALSE(legacy_glass_is_lens(std::nextafter(0.45f, 1.0f)));
    // The values the component library and the gallery use.
    for (float blur : {0.45f, 0.6f, 0.7f, 0.75f, 1.0f, 1.1f, 1.2f, 1.25f, 1.4f, 1.45f, 1.5f, 1.55f, 1.65f, 2.0f, 2.1f}) {
        EXPECT_FALSE(legacy_glass_is_lens(blur)) << blur;
    }
    for (float blur : {0.0f, 0.06f, 0.15f, 0.2f, 0.35f}) {
        EXPECT_TRUE(legacy_glass_is_lens(blur)) << blur;
    }
}

// The press bloom starts above the onset: the shader's bloom is the excess over it, which is
// zero at the onset itself. In double 1.95f is above 1.95, which is where the planner used to
// disagree with the shader.
TEST(GlassFlags, ThePressBloomBitIsSetAboveTheOnsetOnly) {
    EXPECT_EQ(glass_magnitude_flags(200.0f, 200.0f, 1.95f) & kGlassPressBloomBit, 0u);
    EXPECT_NE(glass_magnitude_flags(200.0f, 200.0f, std::nextafter(1.95f, 3.0f)) & kGlassPressBloomBit, 0u);
    EXPECT_EQ(glass_magnitude_flags(200.0f, 200.0f, std::nextafter(1.95f, 0.0f)) & kGlassPressBloomBit, 0u);
    // Resting gains of the component library and the gallery, then pressed and focused ones.
    for (float gain : {1.35f, 1.4f, 1.45f, 1.5f, 1.55f, 1.7f, 1.85f}) {
        EXPECT_EQ(glass_magnitude_flags(200.0f, 200.0f, gain) & kGlassPressBloomBit, 0u) << gain;
    }
    for (float gain : {2.0f, 2.1f, 2.4f, 2.6f, 2.7f, 2.75f}) {
        EXPECT_NE(glass_magnitude_flags(200.0f, 200.0f, gain) & kGlassPressBloomBit, 0u) << gain;
    }
}

TEST(GlassFlags, TheCompactBitIsSetUpToTheLimitOnTheShorterSide) {
    EXPECT_NE(glass_magnitude_flags(84.0f, 300.0f, 1.0f) & kGlassCompactBit, 0u);
    EXPECT_NE(glass_magnitude_flags(300.0f, 84.0f, 1.0f) & kGlassCompactBit, 0u);
    EXPECT_EQ(glass_magnitude_flags(std::nextafter(84.0f, 100.0f), 300.0f, 1.0f) & kGlassCompactBit, 0u);
    EXPECT_NE(glass_magnitude_flags(28.0f, 28.0f, 1.0f) & kGlassCompactBit, 0u);
}

TEST(GlassFlags, SetGlassFlagsStatesEverythingFromTheInstance) {
    GlassInstance g = glassAt(0, 0, 60, 200);
    g.edr_specular_gain = 2.4f;
    g.clip_id = 70000; // More than the 16 bits the flags once kept for it.
    set_glass_flags(g, make_glass_material_flags(GlassProfile::Opal, 6), GlassSurfaceMode::Lens, true);

    EXPECT_EQ(glass_surface_mode(g), GlassSurfaceMode::Lens);
    EXPECT_NE(g.flags & kGlassNestedBit, 0u);
    EXPECT_NE(g.flags & kGlassPressBloomBit, 0u);
    EXPECT_NE(g.flags & kGlassCompactBit, 0u);
    EXPECT_EQ((g.flags >> kGlassProfileShift) & kGlassProfileMask, static_cast<uint32_t>(GlassProfile::Opal));
    EXPECT_EQ(g.clip_id, 70000u);
}

// What a layer's attributes ask for (SkipOpticalState), and what the scene builder makes of it
// with where the glass sits: place_glass_surface(opt.is_lens(), nested).
TEST(GlassMode, AnExplicitModeWinsOverTheBlur) {
    snap::drawing::SkipOpticalState lens;
    lens.requests.glass_mode = GlassSurfaceMode::Lens;
    lens.blur_lod = 2.0f;
    EXPECT_TRUE(lens.is_lens());

    snap::drawing::SkipOpticalState frosted;
    frosted.requests.glass_mode = GlassSurfaceMode::Frosted;
    frosted.blur_lod = 0.06f;
    EXPECT_FALSE(frosted.is_lens());
    EXPECT_EQ(place_glass_surface(frosted.is_lens(), false), GlassSurfaceMode::Frosted);
}

TEST(GlassMode, WithoutOneTheBlurDecidesAsItAlwaysDid) {
    snap::drawing::SkipOpticalState opt;
    EXPECT_FALSE(opt.is_lens()); // the default blur

    opt.blur_lod = 0.45f;
    EXPECT_FALSE(opt.is_lens());
    opt.blur_lod = std::nextafter(0.45f, 0.0f);
    EXPECT_TRUE(opt.is_lens());
    // The default follows the blur as it animates, with no attribute applied in between.
    opt.blur_lod = 0.9f;
    EXPECT_FALSE(opt.is_lens());

    // Resetting glassMode returns to it.
    opt.blur_lod = 0.06f;
    opt.requests.glass_mode = GlassSurfaceMode::Frosted;
    EXPECT_FALSE(opt.is_lens());
    opt.requests.glass_mode.reset();
    EXPECT_TRUE(opt.is_lens());
}

TEST(GlassMode, NestedFrostedGlassIsAPlatterAndANestedLensStaysALens) {
    snap::drawing::SkipOpticalState frosted;
    frosted.requests.glass_mode = GlassSurfaceMode::Frosted;
    EXPECT_EQ(place_glass_surface(frosted.is_lens(), /*nested=*/true), GlassSurfaceMode::Platter);

    snap::drawing::SkipOpticalState legacyFrosted; // no glassMode, default blur
    EXPECT_EQ(place_glass_surface(legacyFrosted.is_lens(), /*nested=*/true), GlassSurfaceMode::Platter);

    snap::drawing::SkipOpticalState lens;
    lens.requests.glass_mode = GlassSurfaceMode::Lens;
    EXPECT_EQ(place_glass_surface(lens.is_lens(), /*nested=*/true), GlassSurfaceMode::Lens);

    snap::drawing::SkipOpticalState legacyLens;
    legacyLens.blur_lod = 0.06f;
    EXPECT_EQ(place_glass_surface(legacyLens.is_lens(), /*nested=*/true), GlassSurfaceMode::Lens);
}

// The shader names the flag layout in constants of its own. tools/gen_scene_abi.mjs --check holds
// them, and the rest of what the shader shares with the scene, to abi/scene_abi.json; this
// repeats the check for the flags where only the C++ tests run.
TEST(GlassFlags, ShaderDeclaresTheSameLayout) {
    const char* srcdir = std::getenv("TEST_SRCDIR");
    const char* workspace = std::getenv("TEST_WORKSPACE");
    ASSERT_NE(srcdir, nullptr);
    ASSERT_NE(workspace, nullptr);
    std::ifstream file(std::string(srcdir) + "/" + workspace + "/valdi_glass/shaders/valdi_glass.wgsl");
    ASSERT_TRUE(file.good());
    std::stringstream buffer;
    buffer << file.rdbuf();
    const std::string shader = buffer.str();

    auto declares = [&shader](const std::string& name, uint32_t value) {
        return shader.find("const " + name + ": u32 = " + std::to_string(value) + "u;") != std::string::npos;
    };
    EXPECT_TRUE(declares("GLASS_FLAG_NESTED_BIT", kGlassNestedBit));
    EXPECT_TRUE(declares("GLASS_FLAG_PROFILE_SHIFT", kGlassProfileShift));
    EXPECT_TRUE(declares("GLASS_FLAG_PROFILE_MASK", kGlassProfileMask));
    EXPECT_TRUE(declares("GLASS_FLAG_FROST_GRAIN_SHIFT", kGlassFrostGrainShift));
    EXPECT_TRUE(declares("GLASS_FLAG_FROST_GRAIN_MASK", kGlassFrostGrainMask));
    EXPECT_TRUE(declares("GLASS_FLAG_ZERO_DISPERSION_SHIFT", kGlassZeroDispersionShift));
    EXPECT_TRUE(declares("GLASS_FLAG_ZERO_DISPERSION_MASK", kGlassZeroDispersionMask));
    EXPECT_TRUE(declares("GLASS_FLAG_SURFACE_MODE_SHIFT", kGlassSurfaceModeShift));
    EXPECT_TRUE(declares("GLASS_FLAG_SURFACE_MODE_MASK", kGlassSurfaceModeMask));
    EXPECT_TRUE(declares("GLASS_FLAG_PRESS_BLOOM_BIT", kGlassPressBloomBit));
    EXPECT_TRUE(declares("GLASS_FLAG_COMPACT_BIT", kGlassCompactBit));
    EXPECT_TRUE(declares("GLASS_MODE_FROSTED", static_cast<uint32_t>(GlassSurfaceMode::Frosted)));
    EXPECT_TRUE(declares("GLASS_MODE_LENS", static_cast<uint32_t>(GlassSurfaceMode::Lens)));
    EXPECT_TRUE(declares("CLIP_CHAIN_MAX", kMaxClipChainDepth));
    EXPECT_NE(shader.find("const EYE_DISTANCE: f32 = 900.0;"), std::string::npos);
    EXPECT_FLOAT_EQ(kEyeDistance, 900.0f);
    // No decode is left that spells a shift out.
    EXPECT_EQ(shader.find(".flags >> 1"), std::string::npos);
    EXPECT_EQ(shader.find(".flags & 1"), std::string::npos);
    // The shader takes the mode of a glass from its flags: no comparison of a blur or a gain
    // with a limit is left, and the bloom's onset is the one named constant.
    EXPECT_EQ(shader.find(".blur_lod <"), std::string::npos);
    EXPECT_EQ(shader.find(".blur_lod >"), std::string::npos);
    EXPECT_EQ(shader.find(".edr_specular_gain <"), std::string::npos);
    EXPECT_EQ(shader.find(".edr_specular_gain >"), std::string::npos);
    EXPECT_NE(shader.find("const PRESS_BLOOM_ONSET_GAIN: f32 = 1.95;"), std::string::npos);
}

// The same for a quad: what it draws is in its flags, and the shader has no other way to tell.
TEST(QuadFlags, ShaderReadsTheModeFromTheFlagsAlone) {
    const char* srcdir = std::getenv("TEST_SRCDIR");
    const char* workspace = std::getenv("TEST_WORKSPACE");
    ASSERT_NE(srcdir, nullptr);
    ASSERT_NE(workspace, nullptr);
    std::ifstream file(std::string(srcdir) + "/" + workspace + "/valdi_glass/shaders/valdi_glass.wgsl");
    ASSERT_TRUE(file.good());
    std::stringstream buffer;
    buffer << file.rdbuf();
    const std::string shader = buffer.str();

    auto declares = [&shader](const std::string& name, uint32_t value) {
        return shader.find("const " + name + ": u32 = " + std::to_string(value) + "u;") != std::string::npos;
    };
    EXPECT_TRUE(declares("QUAD_FLAG_DIAGONAL_GRADIENT_BIT", kQuadDiagonalGradientBit));
    EXPECT_TRUE(declares("QUAD_FLAG_KEYCAP_BIT", kQuadKeycapBit));
    EXPECT_TRUE(declares("QUAD_MODE_FILL", static_cast<uint32_t>(QuadMode::Fill)));
    EXPECT_TRUE(declares("QUAD_MODE_BEAM", static_cast<uint32_t>(QuadMode::Beam)));

    // The quad stage, from its marker to the next stage's.
    const size_t start = shader.find("// @stage quad");
    ASSERT_NE(start, std::string::npos);
    const std::string quad = shader.substr(start, shader.find("// @stage ", start + 1) - start);
    // The fields that used to carry a mode in their value are gone or read as what they are:
    // no sign of a width, no curvature near 4.5, no angle, no rotation in a radius.
    for (const char* gone : {"grad_angle", "radii", "border_width", "4.5", "< -0.5", "< -0.01", "< 0.0)"}) {
        EXPECT_EQ(quad.find(gone), std::string::npos) << gone;
    }
    EXPECT_NE(quad.find("rot2(local, q.rotation)"), std::string::npos);
    EXPECT_NE(quad.find("QUAD_FLAG_KEYCAP_BIT"), std::string::npos);
    EXPECT_NE(quad.find("QUAD_FLAG_DIAGONAL_GRADIENT_BIT"), std::string::npos);
}

TEST(QuadFlags, ModeIsReadBackAndLeavesTheOtherBitsAlone) {
    QuadInstance q{};
    EXPECT_EQ(quad_mode(q), QuadMode::Fill);
    q.flags = kQuadKeycapBit | kQuadDiagonalGradientBit;
    set_quad_mode(q, QuadMode::Beam);
    EXPECT_EQ(quad_mode(q), QuadMode::Beam);
    EXPECT_EQ(q.flags & (kQuadKeycapBit | kQuadDiagonalGradientBit), kQuadKeycapBit | kQuadDiagonalGradientBit);
    set_quad_mode(q, QuadMode::Fill);
    EXPECT_EQ(q.flags, kQuadKeycapBit | kQuadDiagonalGradientBit);
}

// Only a Fill that is not turned and has no border is a plain colour along an edge.
TEST(GlassSceneEdgeColors, AGlowOrATurnedQuadIsNotAFill) {
    const auto top = [](const auto& change) {
        GlassScene scene = emptyScene();
        scene.push_mesh_gradient(flatWallpaper(scene, {1.0f, 1.0f, 1.0f, 1.0f}));
        QuadInstance q = plainQuad(0.0f, 0.0f, 400.0f, 800.0f, {0.0f, 0.0f, 0.0f, 1.0f});
        if (!change(q)) return scene.edge_colors().top.r * 255.0f;
        scene.push_quad(q);
        return scene.edge_colors().top.r * 255.0f;
    };
    const float wallpaper = top([](QuadInstance&) { return false; });
    EXPECT_GT(wallpaper, 200.0f);
    EXPECT_NEAR(top([](QuadInstance&) { return true; }), 0.0f, 0.5f);
    EXPECT_FLOAT_EQ(top([](QuadInstance& q) { q.rotation = 0.3f; return true; }), wallpaper);
    // A curvature is a shape. It used to be read as "keycap" at 4.5 and changes nothing here.
    EXPECT_NEAR(top([](QuadInstance& q) { q.squircle_n = 4.5f; return true; }), 0.0f, 0.5f);
}

// The planner's pads and reach (frame_plan.hpp) are worked out from the shape of the two blur
// kernels and from how far glass refracts. The shader holds those as literals; this holds the
// literals to the numbers the planner counted with, so that changing one side alone fails.
TEST(BlurKernels, ShaderHasTheShapeThePlannerCountedWith) {
    const char* srcdir = std::getenv("TEST_SRCDIR");
    const char* workspace = std::getenv("TEST_WORKSPACE");
    ASSERT_NE(srcdir, nullptr);
    ASSERT_NE(workspace, nullptr);
    std::ifstream file(std::string(srcdir) + "/" + workspace + "/valdi_glass/shaders/valdi_glass.wgsl");
    ASSERT_TRUE(file.good());
    std::stringstream buffer;
    buffer << file.rdbuf();
    const std::string shader = buffer.str();

    // The body of a function, from its name to the next function.
    const auto body = [&shader](const std::string& name) {
        const size_t start = shader.find("fn " + name + "(");
        if (start == std::string::npos) return std::string();
        const size_t end = shader.find("\nfn ", start + 1);
        return shader.substr(start, end == std::string::npos ? std::string::npos : end - start);
    };
    // The largest number the pattern's one group matches in the text.
    const auto largest = [](const std::string& text, const std::string& pattern) {
        const std::regex re(pattern);
        double most = -1.0;
        for (std::sregex_iterator it(text.begin(), text.end(), re), end; it != end; ++it) most = std::max(most, std::stod((*it)[1].str()));
        return most;
    };
    const auto number = [](double v) {
        std::ostringstream out;
        out << v;
        return out.str();
    };

    const std::string down = body("blur_down_fs");
    ASSERT_FALSE(down.empty());
    // Five taps `offset` texels away from this offset on.
    EXPECT_NE(down.find("if (u_blur.offset >= " + number(FramePlanner::kBlurDownNarrowFromOffset) + ")"), std::string::npos);
    EXPECT_NE(down.find("let hp = u_blur.texel_size * u_blur.offset;"), std::string::npos);
    EXPECT_EQ(largest(down, R"(([0-9.]+) \* hp\.)"), -1.0); // No tap further than hp itself.
    // Thirteen below it, on a step of kBlurDownWideTapScale * offset, the far ones two steps away.
    EXPECT_NE(down.find("let d = u_blur.texel_size * (u_blur.offset * " + number(FramePlanner::kBlurDownWideTapScale) + ");"), std::string::npos);
    EXPECT_EQ(largest(down, R"(([0-9.]+) \* d\.)"), 2.0);

    const std::string up = body("blur_up_fs");
    ASSERT_FALSE(up.empty());
    // Taps at whole multiples of `offset` texels from a texel centre, the far ones kBlurUpFarTap.
    EXPECT_NE(up.find("let hp = ts * u_blur.offset;"), std::string::npos);
    EXPECT_NE(up.find("base_c * ts + offsets[i] * hp"), std::string::npos);
    const size_t taps = up.find("let offsets = array<vec2<f32>, 9>(");
    ASSERT_NE(taps, std::string::npos);
    const std::string tap_list = up.substr(taps, up.find(");", taps) - taps);
    EXPECT_EQ(largest(tap_list, R"([( ]-?([0-9.]+)[,)])"), FramePlanner::kBlurUpFarTap);

    // How far glass refracts for each unit of refract_strength (FramePlanner::backdrop_read_pad).
    const std::string glass = body("glass_body");
    ASSERT_FALSE(glass.empty());
    EXPECT_NE(glass.find("let r_str = g.refract_strength * refract_scale * (1.0 + 0.22 * press_pulse);"), std::string::npos);
    EXPECT_NE(glass.find("let refract_scale = select(1.0, 0.35, is_nested_flag);"), std::string::npos);
    EXPECT_NE(glass.find("let disp_out = bend_outer * r_str * 1.15;"), std::string::npos);
    EXPECT_NE(glass.find("let disp_in = bend_inner * r_str * select(0.55, 1.15, liquid && !is_lens);"), std::string::npos);
    EXPECT_NE(glass.find("let disp = select(0.08, 0.055, profile_mode == GLASS_PROFILE_CRYSTAL) * bend_outer * refract_scale;"), std::string::npos);
    EXPECT_DOUBLE_EQ(FramePlanner::kGlassRefractReachPerStrength, 1.22 * 1.15 * 1.08);
    const std::string jfa = body("jfa_comp_fs");
    ASSERT_FALSE(jfa.empty());
    EXPECT_NE(jfa.find("let refract_uv = -normal * (outer_bend * jg.refract_strength) * u_jfa.inv_viewport_pts;"), std::string::npos);
    EXPECT_NE(jfa.find("let disp = 0.11 * outer_bend;"), std::string::npos);
    EXPECT_DOUBLE_EQ(FramePlanner::kJfaRefractReachPerStrength, 1.11);
}

// LayerSpace: what a transform does to a rectangle, a length and a corner. That every layer goes
// through it is held by //valdi_glass/skip_drawing:scene_builder_test, on real layers.
constexpr float kPi = 3.14159265f;

LayerSpace childSpace(const LayerSpace& parent, Rect frame, Vec2 scale, float turn) {
    return parent.child(frame, {0.0f, 0.0f}, scale, turn);
}

void expectRect(const Rect& r, float x, float y, float w, float h) {
    EXPECT_NEAR(r.x, x, 1e-3f);
    EXPECT_NEAR(r.y, y, 1e-3f);
    EXPECT_NEAR(r.w, w, 1e-3f);
    EXPECT_NEAR(r.h, h, 1e-3f);
}

TEST(LayerSpaceTest, WithoutATransformItOnlyMoves) {
    const LayerSpace space = LayerSpace{}.child({10, 20, 100, 50}, {3, 4}, {1, 1}, 0).child({5, 6, 20, 10}, {0, 0}, {1, 1}, 0);
    EXPECT_FALSE(space.is_transformed());
    const PlacedRect placed = space.place({1, 2, 3, 4});
    expectRect(placed.box, 19, 32, 3, 4);
    EXPECT_EQ(placed.rotation, 0.0f);
    EXPECT_EQ(space.length(1.5f), 1.5f);
    EXPECT_EQ(space.corner_radius(7.0f, 10, 10), 7.0f);
}

TEST(LayerSpaceTest, AScaleIsAboutTheCentreOfTheFrameAndReachesEveryDescendant) {
    const LayerSpace outer = childSpace({}, {100, 100, 100, 100}, {2, 0.5f}, 0);
    expectRect(outer.place({0, 0, 100, 100}).box, 50, 125, 200, 50);
    const LayerSpace inner = childSpace(outer, {10, 20, 50, 40}, {1, 1}, 0);
    expectRect(inner.place({0, 0, 50, 40}).box, 70, 135, 100, 20);
    // And again: the scales multiply, each about its own centre.
    expectRect(childSpace(outer, {10, 20, 50, 40}, {2, 2}, 0).place({0, 0, 50, 40}).box, 20, 125, 200, 40);
}

TEST(LayerSpaceTest, TurnsAddUpAndCarryWhatIsInsideAround) {
    const LayerSpace outer = childSpace({}, {0, 0, 100, 100}, {1, 1}, kPi / 2);
    const LayerSpace inner = childSpace(outer, {80, 0, 20, 20}, {1, 1}, 0.25f);
    const PlacedRect placed = inner.place({0, 0, 20, 20});
    // A quarter turn takes the top right corner to the bottom right.
    expectRect(placed.box, 80, 80, 20, 20);
    EXPECT_NEAR(placed.rotation, kPi / 2 + 0.25f, 1e-5f);
}

TEST(LayerSpaceTest, ACapsuleAndACircleStayRoundUnderAStretch) {
    const LayerSpace track = childSpace({}, {0, 0, 300, 6}, {1, 1.1f}, 0);
    EXPECT_FLOAT_EQ(track.corner_radius(3, 300, 6), 3.3f);
    const LayerSpace wide = childSpace({}, {0, 0, 40, 40}, {2, 1}, 0);
    EXPECT_FLOAT_EQ(wide.corner_radius(20, 40, 40), 20.0f);
    EXPECT_FLOAT_EQ(wide.corner_radius(4, 40, 40), 8.0f);
    EXPECT_FLOAT_EQ(wide.length(1), std::sqrt(2.0f));
}

TEST(LayerSpaceTest, MirroringTurnsThePictureOverAndNotTheBox) {
    const LayerSpace space = childSpace({}, {0, 0, 100, 40}, {-1, 1}, 0.3f);
    // About y only: its top stays its top.
    EXPECT_LT(space.scale_x, 0.0f);
    EXPECT_GT(space.scale_y, 0.0f);
    EXPECT_NEAR(space.rotation, 0.3f, 1e-5f);
    expectRect(space.place({0, 0, 100, 40}).box, 0, 0, 100, 40);
    PolySpriteInstance sprite{};
    sprite.u1 = sprite.v1 = 1.0f;
    mirror_picture(sprite, space);
    EXPECT_EQ(sprite.u0, 1.0f);
    EXPECT_EQ(sprite.v0, 0.0f);
}

TEST(LayerSpaceTest, WhatCannotTurnIsUprightAndExactAtQuarterTurns) {
    const Rect frame{0, 0, 200, 60};
    expectRect(childSpace({}, frame, {1, 1}, 0.4f).place_upright(frame), 0, 0, 200, 60);
    expectRect(childSpace({}, frame, {1, 1}, kPi / 2).place_upright(frame), 70, -70, 60, 200);
    expectRect(childSpace({}, frame, {1, 1}, -kPi).place_upright(frame), 0, 0, 200, 60);
    // Its box, for culling.
    expectRect(childSpace({}, {0, 0, 100, 100}, {1, 1}, kPi / 4).bounds({0, 0, 100, 100}), -20.7107f, -20.7107f, 141.4214f, 141.4214f);
}

// A clip that fades keeps a link of its own: where it fades is measured from its own sides.
TEST(GlassSceneClips, AClipThatFadesIsNotFoldedIntoTheRectanglesAroundIt) {
    GlassScene scene = emptyScene();
    const uint32_t outer = scene.push_clip({0, 0, 200, 200});
    const uint32_t faded = scene.push_child_clip(outer, {0, 30, 200, 170}, {}, 4.0f, 0.0f, {0, 20, 0, 0});
    const uint32_t inner = scene.push_child_clip(faded, {0, 0, 100, 400});
    EXPECT_FLOAT_EQ(scene.clips[faded].fade_top, 20.0f);
    EXPECT_FLOAT_EQ(scene.clips[inner].fade_top, 0.0f);
    EXPECT_EQ(scene.clips[inner].parent, faded);
    expectRect(scene.clip_bounds(inner), 0, 30, 100, 170);
}

// A turned clip keeps a link of its own, like a rounded one: it is no part of a rectangle.
TEST(GlassSceneClips, ATurnedClipIsNotFoldedIntoTheRectanglesAroundIt) {
    GlassScene scene = emptyScene();
    const uint32_t outer = scene.push_clip({0, 0, 200, 200});
    const uint32_t turned = scene.push_child_clip(outer, {50, 50, 100, 100}, 0.0f, 4.0f, kPi / 4);
    const uint32_t inner = scene.push_child_clip(turned, {0, 0, 100, 400});

    EXPECT_FLOAT_EQ(scene.clips[turned].rotation, kPi / 4);
    expectRect({scene.clips[turned].x, scene.clips[turned].y, scene.clips[turned].w, scene.clips[turned].h}, 50, 50, 100, 100);
    EXPECT_EQ(scene.clips[inner].parent, turned);
    EXPECT_EQ(scene.clips[inner].rotation, 0.0f);
    // What it lets through is within the box around it, inside the clip above.
    expectRect(scene.clip_bounds(turned), 29.2893f, 29.2893f, 141.4214f, 141.4214f);
    expectRect(scene.clip_bounds(inner), 29.2893f, 29.2893f, 70.7107f, 141.4214f);
}

TEST(TiltTest, TurnsAboutTheMiddleAndNarrowsWhatGoesAway) {
    const Rect card{100, 100, 200, 200};
    const Tilt right{{200, 200}, 0.0f, Tilt::sine(60)};
    const Vec2 middle = right.seen({200, 200});
    EXPECT_FLOAT_EQ(middle.x, 200);
    EXPECT_FLOAT_EQ(middle.y, 200);
    // The right side is further than the left, so it is shorter and nearer to the middle.
    const float far = right.seen({300, 300}).y - right.seen({300, 100}).y;
    const float near = right.seen({100, 300}).y - right.seen({100, 100}).y;
    EXPECT_NEAR(far, 200 / (1 + 100 * std::sin(kPi / 3) / kEyeDistance), 0.01f);
    EXPECT_NEAR(near, 200 / (1 - 100 * std::sin(kPi / 3) / kEyeDistance), 0.01f);
    EXPECT_LT(right.seen({300, 200}).x - 200, 200 - right.seen({100, 200}).x);
    expectRect(Tilt{{200, 200}}.bounds(card), 100, 100, 200, 200);
    // The top goes away by a positive tilt about the horizontal.
    const Tilt back{{200, 200}, Tilt::sine(30), 0.0f};
    EXPECT_LT(back.seen({300, 100}).x, back.seen({300, 300}).x);
}

// A turn on the surface is one: nothing narrows, and it comes before the tilt.
TEST(TiltTest, TurnsOnTheSurface) {
    const Vec2 right = Tilt{{200, 200}, 0.0f, 0.0f, kPi / 2}.seen({300, 200});
    EXPECT_NEAR(right.x, 200, 0.01f);
    EXPECT_NEAR(right.y, 300, 0.01f);
    const float sine = Tilt::sine(30);
    const Vec2 both = Tilt{{200, 200}, 0.0f, sine, kPi / 2}.seen({300, 200});
    const Vec2 tilted = Tilt{{200, 200}, 0.0f, sine}.seen({200, 300});
    EXPECT_NEAR(both.x, tilted.x, 0.01f);
    EXPECT_NEAR(both.y, tilted.y, 0.01f);
}

// A finger finds the point that is seen under it.
TEST(TiltTest, WhatIsTouchedIsWhatIsSeen) {
    const Tilt tilt{{200, 300}, Tilt::sine(-35), Tilt::sine(50), 0.7f};
    for (const Vec2 p : {Vec2{90, 180}, Vec2{310, 180}, Vec2{200, 300}, Vec2{120, 420}, Vec2{300, 410}}) {
        const Vec2 back = tilt.touched(tilt.seen(p));
        EXPECT_NEAR(back.x, p.x, 0.02f);
        EXPECT_NEAR(back.y, p.y, 0.02f);
    }
}

TEST(GlassScenePlanes, WhatIsNestedLiesInThePlaneAndThePlaneInWhatIsAboveIt) {
    GlassScene scene = emptyScene();
    EXPECT_EQ(scene.push_plane(0, {0, 0, 100, 100}, 0.0f, 0.0f), 0u);
    const uint32_t outer = scene.push_clip({0, 0, 200, 200}, 20.0f);
    const uint32_t plane = scene.push_plane(outer, {50, 50, 100, 100}, 0.0f, 0.5f);
    EXPECT_EQ(scene.clips[plane].parent, outer);
    EXPECT_FALSE(scene.in_plane(outer));
    EXPECT_TRUE(scene.in_plane(plane));
    // The rectangle of the plane is its own: it is not cut by the ones above, which are not in it.
    const uint32_t inner = scene.push_child_clip(plane, {50, 50, 400, 100});
    EXPECT_EQ(scene.clips[inner].parent, plane);
    expectRect(scene.clip_bounds(inner), 50, 50, 400, 100);
    // One plane at a time.
    EXPECT_EQ(scene.push_plane(inner, {60, 60, 10, 10}, 0.3f, 0.0f), inner);
}

// However long the chain, what is in a plane never comes out of it.
TEST(GlassScenePlanes, AFullChainKeepsThePlane) {
    GlassScene scene = emptyScene();
    uint32_t clip = 0;
    for (uint32_t i = 0; i < kMaxClipChainDepth; ++i) clip = scene.push_child_clip(clip, {0, 0, 200, 200}, 20.0f);
    const uint32_t plane = scene.push_plane(clip, {50, 50, 100, 100}, 0.2f, 0.0f);
    clip = plane;
    for (uint32_t i = 0; i < kMaxClipChainDepth * 2; ++i) {
        clip = scene.push_child_clip(clip, {50, 50, 100, 100}, i % 3 == 0 ? 0.0f : 10.0f);
        uint32_t links = 0;
        bool found = false;
        for (uint32_t link = clip; link != 0; link = scene.clips[link].parent) {
            ++links;
            found = found || link == plane;
        }
        EXPECT_LE(links, kMaxClipChainDepth);
        EXPECT_TRUE(found);
        EXPECT_EQ(scene.clips[clip].plane, plane);
    }
}

// What is drawn is told apart by its tilt, and by nothing about where in the table the plane is.
TEST(GlassScenePlanes, TheHashFollowsTheTilt) {
    const auto hashOf = [](float tilt, bool another) {
        GlassScene scene = emptyScene();
        if (another) scene.push_clip({0, 0, 10, 10}, 4.0f);
        QuadInstance q{};
        q.w = q.h = 100.0f;
        q.clip_id = scene.push_plane(0, {0, 0, 100, 100}, 0.0f, tilt);
        scene.push_quad(q);
        return scene.instance_hash(BatchKind::Quad, 0);
    };
    EXPECT_NE(hashOf(0.2f, false), hashOf(0.3f, false));
    EXPECT_EQ(hashOf(0.2f, false), hashOf(0.2f, true));
}

// A plane that is only turned is a plane, and not the clip of a turned layer.
TEST(GlassScenePlanes, ATurnAloneMakesAPlane) {
    GlassScene scene = emptyScene();
    const uint32_t plane = scene.push_plane(0, {50, 50, 100, 100}, 0.0f, 0.0f, 0.4f);
    EXPECT_TRUE(scene.in_plane(plane));
    // What is in it is not cut to the box it is turned about.
    const uint32_t inner = scene.push_child_clip(plane, {0, 0, 300, 300});
    EXPECT_EQ(scene.clips[inner].parent, plane);
    expectRect(scene.clip_bounds(inner), 0, 0, 300, 300);

    QuadInstance q{};
    q.w = q.h = 100.0f;
    q.clip_id = plane;
    scene.push_quad(q);
    q.clip_id = scene.push_child_clip(0, {50, 50, 100, 100}, {}, 4.0f, 0.4f);
    scene.push_quad(q);
    EXPECT_NE(scene.instance_hash(BatchKind::Quad, 0), scene.instance_hash(BatchKind::Quad, 1));
}

// Batches change places only when nothing they draw overlaps, and a turned bar reaches past its box.
TEST(GlassSceneBatching, ATurnedInstanceKeepsItsPlaceOverWhatItReaches) {
    const auto batchesWith = [](float rotation) {
        GlassScene scene = emptyScene();
        QuadInstance q{};
        q.w = q.h = 10.0f;
        scene.push_quad(q);
        MonoSpriteInstance bar{};
        bar.x = 100; bar.y = 200; bar.w = 200; bar.h = 10;
        bar.rotation = rotation;
        scene.push_mono_sprite(bar);
        q.x = 195; q.y = 120;
        scene.push_quad(q);
        scene.coalesce_disjoint_batches();
        return scene.batches.size();
    };
    EXPECT_EQ(batchesWith(0.0f), 2u);
    EXPECT_EQ(batchesWith(kPi / 2), 3u);
}

TEST(ImageSprites, AreBatchedByTheTextureTheyAreDrawnFrom) {
    GlassScene scene;
    PolySpriteInstance sprite{};
    sprite.w = sprite.h = 10.0f;
    sprite.atlas_serial = 3;
    scene.push_image_sprite(sprite, 0);
    scene.push_poly_sprite(sprite);
    scene.push_image_sprite(sprite, 8);
    scene.push_image_sprite(sprite, 8);
    scene.push_image_sprite(sprite, 9);
    ASSERT_EQ(scene.batches.size(), 3u);
    EXPECT_EQ(scene.batches[0].count, 2u); // One batch of the atlas, however they were pushed.
    EXPECT_EQ(scene.batches[0].image_texture, 0u);
    EXPECT_EQ(scene.batches[1].count, 2u);
    EXPECT_EQ(scene.batches[1].image_texture, 8u);
    EXPECT_EQ(scene.batches[2].image_texture, 9u);
    // What identifies the picture to whoever keeps pixels is on the instance.
    EXPECT_EQ(scene.poly_sprites[0].atlas_serial, 3u);
    EXPECT_EQ(scene.poly_sprites[2].atlas_serial, 8u);

    scene.coalesce_disjoint_batches();
    for (const DrawBatch& b : scene.batches) {
        for (uint32_t i = b.offset; i < b.offset + b.count; ++i) {
            EXPECT_EQ(scene.poly_sprites[i].atlas_serial, b.image_texture == 0 ? 3u : b.image_texture);
        }
    }
}

// A group whose instances lie beside each other looks the same with the opacity on each of them;
// one where they lie over each other does not, and stays a group.
TEST(SceneGroups, OnlyWhatLiesOverSomethingStaysAGroup) {
    GlassScene scene;
    scene.reset(400, 800, 2);
    const auto quad = [](float x, float alpha) {
        QuadInstance q{};
        q.x = x;
        q.w = q.h = 20;
        q.fill_a = q.fill2_a = alpha;
        return q;
    };
    scene.begin_group(0.5f);
    scene.push_quad(quad(0, 1.0f));
    scene.push_quad(quad(20, 0.5f));
    scene.end_group();
    scene.push_quad(quad(100, 1.0f));
    scene.begin_group(0.25f);
    scene.push_quad(quad(200, 1.0f));
    scene.push_quad(quad(210, 1.0f));
    scene.end_group();

    const uint64_t before = scene.content_hash();
    scene.dissolve_groups();
    EXPECT_NE(before, scene.content_hash());
    ASSERT_EQ(3u, scene.batches.size());
    EXPECT_EQ(0u, scene.batches[0].group);
    EXPECT_FLOAT_EQ(0.5f, scene.quads[0].fill_a);
    EXPECT_FLOAT_EQ(0.25f, scene.quads[1].fill_a);
    EXPECT_FLOAT_EQ(1.0f, scene.quads[2].fill_a);
    EXPECT_EQ(2u, scene.batches[2].group);
    EXPECT_FLOAT_EQ(1.0f, scene.quads[4].fill_a);

    scene.dissolve_groups(/*all=*/true);
    EXPECT_EQ(0u, scene.batches[2].group);
    EXPECT_FLOAT_EQ(0.25f, scene.quads[4].fill_a);
}

// One quad alone would take an opacity itself, but not a blur.
TEST(SceneGroups, ABlurredGroupStaysAGroup) {
    GlassScene scene;
    scene.reset(400, 800, 2);
    QuadInstance q{};
    q.w = q.h = 20;
    q.fill_a = q.fill2_a = 1.0f;
    scene.begin_group(1.0f, 4.0f);
    scene.push_quad(q);
    scene.end_group();
    const uint64_t blurred = scene.content_hash();
    scene.dissolve_groups();
    EXPECT_EQ(1u, scene.batches.at(0).group);
    scene.group_looks[0].blur = 2.0f;
    EXPECT_NE(blurred, scene.content_hash());
}

// A group knows the one it is in: fading takes both, and ending it goes back.
TEST(SceneGroups, AreInOneAnother) {
    GlassScene scene;
    scene.reset(400, 800, 2);
    QuadInstance q{};
    q.w = q.h = 20;
    q.fill_a = q.fill2_a = 1.0f;
    ASSERT_TRUE(scene.begin_group(0.5f));
    scene.push_quad(q);
    ASSERT_TRUE(scene.begin_group(0.5f));
    EXPECT_FLOAT_EQ(0.25f, scene.open_group_opacity());
    scene.push_quad(q);
    scene.end_group();
    EXPECT_EQ(1u, scene.open_group);
    scene.push_quad(q);
    scene.end_group();
    EXPECT_EQ(0u, scene.open_group);
    ASSERT_EQ(3u, scene.batches.size());
    EXPECT_EQ(2u, scene.batches[1].group);
    EXPECT_EQ(1u, scene.group_at(2, 0));
    EXPECT_EQ(0u, scene.group_at(1, 1));

    // The inner one is one thing alone, so it needs no picture; the outer one lies over itself.
    scene.dissolve_groups();
    EXPECT_EQ(1u, scene.batches[1].group);
    EXPECT_FLOAT_EQ(0.5f, scene.quads[1].fill_a);
    EXPECT_FLOAT_EQ(1.0f, scene.quads[0].fill_a);
}

TEST(SceneGroups, GoOnlySoDeepAndAMaskIsInOne) {
    GlassScene scene;
    scene.reset(400, 800, 2);
    GroupLook mask = kPlainGroupLook;
    mask.blend = static_cast<uint32_t>(BlendMode::DestinationIn);
    EXPECT_FALSE(scene.begin_group(mask));
    EXPECT_EQ(0u, scene.open_group);
    for (uint32_t i = 0; i < kMaxGroupLevels; ++i) EXPECT_TRUE(scene.begin_group(0.9f));
    EXPECT_FALSE(scene.begin_group(0.9f));
    EXPECT_EQ(kMaxGroupLevels, scene.open_group);
}

// Where no picture can be made of a group, what a mask is made of is not to be seen.
TEST(SceneGroups, WithoutPicturesAMaskShowsNothingOfItself) {
    GlassScene scene;
    scene.reset(400, 800, 2);
    QuadInstance q{};
    q.w = q.h = 20;
    q.fill_a = q.fill2_a = 1.0f;
    scene.begin_group(1.0f);
    scene.push_quad(q);
    GroupLook mask = kPlainGroupLook;
    mask.blend = static_cast<uint32_t>(BlendMode::DestinationIn);
    scene.begin_group(mask);
    scene.push_quad(q);
    scene.end_group();
    scene.end_group();
    scene.dissolve_groups();
    EXPECT_EQ(1u, scene.batches[0].group);
    EXPECT_EQ(2u, scene.batches[1].group);
    scene.dissolve_groups(/*all=*/true);
    EXPECT_FLOAT_EQ(1.0f, scene.quads[0].fill_a);
    EXPECT_FLOAT_EQ(0.0f, scene.quads[1].fill_a);
}

// A glyph that takes its colour from the backdrop cannot be drawn apart from it.
TEST(SceneGroups, AVibrantGlyphIsFadedByItself) {
    GlassScene scene;
    scene.reset(400, 800, 2);
    MonoSpriteInstance glyph{};
    glyph.w = glyph.h = 10;
    glyph.color_a = 1.0f;
    glyph.vibrancy = kSpriteVibrancyAdaptive;
    scene.begin_group(0.5f);
    scene.push_mono_sprite(glyph);
    scene.end_group();
    EXPECT_EQ(0u, scene.batches.at(0).group);
    EXPECT_FLOAT_EQ(0.5f, scene.mono_sprites[0].color_a);
}

// The corners of an instance that each have a radius of their own, through a mirror and a turn.
TEST(LayerSpaceCorners, FollowTheLayer) {
    const auto expect = [](const Corners& c, float tl, float tr, float br, float bl) {
        EXPECT_NEAR(tl, c.at(0), 0.1f);
        EXPECT_NEAR(tr, c.at(1), 0.1f);
        EXPECT_NEAR(br, c.at(2), 0.1f);
        EXPECT_NEAR(bl, c.at(3), 0.1f);
    };
    const Corners corners(20.0f, 10.0f, 5.0f, 0.0f);
    LayerSpace space;
    expect(space.corners(corners, 100, 100), 20, 10, 5, 0);
    space.scale_x = -1.0f;
    expect(space.corners(corners, 100, 100), 10, 20, 0, 5);
    space.scale_x = 1.0f;
    space.rotation = 1.5707963f;
    // An instance with a rotation turns its corners itself; an upright one is given them turned.
    expect(space.corners(corners, 100, 100), 20, 10, 5, 0);
    expect(space.corners(corners, 100, 100, true), 0, 20, 10, 5);
}

TEST(LayerSpaceTest, LocalUndoesPoint) {
    const LayerSpace space = LayerSpace{}.child({10, 20, 100, 50}, {5, 6}, {-2.0f, 0.5f}, 0.7f);
    const Vec2 back = space.local(space.point({30, 40}));
    EXPECT_NEAR(30, back.x, 1e-3f);
    EXPECT_NEAR(40, back.y, 1e-3f);
}

TEST(DeviceTiltTest, CountsFromHowTheDeviceIsHeld) {
    const auto held = [](DeviceTilt& tilt, float degrees) {
        const float a = degrees * kPi / 180;
        return tilt.gravity(0, std::sin(a), std::cos(a));
    };
    DeviceTilt tilt;
    EXPECT_TRUE(held(tilt, 50));
    EXPECT_FLOAT_EQ(0, tilt.tilt().y);
    EXPECT_FALSE(held(tilt, 50.1f)); // a hand is never still
    EXPECT_TRUE(held(tilt, 62.5f));
    EXPECT_NEAR(0.5f, tilt.tilt().y, 1e-3f);
    // Further than it reads, it takes what is straight along: the way back starts at once.
    held(tilt, 100);
    EXPECT_NEAR(1, tilt.tilt().y, 1e-3f);
    held(tilt, 75);
    EXPECT_NEAR(0, tilt.tilt().y, 1e-3f);
    EXPECT_NEAR(0, tilt.tilt().x, 1e-3f);

    tilt.forget();
    tilt.gravity(0, 1, 0);
    tilt.gravity(std::sin(0.2f), std::cos(0.2f), 0);
    EXPECT_GT(tilt.tilt().x, 0.4f); // the right side is lower
    EXPECT_FALSE(tilt.gravity(0, 0, 0));
}

}  // namespace
}  // namespace valdi_glass
