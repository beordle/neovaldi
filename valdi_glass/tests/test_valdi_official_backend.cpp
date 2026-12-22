// Verification of ValdiGlassTree with ExternalTextureView (Video/WebView)
// sandwiched underneath an Apple 26 Liquid Glass floating overlay bar!

#include "valdi_glass/renderer.hpp"
#include "valdi_glass/valdi_bridge.hpp"

#include <cassert>
#include <cstdio>

using namespace valdi_glass;

int main(int argc, char** argv) {
    std::string out_png = (argc > 1) ? argv[1] : "";

    ValdiGlassTree tree;
    uint64_t root = tree.create_node(NodeKind::View);
    tree.set_root(root);
    auto* r = tree.get_node(root);
    r->frame = {0, 0, 402, 700};
    r->background_color = srgb_to_linear(0.95f, 0.95f, 0.97f, 1.0f);

    // 1. Background ScrollView containing an ExternalTextureView (Video / WebView)
    uint64_t scroll = tree.create_node(NodeKind::ScrollView);
    auto* sc = tree.get_node(scroll);
    sc->frame = {0, 0, 402, 700};
    sc->scroll_offset_y = 24.0f;
    sc->content_height = 1200.0f;
    tree.insert_child(root, scroll);

    // ExternalTextureView (e.g. Video Player / WebView / MapView zero-copy GPU texture)
    uint64_t ext = tree.create_node(NodeKind::ExternalTextureView);
    auto* ev = tree.get_node(ext);
    ev->frame = {16, 40, 370, 420};
    ev->corner_radius = 28.0f;
    ev->external_texture.kind = ExternalTextureKind::AppleIOSurface;
    ev->external_texture.u0 = 0.0f; ev->external_texture.v0 = 0.0f;
    ev->external_texture.u1 = 1.0f; ev->external_texture.v1 = 1.0f;
    ev->external_texture.opacity = 1.0f;
    tree.insert_child(scroll, ext);

    // 2. Floating Apple 26 Liquid Glass overlay SANDWICHED ON TOP of the ExternalTextureView!
    uint64_t glass = tree.create_node(NodeKind::GlassView);
    auto* g = tree.get_node(glass);
    g->frame = {32, 340, 338, 68};
    g->corner_radius = 34.0f;
    g->bevel_width = 20.0f;
    g->refract_strength = 22.0f;
    g->blur_lod = 1.25f;
    g->glass_tint = srgb_to_linear(0.98f, 0.99f, 1.0f, 0.44f);
    g->rim_intensity = 1.05f;
    g->saturation = 1.50f;
    g->has_shadow = true;
    g->shadow_blur = 24.0f;
    g->shadow_offset_y = 10.0f;
    g->shadow_color = srgb_to_linear(0, 0, 0, 0.16f);
    tree.insert_child(root, glass);

    uint64_t lbl = tree.create_node(NodeKind::Label);
    auto* l = tree.get_node(lbl);
    l->frame = {0, 0, 338, 68};
    l->text = "Liquid Glass over ExternalTexture";
    l->text_style.font_size = 16.0f;
    l->text_style.font_weight = 600;
    l->text_style.align = 1;
    l->text_style.color = srgb_to_linear(0.08f, 0.09f, 0.14f, 0.95f);
    tree.insert_child(glass, lbl);

    TextAtlas atlas;
    GlassScene scene;
    tree.build_scene(scene, atlas, 402.0f, 700.0f, 2.0f);

    assert(scene.poly_sprites.size() == 1);
    assert(scene.glasses.size() == 1);
    assert(scene.blur_scroll_y == 24.0f);
    std::printf("[test_valdi_official_backend] ExternalTexture + Liquid Glass sandwich PASS! "
                "(poly=%zu, glass=%zu, sprites=%zu, blur_scroll_y=%.1f)\n",
                scene.poly_sprites.size(), scene.glasses.size(), scene.mono_sprites.size(),
                scene.blur_scroll_y);

    if (!out_png.empty()) {
        auto renderer = create_vulkan_renderer(VALDI_GLASS_SPV_DIR);
        if (!renderer || !renderer->render_to_png(scene, atlas, out_png)) {
            std::fprintf(stderr, "[test_valdi_official_backend] render_to_png failed\n");
            return 1;
        }
        std::printf("[test_valdi_official_backend] Rendered sandwich PNG -> %s\n", out_png.c_str());
    }
    return 0;
}
