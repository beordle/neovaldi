#include "valdi_glass/scene.hpp"
#include "valdi_glass/tilt.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <iterator>

namespace valdi_glass {

static float srgb_chan_to_linear(float c) {
    if (c <= 0.04045f) return c / 12.92f;
    return std::pow((c + 0.055f) / 1.055f, 2.4f);
}

Vec4 srgb_to_linear(float r, float g, float b, float a) {
    return {srgb_chan_to_linear(r), srgb_chan_to_linear(g), srgb_chan_to_linear(b), a};
}

Vec4 hex_to_linear(uint32_t rgb_hex, float a) {
    float r = static_cast<float>((rgb_hex >> 16) & 0xFFu) / 255.0f;
    float g = static_cast<float>((rgb_hex >> 8) & 0xFFu) / 255.0f;
    float b = static_cast<float>(rgb_hex & 0xFFu) / 255.0f;
    return srgb_to_linear(r, g, b, a);
}

namespace {

float srgb_encode(float c) {
    c = std::max(c, 0.0f);
    return c <= 0.0031308f ? c * 12.92f : 1.055f * std::pow(c, 1.0f / 2.4f) - 0.055f;
}

} // namespace

Vec4 GlassScene::clear_layer_color() const {
    if (color_model != ColorModel::Display) return clear_color;
    return {srgb_encode(clear_color.r), srgb_encode(clear_color.g), srgb_encode(clear_color.b), clear_color.a};
}

void GlassScene::reset(float w, float h, float scale, Vec4 clear) {
    viewport_w = w;
    viewport_h = h;
    scale_factor = scale;
    clear_color = clear;
    clips.clear();
    shadows.clear();
    quads.clear();
    mono_sprites.clear();
    poly_sprites.clear();
    glasses.clear();
    jfa_glasses.clear();
    var_blurs.clear();
    mesh_grads.clear();
    gradients.clear();
    effects.clear();
    batches.clear();
    group_looks.clear();
    open_group = 0;
    active_layer = CompositorLayer::Auto;
    seen_glass_in_auto = false;
    clip_chains.clear();
    // Clip 0 is always the full viewport.
    clips.push_back({0.0f, 0.0f, w, h, 0.0f, 4.0f, 0u, 0.0f});
    clip_chains.push_back({{0.0f, 0.0f, w, h}, 0u});
}

namespace {

Rect intersect(const Rect& a, const Rect& b) {
    const float x0 = std::max(a.x, b.x);
    const float y0 = std::max(a.y, b.y);
    const float x1 = std::min(a.x + a.w, b.x + b.w);
    const float y1 = std::min(a.y + a.h, b.y + b.h);
    return {x0, y0, std::max(0.0f, x1 - x0), std::max(0.0f, y1 - y0)};
}

// Below this radius the shader tests a clip as a plain rectangle.
constexpr float kMinRoundedClipRadius = 0.5f;

// An upright rectangle without corners that cuts hard. Such clips intersect into one; any other keeps a link of
// its own in the chain.
bool is_plain_clip(const std::vector<ClipRect>& clips, uint32_t id) {
    return clips[id].radius <= kMinRoundedClipRadius && clips[id].rotation == 0.0f && !is_plane(clips, id) &&
           !ClipFade{clips[id].fade_left, clips[id].fade_top, clips[id].fade_right, clips[id].fade_bottom}.any();
}

// What a plane lets through, being without an edge.
constexpr Rect kEndless{-1e6f, -1e6f, 2e6f, 2e6f};

// The links that have to be left below a plane: the clip that stands in for a full chain, and one more.
constexpr uint32_t kLinksUnderPlane = 2;

}  // namespace

uint32_t GlassScene::push_child_clip(uint32_t parent, Rect r, Corners corners, float squircle_n, float rotation, ClipFade fade) {
    if (parent >= clips.size()) parent = 0;
    const Rect bounds = intersect(turned_bounds(r, rotation), clip_chains[parent].bounds);
    const uint32_t plane = clips[parent].plane;

    if (corners.radius > kMinRoundedClipRadius || rotation != 0.0f || fade.any()) {
        if (depth_under(parent) > kMaxClipChainDepth) {
            parent = push_stand_in(parent);
        }
        // The corners and the fades belong to the layer's own rectangle, so it is kept whole and the chain
        // does the cutting.
        const uint32_t id = static_cast<uint32_t>(clips.size());
        clips.push_back({r.x, r.y, r.w, r.h, corners.radius, squircle_n, parent, rotation, corners.shrink, plane,
                         0.0f, 0.0f, fade.left, fade.top, fade.right, fade.bottom});
        clip_chains.push_back({bounds, depth_under(parent)});
        return id;
    }

    // Rectangles intersect into one rectangle, so a plain clip takes in the plain clips above
    // it and links to the nearest one that is not. `bounds` already holds the rectangle of the whole
    // chain, so a full chain is dropped without letting anything out of it.
    uint32_t link = is_plain_clip(clips, parent) ? clips[parent].parent : parent;
    if (depth_under(link) > kMaxClipChainDepth) link = plane;
    const uint32_t id = static_cast<uint32_t>(clips.size());
    clips.push_back({bounds.x, bounds.y, bounds.w, bounds.h, 0.0f, squircle_n, link, 0.0f, 0u, plane});
    clip_chains.push_back({bounds, depth_under(link)});
    return id;
}

uint32_t GlassScene::depth_under(uint32_t link) const {
    return link == 0 ? 1u : clip_chains[link].depth + 1u;
}

// The chain is full: its bounding rectangle stands in for it, in the plane it lies in.
uint32_t GlassScene::push_stand_in(uint32_t clip) {
    const Rect bounds = clip_chains[clip].bounds;
    const uint32_t plane = clips[clip].plane;
    const uint32_t id = static_cast<uint32_t>(clips.size());
    clips.push_back({bounds.x, bounds.y, bounds.w, bounds.h, 0.0f, 4.0f, plane, 0.0f, 0u, plane});
    clip_chains.push_back({bounds, depth_under(plane)});
    return id;
}

uint32_t GlassScene::push_plane(uint32_t parent, Rect r, float sin_x, float sin_y, float turn) {
    if (parent >= clips.size()) parent = 0;
    if ((sin_x == 0.0f && sin_y == 0.0f && turn == 0.0f) || in_plane(parent)) return parent;
    if (depth_under(parent) + kLinksUnderPlane > kMaxClipChainDepth) parent = push_stand_in(parent);
    const uint32_t id = static_cast<uint32_t>(clips.size());
    clips.push_back({r.x, r.y, r.w, r.h, 0.0f, 4.0f, parent, turn, 0u, id, sin_x, sin_y});
    clip_chains.push_back({kEndless, depth_under(parent)});
    return id;
}

Rect GlassScene::clip_bounds(uint32_t clip_id) const {
    return clip_chains[clip_id < clip_chains.size() ? clip_id : 0].bounds;
}

bool GlassScene::is_rect_clip(uint32_t clip_id) const {
    return clip_id == 0 || (clip_id < clips.size() && is_plain_clip(clips, clip_id) && clips[clip_id].parent == 0);
}

static CompositorLayer resolve_batch_layer(GlassScene& sc, BatchKind kind) {
    bool is_glass_like = (kind == BatchKind::GlassBg || kind == BatchKind::GlassFg ||
                          kind == BatchKind::JfaGlass || kind == BatchKind::VariableBlur);
    if (sc.active_layer != CompositorLayer::Auto) {
        // Glass is made for what floats over a background; of the kinds of it, only a plain glass can
        // be a part of one, and is when it is put there: a wallpaper under ice.
        if (is_glass_like && sc.active_layer == CompositorLayer::Background && kind != BatchKind::GlassBg && kind != BatchKind::GlassFg) {
            return CompositorLayer::Content;
        }
        return sc.active_layer;
    }
    if (is_glass_like) {
        sc.seen_glass_in_auto = true;
        return CompositorLayer::Content;
    }
    return sc.seen_glass_in_auto ? CompositorLayer::Content : CompositorLayer::Background;
}

static void append_batch(GlassScene& scene,
                         BatchKind kind,
                         uint32_t index,
                         CompositorLayer layer,
                         uint64_t tex_id = 0,
                         uint32_t image_texture = 0,
                         uint32_t image2_texture = 0) {
    auto& batches = scene.batches;
    const bool reads_backdrop = kind == BatchKind::VariableBlur || kind == BatchKind::JfaGlass ||
                                (kind == BatchKind::MonoSprite && scene.mono_sprites[index].vibrancy != kSpriteVibrancyNone);
    const uint32_t group = reads_backdrop ? 0u : scene.open_group;
    // Each effect has a pipeline of its own.
    const bool same_pipeline = kind != BatchKind::Effect || batches.empty() || batches.back().kind != kind ||
                               scene.effects[batches.back().offset].effect == scene.effects[index].effect;
    if (same_pipeline && !batches.empty() && batches.back().kind == kind &&
        batches.back().layer == layer &&
        batches.back().texture_id == tex_id &&
        batches.back().image_texture == image_texture &&
        batches.back().image2_texture == image2_texture &&
        batches.back().group == group &&
        batches.back().offset + batches.back().count == index) {
        batches.back().count++;
    } else {
        batches.push_back({kind, index, 1, tex_id, layer, image_texture, group, image2_texture});
    }
}

void GlassScene::push_shadow(const ShadowInstance& s) {
    uint32_t idx = static_cast<uint32_t>(shadows.size());
    shadows.push_back(s);
    append_batch(*this, BatchKind::Shadow, idx, resolve_batch_layer(*this, BatchKind::Shadow));
}

void GlassScene::push_quad(const QuadInstance& q) {
    uint32_t idx = static_cast<uint32_t>(quads.size());
    quads.push_back(q);
    append_batch(*this, BatchKind::Quad, idx, resolve_batch_layer(*this, BatchKind::Quad));
}

void GlassScene::push_mono_sprite(const MonoSpriteInstance& sp) {
    uint32_t idx = static_cast<uint32_t>(mono_sprites.size());
    mono_sprites.push_back(sp);
    if (sp.vibrancy != kSpriteVibrancyNone) mono_sprites.back().color_a *= open_group_opacity();
    append_batch(*this, BatchKind::MonoSprite, idx, resolve_batch_layer(*this, BatchKind::MonoSprite));
}

void GlassScene::push_poly_sprite(const PolySpriteInstance& sp, uint64_t external_tex_id) {
    uint32_t idx = static_cast<uint32_t>(poly_sprites.size());
    poly_sprites.push_back(sp);
    append_batch(*this, BatchKind::PolySprite, idx, resolve_batch_layer(*this, BatchKind::PolySprite), external_tex_id);
}

void GlassScene::push_image_sprite(const PolySpriteInstance& sp, uint32_t image_texture) {
    uint32_t idx = static_cast<uint32_t>(poly_sprites.size());
    poly_sprites.push_back(sp);
    // Whatever is kept of a layer is recognised by its instances.
    if (image_texture != 0) poly_sprites.back().atlas_serial = image_texture;
    append_batch(*this, BatchKind::PolySprite, idx, resolve_batch_layer(*this, BatchKind::PolySprite), 0, image_texture);
}

namespace {

// A batch of unmerged glasses is drawn as all of their rims and then all of their bodies, so the
// glasses in it must not overlap: a glass drawn over another (a lens on its track, an overlay on
// a card) would have its rim painted over by the body of the one beneath. Such a glass starts a
// batch of its own, which keeps it in painter order.
bool overlaps_any(const GlassScene& scene, const DrawBatch& batch, const GlassInstance& glass) {
    const Footprint seen = Footprint::of(scene.clips, glass);
    for (uint32_t i = batch.offset; i < batch.offset + batch.count; ++i) {
        if (meet(seen, Footprint::of(scene.clips, scene.glasses[i]))) return true;
    }
    return false;
}

}  // namespace

uint32_t GlassScene::push_glass_bg(const GlassInstance& g) {
    uint32_t idx = static_cast<uint32_t>(glasses.size());
    glasses.push_back(g);
    CompositorLayer layer = resolve_batch_layer(*this, BatchKind::GlassBg);
    if (!batches.empty() && batches.back().kind == BatchKind::GlassBg &&
        batches.back().layer == layer &&
        batches.back().offset + batches.back().count == idx &&
        batches.back().offset < glasses.size() &&
        glasses[batches.back().offset].merge_group == g.merge_group &&
        (g.merge_group != 0 || !overlaps_any(*this, batches.back(), g))) {
        batches.back().count++;
    } else {
        batches.push_back({BatchKind::GlassBg, idx, 1, 0, layer});
    }
    return idx;
}

void GlassScene::push_glass_fg(uint32_t glass_offset, uint32_t glass_count) {
    if (glass_count == 0) return;
    CompositorLayer layer = resolve_batch_layer(*this, BatchKind::GlassFg);
    if (!batches.empty() && batches.back().kind == BatchKind::GlassFg &&
        batches.back().layer == layer &&
        batches.back().offset + batches.back().count == glass_offset &&
        batches.back().offset < glasses.size() &&
        glass_offset < glasses.size() &&
        glasses[batches.back().offset].merge_group == glasses[glass_offset].merge_group) {
        batches.back().count += glass_count;
    } else {
        batches.push_back({BatchKind::GlassFg, glass_offset, glass_count, 0, layer});
    }
}

void GlassScene::push_glass_edge(const GlassInstance& g) {
    glasses.push_back(g);
    push_glass_fg(static_cast<uint32_t>(glasses.size() - 1));
}

void GlassScene::push_variable_blur(const VariableBlurInstance& vb) {
    uint32_t idx = static_cast<uint32_t>(var_blurs.size());
    var_blurs.push_back(vb);
    append_batch(*this, BatchKind::VariableBlur, idx, resolve_batch_layer(*this, BatchKind::VariableBlur));
}

void GlassScene::push_jfa_glass(const JfaGlassInstance& jg) {
    uint32_t idx = static_cast<uint32_t>(jfa_glasses.size());
    jfa_glasses.push_back(jg);
    append_batch(*this, BatchKind::JfaGlass, idx, resolve_batch_layer(*this, BatchKind::JfaGlass));
}

void GlassScene::push_mesh_gradient(const MeshGradientInstance& mg) {
    uint32_t idx = static_cast<uint32_t>(mesh_grads.size());
    mesh_grads.push_back(mg);
    CompositorLayer layer = (active_layer == CompositorLayer::Auto)
                                ? CompositorLayer::Background
                                : active_layer;
    append_batch(*this, BatchKind::MeshGradient, idx, layer);
}

void GlassScene::push_gradient(const GradientInstance& g) {
    uint32_t idx = static_cast<uint32_t>(gradients.size());
    gradients.push_back(g);
    append_batch(*this, BatchKind::Gradient, idx, resolve_batch_layer(*this, BatchKind::Gradient));
}

void GlassScene::push_effect(const EffectInstance& e, const std::array<uint32_t, kEffectImages>& images) {
    uint32_t idx = static_cast<uint32_t>(effects.size());
    effects.push_back(e);
    append_batch(*this, BatchKind::Effect, idx, resolve_batch_layer(*this, BatchKind::Effect), 0, images[0], images[1]);
}

bool GlassScene::begin_group(GroupLook look) {
    look.parent = open_group;
    look.level = open_group == 0 ? 0u : group_look(open_group).level + 1u;
    const bool is_mask = look.blend == static_cast<uint32_t>(BlendMode::DestinationIn);
    if (look.level >= kMaxGroupLevels || (is_mask && open_group == 0)) return false;
    look.opacity = std::clamp(look.opacity, 0.0f, 1.0f);
    look.blur = std::max(look.blur, 0.0f);
    if (!is_rect_clip(look.clip_id)) look.clip_id = 0;
    group_looks.push_back(look);
    open_group = static_cast<uint32_t>(group_looks.size());
    return true;
}

bool GlassScene::begin_group(float opacity, float blur) {
    GroupLook look = kPlainGroupLook;
    look.opacity = opacity;
    look.blur = blur;
    return begin_group(look);
}

float GlassScene::group_opacity(uint32_t group) const {
    float opacity = 1.0f;
    for (; group != 0; group = group_look(group).parent) opacity *= group_look(group).opacity;
    return opacity;
}

uint32_t GlassScene::group_at(uint32_t group, uint32_t level) const {
    while (group != 0 && group_look(group).level > level) group = group_look(group).parent;
    return group != 0 && group_look(group).level == level ? group : 0u;
}

void GlassScene::dissolve_groups(bool all) {
    // More pairs than this are not looked at: such a group is drawn as a picture.
    constexpr size_t kMaxPairs = 4096;
    // Neighbours that share an edge overlap in its antialiasing alone.
    constexpr float kTouch = 0.5f;
    struct Drawn {
        Rect box;
        bool glyph;
    };
    std::vector<Drawn> drawn;

    const auto instance_box = [this](const auto& i, float pad) {
        return on_surface(clips, i.clip_id, turned_bounds({i.x - pad, i.y - pad, i.w + pad * 2.0f, i.h + pad * 2.0f}, i.rotation));
    };
    const auto collect = [&](const DrawBatch& b) {
        for (uint32_t i = b.offset; i < b.offset + b.count; ++i) {
            switch (b.kind) {
                case BatchKind::Shadow: {
                    Rect box = instance_box(shadows[i], shadows[i].blur * 2.5f);
                    box.x += shadows[i].offset_x;
                    box.y += shadows[i].offset_y;
                    drawn.push_back({box, false});
                    break;
                }
                case BatchKind::Quad: {
                    const QuadInstance& q = quads[i];
                    drawn.push_back({instance_box(q, quad_mode(q) == QuadMode::Fill ? 0.0f : q.edge_width), false});
                    break;
                }
                // Glyphs beside each other may touch, and no one sees where.
                case BatchKind::MonoSprite: drawn.push_back({instance_box(mono_sprites[i], 0.0f), true}); break;
                case BatchKind::PolySprite: drawn.push_back({instance_box(poly_sprites[i], 0.0f), false}); break;
                case BatchKind::Gradient:
                    drawn.push_back({instance_box(gradients[i], 0.0f), (gradients[i].flags & kGradientMaskedBit) != 0u});
                    break;
                case BatchKind::Effect: drawn.push_back({instance_box(effects[i], 0.0f), false}); break;
                case BatchKind::MeshGradient:
                    drawn.push_back({{mesh_grads[i].x, mesh_grads[i].y, mesh_grads[i].w, mesh_grads[i].h}, false});
                    break;
                default: break;
            }
        }
    };
    const auto lies_over_itself = [&]() {
        size_t pairs = 0;
        for (size_t i = 0; i < drawn.size(); ++i) {
            for (size_t j = 0; j < i; ++j) {
                if (drawn[i].glyph && drawn[j].glyph) continue;
                const Rect& a = drawn[i].box;
                const Rect& b = drawn[j].box;
                if (a.x + kTouch < b.x + b.w && b.x + kTouch < a.x + a.w && a.y + kTouch < b.y + b.h && b.y + kTouch < a.y + a.h) return true;
                if (++pairs > kMaxPairs) return true;
            }
        }
        return false;
    };
    const auto fade = [&](const DrawBatch& b, float opacity) {
        for (uint32_t i = b.offset; i < b.offset + b.count; ++i) {
            switch (b.kind) {
                case BatchKind::Shadow: shadows[i].color_a *= opacity; break;
                case BatchKind::Quad:
                    quads[i].fill_a *= opacity;
                    quads[i].fill2_a *= opacity;
                    quads[i].edge_a *= opacity;
                    break;
                case BatchKind::MonoSprite: mono_sprites[i].color_a *= opacity; break;
                case BatchKind::PolySprite: poly_sprites[i].opacity *= opacity; break;
                case BatchKind::Gradient: gradients[i].opacity *= opacity; break;
                case BatchKind::Effect: effects[i].opacity *= opacity; break;
                case BatchKind::MeshGradient:
                    for (auto& color : mesh_grads[i].colors) color[3] *= opacity;
                    break;
                default: break;
            }
        }
    };

    if (all) {
        for (DrawBatch& b : batches) {
            bool shows = true;
            for (uint32_t g = b.group; g != 0; g = group_look(g).parent) {
                const auto blend = static_cast<BlendMode>(group_look(g).blend);
                shows = shows && blend != BlendMode::DestinationIn && blend != BlendMode::DestinationOut;
            }
            fade(b, shows ? group_opacity(b.group) : 0.0f);
            b.group = 0;
        }
        return;
    }
    // The innermost first: a group that is left with nothing but instances can go in its turn.
    for (uint32_t level = kMaxGroupLevels; level-- > 0;) {
        for (size_t first = 0; first < batches.size();) {
            const uint32_t group = group_at(batches[first].group, level);
            size_t end = first + 1;
            if (group == 0) {
                first = end;
                continue;
            }
            while (end < batches.size() && group_at(batches[end].group, level) == group && batches[end].layer == batches[first].layer) ++end;
            const GroupLook look = group_look(group);
            bool keep = !is_only_faded(look);
            for (size_t bi = first; bi < end; ++bi) keep = keep || batches[bi].group != group;
            if (!keep && look.opacity < 1.0f) {
                drawn.clear();
                for (size_t bi = first; bi < end; ++bi) collect(batches[bi]);
                keep = lies_over_itself();
            }
            for (size_t bi = first; bi < end && !keep; ++bi) {
                fade(batches[bi], look.opacity);
                batches[bi].group = look.parent;
            }
            first = end;
        }
    }
}

void GlassScene::coalesce_disjoint_batches() {
    if (batches.size() < 2) return;

    struct Box { float x0, y0, x1, y1; bool barrier; };
    auto box_overlaps = [](const Box& a, const Box& b) {
        return a.x0 < b.x1 && a.x1 > b.x0 && a.y0 < b.y1 && a.y1 > b.y0;
    };
    auto compute_box = [&](const DrawBatch& b) -> Box {
        if (b.kind == BatchKind::VariableBlur || b.kind == BatchKind::JfaGlass || b.kind == BatchKind::MeshGradient) {
            return {0.0f, 0.0f, viewport_w, viewport_h, true};
        }
        float x0 = 1e9f, y0 = 1e9f, x1 = -1e9f, y1 = -1e9f;
        auto acc = [&](float x, float y, float w, float h, float pad, float rotation = 0.0f, uint32_t clip_id = 0) {
            if (rotation != 0.0f || in_plane(clip_id)) {
                const Rect box = on_surface(clips, clip_id, turned_bounds({x, y, w, h}, rotation));
                x = box.x; y = box.y; w = box.w; h = box.h;
            }
            x0 = std::min(x0, x - pad); y0 = std::min(y0, y - pad);
            x1 = std::max(x1, x + w + pad); y1 = std::max(y1, y + h + pad);
        };
        switch (b.kind) {
            case BatchKind::Shadow:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < shadows.size(); ++k) {
                    const auto& s = shadows[b.offset + k]; acc(s.x, s.y, s.w, s.h, 36.0f, s.rotation, s.clip_id);
                }
                break;
            case BatchKind::Quad:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < quads.size(); ++k) {
                    const auto& q = quads[b.offset + k]; acc(q.x, q.y, q.w, q.h, 4.0f, q.rotation, q.clip_id);
                }
                break;
            case BatchKind::MonoSprite:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < mono_sprites.size(); ++k) {
                    const auto& sp = mono_sprites[b.offset + k]; acc(sp.x, sp.y, sp.w, sp.h, 2.0f, sp.rotation, sp.clip_id);
                }
                break;
            case BatchKind::PolySprite:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < poly_sprites.size(); ++k) {
                    const auto& ps = poly_sprites[b.offset + k]; acc(ps.x, ps.y, ps.w, ps.h, 2.0f, ps.rotation, ps.clip_id);
                }
                break;
            case BatchKind::Gradient:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < gradients.size(); ++k) {
                    const auto& gr = gradients[b.offset + k]; acc(gr.x, gr.y, gr.w, gr.h, 2.0f, gr.rotation, gr.clip_id);
                }
                break;
            case BatchKind::Effect:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < effects.size(); ++k) {
                    const auto& e = effects[b.offset + k]; acc(e.x, e.y, e.w, e.h, 2.0f, e.rotation, e.clip_id);
                }
                break;
            case BatchKind::GlassBg:
            case BatchKind::GlassFg:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < glasses.size(); ++k) {
                    const auto& g = glasses[b.offset + k]; acc(g.x, g.y, g.w, g.h, 24.0f, 0.0f, g.clip_id);
                }
                break;
            default:
                return {0.0f, 0.0f, viewport_w, viewport_h, true};
        }
        if (x1 <= x0 || y1 <= y0) return {0.0f, 0.0f, 0.0f, 0.0f, false};
        return {x0, y0, x1, y1, false};
    };

    auto can_merge = [&](const DrawBatch& a, const DrawBatch& b) -> bool {
        if (a.kind != b.kind || a.layer != b.layer || a.texture_id != b.texture_id || a.image_texture != b.image_texture ||
            a.image2_texture != b.image2_texture ||
            a.group != b.group) return false;
        if (a.offset + a.count != b.offset) return false;
        if (a.kind == BatchKind::Effect && effects[a.offset].effect != effects[b.offset].effect) return false;
        if ((a.kind == BatchKind::GlassBg || a.kind == BatchKind::GlassFg) &&
            a.offset < glasses.size() && b.offset < glasses.size()) {
            if (glasses[a.offset].merge_group != glasses[b.offset].merge_group) return false;
        }
        return true;
    };

    std::vector<DrawBatch> out;
    std::vector<Box> out_boxes;
    out.reserve(batches.size());
    out_boxes.reserve(batches.size());

    for (const auto& cur : batches) {
        Box cb = compute_box(cur);
        const bool is_fused_glass =
            (cur.kind == BatchKind::GlassBg || cur.kind == BatchKind::GlassFg) &&
            cur.offset < glasses.size() && glasses[cur.offset].merge_group != 0;
        if (!cb.barrier && !out.empty()) {
            // Walk backwards past spatially disjoint same-layer batches to find a contiguous-offset merge target!
            // For `merge_group > 0` glasses (e.g. Liquid Dock tab bar + composer + jump-to-latest droplet
            // wrapped in separate `<view>` containers), allow crossing overlapping children/GlassFg of the
            // same group so all members fuse into one contiguous `GlassBg` (under children) and one
            // contiguous `GlassFg` (over all children).
            int merge_idx = -1;
            for (int i = static_cast<int>(out.size()) - 1; i >= 0; --i) {
                if (out[i].layer != cur.layer || out_boxes[i].barrier) break;
                if (can_merge(out[i], cur)) {
                    // For GlassBg/GlassFg with merge_group==0, also verify cur doesn't overlap out[i] itself!
                    if ((cur.kind == BatchKind::GlassBg || cur.kind == BatchKind::GlassFg) &&
                        cur.offset < glasses.size() && glasses[cur.offset].merge_group == 0 &&
                        box_overlaps(out_boxes[i], cb)) {
                        break;
                    }
                    merge_idx = i;
                    break;
                }
                if (is_fused_glass) {
                    // Stop if we hit a GlassBg/GlassFg from a different merge group whose box overlaps.
                    if ((out[i].kind == BatchKind::GlassBg || out[i].kind == BatchKind::GlassFg) &&
                        out[i].offset < glasses.size() &&
                        glasses[out[i].offset].merge_group != glasses[cur.offset].merge_group &&
                        box_overlaps(out_boxes[i], cb)) {
                        break;
                    }
                    continue;
                }
                if (box_overlaps(out_boxes[i], cb)) {
                    break;
                }
            }
            if (merge_idx >= 0) {
                if (is_fused_glass && cur.kind == BatchKind::GlassFg) {
                    // Keep fused GlassFg AFTER all children of the merged group.
                    DrawBatch merged = out[merge_idx];
                    merged.count += cur.count;
                    Box merged_box = out_boxes[merge_idx];
                    merged_box.x0 = std::min(merged_box.x0, cb.x0);
                    merged_box.y0 = std::min(merged_box.y0, cb.y0);
                    merged_box.x1 = std::max(merged_box.x1, cb.x1);
                    merged_box.y1 = std::max(merged_box.y1, cb.y1);
                    out.erase(out.begin() + merge_idx);
                    out_boxes.erase(out_boxes.begin() + merge_idx);
                    out.push_back(merged);
                    out_boxes.push_back(merged_box);
                } else {
                    out[merge_idx].count += cur.count;
                    out_boxes[merge_idx].x0 = std::min(out_boxes[merge_idx].x0, cb.x0);
                    out_boxes[merge_idx].y0 = std::min(out_boxes[merge_idx].y0, cb.y0);
                    out_boxes[merge_idx].x1 = std::max(out_boxes[merge_idx].x1, cb.x1);
                    out_boxes[merge_idx].y1 = std::max(out_boxes[merge_idx].y1, cb.y1);
                }
                continue;
            }
        }
        out.push_back(cur);
        out_boxes.push_back(cb);
    }
    batches = std::move(out);
}

namespace {

struct ContentHasher {
    uint64_t state = 1469598103934665603ULL;

    // FNV-1a over 8-byte words, then the tail.
    void bytes(const void* data, size_t size) {
        const auto* p = static_cast<const unsigned char*>(data);
        size_t i = 0;
        for (; i + 8 <= size; i += 8) {
            uint64_t word;
            std::memcpy(&word, p + i, 8);
            state = (state ^ word) * 1099511628211ULL;
        }
        for (; i < size; ++i) state = (state ^ p[i]) * 1099511628211ULL;
    }

    template <typename T>
    void value(const T& v) { bytes(&v, sizeof(T)); }

    template <typename T>
    void array(const std::vector<T>& v) {
        value(static_cast<uint64_t>(v.size()));
        if (!v.empty()) bytes(v.data(), v.size() * sizeof(T));
    }
};

// The clips an instance is drawn through, from `clip` up its chain, by value: a clip id is a
// position in `clips`, which shifts when another layer adds or drops a clip.
void hash_clip_chain(ContentHasher& h, const std::vector<ClipRect>& clips, uint32_t clip) {
    uint32_t links = 0;
    for (; clip != 0 && clip < clips.size() && links < kMaxClipChainDepth; ++links) {
        ClipRect link = clips[clip];
        // Which link the plane is shows from the chain; that a link is one does not.
        link.plane = is_plane(clips, clip) ? 1 : 0;
        clip = link.parent;
        link.parent = 0;
        h.value(link);
    }
    h.value(links);
}

// An instance with a clip_id member, and its clips in place of the id.
template <typename Instance>
void hash_clipped(ContentHasher& h, const std::vector<ClipRect>& clips, Instance instance) {
    const uint32_t clip = instance.clip_id;
    instance.clip_id = 0;
    h.value(instance);
    hash_clip_chain(h, clips, clip);
}

} // namespace

namespace {

// How a batch fades with the ones beside it. The number of a group is only its place in the scene.
// A run of batches is told apart from two of them by the counts hashed with each.
void hash_group(ContentHasher& h, const GlassScene& scene, const DrawBatch& b) {
    const uint32_t before = &b != scene.batches.data() ? (&b)[-1].group : 0u;
    for (uint32_t group = b.group; group != 0; group = scene.group_look(group).parent) {
        GroupLook look = scene.group_look(group);
        const uint32_t clip = look.clip_id;
        look.parent = look.clip_id = 0;
        h.value(look);
        hash_clip_chain(h, scene.clips, clip);
        h.value(scene.group_at(before, look.level) == group);
    }
    h.value(b.group == 0);
}

} // namespace

uint64_t GlassScene::group_hash(uint32_t index) const {
    ContentHasher h;
    hash_group(h, *this, batches[index]);
    return h.state;
}

uint64_t GlassScene::content_hash() const {
    ContentHasher h;
    h.value(viewport_w);
    h.value(viewport_h);
    h.value(scale_factor);
    h.value(pointer_x);
    h.value(pointer_y);
    h.value(clear_color);
    h.value(static_cast<uint32_t>(color_model));
    h.array(clips);
    h.array(shadows);
    h.array(quads);
    h.array(mono_sprites);
    h.array(poly_sprites);
    h.array(glasses);
    h.array(jfa_glasses);
    h.array(var_blurs);
    h.array(mesh_grads);
    h.array(gradients);
    h.array(effects);
    // Batches are hashed field by field: the struct has padding.
    h.value(static_cast<uint64_t>(batches.size()));
    for (const DrawBatch& b : batches) {
        h.value(static_cast<uint32_t>(b.kind));
        h.value(b.offset);
        h.value(b.count);
        h.value(b.texture_id);
        h.value(b.image_texture);
        h.value(b.image2_texture);
        h.value(static_cast<uint32_t>(b.layer));
        hash_group(h, *this, b);
    }
    return h.state;
}

uint64_t GlassScene::background_hash() const {
    ContentHasher h;
    h.value(viewport_w);
    h.value(viewport_h);
    h.value(scale_factor);
    // The pointer is left out: no shader that draws into the background reads it, and hashing it
    // threw the cached wallpaper away on every hover.
    h.value(clear_color);
    h.value(static_cast<uint32_t>(color_model));

    // An instance is hashed with the clips it is drawn through in place of its clip id.
    auto hash_range = [&h, this](const auto& instances, const DrawBatch& b) {
        for (uint32_t i = b.offset; i < b.offset + b.count && i < instances.size(); ++i) {
            hash_clipped(h, clips, instances[i]);
        }
    };

    bool background_ended = false;
    for (const DrawBatch& b : batches) {
        if (b.layer != CompositorLayer::Background) {
            background_ended = true;
            continue;
        }
        if (background_ended || b.texture_id != 0) return 0;
        hash_group(h, *this, b);
        h.value(static_cast<uint32_t>(b.kind));
        h.value(b.count);
        switch (b.kind) {
            case BatchKind::Shadow: hash_range(shadows, b); break;
            case BatchKind::Quad: hash_range(quads, b); break;
            case BatchKind::MonoSprite: hash_range(mono_sprites, b); break;
            case BatchKind::PolySprite: hash_range(poly_sprites, b); break;
            case BatchKind::MeshGradient: hash_range(mesh_grads, b); break;
            case BatchKind::Gradient: hash_range(gradients, b); break;
            case BatchKind::Effect: hash_range(effects, b); break;
            // It reads only what is drawn before it, which is hashed here too. The pointer lights it as
            // it was when the background was drawn: a background does not follow the pointer.
            case BatchKind::GlassBg:
            case BatchKind::GlassFg: hash_range(glasses, b); break;
            // Blur and shaped glass never resolve to the Background layer.
            default: return 0;
        }
    }
    return h.state == 0 ? 1 : h.state;
}

namespace {

// Colour math of shaders/valdi_glass.wgsl, for GlassScene::edge_colors. Linear sRGB unless named.
struct Rgb {
    float r = 0.0f;
    float g = 0.0f;
    float b = 0.0f;
};

Rgb mix(Rgb a, Rgb b, float t) {
    return {a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t};
}

float smooth01(float t) {
    return t * t * (3.0f - 2.0f * t);
}

// linear_srgb_to_oklab
Rgb to_oklab(Rgb c) {
    const float l = std::cbrt(std::max(0.4122214708f * c.r + 0.5363325363f * c.g + 0.0514459929f * c.b, 0.0f));
    const float m = std::cbrt(std::max(0.2119034982f * c.r + 0.6806995451f * c.g + 0.1073969566f * c.b, 0.0f));
    const float s = std::cbrt(std::max(0.0883024619f * c.r + 0.2817188376f * c.g + 0.6299787005f * c.b, 0.0f));
    return {0.2104542553f * l + 0.7936177850f * m - 0.0040720468f * s,
            1.9779984951f * l - 2.4285922050f * m + 0.4505937099f * s,
            0.0259040371f * l + 0.7827717662f * m - 0.8086757660f * s};
}

// oklab_to_linear_srgb, with the floor both callers put under it
Rgb from_oklab(Rgb lab) {
    const float l_ = lab.r + 0.3963377774f * lab.g + 0.2158037573f * lab.b;
    const float m_ = lab.r - 0.1055613458f * lab.g - 0.0638541728f * lab.b;
    const float s_ = lab.r - 0.0894841775f * lab.g - 1.2914855480f * lab.b;
    const float l = l_ * l_ * l_;
    const float m = m_ * m_ * m_;
    const float s = s_ * s_ * s_;
    return {std::max(4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s, -0.75f),
            std::max(-1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s, -0.75f),
            std::max(-0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s, -0.75f)};
}

// display_p3_to_srgb
Rgb display_p3_to_srgb(Rgb c) {
    return {1.2249401763f * c.r - 0.2249401763f * c.g,
            1.0420569547f * c.g - 0.0420569547f * c.r,
            1.0982736001f * c.b - 0.0196375546f * c.r - 0.0786360456f * c.g};
}

// mesh_fs at `u`, `v` of the gradient's rectangle, without its dither. `corners` are the
// gradient's nine colours in OKLab.
Rgb mesh_color(const MeshGradientInstance& mg, const Rgb corners[9], float u, float v) {
    const float t = mg.time_sec;
    const float px =
        std::clamp(u + 0.055f * std::sin(v * 3.6f + t * 0.72f) + 0.025f * std::cos(u * 4.2f - t * 0.58f), 0.0f, 1.0f);
    const float py =
        std::clamp(v + 0.055f * std::cos(u * 3.4f - t * 0.66f) + 0.025f * std::sin(v * 4.0f + t * 0.84f), 0.0f, 1.0f);
    const float gx = std::clamp(px * 2.0f, 0.0f, 1.9999f);
    const float gy = std::clamp(py * 2.0f, 0.0f, 1.9999f);
    const int ix = gx >= 1.0f ? 1 : 0;
    const int iy = gy >= 1.0f ? 1 : 0;
    const float sx = smooth01(gx - static_cast<float>(ix));
    const float sy = smooth01(gy - static_cast<float>(iy));
    const Rgb* c = corners + iy * 3 + ix;
    return from_oklab(mix(mix(c[0], c[1], sx), mix(c[3], c[4], sx), sy));
}

// The fill of quad_fs at `u`, `v` of a rectangle that has no corner or border: colour and alpha
Vec4 plain_quad_color(const QuadInstance& q, float u, float v) {
    const Rgb fill{q.fill_r, q.fill_g, q.fill_b};
    const Rgb fill2{q.fill2_r, q.fill2_g, q.fill2_b};
    const bool diagonal = (q.flags & kQuadDiagonalGradientBit) != 0u;
    const float t = smooth01(diagonal ? std::clamp((u + v) * 0.5f, 0.0f, 1.0f) : std::clamp(v, 0.0f, 1.0f));
    const Rgb d{fill.r - fill2.r, fill.g - fill2.g, fill.b - fill2.b};
    const Rgb c = d.r * d.r + d.g * d.g + d.b * d.b > 1e-4f ? from_oklab(mix(to_oklab(fill), to_oklab(fill2), t))
                                                           : mix(fill, fill2, t);
    return {c.r, c.g, c.b, q.fill_a + (q.fill2_a - q.fill_a) * t};
}

// A rectangle the shader draws as its fill: a Fill that is not turned and has no border.
bool is_plain_quad(const QuadInstance& q) {
    return quad_mode(q) == QuadMode::Fill && q.rotation == 0.0f && (q.edge_width <= 0.01f || q.edge_a <= 0.001f);
}

// Whether `x`, `y` is inside the rectangle with corners of `radius`. The corners are taken as
// circles: a squircle differs from one by a point or so.
bool in_rounded_rect(float x, float y, float rx, float ry, float rw, float rh, float radius) {
    const float lx = x - rx;
    const float ly = y - ry;
    if (lx < 0.0f || ly < 0.0f || lx > rw || ly > rh) return false;
    const bool left = lx < rw * 0.5f;
    const bool top = ly < rh * 0.5f;
    const float r = std::min(std::max(radius, 0.0f), std::min(rw, rh) * 0.5f);
    const float dx = r - (left ? lx : rw - lx);
    const float dy = r - (top ? ly : rh - ly);
    return dx <= 0.0f || dy <= 0.0f || dx * dx + dy * dy <= r * r;
}

// The body of a glass over a backdrop of one colour, as glass_interior_fs draws it: the backdrop
// through the vibrancy matrix, under the tint, with the sheen that fades down any but a liquid one. A blurred
// backdrop of one colour is that colour; what else lies under the glass (content, another glass's
// rim) is not known here, nor are the bevel, the rim light and the grain.
Rgb glass_body_color(const GlassInstance& g, Rgb bg, float v) {
    const float luma = 0.2126f * bg.r + 0.7152f * bg.g + 0.0722f * bg.b;
    const float bright = smooth01(std::clamp((luma - 0.62f) / (0.96f - 0.62f), 0.0f, 1.0f));
    const float sat = g.saturation * 1.06f + (std::max(std::min(g.saturation, 1.12f), g.saturation * 0.90f) - g.saturation * 1.06f) * bright;
    const float lift = (g.vibrancy_lift + 0.014f) + (g.vibrancy_lift * 0.55f - (g.vibrancy_lift + 0.014f)) * bright;
    const auto vibrant = [&](float c) { return std::max(luma + (c - luma) * sat + lift, -0.75f); };
    if (((g.flags >> kGlassProfileShift) & kGlassProfileMask) == static_cast<uint32_t>(GlassProfile::Liquid)) {
        // liquid_body
        const auto channel = [&](float c, float tint) {
            const float through = srgb_encode(std::max(luma + (c - luma) * g.saturation + g.vibrancy_lift, 0.0f));
            return srgb_to_linear(through + (srgb_encode(tint) - through) * g.tint_a, 0.0f, 0.0f).r;
        };
        return {channel(bg.r, g.tint_r), channel(bg.g, g.tint_g), channel(bg.b, g.tint_b)};
    }
    const Rgb through{vibrant(bg.r), vibrant(bg.g), vibrant(bg.b)};
    Rgb c = mix(through, {g.tint_r, g.tint_g, g.tint_b}, g.tint_a);
    const float inv = 1.0f - std::clamp(v, 0.0f, 1.0f);
    const float sheen = inv * inv * (1.0f + (inv - 1.0f) * 0.2f) * (0.009f + 0.014f * bright);
    c = {c.r + sheen, c.g + sheen, c.b + sheen};
    const float mx = std::max({c.r, c.g, c.b});
    if (mx > 2.2f) {
        const float k = 2.2f / mx;
        return {c.r * k, c.g * k, c.b * k};
    }
    return {std::max(c.r, -0.75f), std::max(c.g, -0.75f), std::max(c.b, -0.75f)};
}

// present_sdr_fs, without its dither
float present_channel(float c) {
    constexpr float kKnee = 0.88f;
    c = std::max(c, 0.0f);
    if (c > kKnee) {
        const float over = c - kKnee;
        c = kKnee + (over / (1.0f + over * 2.2f)) * 0.24f;
    }
    return std::clamp(srgb_encode(c), 0.0f, 1.0f);
}

// `over` drawn over `under` with this much of it covering, both in linear light.
Rgb blend(ColorModel model, Rgb under, Rgb over, float part) {
    if (model != ColorModel::Display) return mix(under, over, part);
    const auto channel = [part](float a, float b) {
        const float ea = srgb_encode(a);
        return srgb_to_linear(ea + (srgb_encode(b) - ea) * part, 0.0f, 0.0f).r;
    };
    return {channel(under.r, over.r), channel(under.g, over.g), channel(under.b, over.b)};
}

// A colour of linear light as an sRGB surface shows it.
Rgb presented(ColorModel model, Rgb c) {
    if (model != ColorModel::Display) return {present_channel(c.r), present_channel(c.g), present_channel(c.b)};
    // present_display_srgb_fs: from Display P3.
    const auto shown = [](float v) { return std::clamp(srgb_encode(v), 0.0f, 1.0f); };
    const Rgb s = display_p3_to_srgb(c);
    return {shown(s.r), shown(s.g), shown(s.b)};
}

} // namespace

Vec4 gradient_stop(GradientMixing mixing, ColorModel model, const Vec4& color) {
    Rgb c{color.r, color.g, color.b};
    if (mixing != GradientMixing::Encoded) {
        const Vec4 light = srgb_to_linear(color.r, color.g, color.b);
        c = {light.r, light.g, light.b};
        if (mixing == GradientMixing::Oklab) c = to_oklab(model == ColorModel::Display ? display_p3_to_srgb(c) : c);
    }
    return {c.r * color.a, c.g * color.a, c.b * color.a, color.a};
}

SurfaceEdgeColors GlassScene::edge_colors() const {
    // The backdrop is smooth along an edge, so a few samples give its mean.
    constexpr int kSamples = 16;
    constexpr float kSlack = 0.5f;

    const auto edge = [this](float y) {
        const auto spans = [this, y](const Rect& r) {
            return r.x <= kSlack && r.x + r.w >= viewport_w - kSlack && r.y <= y && r.y + r.h >= y;
        };
        const auto covers = [this, &spans](const auto& instance) {
            return instance.w > 0.0f && instance.h > 0.0f && !in_plane(instance.clip_id) && spans({instance.x, instance.y, instance.w, instance.h}) &&
                   spans(clip_bounds(instance.clip_id));
        };
        const auto at = [this](int i) { return (static_cast<float>(i) + 0.5f) / kSamples * viewport_w; };
        // Whether a rectangle with its clip counts at all, and then at which places along the
        // line. Content moves under an edge as it scrolls, and the edge's colour must not follow
        // each card: in the Content layer only what spans the whole edge counts. What lies behind
        // or over the content (a sheet with a margin on each side) counts where it covers.
        const auto counts = [&](CompositorLayer layer, const Rect& r, const Rect& clip) {
            if (!(r.w > 0.0f && r.h > 0.0f && r.y <= y && r.y + r.h >= y && clip.y <= y && clip.y + clip.h >= y)) return false;
            return layer != CompositorLayer::Content || (spans(r) && spans(clip));
        };
        const auto within = [&](int i, const Rect& clip) { return at(i) >= clip.x && at(i) <= clip.x + clip.w; };

        Rgb colors[kSamples];
        std::fill(std::begin(colors), std::end(colors), Rgb{clear_color.r, clear_color.g, clear_color.b});
        const auto draw = [&](const DrawBatch& b) {
            if (b.kind == BatchKind::MeshGradient) {
                for (uint32_t k = b.offset; k < b.offset + b.count && k < mesh_grads.size(); ++k) {
                    const MeshGradientInstance& mg = mesh_grads[k];
                    if (!covers(mg)) continue;
                    Rgb corners[9];
                    for (int i = 0; i < 9; ++i) {
                        corners[i] = to_oklab({mg.colors[i][0], mg.colors[i][1], mg.colors[i][2]});
                    }
                    for (int i = 0; i < kSamples; ++i) {
                        colors[i] = mesh_color(mg, corners, (at(i) - mg.x) / mg.w, (y - mg.y) / mg.h);
                    }
                }
            } else if (b.kind == BatchKind::Quad) {
                for (uint32_t k = b.offset; k < b.offset + b.count && k < quads.size(); ++k) {
                    const QuadInstance& q = quads[k];
                    const Rect clip = clip_bounds(q.clip_id);
                    if (!is_plain_quad(q) || in_plane(q.clip_id) || !counts(b.layer, {q.x, q.y, q.w, q.h}, clip)) continue;
                    for (int i = 0; i < kSamples; ++i) {
                        if (!within(i, clip) || !in_rounded_rect(at(i), y, q.x, q.y, q.w, q.h, q.radius)) continue;
                        const Vec4 c = plain_quad_color(q, (at(i) - q.x) / q.w, (y - q.y) / q.h);
                        colors[i] = blend(color_model, colors[i], {c.r, c.g, c.b}, std::clamp(c.a, 0.0f, 1.0f) * group_opacity(b.group));
                    }
                }
            } else if (b.kind == BatchKind::GlassBg) {
                // The body of each glass; the GlassFg batch that follows draws only its rim.
                for (uint32_t k = b.offset; k < b.offset + b.count && k < glasses.size(); ++k) {
                    const GlassInstance& g = glasses[k];
                    const Rect clip = clip_bounds(g.clip_id);
                    if (in_plane(g.clip_id) || !counts(b.layer, {g.x, g.y, g.w, g.h}, clip)) continue;
                    for (int i = 0; i < kSamples; ++i) {
                        if (!within(i, clip) || !in_rounded_rect(at(i), y, g.x, g.y, g.w, g.h, g.radius)) continue;
                        colors[i] = glass_body_color(g, colors[i], (y - g.y) / g.h);
                    }
                }
            }
        };
        // Batches are in the order of the tree; a renderer draws them layer by layer.
        for (const CompositorLayer layer :
             {CompositorLayer::Background, CompositorLayer::Content, CompositorLayer::Overlay}) {
            for (const DrawBatch& b : batches) {
                if (b.layer == layer) draw(b);
            }
        }

        Vec4 mean{0.0f, 0.0f, 0.0f, 1.0f};
        for (const Rgb& c : colors) {
            const Rgb shown = presented(color_model, c);
            mean.r += shown.r / kSamples;
            mean.g += shown.g / kSamples;
            mean.b += shown.b / kSamples;
        }
        return mean;
    };

    const float inset = std::min(kSurfaceEdgeInset, viewport_h * 0.5f);
    return {edge(inset), edge(viewport_h - inset)};
}

uint64_t GlassScene::instance_hash(BatchKind kind, uint32_t index) const {
    ContentHasher h;
    h.value(static_cast<uint32_t>(kind));
    const auto clipped = [&h, this, index](const auto& instances) {
        if (index >= instances.size()) return false;
        hash_clipped(h, clips, instances[index]);
        return true;
    };
    bool found = false;
    switch (kind) {
        case BatchKind::Shadow: found = clipped(shadows); break;
        case BatchKind::Quad: found = clipped(quads); break;
        case BatchKind::MonoSprite: found = clipped(mono_sprites); break;
        case BatchKind::PolySprite: found = clipped(poly_sprites); break;
        case BatchKind::VariableBlur: found = clipped(var_blurs); break;
        case BatchKind::MeshGradient: found = clipped(mesh_grads); break;
        case BatchKind::Gradient: found = clipped(gradients); break;
        case BatchKind::Effect: found = clipped(effects); break;
        // A glass is lit by the pointer wherever it is.
        case BatchKind::GlassBg:
        case BatchKind::GlassFg:
            found = clipped(glasses);
            h.value(pointer_x);
            h.value(pointer_y);
            break;
        case BatchKind::JfaGlass:
            found = clipped(jfa_glasses);
            h.value(pointer_x);
            h.value(pointer_y);
            break;
    }
    if (!found) return 0;
    return h.state == 0 ? 1 : h.state;
}

uint64_t GlassScene::layer_hash(CompositorLayer layer) const {
    ContentHasher h;
    h.value(viewport_w);
    h.value(viewport_h);
    h.value(scale_factor);
    for (const DrawBatch& b : batches) {
        if (b.layer != layer) continue;
        if (b.texture_id != 0) return 0;
        hash_group(h, *this, b);
        h.value(static_cast<uint32_t>(b.kind));
        h.value(b.count);
        for (uint32_t i = 0; i < b.count; ++i) {
            const uint64_t instance = instance_hash(b.kind, b.offset + i);
            if (instance == 0) break; // The batch names more instances than there are.
            h.value(instance);
        }
    }
    return h.state == 0 ? 1 : h.state;
}

uint64_t GlassScene::content_layer_hash() const {
    return layer_hash(CompositorLayer::Content);
}

uint64_t GlassScene::overlay_layer_hash() const {
    return layer_hash(CompositorLayer::Overlay);
}

} // namespace valdi_glass
