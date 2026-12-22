#import <AppKit/AppKit.h>
#import <QuartzCore/CADisplayLink.h>
#import <QuartzCore/CAMetalLayer.h>
#include <cmath>

#include "valdi_glass/renderer.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"
#include "valdi_glass/valdi_bridge.hpp"

#include <cstdio>
#include <cstring>
#include <memory>
#include <string>

using namespace valdi_glass;

// Showcase 1: M4.8 Flagship (GPU Bicubic MeshGradient + Two-Layer Glass + JFA Star + PolySprite + VarBlur)
static void build_showcase_tree(ValdiGlassTree& tree, float W, float H,
                                float pill_x, float pill_y, float vel_x, float vel_y, float time_sec = 0.0f) {
    uint64_t root = tree.create_node(NodeKind::MeshGradientView);
    tree.set_root(root);
    auto* r = tree.get_node(root);
    r->frame = {0, 0, W, H};
    r->mesh_time = time_sec;
    // 3x3 Apple 26 Tahoe Aurora Fluid MeshGradient control palette (linear RGBA16F!)
    const uint32_t palette[9] = {
        0xFF4D38, 0x00B4FF, 0x0A3DFF,
        0xD92B7A, 0x1E1B5E, 0x7C3AED,
        0x0D9488, 0x06B6D4, 0xEC4899,
    };
    const Vec2 pts[9] = {
        {0.05f, 0.05f}, {0.52f, 0.08f}, {0.95f, 0.06f},
        {0.08f, 0.48f}, {0.46f, 0.52f}, {0.92f, 0.46f},
        {0.10f, 0.94f}, {0.48f, 0.90f}, {0.94f, 0.95f},
    };
    for (int i = 0; i < 9; ++i) {
        r->mesh_colors[i] = hex_to_linear(palette[i], 1.0f);
        r->mesh_points[i] = pts[i];
    }

    // Crisp luminous accent ribbons over the fluid MeshGradient so Liquid Glass refraction bending pops!
    struct Ribbon { float x, y, w, h, rad; uint32_t c1, c2; float a; };
    const Ribbon ribbons[] = {
        { 220,  160, 560,  36,  18, 0xFDE047, 0xFB923C, 0.92f },
        {  40,  260, 420,  24,  12, 0x38BDF8, 0x818CF8, 0.88f },
        { 140,  460, 620,  28,  14, 0xF472B6, 0xFB7185, 0.88f },
    };
    for (const auto& o : ribbons) {
        uint64_t id = tree.create_node(NodeKind::View);
        auto* n = tree.get_node(id);
        n->frame = {o.x, o.y, o.w, o.h};
        n->corner_radius = o.rad;
        n->squircle_n = 2.0f;
        n->background_color = hex_to_linear(o.c1, o.a);
        n->background_color_end = hex_to_linear(o.c2, o.a);
        n->has_gradient = true;
        n->grad_angle = 1.0f;
        tree.insert_child(root, id);
    }

    // 2. Left Panel: macOS 26 Light Liquid Glass Control Center Card (Two-Layer Sandwich)
    uint64_t card = tree.create_node(NodeKind::GlassView);
    {
        auto* n = tree.get_node(card);
        n->frame = {42, 68, 360, 428};
        n->corner_radius = 34.0f;
        n->squircle_n = 4.0f;
        n->bevel_width = 26.0f;
        n->inner_bevel_width = 6.0f;
        n->refract_strength = 22.0f;
        n->blur_lod = 1.45f;
        n->glass_tint = srgb_to_linear(0.96f, 0.97f, 1.0f, 0.14f);
        n->rim_intensity = 0.95f;
        n->saturation = 1.45f;
        n->vibrancy_lift = 0.022f;
        n->edr_specular_gain = 1.55f;
        n->inner_shadow_strength = 0.24f;
        n->has_shadow = true;
        n->shadow_blur = 32.0f;
        n->shadow_offset_y = 14.0f;
        n->shadow_color = {0.0f, 0.0f, 0.0f, 0.35f};
        tree.insert_child(root, card);
    }

    {
        uint64_t lbl = tree.create_node(NodeKind::Label);
        auto* n = tree.get_node(lbl);
        n->frame = {28, 22, 304, 34};
        n->text = "Valdi-Glass M4";
        n->text_style = {".AppleSystemUIFont", 24.0f, 700, srgb_to_linear(1.0f, 1.0f, 1.0f, 0.96f), 0};
        tree.insert_child(card, lbl);

        uint64_t sub = tree.create_node(NodeKind::Label);
        auto* s = tree.get_node(sub);
        s->frame = {28, 56, 304, 24};
        s->text = "JFA Arbitrary SDF • PolySprite • XDR EDR";
        s->text_style = {".AppleSystemUIFont", 13.0f, 500, srgb_to_linear(0.92f, 0.95f, 1.0f, 0.82f), 0};
        tree.insert_child(card, sub);
    }

    // Two fused Liquid Glass control tiles inside the card (merge_group = 1)
    {
        uint64_t tile1 = tree.create_node(NodeKind::GlassView);
        auto* t1 = tree.get_node(tile1);
        t1->frame = {24, 98, 150, 108};
        t1->corner_radius = 24.0f;
        t1->bevel_width = 18.0f;
        t1->refract_strength = 16.0f;
        t1->blur_lod = 1.15f;
        t1->glass_tint = hex_to_linear(0x0A84FF, 0.24f);
        t1->rim_intensity = 0.9f;
        t1->merge_group = 1;
        tree.insert_child(card, tile1);

        uint64_t t1_l = tree.create_node(NodeKind::Label);
        auto* l1 = tree.get_node(t1_l);
        l1->frame = {16, 20, 118, 26};
        l1->text = "Wi-Fi";
        l1->text_style = {".AppleSystemUIFont", 17.0f, 600, srgb_to_linear(1, 1, 1, 0.98f), 0};
        tree.insert_child(tile1, t1_l);

        uint64_t t1_s = tree.create_node(NodeKind::Label);
        auto* s1 = tree.get_node(t1_s);
        s1->frame = {16, 48, 118, 22};
        s1->text = "Tahoe-5G";
        s1->text_style = {".AppleSystemUIFont", 13.0f, 400, srgb_to_linear(0.9f, 0.95f, 1.0f, 0.82f), 0};
        tree.insert_child(tile1, t1_s);

        uint64_t tile2 = tree.create_node(NodeKind::GlassView);
        auto* t2 = tree.get_node(tile2);
        t2->frame = {186, 98, 150, 108};
        t2->corner_radius = 24.0f;
        t2->bevel_width = 18.0f;
        t2->refract_strength = 16.0f;
        t2->blur_lod = 1.15f;
        t2->glass_tint = hex_to_linear(0x30D158, 0.20f);
        t2->rim_intensity = 0.9f;
        t2->merge_group = 1;
        tree.insert_child(card, tile2);

        uint64_t t2_l = tree.create_node(NodeKind::Label);
        auto* l2 = tree.get_node(t2_l);
        l2->frame = {16, 20, 118, 26};
        l2->text = "AirDrop";
        l2->text_style = {".AppleSystemUIFont", 17.0f, 600, srgb_to_linear(1, 1, 1, 0.98f), 0};
        tree.insert_child(tile2, t2_l);

        uint64_t t2_s = tree.create_node(NodeKind::Label);
        auto* s2 = tree.get_node(t2_s);
        s2->frame = {16, 48, 118, 22};
        s2->text = "Contacts Only";
        s2->text_style = {".AppleSystemUIFont", 13.0f, 400, srgb_to_linear(0.9f, 0.95f, 1.0f, 0.82f), 0};
        tree.insert_child(tile2, t2_s);
    }

    // M4 Now Playing Media Card with PolySprite Squircle Artwork!
    {
        uint64_t media = tree.create_node(NodeKind::View);
        auto* m = tree.get_node(media);
        m->frame = {24, 222, 312, 92};
        m->corner_radius = 22.0f;
        m->background_color = srgb_to_linear(0.06f, 0.08f, 0.14f, 0.42f);
        m->border_width = 0.8f;
        m->border_color = srgb_to_linear(1.0f, 1.0f, 1.0f, 0.22f);
        tree.insert_child(card, media);

        // Full-color PolySprite album artwork with analytic Squircle clipping!
        uint64_t art = tree.create_node(NodeKind::PolyImageView);
        auto* a = tree.get_node(art);
        a->frame = {12, 12, 68, 68};
        a->corner_radius = 15.0f;
        a->squircle_n = 4.0f;
        a->image_opacity = 1.0f;
        tree.insert_child(media, art);

        uint64_t m1 = tree.create_node(NodeKind::Label);
        auto* l1 = tree.get_node(m1);
        l1->frame = {92, 18, 206, 26};
        l1->text = "Tahoe Sunset";
        l1->text_style = {".AppleSystemUIFont", 16.0f, 600, srgb_to_linear(1, 1, 1, 0.96f), 0};
        tree.insert_child(media, m1);

        uint64_t m2 = tree.create_node(NodeKind::Label);
        auto* l2 = tree.get_node(m2);
        l2->frame = {92, 46, 206, 24};
        l2->text = "PolySprite • Squircle Clip";
        l2->text_style = {".AppleSystemUIFont", 12.5f, 400, srgb_to_linear(0.85f, 0.90f, 1.0f, 0.78f), 0};
        tree.insert_child(media, m2);
    }

    // Brightness slider pill
    {
        uint64_t slider_bg = tree.create_node(NodeKind::View);
        auto* sb = tree.get_node(slider_bg);
        sb->frame = {24, 334, 312, 42};
        sb->corner_radius = 21.0f;
        sb->squircle_n = 2.0f;
        sb->background_color = srgb_to_linear(0.0f, 0.0f, 0.0f, 0.28f);
        sb->border_width = 0.8f;
        sb->border_color = srgb_to_linear(1.0f, 1.0f, 1.0f, 0.22f);
        tree.insert_child(card, slider_bg);

        uint64_t slider_fill = tree.create_node(NodeKind::View);
        auto* sf = tree.get_node(slider_fill);
        sf->frame = {3, 3, 214, 36};
        sf->corner_radius = 18.0f;
        sf->squircle_n = 2.0f;
        sf->background_color = srgb_to_linear(1.0f, 1.0f, 1.0f, 0.92f);
        tree.insert_child(slider_bg, slider_fill);

        uint64_t sl_lbl = tree.create_node(NodeKind::Label);
        auto* sl = tree.get_node(sl_lbl);
        sl->frame = {16, 6, 160, 24};
        sl->text = "XDR EDR  145%";
        sl->text_style = {".AppleSystemUIFont", 13.5f, 600, srgb_to_linear(0.12f, 0.14f, 0.18f, 0.92f), 0};
        tree.insert_child(slider_fill, sl_lbl);
    }

    // 3. Right Panel: macOS 26 Dark Liquid Glass Calculator
    uint64_t calc = tree.create_node(NodeKind::GlassView);
    {
        auto* c = tree.get_node(calc);
        c->frame = {442, 68, 296, 488};
        c->corner_radius = 36.0f;
        c->squircle_n = 4.0f;
        c->bevel_width = 24.0f;
        c->inner_bevel_width = 5.5f;
        c->refract_strength = 20.0f;
        c->blur_lod = 1.65f;
        c->glass_tint = srgb_to_linear(0.08f, 0.08f, 0.10f, 0.66f);
        c->rim_intensity = 0.88f;
        c->saturation = 1.32f;
        c->vibrancy_lift = 0.012f;
        c->edr_specular_gain = 1.48f;
        c->inner_shadow_strength = 0.28f;
        c->has_shadow = true;
        c->shadow_blur = 34.0f;
        c->shadow_offset_y = 16.0f;
        c->shadow_color = {0.0f, 0.0f, 0.0f, 0.45f};
        tree.insert_child(root, calc);
    }

    const uint32_t tl_colors[3] = {0xFF5F57, 0xFEBC2E, 0x28C840};
    for (int i = 0; i < 3; ++i) {
        uint64_t dot = tree.create_node(NodeKind::View);
        auto* d = tree.get_node(dot);
        d->frame = {22.0f + i * 20.0f, 20.0f, 12.0f, 12.0f};
        d->corner_radius = 6.0f;
        d->squircle_n = 2.0f;
        d->background_color = hex_to_linear(tl_colors[i], 1.0f);
        tree.insert_child(calc, dot);
    }

    {
        uint64_t disp = tree.create_node(NodeKind::Label);
        auto* d = tree.get_node(disp);
        d->frame = {20, 84, 256, 66};
        d->text = "1,024";
        d->text_style = {".AppleSystemUIFont", 52.0f, 300, srgb_to_linear(1, 1, 1, 0.98f), 2};
        tree.insert_child(calc, disp);
    }

    const char* keys[5][4] = {
        {"AC", "+/-", "%", "÷"},
        {"7",  "8",   "9", "×"},
        {"4",  "5",   "6", "−"},
        {"1",  "2",   "3", "+"},
        {"0",  "",    ".", "="},
    };
    float bx0 = 18.0f, by0 = 164.0f, bw = 58.0f, bh = 54.0f, gap = 9.0f;
    for (int row = 0; row < 5; ++row) {
        for (int col = 0; col < 4; ++col) {
            if (row == 4 && col == 1) continue;
            float w = (row == 4 && col == 0) ? (bw * 2.0f + gap) : bw;
            uint64_t btn = tree.create_node(NodeKind::View);
            auto* b = tree.get_node(btn);
            b->frame = {bx0 + col * (bw + gap), by0 + row * (bh + gap), w, bh};
            b->corner_radius = bh * 0.5f;
            b->squircle_n = 2.0f;
            if (col == 3) {
                b->background_color = hex_to_linear(0xFF9F0A, 0.98f);
            } else if (row == 0) {
                b->background_color = srgb_to_linear(0.46f, 0.46f, 0.50f, 0.72f);
            } else {
                b->background_color = srgb_to_linear(0.24f, 0.24f, 0.28f, 0.78f);
            }
            b->border_width = 0.7f;
            b->border_color = srgb_to_linear(1.0f, 1.0f, 1.0f, 0.16f);
            tree.insert_child(calc, btn);

            uint64_t kl = tree.create_node(NodeKind::Label);
            auto* l = tree.get_node(kl);
            l->frame = {0, 0, w, bh};
            l->text = keys[row][col];
            l->text_style = {".AppleSystemUIFont", (col == 3 ? 25.0f : 20.0f), 500,
                             srgb_to_linear(1, 1, 1, 0.98f), 1};
            tree.insert_child(btn, kl);
        }
    }

    // 4. Progressive Variable Blur Top Bar
    uint64_t topbar = tree.create_node(NodeKind::VariableBlurView);
    {
        auto* tb = tree.get_node(topbar);
        tb->frame = {0, 0, W, 58};
        tb->var_blur_grad_x0 = 0.0f;
        tb->var_blur_grad_y0 = 0.0f;
        tb->var_blur_grad_x1 = 0.0f;
        tb->var_blur_grad_y1 = 1.0f;
        tb->var_blur_max_lod = 1.90f;
        tb->glass_tint = srgb_to_linear(0.06f, 0.08f, 0.16f, 0.36f);
        tree.insert_child(root, topbar);

        uint64_t tb_title = tree.create_node(NodeKind::Label);
        auto* tt = tree.get_node(tb_title);
        tt->frame = {42, 14, 460, 26};
        tt->text = "Valdi-Glass M4  •  JFA Arbitrary SDF + XDR EDR";
        tt->text_style = {".AppleSystemUIFont", 14.0f, 600, srgb_to_linear(1, 1, 1, 0.92f), 0};
        tree.insert_child(topbar, tb_title);

        uint64_t tb_badge = tree.create_node(NodeKind::GlassView);
        auto* bd = tree.get_node(tb_badge);
        bd->frame = {W - 196, 10, 154, 30};
        bd->corner_radius = 15.0f;
        bd->squircle_n = 2.0f;
        bd->bevel_width = 10.0f;
        bd->inner_bevel_width = 3.5f;
        bd->refract_strength = 10.0f;
        bd->blur_lod = 0.85f;
        bd->glass_tint = srgb_to_linear(1.0f, 1.0f, 1.0f, 0.16f);
        bd->rim_intensity = 1.05f;
        bd->edr_specular_gain = 1.60f;
        tree.insert_child(topbar, tb_badge);

        uint64_t tb_bl = tree.create_node(NodeKind::Label);
        auto* bl = tree.get_node(tb_bl);
        bl->frame = {0, 0, 154, 30};
        bl->text = "RGBA16F • XDR";
        bl->text_style = {".AppleSystemUIFont", 12.0f, 600, srgb_to_linear(1, 1, 1, 0.96f), 1};
        tree.insert_child(tb_badge, tb_bl);
    }

    // 5. Floating Interactive Liquid Glass Pill (with velocity liquid squish!)
    uint64_t pill = tree.create_node(NodeKind::GlassView);
    {
        auto* p = tree.get_node(pill);
        p->frame = {pill_x, pill_y, 260, 62};
        p->corner_radius = 31.0f;
        p->squircle_n = 4.0f;
        p->bevel_width = 22.0f;
        p->inner_bevel_width = 5.0f;
        p->refract_strength = 26.0f;
        p->blur_lod = 0.95f;
        p->glass_tint = srgb_to_linear(1.0f, 1.0f, 1.0f, 0.11f);
        p->rim_intensity = 1.15f;
        p->saturation = 1.55f;
        p->vibrancy_lift = 0.028f;
        p->edr_specular_gain = 1.75f;
        p->inner_shadow_strength = 0.20f;
        p->vel_x = vel_x;
        p->vel_y = vel_y;
        p->has_shadow = true;
        p->shadow_blur = 24.0f;
        p->shadow_offset_y = 10.0f;
        p->shadow_color = {0.0f, 0.0f, 0.0f, 0.35f};
        tree.insert_child(root, pill);

        uint64_t pl = tree.create_node(NodeKind::Label);
        auto* l = tree.get_node(pl);
        l->frame = {0, 0, 260, 62};
        l->text = "Drag Me • Liquid Squish";
        l->text_style = {".AppleSystemUIFont", 15.0f, 600, srgb_to_linear(1, 1, 1, 0.98f), 1};
        tree.insert_child(pill, pl);
    }

    // 6. M4 JFA Arbitrary-Shape Liquid Glass: Non-Convex 4-Point Apple Intelligence Star!
    //    Floating right between the card, calculator, and yellow ribbon to show off JFA refraction!
    uint64_t jfa_star = tree.create_node(NodeKind::JfaGlassView);
    {
        auto* j = tree.get_node(jfa_star);
        j->frame = {354, 488, 108, 108};
        j->jfa_shape_kind = 1; // 4-point concave sparkle star via 7-pass GPU Jump Flooding!
        j->bevel_width = 18.0f;
        j->refract_strength = 28.0f;
        j->blur_lod = 0.55f;
        j->glass_tint = srgb_to_linear(0.95f, 0.98f, 1.0f, 0.14f);
        j->rim_intensity = 1.25f;
        j->saturation = 1.65f;
        j->vibrancy_lift = 0.035f;
        j->edr_specular_gain = 1.85f;
        tree.insert_child(root, jfa_star);
    }
}

// Showcase 2: macOS 26 Light-Mode Dictionary.app (Clean-Room White-on-White Porcelain Liquid Glass!)
static void build_light_dictionary_tree(ValdiGlassTree& tree, float W, float H) {
    uint64_t root = tree.create_node(NodeKind::View);
    tree.set_root(root);
    auto* r = tree.get_node(root);
    r->frame = {0, 0, W, H};
    r->background_color = srgb_to_linear(0.995f, 0.995f, 0.998f, 1.0f);

    // Top subtle toolbar header strip (#FAFAFC)
    uint64_t hdr = tree.create_node(NodeKind::View);
    auto* hd = tree.get_node(hdr);
    hd->frame = {0, 0, W, 94};
    hd->background_color = srgb_to_linear(0.988f, 0.989f, 0.992f, 1.0f);
    tree.insert_child(root, hdr);

    // Hairline bottom divider under toolbar
    uint64_t div = tree.create_node(NodeKind::View);
    auto* dv = tree.get_node(div);
    dv->frame = {0, 94, W, 1.0f};
    dv->background_color = srgb_to_linear(0.88f, 0.885f, 0.90f, 1.0f);
    tree.insert_child(root, div);

    // Traffic lights
    const uint32_t tl_colors[3] = {0xFF5F57, 0xFEBC2E, 0x28C840};
    for (int i = 0; i < 3; ++i) {
        uint64_t dot = tree.create_node(NodeKind::View);
        auto* d = tree.get_node(dot);
        d->frame = {22.0f + i * 20.0f, 22.0f, 12.0f, 12.0f};
        d->corner_radius = 6.0f;
        d->squircle_n = 2.0f;
        d->background_color = hex_to_linear(tl_colors[i], 1.0f);
        d->border_width = 0.5f;
        d->border_color = srgb_to_linear(0.0f, 0.0f, 0.0f, 0.14f);
        tree.insert_child(hdr, dot);
    }

    // Helper for macOS 26 Light-Mode White-on-White Porcelain Liquid Glass Capsule
    auto add_light_pill = [&](float x, float y, float w, float h) -> uint64_t {
        uint64_t id = tree.create_node(NodeKind::GlassView);
        auto* p = tree.get_node(id);
        p->frame = {x, y, w, h};
        p->corner_radius = h * 0.5f;
        p->squircle_n = 2.0f;
        p->bevel_width = 10.0f;
        p->inner_bevel_width = 3.5f;
        p->refract_strength = 8.0f;
        p->blur_lod = 0.9f;
        p->glass_tint = srgb_to_linear(1.0f, 1.0f, 1.0f, 0.92f);
        p->rim_intensity = 0.72f;
        p->saturation = 1.05f;
        p->vibrancy_lift = 0.020f;
        p->edr_specular_gain = 1.20f;
        p->inner_shadow_strength = 0.05f;
        p->outer_stroke_alpha = 0.16f; // Crisp cool-grey hairline rim on white!
        p->has_shadow = true;
        p->shadow_blur = 16.0f;
        p->shadow_offset_y = 4.5f;
        p->shadow_color = srgb_to_linear(0.08f, 0.10f, 0.16f, 0.15f);
        tree.insert_child(hdr, id);
        return id;
    };

    // 1. Segmented < | > pill
    uint64_t nav = add_light_pill(94, 12, 72, 32);
    {
        uint64_t sep = tree.create_node(NodeKind::View);
        auto* sp = tree.get_node(sep);
        sp->frame = {35.5f, 8, 1.0f, 16};
        sp->background_color = srgb_to_linear(0.84f, 0.85f, 0.87f, 0.85f);
        tree.insert_child(nav, sep);

        uint64_t l_btn = tree.create_node(NodeKind::Label);
        auto* lb = tree.get_node(l_btn);
        lb->frame = {2, 0, 32, 32};
        lb->text = "‹";
        lb->text_style = {".AppleSystemUIFont", 20.0f, 400, srgb_to_linear(0.68f, 0.69f, 0.72f, 1.0f), 1};
        tree.insert_child(nav, l_btn);

        uint64_t r_btn = tree.create_node(NodeKind::Label);
        auto* rb = tree.get_node(r_btn);
        rb->frame = {38, 0, 32, 32};
        rb->text = "›";
        rb->text_style = {".AppleSystemUIFont", 20.0f, 400, srgb_to_linear(0.68f, 0.69f, 0.72f, 1.0f), 1};
        tree.insert_child(nav, r_btn);
    }

    // 2. Bold Window Title: Dictionary
    {
        uint64_t title = tree.create_node(NodeKind::Label);
        auto* t = tree.get_node(title);
        t->frame = {180, 15, 160, 26};
        t->text = "Dictionary";
        t->text_style = {".AppleSystemUIFont", 15.0f, 700, srgb_to_linear(0.24f, 0.25f, 0.28f, 1.0f), 0};
        tree.insert_child(hdr, title);
    }

    // 3. Segmented A | A font-size pill
    uint64_t aa_pill = add_light_pill(380, 12, 74, 32);
    {
        uint64_t sep = tree.create_node(NodeKind::View);
        auto* sp = tree.get_node(sep);
        sp->frame = {36.5f, 8, 1.0f, 16};
        sp->background_color = srgb_to_linear(0.84f, 0.85f, 0.87f, 0.85f);
        tree.insert_child(aa_pill, sep);

        uint64_t a_sm = tree.create_node(NodeKind::Label);
        auto* s = tree.get_node(a_sm);
        s->frame = {2, 1, 33, 30};
        s->text = "A";
        s->text_style = {".AppleSystemUIFont", 11.5f, 600, srgb_to_linear(0.26f, 0.27f, 0.30f, 1.0f), 1};
        tree.insert_child(aa_pill, a_sm);

        uint64_t a_lg = tree.create_node(NodeKind::Label);
        auto* l = tree.get_node(a_lg);
        l->frame = {38, 0, 34, 32};
        l->text = "A";
        l->text_style = {".AppleSystemUIFont", 16.0f, 500, srgb_to_linear(0.26f, 0.27f, 0.30f, 1.0f), 1};
        tree.insert_child(aa_pill, a_lg);
    }

    // 4. Floating Search Glass Pill with active focus caret
    uint64_t search = add_light_pill(470, 12, W - 492, 32);
    {
        uint64_t caret = tree.create_node(NodeKind::View);
        auto* c = tree.get_node(caret);
        c->frame = {34, 7, 1.8f, 18};
        c->corner_radius = 0.9f;
        c->background_color = hex_to_linear(0x007AFF, 1.0f);
        tree.insert_child(search, caret);

        uint64_t sl = tree.create_node(NodeKind::Label);
        auto* l = tree.get_node(sl);
        l->frame = {14, 0, 200, 32};
        l->text = "⌕  Search";
        l->text_style = {".AppleSystemUIFont", 13.5f, 400, srgb_to_linear(0.56f, 0.57f, 0.60f, 1.0f), 0};
        tree.insert_child(search, sl);
    }

    // 5. Tab bar row: [All]  Wikipedia
    {
        uint64_t all_bg = tree.create_node(NodeKind::View);
        auto* ab = tree.get_node(all_bg);
        ab->frame = {16, 60, 38, 22};
        ab->corner_radius = 6.0f;
        ab->squircle_n = 2.0f;
        ab->background_color = srgb_to_linear(0.87f, 0.875f, 0.89f, 0.95f);
        tree.insert_child(hdr, all_bg);

        uint64_t all_l = tree.create_node(NodeKind::Label);
        auto* al = tree.get_node(all_l);
        al->frame = {0, 0, 38, 22};
        al->text = "All";
        al->text_style = {".AppleSystemUIFont", 12.0f, 600, srgb_to_linear(0.24f, 0.25f, 0.28f, 1.0f), 1};
        tree.insert_child(all_bg, all_l);

        uint64_t wiki = tree.create_node(NodeKind::Label);
        auto* wl = tree.get_node(wiki);
        wl->frame = {66, 60, 90, 22};
        wl->text = "Wikipedia";
        wl->text_style = {".AppleSystemUIFont", 12.0f, 500, srgb_to_linear(0.46f, 0.47f, 0.50f, 1.0f), 0};
        tree.insert_child(hdr, wiki);
    }

    // 6. Clean centered content typography
    {
        uint64_t c1 = tree.create_node(NodeKind::Label);
        auto* t1 = tree.get_node(c1);
        t1->frame = {0, 148, W, 30};
        t1->text = "Type a word to look up in…";
        t1->text_style = {"Georgia", 18.0f, 400, srgb_to_linear(0.48f, 0.49f, 0.51f, 1.0f), 1};
        tree.insert_child(root, c1);

        uint64_t c2 = tree.create_node(NodeKind::Label);
        auto* t2 = tree.get_node(c2);
        t2->frame = {0, 206, W, 36};
        t2->text = "Wikipedia";
        t2->text_style = {"Georgia", 24.0f, 400, srgb_to_linear(0.48f, 0.49f, 0.51f, 1.0f), 1};
        tree.insert_child(root, c2);
    }
}

@interface ValdiGlassView : NSView
@property (nonatomic, strong) CADisplayLink* displayLink;
@end

@implementation ValdiGlassView {
    std::unique_ptr<IGlassRenderer> renderer_;
    TextAtlas atlas_;
    GlassScene scene_;
    SpringState pill_x_;
    SpringState pill_y_;
    float pointer_x_;
    float pointer_y_;
    float time_sec_;
    CFTimeInterval last_target_ts_;
    CFTimeInterval fps_last_ts_;
    int fps_frames_;
    bool dragging_;
    bool needs_redraw_;
    bool animate_bg_;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
        CAMetalLayer* metalLayer = [CAMetalLayer layer];
        self.layer = metalLayer;
        renderer_ = create_metal_renderer((__bridge void*)metalLayer, VALDI_GLASS_SHADER_PATH);
        pill_x_.value = pill_x_.target = 72.0f;
        pill_y_.value = pill_y_.target = 510.0f;
        pointer_x_ = 0.28f;
        pointer_y_ = 0.22f;
        last_target_ts_ = 0.0;
        fps_last_ts_ = 0.0;
        fps_frames_ = 0;
        dragging_ = false;
        needs_redraw_ = true;
        animate_bg_ = true;
        NSTrackingArea* area = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                            options:(NSTrackingMouseMoved | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect)
                                                              owner:self
                                                           userInfo:nil];
        [self addTrackingArea:area];
    }
    return self;
}

- (void)syncBackingScale {
    CGFloat scale = (self.window && self.window.backingScaleFactor > 0) ? self.window.backingScaleFactor : 2.0;
    if (self.layer) {
        self.layer.contentsScale = scale;
    }
    needs_redraw_ = true;
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self syncBackingScale];
    if (self.displayLink) {
        [self.displayLink invalidate];
        self.displayLink = nil;
    }
    if (self.window) {
        if (@available(macOS 14.0, *)) {
            CADisplayLink* link = [self displayLinkWithTarget:self selector:@selector(onDisplayLink:)];
            link.preferredFrameRateRange = CAFrameRateRangeMake(80.0f, 120.0f, 120.0f);
            [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
            self.displayLink = link;
        }
    }
}

- (void)viewDidChangeBackingProperties {
    [super viewDidChangeBackingProperties];
    [self syncBackingScale];
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self syncBackingScale];
}

- (void)dealloc {
    [self.displayLink invalidate];
}

- (BOOL)isFlipped { return YES; }

- (void)updatePointer:(NSEvent*)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    float w = std::max(static_cast<float>(self.bounds.size.width), 1.0f);
    float h = std::max(static_cast<float>(self.bounds.size.height), 1.0f);
    pointer_x_ = std::clamp(static_cast<float>(p.x) / w, 0.0f, 1.0f);
    pointer_y_ = std::clamp(static_cast<float>(p.y) / h, 0.0f, 1.0f);
}

- (void)mouseMoved:(NSEvent*)event {
    [self updatePointer:event];
    needs_redraw_ = true;
}

- (void)scrollWheel:(NSEvent*)event {
    // Native macOS NSEventPhase / momentumPhase forwarding for 120Hz trackpad feel!
    if (event.phase == NSEventPhaseBegan || event.phase == NSEventPhaseChanged ||
        event.momentumPhase == NSEventPhaseBegan || event.momentumPhase == NSEventPhaseChanged) {
        pill_y_.target = std::clamp(pill_y_.target - static_cast<float>(event.scrollingDeltaY), 68.0f, 520.0f);
        needs_redraw_ = true;
    }
}

- (void)mouseDown:(NSEvent*)event {
    dragging_ = true;
    needs_redraw_ = true;
    [self mouseDragged:event];
}

- (void)mouseDragged:(NSEvent*)event {
    [self updatePointer:event];
    needs_redraw_ = true;
    if (!dragging_) return;
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    pill_x_.target = static_cast<float>(p.x) - 130.0f;
    pill_y_.target = static_cast<float>(p.y) - 31.0f;
}

- (void)mouseUp:(NSEvent*)event {
    dragging_ = false;
    needs_redraw_ = true;
}

- (void)onDisplayLink:(CADisplayLink*)link {
    CFTimeInterval target_ts = link.targetTimestamp;
    float dt = (last_target_ts_ > 0.0) ? static_cast<float>(target_ts - last_target_ts_) : (1.0f / 120.0f);
    dt = std::clamp(dt, 0.001f, 0.05f);
    last_target_ts_ = target_ts;

    fps_frames_++;
    if (fps_last_ts_ == 0.0) fps_last_ts_ = target_ts;
    else if (target_ts - fps_last_ts_ >= 0.5) {
        int hz = static_cast<int>(std::round(fps_frames_ / (target_ts - fps_last_ts_)));
        self.window.title = [NSString stringWithFormat:@"Valdi-Glass • Native Metal ProMotion (%d Hz)", hz];
        fps_frames_ = 0;
        fps_last_ts_ = target_ts;
    }

    bool active = animate_bg_ || dragging_ || needs_redraw_ || !pill_x_.is_settled() || !pill_y_.is_settled();
    if (!active) return; // On-Demand 0% GPU idle when settled!
    needs_redraw_ = false;
    time_sec_ += dt;
    pill_x_.step(dt);
    pill_y_.step(dt);
    float w = static_cast<float>(self.bounds.size.width);
    float h = static_cast<float>(self.bounds.size.height);
    float scale = static_cast<float>(self.window.backingScaleFactor > 0 ? self.window.backingScaleFactor : 2.0);
    ValdiGlassTree tree;
    build_showcase_tree(tree, w, h, pill_x_.value, pill_y_.value, pill_x_.velocity, pill_y_.velocity, time_sec_);
    tree.build_scene(scene_, atlas_, w, h, scale);
    scene_.pointer_x = pointer_x_;
    scene_.pointer_y = pointer_y_;
    if (renderer_) {
        renderer_->render_to_surface(scene_, atlas_, target_ts);
    }
}
@end

int main(int argc, char** argv) {
    @autoreleasepool {
        bool use_vulkan = false;
        int arg_i = 1;
        if (argc > arg_i && std::strcmp(argv[arg_i], "--vulkan") == 0) {
            use_vulkan = true;
            arg_i++;
        }
        if (argc >= arg_i + 2 && (std::strcmp(argv[arg_i], "--headless") == 0 || std::strcmp(argv[arg_i], "--headless-light") == 0)) {
            bool light_mode = (std::strcmp(argv[arg_i], "--headless-light") == 0);
            std::string out_png = argv[arg_i + 1];
            auto renderer = use_vulkan
                                ? create_vulkan_renderer(VALDI_GLASS_SPV_DIR)
                                : create_metal_renderer(nullptr, VALDI_GLASS_SHADER_PATH);
            if (!renderer) return 1;
            TextAtlas atlas;
            GlassScene scene;
            ValdiGlassTree tree;
            if (light_mode) {
                build_light_dictionary_tree(tree, 740.0f, 560.0f);
                tree.build_scene(scene, atlas, 740.0f, 560.0f, 2.0f);
            } else {
                build_showcase_tree(tree, 780.0f, 600.0f, 72.0f, 512.0f, 180.0f, 0.0f);
                tree.build_scene(scene, atlas, 780.0f, 600.0f, 2.0f);
            }
            if (!renderer->render_to_png(scene, atlas, out_png)) {
                std::fprintf(stderr, "[valdi_glass] render_to_png failed!\n");
                return 2;
            }
            std::printf("[valdi_glass] Rendered %s (%s) -> %s (quads=%zu, shadows=%zu, sprites=%zu, polys=%zu, glass=%zu, jfa=%zu, batches=%zu)\n",
                        light_mode ? "Light Dictionary" : "M5 Showcase",
                        use_vulkan ? "Vulkan 1.1" : "Metal",
                        out_png.c_str(),
                        scene.quads.size(), scene.shadows.size(), scene.mono_sprites.size(),
                        scene.poly_sprites.size(), scene.glasses.size(), scene.jfa_glasses.size(), scene.batches.size());
            return 0;
        }

        NSApplication* app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSRect frame = NSMakeRect(0, 0, 780, 600);
        NSWindow* win = [[NSWindow alloc] initWithContentRect:frame
                                                    styleMask:(NSWindowStyleMaskTitled |
                                                               NSWindowStyleMaskClosable |
                                                               NSWindowStyleMaskMiniaturizable |
                                                               NSWindowStyleMaskResizable)
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
        win.title = @"Valdi-Glass M4 • Zero-Skia Apple 26 Liquid Glass (XDR EDR)";
        [win center];
        ValdiGlassView* view = [[ValdiGlassView alloc] initWithFrame:frame];
        win.contentView = view;
        [win makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];
        [app run];
    }
    return 0;
}
