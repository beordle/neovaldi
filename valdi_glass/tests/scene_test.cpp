#include "valdi_glass/scene.hpp"

#include <gtest/gtest.h>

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
    const uint32_t flags = pack_glass_flags(material, true, 0xABCD);

    EXPECT_EQ(flags & 1u, 1u);
    EXPECT_EQ((flags >> 1u) & 7u, 4u);
    EXPECT_EQ((flags >> 4u) & 15u, 6u);
    EXPECT_EQ((flags >> 8u) & 1u, 1u);
    EXPECT_EQ(flags >> 16u, 0xABCDu);
    EXPECT_EQ(pack_glass_flags(material, false, 0) & 1u, 0u);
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
    EXPECT_TRUE(declares("GLASS_FLAG_CLIP_ID_SHIFT", kGlassClipIdShift));
    EXPECT_TRUE(declares("CLIP_CHAIN_MAX", kMaxClipChainDepth));
    // No decode is left that spells a shift out.
    EXPECT_EQ(shader.find(".is_nested >> 1"), std::string::npos);
    EXPECT_EQ(shader.find(".is_nested & 1"), std::string::npos);
}

}  // namespace
}  // namespace valdi_glass
