#include "valdi_glass/scene.hpp"

#include "snap_drawing/cpp/Layers/SkipGlassOptical.hpp"

#include <gtest/gtest.h>

#include <cmath>
#include <cstdlib>
#include <fstream>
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

TEST(GlassFlags, PackKeepsEachFieldInItsBits) {
    const uint32_t material = make_glass_material_flags(GlassProfile::Vinyl, 6, true);
    const uint32_t flags = pack_glass_flags(material, GlassSurfaceMode::Platter, true, 0xABCD);

    EXPECT_EQ(flags & 1u, 1u);
    EXPECT_EQ((flags >> 1u) & 7u, 4u);
    EXPECT_EQ((flags >> 4u) & 15u, 6u);
    EXPECT_EQ((flags >> 8u) & 1u, 1u);
    EXPECT_EQ((flags >> 9u) & 3u, static_cast<uint32_t>(GlassSurfaceMode::Platter));
    EXPECT_EQ(flags >> 16u, 0xABCDu);
    EXPECT_EQ(pack_glass_flags(material, GlassSurfaceMode::Frosted, false, 0) & 1u, 0u);
}

// `materialFlags` is what a glass is made of. It cannot state a mode or a magnitude bit: those
// are the builder's to decide.
TEST(GlassFlags, MaterialFlagsCannotStateTheModeOrAMagnitude) {
    const uint32_t everything = 0xFFFFFFFFu;
    const uint32_t flags = pack_glass_flags(everything, GlassSurfaceMode::Frosted, false, 0);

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
    set_glass_flags(g, make_glass_material_flags(GlassProfile::Opal, 6), GlassSurfaceMode::Lens, true, 7);

    EXPECT_EQ(glass_surface_mode(g), GlassSurfaceMode::Lens);
    EXPECT_NE(g.is_nested & kGlassNestedBit, 0u);
    EXPECT_NE(g.is_nested & kGlassPressBloomBit, 0u);
    EXPECT_NE(g.is_nested & kGlassCompactBit, 0u);
    EXPECT_EQ((g.is_nested >> kGlassProfileShift) & kGlassProfileMask, static_cast<uint32_t>(GlassProfile::Opal));
    EXPECT_EQ(g.is_nested >> kGlassClipIdShift, 7u);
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
    EXPECT_TRUE(declares("GLASS_FLAG_CLIP_ID_SHIFT", kGlassClipIdShift));
    EXPECT_TRUE(declares("CLIP_CHAIN_MAX", kMaxClipChainDepth));
    // No decode is left that spells a shift out.
    EXPECT_EQ(shader.find(".is_nested >> 1"), std::string::npos);
    EXPECT_EQ(shader.find(".is_nested & 1"), std::string::npos);
    // The shader takes the mode of a glass from its flags: no comparison of a blur or a gain
    // with a limit is left, and the bloom's onset is the one named constant.
    EXPECT_EQ(shader.find(".blur_lod <"), std::string::npos);
    EXPECT_EQ(shader.find(".blur_lod >"), std::string::npos);
    EXPECT_EQ(shader.find(".edr_specular_gain <"), std::string::npos);
    EXPECT_EQ(shader.find(".edr_specular_gain >"), std::string::npos);
    EXPECT_NE(shader.find("const PRESS_BLOOM_ONSET_GAIN: f32 = 1.95;"), std::string::npos);
}

}  // namespace
}  // namespace valdi_glass
