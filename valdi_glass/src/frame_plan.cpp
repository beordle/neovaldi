#include "valdi_glass/frame_plan.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>

namespace valdi_glass {

namespace {

// Geometry is worked out in double (FramePlanner::RectD): the instances hold floats, and sums
// and products of them must not round a second time on the way to a pixel.
template <typename Rect, typename Instance>
Rect rect_of(const Instance& i) {
    return {static_cast<double>(i.x), static_cast<double>(i.y), static_cast<double>(i.w), static_cast<double>(i.h)};
}

template <typename Rect>
bool rects_overlap(const Rect& a, const Rect& b) {
    return a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y;
}

double viewport_side(float side) {
    return std::max(1.0, static_cast<double>(side));
}

double scale_of(const GlassScene& scene) {
    return std::max(1.0, static_cast<double>(scene.scale_factor));
}

bool is_nested(const GlassInstance& g) {
    return (g.is_nested & kGlassNestedBit) != 0u;
}

uint32_t glass_profile(const GlassInstance& g) {
    return (g.is_nested >> kGlassProfileShift) & kGlassProfileMask;
}

uint32_t glass_frost_grain(const GlassInstance& g) {
    return (g.is_nested >> kGlassFrostGrainShift) & kGlassFrostGrainMask;
}

// A glass the shader draws in its standard mode: the Liquid profile, without the press bloom.
bool is_standard_liquid(const GlassInstance& g) {
    return glass_profile(g) == static_cast<uint32_t>(GlassProfile::Liquid) && (g.is_nested & kGlassPressBloomBit) == 0u;
}

// A glass with a blurred body apart from its rim: anything but a lens.
bool has_blurred_body(const GlassInstance& g) {
    return glass_surface_mode(g) != GlassSurfaceMode::Lens;
}

// A pill or a control: the shader draws it with dispersion and caustics.
bool is_compact(const GlassInstance& g) {
    return (g.is_nested & kGlassCompactBit) != 0u;
}

// The batch's glasses are one merged group, drawn as a single shape.
bool is_merged_group(const GlassScene& scene, const DrawBatch& b) {
    return b.count > 1 && b.offset < scene.glasses.size() && scene.glasses[b.offset].merge_group != 0u;
}

FramePlanStep make_step(FrameStepKind kind) {
    FramePlanStep step{};
    step.kind = static_cast<uint32_t>(kind);
    return step;
}

uint32_t level_side(uint32_t side, uint32_t shift) {
    return std::max(1u, side >> shift);
}

} // namespace

bool FramePlanner::JfaFieldKey::operator==(const JfaFieldKey& o) const {
    return shape_kind == o.shape_kind && atlas_epoch == o.atlas_epoch && std::memcmp(uv, o.uv, sizeof(uv)) == 0;
}

FrameTargetSize FramePlanner::target_size(const GlassScene& scene) {
    const double scale = scale_of(scene);
    // Half a pixel rounds up.
    const auto pixels = [scale](float side) {
        return static_cast<uint32_t>(std::max(1.0, std::floor(viewport_side(side) * scale + 0.5)));
    };
    return {pixels(scene.viewport_w), pixels(scene.viewport_h)};
}

// The part of the screen, in scene pixels, where batches [first, end) of `layer` read the
// backdrop: glass and variable blur around themselves, vibrant text under itself. None when
// none of them is on screen.
FramePlanner::PixelRect FramePlanner::backdrop_read_region(const GlassScene& scene,
                                                           size_t first,
                                                           size_t end,
                                                           CompositorLayer layer) const {
    const double vp_w = viewport_side(scene.viewport_w);
    const double vp_h = viewport_side(scene.viewport_h);
    const double inf = std::numeric_limits<double>::infinity();
    double x0 = inf, y0 = inf, x1 = -inf, y1 = -inf;
    const auto add = [&](const RectD& r, double pad) {
        const double ax0 = std::max(0.0, r.x - pad), ay0 = std::max(0.0, r.y - pad);
        const double ax1 = std::min(vp_w, r.x + r.w + pad), ay1 = std::min(vp_h, r.y + r.h + pad);
        if (!(ax1 > ax0 && ay1 > ay0)) return; // Off screen: parked, or scrolled away.
        x0 = std::min(x0, ax0);
        y0 = std::min(y0, ay0);
        x1 = std::max(x1, ax1);
        y1 = std::max(y1, ay1);
    };
    const auto add_all = [&](const auto& instances, const DrawBatch& b) {
        for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < instances.size(); ++k) {
            add(rect_of<RectD>(instances[k]), kBackdropReadPadPts);
        }
    };
    for (size_t i = first; i < end && i < scene.batches.size(); ++i) {
        const DrawBatch& b = scene.batches[i];
        if (b.layer != layer) continue;
        switch (b.kind) {
            case BatchKind::GlassBg:
            case BatchKind::GlassFg:
                add_all(scene.glasses, b);
                break;
            case BatchKind::JfaGlass:
                add_all(scene.jfa_glasses, b);
                break;
            case BatchKind::VariableBlur:
                add_all(scene.var_blurs, b);
                break;
            case BatchKind::MonoSprite:
                for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.mono_sprites.size(); ++k) {
                    const MonoSpriteInstance& sp = scene.mono_sprites[k];
                    if (sp.vibrancy == kSpriteVibrancyNone) continue;
                    // A sprite may be rotated about its centre; half its diagonal covers any angle.
                    add(rect_of<RectD>(sp), sp.rotation == 0.0f
                                         ? 0.0
                                         : std::hypot(static_cast<double>(sp.w), static_cast<double>(sp.h)) * 0.5);
                }
                break;
            default:
                break;
        }
    }
    if (!(x1 > x0 && y1 > y0)) return {};
    const double scale = scale_of(scene);
    PixelRect px;
    px.x0 = static_cast<uint32_t>(std::floor(x0 * scale));
    px.y0 = static_cast<uint32_t>(std::floor(y0 * scale));
    px.x1 = static_cast<uint32_t>(std::min(static_cast<double>(target_.w), std::ceil(x1 * scale)));
    px.y1 = static_cast<uint32_t>(std::min(static_cast<double>(target_.h), std::ceil(y1 * scale)));
    px.any = true;
    return px;
}

// Where a content glass that overlaps an earlier one stops reading its own capture: after the
// foreground batch of the same glasses, or before the next separate glass.
size_t FramePlanner::overlap_span_end(const GlassScene& scene, size_t first) const {
    const DrawBatch& glass = scene.batches[first];
    const uint32_t fg_end = glass.offset + glass.count;
    size_t end = first + 1;
    for (; end < scene.batches.size(); ++end) {
        const DrawBatch& b = scene.batches[end];
        if (b.layer != CompositorLayer::Content) break;
        if (b.count == 0) continue;
        if (b.kind == BatchKind::JfaGlass) break;
        if (b.kind == BatchKind::GlassBg && b.offset < scene.glasses.size() && !is_nested(scene.glasses[b.offset])) break;
        if (b.kind == BatchKind::GlassFg && b.offset + b.count == fg_end) {
            ++end;
            break;
        }
    }
    return end;
}

// Copies the scene into level 0 of `pyramid` and builds its blurred levels 1..3 from it.
// `region`, when given, is the only part that will be read: just that part is refreshed and the
// rest of the pyramid keeps what it had. A region covering most of the screen is captured whole.
void FramePlanner::capture(FramePyramid pyramid, const PixelRect* region) {
    const bool use_region =
        region != nullptr &&
        static_cast<uint64_t>(region->x1 - region->x0) * (region->y1 - region->y0) * 100u <
            static_cast<uint64_t>(target_.w) * target_.h * 75u;
    // Fills in the part of a target `shift` levels below the scene that covers the region,
    // grown by `pad` texels of that target; the whole target without a region.
    const auto set_rect = [&](FramePlanStep& step, uint32_t shift, uint32_t pad) {
        const uint32_t w = shift == 0 ? target_.w : level_side(target_.w, shift);
        const uint32_t h = shift == 0 ? target_.h : level_side(target_.h, shift);
        if (!use_region) {
            step.x0 = 0;
            step.y0 = 0;
            step.x1 = w;
            step.y1 = h;
            return;
        }
        const uint32_t round = (1u << shift) - 1u;
        const auto low = [&](uint32_t v) { return (v >> shift) > pad ? (v >> shift) - pad : 0u; };
        step.x0 = low(region->x0);
        step.y0 = low(region->y0);
        step.x1 = std::min(w, ((region->x1 + round) >> shift) + pad);
        step.y1 = std::min(h, ((region->y1 + round) >> shift) + pad);
    };
    const auto copy = [&](FrameTarget src, uint32_t level, uint32_t pad) {
        FramePlanStep step = make_step(FrameStepKind::CopyToPyramid);
        step.pyramid = static_cast<uint32_t>(pyramid);
        step.src = static_cast<uint32_t>(src);
        step.level = level;
        set_rect(step, level, pad);
        steps_.push_back(step);
    };
    const auto blur = [&](FrameStepKind kind, FrameTarget src, FrameTarget dst, float offset, uint32_t shift, uint32_t pad) {
        FramePlanStep step = make_step(kind);
        step.src = static_cast<uint32_t>(src);
        step.dst = static_cast<uint32_t>(dst);
        step.blur_offset = offset;
        set_rect(step, shift, pad);
        steps_.push_back(step);
    };
    copy(FrameTarget::Scene, 0, kPadLevel0);
    if (down_only_pyramid_) {
        blur(FrameStepKind::BlurDown, FrameTarget::Scene, FrameTarget::Half, 1.5f, 1, kPadDownOnlyHalf);
        blur(FrameStepKind::BlurDown, FrameTarget::Half, FrameTarget::Quarter, 2.2f, 2, kPadDownOnlyQuarter);
        blur(FrameStepKind::BlurDown, FrameTarget::Quarter, FrameTarget::Eighth, 2.5f, 3, kPadDownOnlyEighth);
        copy(FrameTarget::Half, 1, kPadDownOnlyHalf);
        copy(FrameTarget::Quarter, 2, kPadDownOnlyQuarter);
        copy(FrameTarget::Eighth, 3, kPadDownOnlyEighth);
        return;
    }
    blur(FrameStepKind::BlurDown, FrameTarget::Scene, FrameTarget::Half, 1.5f, 1, kPadHalf);
    blur(FrameStepKind::BlurDown, FrameTarget::Half, FrameTarget::Quarter, 2.2f, 2, kPadQuarter);
    blur(FrameStepKind::BlurDown, FrameTarget::Quarter, FrameTarget::Eighth, 2.5f, 3, kPadEighth);
    blur(FrameStepKind::BlurUp, FrameTarget::Eighth, FrameTarget::Blur2, 2.2f, 2, kPadBlur2);
    blur(FrameStepKind::BlurUp, FrameTarget::Blur2, FrameTarget::Blur1, 1.4f, 1, kPadBlur1);
    copy(FrameTarget::Blur1, 1, kPadBlur1);
    copy(FrameTarget::Blur2, 2, kPadBlur2);
    copy(FrameTarget::Eighth, 3, kPadEighth);
}

// A glass batch, with the fragment variant that has the least in it and can still draw every
// glass of the batch, and whether any of them has an interior worth its own draw.
void FramePlanner::draw_glass(const GlassScene& scene, uint32_t batch_index, FramePyramid backdrop) {
    const DrawBatch& b = scene.batches[batch_index];
    const bool merged = is_merged_group(scene, b);
    const bool is_bg = b.kind == BatchKind::GlassBg;
    GlassVariant variant = is_bg ? GlassVariant::Bg : GlassVariant::Fg;
    bool any_interior = false;
    if (!merged) {
        bool all_standard = true;       // GlassFg: every glass is standard Liquid.
        bool all_standard_large = true; // GlassBg: and has no grain, a blurred body and is not compact.
        for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.glasses.size(); ++k) {
            const GlassInstance& g = scene.glasses[k];
            const double min_side = std::min(static_cast<double>(g.w), static_cast<double>(g.h));
            if (!is_standard_liquid(g)) all_standard = false;
            if (!(is_standard_liquid(g) && glass_frost_grain(g) == 0u && has_blurred_body(g) && !is_compact(g))) {
                all_standard_large = false;
            }
            // Geometry, not a mode: an interior draw of a glass this small covers nothing (the
            // interior vertex stage works out the exact rectangle and drops an empty one).
            if (has_blurred_body(g) && min_side > 16.0) any_interior = true;
        }
        if (is_bg) {
            variant = all_standard_large ? GlassVariant::BgRim : GlassVariant::BgSingle;
        } else if (all_standard) {
            variant = GlassVariant::FgSingle;
        }
    }
    FramePlanStep step = make_step(FrameStepKind::DrawBatch);
    step.batch = batch_index;
    step.variant = static_cast<uint32_t>(variant);
    step.merged = merged ? 1u : 0u;
    step.interior = (is_bg && any_interior) ? 1u : 0u;
    step.pyramid = static_cast<uint32_t>(backdrop);
    steps_.push_back(step);
}

// The slot holding the distance field `key`, and whether the field has to be built into it
// first. The renderer keeps kJfaFieldSlots fields. A new one takes a free slot, or the slot of
// the least recently used field that no glass of this plan is drawn with: a field this plan
// uses stays, so that the next plan of the same scene finds it.
//
// When every slot holds a field of this plan there are more distinct fields in the frame than
// slots. The ones that do not fit share one slot, that of the field the plan used first, each
// built over the one before. None of them is held afterwards, and neither is the field whose
// slot they took: the next plan of the same scene builds that one and the spilled ones again,
// and finds the other kJfaFieldSlots - 1 as they were.
uint32_t FramePlanner::jfa_slot_for(const JfaFieldKey& key, bool& build) {
    build = false;
    const auto held = std::find_if(jfa_fields_.begin(), jfa_fields_.end(),
                                   [&key](const JfaField& f) { return f.key == key; });
    if (held != jfa_fields_.end()) {
        JfaField field = *held;
        field.used = true;
        jfa_fields_.erase(held);
        jfa_fields_.push_back(field); // Most recently used last.
        return field.slot;
    }
    if (jfa_spill_) {
        build = !(jfa_spill_key_ == key);
        jfa_spill_key_ = key;
        return jfa_spill_slot_;
    }
    build = true;
    JfaField field{key, 0, true};
    if (jfa_fields_.size() < kJfaFieldSlots) {
        // The lowest slot no field is in.
        bool taken[kJfaFieldSlots] = {};
        for (const JfaField& f : jfa_fields_) taken[f.slot] = true;
        while (taken[field.slot]) ++field.slot;
    } else {
        const auto unused = std::find_if(jfa_fields_.begin(), jfa_fields_.end(), [](const JfaField& f) { return !f.used; });
        if (unused == jfa_fields_.end()) {
            // All of them are this plan's; the first is the one it used first.
            jfa_spill_ = true;
            jfa_spill_slot_ = jfa_fields_.front().slot;
            jfa_spill_key_ = key;
            jfa_fields_.erase(jfa_fields_.begin());
            return jfa_spill_slot_;
        }
        field.slot = unused->slot;
        jfa_fields_.erase(unused);
    }
    jfa_fields_.push_back(field);
    return field.slot;
}

// Each JFA glass of the batch, after the distance field of its shape if the renderer does not
// hold it.
void FramePlanner::draw_jfa(const GlassScene& scene, const DrawBatch& batch, FramePyramid backdrop, uint32_t atlas_epoch) {
    for (size_t k = batch.offset; k < static_cast<size_t>(batch.offset) + batch.count && k < scene.jfa_glasses.size(); ++k) {
        const JfaGlassInstance& jg = scene.jfa_glasses[k];
        JfaFieldKey key;
        key.shape_kind = jg.shape_kind;
        if (jg.shape_kind == kJfaShapeGlyphMask) {
            key.atlas_epoch = atlas_epoch;
            key.uv[0] = jg.u0;
            key.uv[1] = jg.v0;
            key.uv[2] = jg.u1;
            key.uv[3] = jg.v1;
        }
        bool needs_build = false;
        const uint32_t slot = jfa_slot_for(key, needs_build);
        if (needs_build) {
            FramePlanStep build = make_step(FrameStepKind::BuildJfaField);
            build.batch = static_cast<uint32_t>(k);
            build.slot = slot;
            steps_.push_back(build);
        }

        FramePlanStep draw = make_step(FrameStepKind::DrawJfaGlass);
        draw.batch = static_cast<uint32_t>(k);
        draw.slot = slot;
        draw.pyramid = static_cast<uint32_t>(backdrop);
        steps_.push_back(draw);
    }
}

const std::vector<FramePlanStep>& FramePlanner::plan(const GlassScene& scene, const FramePlanInputs& inputs) {
    steps_.clear();
    target_ = target_size(scene);
    // A pyramid kept from a frame planned with the other chain is not the one this frame reads.
    if (inputs.down_only_pyramid != down_only_pyramid_) held_background_ = 0;
    down_only_pyramid_ = inputs.down_only_pyramid;
    if (inputs.lost & kFrameLostPyramids) held_background_ = 0;
    if (inputs.lost & kFrameLostJfaFields) jfa_fields_.clear();
    for (JfaField& field : jfa_fields_) field.used = false;
    jfa_spill_ = false;
    content_glasses_.clear();

    // The wallpaper rarely changes while everything above it animates. When the background is
    // the one whose picture and blur pyramid the renderer still holds, the frame starts from
    // that picture instead of drawing and blurring it again.
    const uint64_t background = scene.background_hash();
    const bool reuse_background = background != 0 && held_background_ == background;
    if (reuse_background) {
        FramePlanStep restore = make_step(FrameStepKind::RestoreBackground);
        restore.pyramid = static_cast<uint32_t>(FramePyramid::Background);
        restore.x1 = target_.w;
        restore.y1 = target_.h;
        steps_.push_back(restore);
    } else {
        held_background_ = 0;
        steps_.push_back(make_step(FrameStepKind::ClearScene));
    }

    bool background_captured = reuse_background;
    // Whether the Local pyramid holds a capture taken for the overlay batches being drawn: one
    // was taken, and nothing below the overlay has been drawn since. A batch of another layer
    // drawn after it both changes what the overlay lies on and may capture into Local itself.
    bool overlay_capture_current = false;
    // What an overlay batch reads: that capture, or the background when nothing of the overlay
    // read a backdrop where the capture would have been taken.
    FramePyramid overlay_backdrop = FramePyramid::Background;
    // A batch reads the backdrop of its layer, except inside the span of a content glass that
    // overlaps an earlier one, which reads the capture taken for that glass.
    size_t overlap_end = scene.batches.size() + 1; // No span open.
    const auto is_drawn = [&](const DrawBatch& b) {
        return b.count != 0 && !(b.layer == CompositorLayer::Background && reuse_background);
    };

    for (size_t bi = 0; bi < scene.batches.size(); ++bi) {
        const DrawBatch& b = scene.batches[bi];
        if (bi == overlap_end) overlap_end = scene.batches.size() + 1;
        if (!is_drawn(b)) continue;
        const bool in_overlap_span = overlap_end <= scene.batches.size();

        if ((b.layer == CompositorLayer::Content || b.layer == CompositorLayer::Overlay) && !background_captured) {
            // Everything above the background reads it, so it is captured whole, and kept.
            capture(FramePyramid::Background, nullptr);
            held_background_ = background;
            background_captured = true;
        }
        if (b.layer != CompositorLayer::Overlay) {
            overlay_capture_current = false;
        } else if (!overlay_capture_current) {
            // The overlay reads what has been drawn beneath it as its backdrop, but only where
            // something of it reads a backdrop at all; with nothing of the kind on screen there
            // is no capture. The capture serves the overlay batches up to the next batch of
            // another layer. A scene that draws its layers in order has one such run, and one
            // capture; an overlay that comes back after more content is captured for again.
            size_t run_end = bi + 1;
            while (run_end < scene.batches.size() &&
                   !(scene.batches[run_end].layer != CompositorLayer::Overlay && is_drawn(scene.batches[run_end]))) {
                ++run_end;
            }
            const PixelRect region = backdrop_read_region(scene, bi, run_end, CompositorLayer::Overlay);
            if (region.any) capture(FramePyramid::Local, &region);
            overlay_backdrop = region.any ? FramePyramid::Local : FramePyramid::Background;
            overlay_capture_current = true;
        }
        FramePyramid backdrop = in_overlap_span
                                    ? FramePyramid::Local
                                    : b.layer == CompositorLayer::Overlay ? overlay_backdrop : FramePyramid::Background;

        switch (b.kind) {
            case BatchKind::GlassBg: {
                if (b.offset >= scene.glasses.size()) break;
                if (b.layer == CompositorLayer::Content && !is_nested(scene.glasses[b.offset])) {
                    const size_t glasses_end = std::min(scene.glasses.size(), static_cast<size_t>(b.offset) + b.count);
                    bool overlaps = false;
                    for (size_t k = b.offset; k < glasses_end && !overlaps; ++k) {
                        const RectD r = rect_of<RectD>(scene.glasses[k]);
                        for (const RectD& earlier : content_glasses_) {
                            if (rects_overlap(r, earlier)) {
                                overlaps = true;
                                break;
                            }
                        }
                    }
                    if (overlaps) {
                        // This glass lies over one already drawn, so it must see that one: what
                        // has been drawn so far is captured, only where the batches up to this
                        // glass's foreground read it, and those batches read the capture instead
                        // of the layer's backdrop.
                        overlap_end = overlap_span_end(scene, bi);
                        const PixelRect region = backdrop_read_region(scene, bi, overlap_end, CompositorLayer::Content);
                        if (region.any) capture(FramePyramid::Local, &region);
                        backdrop = FramePyramid::Local;
                    }
                    for (size_t k = b.offset; k < glasses_end; ++k) content_glasses_.push_back(rect_of<RectD>(scene.glasses[k]));
                }
                draw_glass(scene, static_cast<uint32_t>(bi), backdrop);
                break;
            }
            case BatchKind::GlassFg:
                if (b.offset >= scene.glasses.size()) break;
                draw_glass(scene, static_cast<uint32_t>(bi), backdrop);
                break;
            case BatchKind::JfaGlass:
                draw_jfa(scene, b, backdrop, inputs.atlas_epoch);
                break;
            case BatchKind::Shadow:
            case BatchKind::Quad:
            case BatchKind::MonoSprite:
            case BatchKind::PolySprite:
            case BatchKind::VariableBlur:
            case BatchKind::MeshGradient: {
                FramePlanStep step = make_step(FrameStepKind::DrawBatch);
                step.batch = static_cast<uint32_t>(bi);
                step.pyramid = static_cast<uint32_t>(backdrop);
                steps_.push_back(step);
                break;
            }
        }
    }

    steps_.push_back(make_step(FrameStepKind::Present));
    return steps_;
}

} // namespace valdi_glass
