#include "valdi_glass/scene.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>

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

void SpringState::step(float dt) {
    // Semi-implicit Euler with sub-stepping for unconditional stability at 60/120Hz.
    constexpr int kSubSteps = 4;
    float h = dt / static_cast<float>(kSubSteps);
    for (int i = 0; i < kSubSteps; ++i) {
        float force = -stiffness * (value - target) - damping * velocity;
        velocity += force * h;
        value += velocity * h;
    }
}

bool SpringState::is_settled(float eps) const {
    return std::fabs(value - target) < eps && std::fabs(velocity) < eps;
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
    batches.clear();
    active_layer = CompositorLayer::Auto;
    seen_glass_in_auto = false;
    clip_chains.clear();
    // Clip 0 is always the full viewport.
    clips.push_back({0.0f, 0.0f, w, h, 0.0f, 4.0f, 0u, 0u});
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

}  // namespace

uint32_t GlassScene::push_child_clip(uint32_t parent, Rect r, float radius, float squircle_n) {
    if (parent >= clips.size()) parent = 0;
    const Rect bounds = intersect(r, clip_chains[parent].bounds);
    const auto depth_under = [this](uint32_t link) { return link == 0 ? 1u : clip_chains[link].depth + 1u; };

    if (radius > kMinRoundedClipRadius) {
        if (depth_under(parent) > kMaxClipChainDepth) {
            // The chain is full: its bounding rectangle stands in for it.
            const Rect parent_bounds = clip_chains[parent].bounds;
            parent = static_cast<uint32_t>(clips.size());
            clips.push_back({parent_bounds.x, parent_bounds.y, parent_bounds.w, parent_bounds.h, 0.0f, 4.0f, 0u, 0u});
            clip_chains.push_back({parent_bounds, 1u});
        }
        // The corners belong to the layer's own rectangle, so it is kept whole and the chain
        // does the cutting.
        const uint32_t id = static_cast<uint32_t>(clips.size());
        clips.push_back({r.x, r.y, r.w, r.h, radius, squircle_n, parent, 0u});
        clip_chains.push_back({bounds, depth_under(parent)});
        return id;
    }

    // Rectangles intersect into one rectangle, so a plain clip takes in the plain clips above
    // it and links to the nearest rounded one. `bounds` already holds the rectangle of the whole
    // chain, so a full chain is dropped without letting anything out of it.
    uint32_t link = clips[parent].radius > kMinRoundedClipRadius ? parent : clips[parent].parent;
    if (depth_under(link) > kMaxClipChainDepth) link = 0;
    const uint32_t id = static_cast<uint32_t>(clips.size());
    clips.push_back({bounds.x, bounds.y, bounds.w, bounds.h, 0.0f, squircle_n, link, 0u});
    clip_chains.push_back({bounds, depth_under(link)});
    return id;
}

Rect GlassScene::clip_bounds(uint32_t clip_id) const {
    return clip_chains[clip_id < clip_chains.size() ? clip_id : 0].bounds;
}

static CompositorLayer resolve_batch_layer(GlassScene& sc, BatchKind kind) {
    bool is_glass_like = (kind == BatchKind::GlassBg || kind == BatchKind::GlassFg ||
                          kind == BatchKind::JfaGlass || kind == BatchKind::VariableBlur);
    if (sc.active_layer != CompositorLayer::Auto) {
        if (is_glass_like && sc.active_layer == CompositorLayer::Background) {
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

static void append_batch(std::vector<DrawBatch>& batches,
                         BatchKind kind,
                         uint32_t index,
                         CompositorLayer layer,
                         uint64_t tex_id = 0) {
    if (!batches.empty() && batches.back().kind == kind &&
        batches.back().layer == layer &&
        batches.back().texture_id == tex_id &&
        batches.back().offset + batches.back().count == index) {
        batches.back().count++;
    } else {
        batches.push_back({kind, index, 1, tex_id, layer});
    }
}

void GlassScene::push_shadow(const ShadowInstance& s) {
    uint32_t idx = static_cast<uint32_t>(shadows.size());
    shadows.push_back(s);
    append_batch(batches, BatchKind::Shadow, idx, resolve_batch_layer(*this, BatchKind::Shadow));
}

void GlassScene::push_quad(const QuadInstance& q) {
    uint32_t idx = static_cast<uint32_t>(quads.size());
    quads.push_back(q);
    append_batch(batches, BatchKind::Quad, idx, resolve_batch_layer(*this, BatchKind::Quad));
}

void GlassScene::push_mono_sprite(const MonoSpriteInstance& sp) {
    uint32_t idx = static_cast<uint32_t>(mono_sprites.size());
    mono_sprites.push_back(sp);
    append_batch(batches, BatchKind::MonoSprite, idx, resolve_batch_layer(*this, BatchKind::MonoSprite));
}

void GlassScene::push_poly_sprite(const PolySpriteInstance& sp, uint64_t external_tex_id) {
    uint32_t idx = static_cast<uint32_t>(poly_sprites.size());
    poly_sprites.push_back(sp);
    append_batch(batches, BatchKind::PolySprite, idx, resolve_batch_layer(*this, BatchKind::PolySprite), external_tex_id);
}

namespace {

// A batch of unmerged glasses is drawn as all of their rims and then all of their bodies, so the
// glasses in it must not overlap: a glass drawn over another (a lens on its track, an overlay on
// a card) would have its rim painted over by the body of the one beneath. Such a glass starts a
// batch of its own, which keeps it in painter order.
bool overlaps_any(const std::vector<GlassInstance>& glasses, const DrawBatch& batch, const GlassInstance& g) {
    for (uint32_t i = batch.offset; i < batch.offset + batch.count; ++i) {
        const GlassInstance& o = glasses[i];
        if (g.x < o.x + o.w && o.x < g.x + g.w && g.y < o.y + o.h && o.y < g.y + g.h) return true;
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
        (g.merge_group != 0 || !overlaps_any(glasses, batches.back(), g))) {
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

void GlassScene::push_variable_blur(const VariableBlurInstance& vb) {
    uint32_t idx = static_cast<uint32_t>(var_blurs.size());
    var_blurs.push_back(vb);
    append_batch(batches, BatchKind::VariableBlur, idx, resolve_batch_layer(*this, BatchKind::VariableBlur));
}

void GlassScene::push_jfa_glass(const JfaGlassInstance& jg) {
    uint32_t idx = static_cast<uint32_t>(jfa_glasses.size());
    jfa_glasses.push_back(jg);
    append_batch(batches, BatchKind::JfaGlass, idx, resolve_batch_layer(*this, BatchKind::JfaGlass));
}

void GlassScene::push_mesh_gradient(const MeshGradientInstance& mg) {
    uint32_t idx = static_cast<uint32_t>(mesh_grads.size());
    mesh_grads.push_back(mg);
    CompositorLayer layer = (active_layer == CompositorLayer::Auto)
                                ? CompositorLayer::Background
                                : active_layer;
    append_batch(batches, BatchKind::MeshGradient, idx, layer);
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
        auto acc = [&](float x, float y, float w, float h, float pad) {
            x0 = std::min(x0, x - pad); y0 = std::min(y0, y - pad);
            x1 = std::max(x1, x + w + pad); y1 = std::max(y1, y + h + pad);
        };
        switch (b.kind) {
            case BatchKind::Shadow:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < shadows.size(); ++k) {
                    const auto& s = shadows[b.offset + k]; acc(s.x, s.y, s.w, s.h, 36.0f);
                }
                break;
            case BatchKind::Quad:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < quads.size(); ++k) {
                    const auto& q = quads[b.offset + k]; acc(q.x, q.y, q.w, q.h, 4.0f);
                }
                break;
            case BatchKind::MonoSprite:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < mono_sprites.size(); ++k) {
                    const auto& sp = mono_sprites[b.offset + k]; acc(sp.x, sp.y, sp.w, sp.h, 2.0f);
                }
                break;
            case BatchKind::PolySprite:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < poly_sprites.size(); ++k) {
                    const auto& ps = poly_sprites[b.offset + k]; acc(ps.x, ps.y, ps.w, ps.h, 2.0f);
                }
                break;
            case BatchKind::GlassBg:
            case BatchKind::GlassFg:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < glasses.size(); ++k) {
                    const auto& g = glasses[b.offset + k]; acc(g.x, g.y, g.w, g.h, 24.0f);
                }
                break;
            default:
                return {0.0f, 0.0f, viewport_w, viewport_h, true};
        }
        if (x1 <= x0 || y1 <= y0) return {0.0f, 0.0f, 0.0f, 0.0f, false};
        return {x0, y0, x1, y1, false};
    };

    auto can_merge = [&](const DrawBatch& a, const DrawBatch& b) -> bool {
        if (a.kind != b.kind || a.layer != b.layer || a.texture_id != b.texture_id) return false;
        if (a.offset + a.count != b.offset) return false;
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
        if (!cb.barrier && !out.empty()) {
            // Walk backwards past spatially disjoint same-layer batches to find a contiguous-offset merge target!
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
                if (box_overlaps(out_boxes[i], cb)) {
                    break;
                }
            }
            if (merge_idx >= 0) {
                out[merge_idx].count += cur.count;
                out_boxes[merge_idx].x0 = std::min(out_boxes[merge_idx].x0, cb.x0);
                out_boxes[merge_idx].y0 = std::min(out_boxes[merge_idx].y0, cb.y0);
                out_boxes[merge_idx].x1 = std::max(out_boxes[merge_idx].x1, cb.x1);
                out_boxes[merge_idx].y1 = std::max(out_boxes[merge_idx].y1, cb.y1);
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

uint64_t GlassScene::content_hash() const {
    ContentHasher h;
    h.value(viewport_w);
    h.value(viewport_h);
    h.value(scale_factor);
    h.value(pointer_x);
    h.value(pointer_y);
    h.value(blur_scroll_y);
    h.value(clear_color);
    h.array(clips);
    h.array(shadows);
    h.array(quads);
    h.array(mono_sprites);
    h.array(poly_sprites);
    h.array(glasses);
    h.array(jfa_glasses);
    h.array(var_blurs);
    h.array(mesh_grads);
    // Batches are hashed field by field: the struct has padding.
    h.value(static_cast<uint64_t>(batches.size()));
    for (const DrawBatch& b : batches) {
        h.value(static_cast<uint32_t>(b.kind));
        h.value(b.offset);
        h.value(b.count);
        h.value(b.texture_id);
        h.value(static_cast<uint32_t>(b.layer));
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
        h.value(static_cast<uint32_t>(b.kind));
        h.value(b.count);
        switch (b.kind) {
            case BatchKind::Shadow: hash_range(shadows, b); break;
            case BatchKind::Quad: hash_range(quads, b); break;
            case BatchKind::MonoSprite: hash_range(mono_sprites, b); break;
            case BatchKind::PolySprite: hash_range(poly_sprites, b); break;
            case BatchKind::MeshGradient: hash_range(mesh_grads, b); break;
            // Glass and blur never resolve to the Background layer.
            default: return 0;
        }
    }
    return h.state == 0 ? 1 : h.state;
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
        case BatchKind::GlassBg:
        case BatchKind::GlassFg: {
            if (index >= glasses.size()) break;
            // A glass keeps its clip id in its flags word.
            GlassInstance g = glasses[index];
            const uint32_t clip = (g.is_nested >> kGlassClipIdShift) & kGlassClipIdMask;
            g.is_nested &= ~(kGlassClipIdMask << kGlassClipIdShift);
            h.value(g);
            hash_clip_chain(h, clips, clip);
            h.value(pointer_x);
            h.value(pointer_y);
            found = true;
            break;
        }
        case BatchKind::JfaGlass:
            if (index >= jfa_glasses.size()) break;
            h.value(jfa_glasses[index]); // Not clipped.
            h.value(pointer_x);
            h.value(pointer_y);
            found = true;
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
