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

double viewport_side(float side) {
    return std::max(1.0, static_cast<double>(side));
}

double scale_of(const GlassScene& scene) {
    return std::max(1.0, static_cast<double>(scene.scale_factor));
}

bool is_nested(const GlassInstance& g) {
    return (g.flags & kGlassNestedBit) != 0u;
}

uint32_t glass_profile(const GlassInstance& g) {
    return (g.flags >> kGlassProfileShift) & kGlassProfileMask;
}

uint32_t glass_frost_grain(const GlassInstance& g) {
    return (g.flags >> kGlassFrostGrainShift) & kGlassFrostGrainMask;
}

// A glass the shader draws in its standard mode: the Liquid profile, without the press bloom
// or extended optical flags (no-bleed, conic specular).
bool is_standard_liquid(const GlassInstance& g) {
    return glass_profile(g) == static_cast<uint32_t>(GlassProfile::Liquid) &&
           (g.flags & (kGlassPressBloomBit | kGlassNoBleedBit | kGlassConicSpecularBit |
                       kGlassMotionBlurBit | (kGlassRippleMask << kGlassRippleShift) |
                       (kGlassBloomGloomMask << kGlassBloomGloomShift) |
                       (kGlassDistortMask << kGlassDistortShift) |
                       (kGlassMosaicMask << kGlassMosaicShift) |
                       kGlassZoomBlurBit | kGlassChromaticRimBit |
                       kGlassFlutedBit | kGlassThermalBit)) == 0u;
}

// A glass with a blurred body apart from its rim: anything but a lens or extended interior effects
// (which run glass_bg_fs across the whole surface instead of splitting off glass_interior_fs).
bool has_blurred_body(const GlassInstance& g) {
    if (glass_surface_mode(g) == GlassSurfaceMode::Lens) return false;
    const uint32_t prof = glass_profile(g);
    if (prof == static_cast<uint32_t>(GlassProfile::Raindrop) || prof == static_cast<uint32_t>(GlassProfile::Frost)) {
        return false;
    }
    constexpr uint32_t kExtInteriorMask =
        kGlassNoBleedBit | kGlassMotionBlurBit |
        (kGlassRippleMask << kGlassRippleShift) |
        (kGlassBloomGloomMask << kGlassBloomGloomShift) |
        (kGlassDistortMask << kGlassDistortShift) |
        (kGlassMosaicMask << kGlassMosaicShift) |
        kGlassZoomBlurBit | kGlassFlutedBit | kGlassThermalBit;
    return (g.flags & kExtInteriorMask) == 0u;
}

// A pill or a control: the shader draws it with dispersion and caustics.
bool is_compact(const GlassInstance& g) {
    return (g.flags & kGlassCompactBit) != 0u;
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

template <typename PixelRect>
void set_rect(FramePlanStep& step, const PixelRect& rect) {
    step.x0 = rect.x0;
    step.y0 = rect.y0;
    step.x1 = rect.x1;
    step.y1 = rect.y1;
}

// The target a step draws into, and the rectangle it is held to when there is one.
template <typename DrawInto>
void set_into(FramePlanStep& step, const DrawInto& into) {
    step.dst = static_cast<uint32_t>(into.target);
    if (into.rect.any) set_rect(step, into.rect);
}

template <typename PixelRect>
bool pixels_intersect(const PixelRect& a, const PixelRect& b) {
    return a.any && b.any && a.x0 < b.x1 && b.x0 < a.x1 && a.y0 < b.y1 && b.y0 < a.y1;
}

template <typename PixelRect>
bool pixels_contain(const PixelRect& outer, const PixelRect& inner) {
    return outer.any && inner.any && outer.x0 <= inner.x0 && outer.y0 <= inner.y0 && outer.x1 >= inner.x1 && outer.y1 >= inner.y1;
}

template <typename PixelRect>
void pixels_add(PixelRect& sum, const PixelRect& r) {
    if (!r.any) return;
    if (!sum.any) {
        sum = r;
        return;
    }
    sum.x0 = std::min(sum.x0, r.x0);
    sum.y0 = std::min(sum.y0, r.y0);
    sum.x1 = std::max(sum.x1, r.x1);
    sum.y1 = std::max(sum.y1, r.y1);
}

template <typename PixelRect>
PixelRect pixels_common(const PixelRect& a, const PixelRect& b) {
    if (!pixels_intersect(a, b)) return {};
    return {std::max(a.x0, b.x0), std::max(a.y0, b.y0), std::min(a.x1, b.x1), std::min(a.y1, b.y1), true};
}

template <typename PixelRect>
uint64_t pixels_area(const PixelRect& r) {
    return r.any ? static_cast<uint64_t>(r.x1 - r.x0) * (r.y1 - r.y0) : 0u;
}

// A rounded rectangle and no more: none of the effects a quad's flags add.
bool is_plain_fill(const QuadInstance& q) {
    return quad_mode(q) == QuadMode::Fill &&
           (q.flags & (kQuadKeycapBit | kQuadInnerShadowBit | kQuadInnerGlowBit | kQuadBevelEmbossBit |
                        kQuadSmoothEmbossBit | kQuadInnerBevelEmbossBit | kQuadEmbossColorizeBit |
                        kQuadBrushedMetalBit | kQuadConicGradientBit |
                        kQuadLensFlareBit | kQuadSpotVignetteBit | kQuadAtmosphereBit |
                        (kQuadDissolveMask << kQuadDissolveShift) |
                        (kQuadPageFoldMask << kQuadPageFoldShift) |
                        kQuadSunbeamsBit |
                        (kQuadSurfaceMaterialMask << kQuadSurfaceMaterialShift) |
                        kQuadFilmHalationBit | kQuadCrtScanlineBit | kQuadHalftoneDotsBit |
                        kQuadGlitchChromaBit | kQuadGoldLeafBit)) == 0u;
}

uint64_t mix_key(uint64_t key, uint64_t value) {
    return (key ^ value) * 1099511628211ULL;
}

bool is_drawn_batch(const DrawBatch& b) {
    return b.count != 0;
}

uint32_t level_side(uint32_t side, uint32_t shift) {
    return std::max(1u, side >> shift);
}

// An instance that may be turned about its centre covers at most the square of its diagonal.
template <typename Rect>
Rect turned(const Rect& r, bool is_turned) {
    if (!is_turned) return r;
    const double d = std::hypot(r.w, r.h);
    return Rect{r.x + r.w * 0.5 - d * 0.5, r.y + r.h * 0.5 - d * 0.5, d, d};
}

template <typename Rect>
Rect padded(const Rect& r, double pad) {
    return Rect{r.x - pad, r.y - pad, r.w + 2.0 * pad, r.h + 2.0 * pad};
}

// Where a glass or a progressive blur is seen: what it reads of the backdrop is around that, tilted or not.
template <typename Rect, typename Instance>
Rect seen_rect(const GlassScene& scene, const Instance& i) {
    return rect_of<Rect>(on_surface(scene.clips, i.clip_id, {i.x, i.y, i.w, i.h}));
}

// How many instances of a kind the scene has.
size_t instance_count(const GlassScene& scene, BatchKind kind) {
    switch (kind) {
        case BatchKind::Shadow: return scene.shadows.size();
        case BatchKind::Quad: return scene.quads.size();
        case BatchKind::MonoSprite: return scene.mono_sprites.size();
        case BatchKind::PolySprite: return scene.poly_sprites.size();
        case BatchKind::GlassBg:
        case BatchKind::GlassFg: return scene.glasses.size();
        case BatchKind::JfaGlass: return scene.jfa_glasses.size();
        case BatchKind::VariableBlur: return scene.var_blurs.size();
        case BatchKind::MeshGradient: return scene.mesh_grads.size();
        case BatchKind::Gradient: return scene.gradients.size();
        case BatchKind::Effect: return scene.effects.size();
    }
    return 0;
}

} // namespace

bool FramePlanner::JfaFieldKey::operator==(const JfaFieldKey& o) const {
    return shape_kind == o.shape_kind && atlas_serial == o.atlas_serial && std::memcmp(uv, o.uv, sizeof(uv)) == 0;
}

namespace {
// The read pad for a refraction that reaches `per_strength` points for each unit of `strength`.
// A strength that is not a number reads from anywhere.
double read_pad_for(float strength, double per_strength) {
    const double reach = std::fabs(static_cast<double>(strength)) * per_strength + FramePlanner::kRefractReachSlackPts;
    if (!std::isfinite(reach)) return 1e9;
    return std::max(FramePlanner::kBackdropReadPadPts, reach);
}
} // namespace

double FramePlanner::backdrop_read_pad(const GlassInstance& glass) {
    return read_pad_for(glass.refract_strength, kGlassRefractReachPerStrength);
}

double FramePlanner::backdrop_read_pad(const JfaGlassInstance& glass) {
    return read_pad_for(glass.refract_strength, kJfaRefractReachPerStrength);
}

FrameTargetSize FramePlanner::target_size(const GlassScene& scene) {
    const double scale = scale_of(scene);
    // Half a pixel rounds up.
    const auto pixels = [scale](float side) {
        return static_cast<uint32_t>(std::max(1.0, std::floor(viewport_side(side) * scale + 0.5)));
    };
    return {pixels(scene.viewport_w), pixels(scene.viewport_h)};
}

bool FramePlanner::PixelRegion::contains(const PixelRect& rect) const {
    return std::any_of(begin(), end(), [&](const PixelRect& r) { return pixels_contain(r, rect); });
}

bool FramePlanner::PixelRegion::contains(const PixelRegion& region) const {
    return std::all_of(region.begin(), region.end(), [this](const PixelRect& r) { return contains(r); });
}

// What a capture of `rect` costs, in pixels of the target: each pass draws around it what the next one
// reads, and changing targets a dozen times is like drawing a twentieth of the screen.
uint64_t FramePlanner::capture_cost(const PixelRect& rect) const {
    return pixels_area(spread(rect, capture_reach_px(down_only_pyramid_, wide_blur_))) + static_cast<uint64_t>(target_.w) * target_.h / 20u;
}

// Rectangles become one where capturing that is no dearer than capturing each, or where there are too many.
void FramePlanner::add_to(PixelRegion& region, const PixelRect& rect) const {
    if (!rect.any || region.contains(rect)) return;
    PixelRect added = rect;
    for (;;) {
        size_t best = region.count;
        int64_t least = region.count == PixelRegion::kMost ? std::numeric_limits<int64_t>::max() : 1;
        for (size_t i = 0; i < region.count; ++i) {
            PixelRect both = region.rects[i];
            pixels_add(both, added);
            const int64_t more = static_cast<int64_t>(capture_cost(both)) - static_cast<int64_t>(capture_cost(region.rects[i]) + capture_cost(added));
            if (more < least) {
                least = more;
                best = i;
            }
        }
        if (best == region.count) break;
        // What it has grown to may be worth joining with another.
        pixels_add(added, region.rects[best]);
        region.rects[best] = region.rects[--region.count];
    }
    region.rects[region.count++] = added;
}

// What of `reads` a pyramid that holds `held` has to capture: each part that it does not hold,
// and of the others what is `stale`.
FramePlanner::PixelRegion FramePlanner::to_capture(const PixelRegion& reads, const PixelRegion& held, const PixelRect& stale) const {
    PixelRegion region;
    for (const PixelRect& rect : reads) add_to(region, held.contains(rect) ? pixels_common(stale, rect) : rect);
    return region;
}

// The parts of the screen, in scene pixels, where batches [first, end) of `layer` read the
// backdrop: glass and variable blur around themselves, vibrant text under itself. None when
// none of them that is drawn is on screen. `background_only`: without those that read a capture of
// their own.
FramePlanner::PixelRegion FramePlanner::backdrop_read_region(const GlassScene& scene,
                                                           size_t first,
                                                           size_t end,
                                                           CompositorLayer layer,
                                                           bool background_only) const {
    PixelRegion region;
    const double vp_w = viewport_side(scene.viewport_w);
    const double vp_h = viewport_side(scene.viewport_h);
    const double scale = scale_of(scene);
    const auto add = [&](const RectD& r, double pad) {
        const double x0 = std::max(0.0, r.x - pad), y0 = std::max(0.0, r.y - pad);
        const double x1 = std::min(vp_w, r.x + r.w + pad), y1 = std::min(vp_h, r.y + r.h + pad);
        if (!(x1 > x0 && y1 > y0)) return; // Off screen: parked, or scrolled away.
        add_to(region, {static_cast<uint32_t>(std::floor(x0 * scale)), static_cast<uint32_t>(std::floor(y0 * scale)),
                        static_cast<uint32_t>(std::min(static_cast<double>(target_.w), std::ceil(x1 * scale))),
                        static_cast<uint32_t>(std::min(static_cast<double>(target_.h), std::ceil(y1 * scale))), true});
    };
    for (size_t i = first; i < end && i < scene.batches.size(); ++i) {
        const DrawBatch& b = scene.batches[i];
        // A batch that is not drawn reads nothing.
        if (b.layer != layer || !batch_draws_[i] || (background_only && reads_own_capture_[i])) continue;
        switch (b.kind) {
            case BatchKind::GlassBg:
            case BatchKind::GlassFg:
                for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.glasses.size(); ++k) {
                    if (is_hidden(i, static_cast<uint32_t>(k - b.offset))) continue;
                    add(seen_rect<RectD>(scene, scene.glasses[k]), backdrop_read_pad(scene.glasses[k]));
                }
                break;
            case BatchKind::JfaGlass:
                // Each JFA glass is a draw of its own.
                for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.jfa_glasses.size(); ++k) {
                    if (!is_hidden(i, static_cast<uint32_t>(k - b.offset)) && instance_bounds(scene, BatchKind::JfaGlass, static_cast<uint32_t>(k)).any) {
                        add(rect_of<RectD>(scene.jfa_glasses[k]), backdrop_read_pad(scene.jfa_glasses[k]));
                    }
                }
                break;
            case BatchKind::VariableBlur:
                for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.var_blurs.size(); ++k) {
                    if (is_hidden(i, static_cast<uint32_t>(k - b.offset))) continue;
                    add(seen_rect<RectD>(scene, scene.var_blurs[k]), kBackdropReadPadPts);
                }
                break;
            case BatchKind::MonoSprite:
                for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.mono_sprites.size(); ++k) {
                    const MonoSpriteInstance& sp = scene.mono_sprites[k];
                    if (sp.vibrancy == kSpriteVibrancyNone || is_hidden(i, static_cast<uint32_t>(k - b.offset))) continue;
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
    return region;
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

// Copies target `from` into level 0 of `pyramid` and builds its blurred levels from it.
// `region` is the only part that will be read: just that part is refreshed and the
// rest of the pyramid keeps what it had. A region covering most of the screen is captured whole.
void FramePlanner::capture(FramePyramid pyramid, const PixelRegion& region, FrameTarget from) {
    // Most of the target is as well captured whole.
    const bool use_region = std::none_of(region.begin(), region.end(), [&](const PixelRect& rect) {
        return pixels_area(rect) * 100u >= static_cast<uint64_t>(target_.w) * target_.h * 75u;
    });
    // Adds `step` for the part of a target `shift` levels below the scene that covers each rectangle of
    // the region, grown by `pad` texels of that target; for the whole target without a region. One after
    // the other, so that a renderer can draw them in one pass.
    const auto add_steps = [&](FramePlanStep step, uint32_t shift, uint32_t pad) {
        const uint32_t w = shift == 0 ? target_.w : level_side(target_.w, shift);
        const uint32_t h = shift == 0 ? target_.h : level_side(target_.h, shift);
        const uint32_t round = (1u << shift) - 1u;
        const auto low = [&](uint32_t v) { return (v >> shift) > pad ? (v >> shift) - pad : 0u; };
        for (const PixelRect& rect : region) {
            step.x0 = use_region ? low(rect.x0) : 0;
            step.y0 = use_region ? low(rect.y0) : 0;
            step.x1 = use_region ? std::min(w, ((rect.x1 + round) >> shift) + pad) : w;
            step.y1 = use_region ? std::min(h, ((rect.y1 + round) >> shift) + pad) : h;
            steps_.push_back(step);
            if (!use_region) break;
        }
    };
    const auto copy = [&](FrameTarget src, uint32_t level, uint32_t pad) {
        FramePlanStep step = make_step(FrameStepKind::CopyToPyramid);
        step.pyramid = static_cast<uint32_t>(pyramid);
        step.src = static_cast<uint32_t>(src);
        step.level = level;
        add_steps(step, level, pad);
    };
    const auto blur = [&](FrameStepKind kind, FrameTarget src, FrameTarget dst, float offset, uint32_t shift, uint32_t pad) {
        FramePlanStep step = make_step(kind);
        step.src = static_cast<uint32_t>(src);
        step.dst = static_cast<uint32_t>(dst);
        step.blur_offset = offset;
        step.pyramid = static_cast<uint32_t>(pyramid);
        add_steps(step, shift, pad);
    };
    static_assert(kBlurOffsetHalf < kBlurDownNarrowFromOffset && kBlurOffsetQuarter >= kBlurDownNarrowFromOffset);
    copy(from, 0, kPadLevel0);
    const uint32_t pad_half = wide_blur_ ? kPadWideHalf : down_only_pyramid_ ? kPadDownOnlyHalf : kPadHalf;
    const uint32_t pad_quarter = wide_blur_ ? kPadWideQuarter : down_only_pyramid_ ? kPadDownOnlyQuarter : kPadQuarter;
    const uint32_t pad_eighth = wide_blur_ ? kPadWideEighth : down_only_pyramid_ ? kPadDownOnlyEighth : kPadEighth;
    // The fourth level, from the third; the smoothing takes out the grid of the downsampling.
    const auto widen = [&](FrameTarget eighth, FrameTarget level) {
        if (!wide_blur_) return;
        blur(FrameStepKind::BlurDown, eighth, FrameTarget::Sixteenth, kBlurOffsetSixteenth, 4, kPadSixteenth);
        blur(FrameStepKind::BlurUp, FrameTarget::Sixteenth, level, kBlurOffsetBlur4, 4, kPadBlur4);
    };
    if (down_only_pyramid_ && pyramid_levels_are_targets_) {
        // The same three passes, each into the level it is for.
        blur(FrameStepKind::BlurDown, from, FrameTarget::PyramidLevel1, kBlurOffsetHalf, 1, pad_half);
        blur(FrameStepKind::BlurDown, FrameTarget::PyramidLevel1, FrameTarget::PyramidLevel2, kBlurOffsetQuarter, 2, pad_quarter);
        blur(FrameStepKind::BlurDown, FrameTarget::PyramidLevel2, FrameTarget::PyramidLevel3, kBlurOffsetEighth, 3, pad_eighth);
        widen(FrameTarget::PyramidLevel3, FrameTarget::PyramidLevel4);
        return;
    }
    if (down_only_pyramid_) {
        blur(FrameStepKind::BlurDown, from, FrameTarget::Half, kBlurOffsetHalf, 1, pad_half);
        blur(FrameStepKind::BlurDown, FrameTarget::Half, FrameTarget::Quarter, kBlurOffsetQuarter, 2, pad_quarter);
        blur(FrameStepKind::BlurDown, FrameTarget::Quarter, FrameTarget::Eighth, kBlurOffsetEighth, 3, pad_eighth);
        widen(FrameTarget::Eighth, FrameTarget::Blur4);
        copy(FrameTarget::Half, 1, pad_half);
        copy(FrameTarget::Quarter, 2, pad_quarter);
        copy(FrameTarget::Eighth, 3, pad_eighth);
        if (wide_blur_) copy(FrameTarget::Blur4, 4, kPadBlur4);
        return;
    }
    blur(FrameStepKind::BlurDown, from, FrameTarget::Half, kBlurOffsetHalf, 1, pad_half);
    blur(FrameStepKind::BlurDown, FrameTarget::Half, FrameTarget::Quarter, kBlurOffsetQuarter, 2, pad_quarter);
    blur(FrameStepKind::BlurDown, FrameTarget::Quarter, FrameTarget::Eighth, kBlurOffsetEighth, 3, pad_eighth);
    widen(FrameTarget::Eighth, FrameTarget::Blur4);
    blur(FrameStepKind::BlurUp, FrameTarget::Eighth, FrameTarget::Blur2, kBlurOffsetBlur2, 2, kPadBlur2);
    blur(FrameStepKind::BlurUp, FrameTarget::Blur2, FrameTarget::Blur1, kBlurOffsetBlur1, 1, kPadBlur1);
    copy(FrameTarget::Blur1, 1, kPadBlur1);
    copy(FrameTarget::Blur2, 2, kPadBlur2);
    copy(FrameTarget::Eighth, 3, pad_eighth);
    if (wide_blur_) copy(FrameTarget::Blur4, 4, kPadBlur4);
}

// A glass batch, with the fragment variant that has the least in it and can still draw every
// glass of the batch, and whether any of them has an interior worth its own draw.
void FramePlanner::draw_glass(const GlassScene& scene, uint32_t batch_index, FramePyramid backdrop, const DrawInto& into) {
    const DrawBatch& b = scene.batches[batch_index];
    const bool merged = is_merged_group(scene, b);
    const bool is_bg = b.kind == BatchKind::GlassBg;
    GlassVariant variant = is_bg ? GlassVariant::Bg : GlassVariant::Fg;
    bool any_interior = false;
    if (!merged) {
        bool all_standard = true;       // GlassFg: every glass is standard Liquid.
        bool all_standard_large = true; // GlassBg: and is polished, with no grain, a blurred body and is not compact.
        for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.glasses.size(); ++k) {
            const GlassInstance& g = scene.glasses[k];
            const double min_side = std::min(static_cast<double>(g.w), static_cast<double>(g.h));
            if (!is_standard_liquid(g)) all_standard = false;
            if (!(is_standard_liquid(g) && glass_frost_grain(g) == 0u && g.roughness <= 0.0f && g.body_inset <= 0.0f && has_blurred_body(g) && !is_compact(g))) {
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
    set_into(step, into);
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
void FramePlanner::draw_jfa(const GlassScene& scene,
                            const DrawBatch& batch,
                            FramePyramid backdrop,
                            const DrawInto& into) {
    for (size_t k = batch.offset; k < static_cast<size_t>(batch.offset) + batch.count && k < scene.jfa_glasses.size(); ++k) {
        const JfaGlassInstance& jg = scene.jfa_glasses[k];
        // Off the target, or held to a rectangle this glass cannot reach, it draws nothing and
        // needs no field.
        const PixelRect bounds = instance_bounds(scene, BatchKind::JfaGlass, static_cast<uint32_t>(k));
        if (!bounds.any || (into.rect.any && !pixels_intersect(bounds, into.rect))) continue;
        JfaFieldKey key;
        key.shape_kind = jg.shape_kind;
        if (jg.shape_kind == kJfaShapeGlyphMask) {
            key.atlas_serial = jg.atlas_serial;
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
        set_into(draw, into);
        steps_.push_back(draw);
    }
}

// Any batch, as its kind is drawn; nothing for a batch that cannot draw in the target. Returns
// whether a step was planned.
bool FramePlanner::draw_batch(const GlassScene& scene,
                              uint32_t batch_index,
                              FramePyramid backdrop,
                              const DrawInto& into) {
    const DrawBatch& b = scene.batches[batch_index];
    if (!batch_draws_[batch_index]) return false;
    const size_t steps_before = steps_.size();
    switch (b.kind) {
        case BatchKind::GlassBg:
        case BatchKind::GlassFg:
            if (b.offset >= scene.glasses.size()) break;
            draw_glass(scene, batch_index, backdrop, into);
            break;
        case BatchKind::JfaGlass:
            draw_jfa(scene, b, backdrop, into);
            break;
        case BatchKind::Shadow:
        case BatchKind::Quad:
        case BatchKind::MonoSprite:
        case BatchKind::PolySprite:
        case BatchKind::VariableBlur:
        case BatchKind::MeshGradient:
        case BatchKind::Gradient:
        case BatchKind::Effect: {
            FramePlanStep step = make_step(FrameStepKind::DrawBatch);
            step.batch = batch_index;
            if (b.kind == BatchKind::Quad && simple_quad_pipeline_ && quad_batch_is_simple(scene, b)) {
                step.variant = static_cast<uint32_t>(QuadVariant::Simple);
            }
            step.pyramid = static_cast<uint32_t>(backdrop);
            set_into(step, into);
            steps_.push_back(step);
            break;
        }
    }
    return steps_.size() != steps_before;
}

namespace {

// The end of the run of batches that are in one group, `level` groups deep, with batch `first`.
size_t group_run_end(const GlassScene& scene, size_t first, size_t end, uint32_t level) {
    const uint32_t group = scene.group_at(scene.batches[first].group, level);
    size_t bi = first + 1;
    while (bi < end && scene.group_at(scene.batches[bi].group, level) == group && scene.batches[bi].layer == scene.batches[first].layer) ++bi;
    return bi;
}

FramePlanner::GroupBlur group_blur(const GlassScene& scene, uint32_t group) {
    return FramePlanner::GroupBlur::of(scene.group_look(group).blur * scale_of(scene));
}

// How far the blur of a group carries its picture, in pixels of the target.
double group_spread(const GlassScene& scene, uint32_t group) { return group_blur(scene, group).reach; }

// How far the blurs of `group` and of the groups it is in carry what is in it, up to and with the one
// that is in `level` others.
double groups_spread(const GlassScene& scene, uint32_t group, uint32_t level = 0) {
    double spread = 0.0;
    for (; group != 0 && scene.group_look(group).level >= level; group = scene.group_look(group).parent) {
        spread += group_spread(scene, group);
    }
    return spread;
}

bool is_mask(const GroupLook& look) { return look.blend == static_cast<uint32_t>(BlendMode::DestinationIn); }

// The target that the groups which are in `level` others are drawn in.
FrameTarget groups_target(uint32_t level) {
    static_assert(static_cast<uint32_t>(FrameTarget::Groups2) + kMaxGroupLevels - 2 == static_cast<uint32_t>(FrameTarget::Groups8));
    return level == 0 ? FrameTarget::Groups : static_cast<FrameTarget>(static_cast<uint32_t>(FrameTarget::Groups2) + level - 1);
}

} // namespace

FramePlanner::GroupBlur FramePlanner::GroupBlur::of(double spread) {
    GroupBlur blur;
    const double wanted = spread * spread / 4.0;
    // Four of the eight parts of a downsampling lie kDownOffset texels off, on both axes.
    static_assert(kDownOffset >= kBlurDownNarrowFromOffset);
    double done = 0.0, texel = 1.0;
    blur.radius = spread;
    while (blur.radius > kMostRadius && blur.levels < kMostLevels) {
        done += kDownOffset * kDownOffset * 0.5 * texel * texel;
        texel *= 2.0;
        ++blur.levels;
        blur.radius = 2.0 * std::sqrt(wanted - done) / texel;
    }
    blur.reach = blur.reach_into(0);
    return blur;
}

double FramePlanner::GroupBlur::reach_into(uint32_t level) const {
    if (radius < 0.5) return 0.0; // Sharp; only what is halved spreads, and that leaves more than this.
    // group_picture of the shader: three standard deviations, and what of a pair of texels is beyond.
    double reach = (1.5 * radius + 2.0) * static_cast<double>(1u << levels);
    for (uint32_t l = levels; l-- > level;) reach += (kDownOffset + 1.0) * static_cast<double>(1u << l);
    return reach;
}

// `rect` with `pad` more pixels on every side, inside the target.
FramePlanner::PixelRect FramePlanner::spread(PixelRect rect, double pad) const {
    if (!rect.any || pad <= 0.0) return rect;
    const uint32_t by = static_cast<uint32_t>(std::ceil(pad));
    rect.x0 -= std::min(rect.x0, by);
    rect.y0 -= std::min(rect.y0, by);
    rect.x1 = std::min(rect.x1 + by, target_.w);
    rect.y1 = std::min(rect.y1 + by, target_.h);
    return rect;
}

// `rect` inside `held`, which holds everything when it is empty.
FramePlanner::PixelRect FramePlanner::held_to(PixelRect rect, const PixelRect& held) {
    if (!rect.any || !held.any) return rect;
    rect.x0 = std::max(rect.x0, held.x0);
    rect.y0 = std::max(rect.y0, held.y0);
    rect.x1 = std::min(rect.x1, held.x1);
    rect.y1 = std::min(rect.y1, held.y1);
    rect.any = rect.x1 > rect.x0 && rect.y1 > rect.y0;
    return rect;
}

// `rect` inside the clip of a look, which lets a pixel through when it does the middle of it.
FramePlanner::PixelRect FramePlanner::clipped(const GlassScene& scene, const GroupLook& look, PixelRect rect) {
    if (!rect.any || look.clip_id == 0) return rect;
    const Rect clip = scene.clip_bounds(look.clip_id);
    const float scale = static_cast<float>(scale_of(scene));
    const auto edge = [scale](float at) { return static_cast<uint32_t>(std::max(0.0f, std::ceil(at * scale - 0.5f))); };
    rect.x0 = std::max(rect.x0, edge(clip.x));
    rect.y0 = std::max(rect.y0, edge(clip.y));
    rect.x1 = std::min(rect.x1, edge(clip.x + clip.w));
    rect.y1 = std::min(rect.y1, edge(clip.y + clip.h));
    rect.any = rect.x1 > rect.x0 && rect.y1 > rect.y0;
    return rect;
}

// Where the picture of a group that is put on `into` can have something: batches [first, end) are the
// group's, which is in `level` others. A mask says something everywhere.
FramePlanner::PixelRect FramePlanner::group_bounds(const GlassScene& scene, size_t first, size_t end, uint32_t level, const DrawInto& into) const {
    const uint32_t group = scene.group_at(scene.batches[first].group, level);
    const double reach = group_spread(scene, group);
    if (is_mask(scene.group_look(group))) return spread(into.rect, reach);
    PixelRect bounds;
    for (size_t bi = first; bi < end; ++bi) {
        const DrawBatch& b = scene.batches[bi];
        const double within = groups_spread(scene, b.group, level + 1);
        for (uint32_t k = 0; k < b.count && batch_draws_[bi]; ++k) {
            pixels_add(bounds, spread(instance_bounds(scene, b.kind, b.offset + k), within));
        }
    }
    return spread(held_to(bounds, spread(into.rect, reach)), reach);
}

// Batch `batch_index` of a group, of the batches up to `end` that are drawn into `into` in order;
// the group is in `level` others, which `into` is the picture of.
// A group is put on the target where its first batch comes, from the Groups target of its level, which by
// then holds it. Changing targets is what costs, so the groups that follow are put there with it,
// up to one that would land on another. Nothing in a group reads what is beneath it, so it can be
// drawn there ahead of its turn; what its look makes of what is beneath is done when it is put on that.
// A blurred group reads around each pixel it draws, so what is put there is the group as far as its
// blur reaches from `into`, and it lands as far around itself.
bool FramePlanner::draw_grouped(const GlassScene& scene, size_t batch_index, size_t end, uint32_t level, const DrawInto& into) {
    GroupsDrawn& drawn = groups_drawn_[level];
    if (batch_index < drawn.drawn_end) return false; // With the first of its run.
    const size_t run_end = group_run_end(scene, batch_index, end, level);
    drawn.drawn_end = run_end;
    const uint32_t group = scene.group_at(scene.batches[batch_index].group, level);
    const GroupLook look = scene.group_look(group);
    const PixelRect place = clipped(scene, look, held_to(group_bounds(scene, batch_index, run_end, level, into), into.rect));
    if (!place.any) return false;

    if (batch_index >= drawn.held_end) {
        drawn.runs.clear();
        PixelRect all;
        size_t bi = batch_index;
        while (bi < end) {
            if (scene.group_at(scene.batches[bi].group, level) == 0) {
                ++bi;
                continue;
            }
            const size_t next = group_run_end(scene, bi, end, level);
            const PixelRect bounds = group_bounds(scene, bi, next, level, into);
            if (bounds.any) {
                // All that is read when it is put on the target, which is nothing where nothing is drawn.
                const uint32_t of = scene.group_at(scene.batches[bi].group, level);
                const PixelRect read = spread(clipped(scene, scene.group_look(of), held_to(bounds, into.rect)), group_spread(scene, of));
                const bool taken = std::any_of(drawn.runs.begin(), drawn.runs.end(), [&](const GroupRun& run) {
                    return pixels_intersect(run.bounds, read) || pixels_intersect(run.read, bounds);
                });
                if (taken) break;
                drawn.runs.push_back({bi, next, bounds, read});
                pixels_add(all, read);
            }
            bi = next;
        }
        drawn.held_end = bi;

        const DrawInto apart{groups_target(level), all};
        FramePlanStep clear = make_step(FrameStepKind::ClearGroups);
        set_into(clear, apart);
        steps_.push_back(clear);
        for (const GroupRun& run : drawn.runs) {
            const DrawInto picture{apart.target, run.bounds};
            if (level + 1 < kMaxGroupLevels) groups_drawn_[level + 1].forget();
            for (size_t b = run.first; b < run.end; ++b) {
                if (scene.group_at(scene.batches[b].group, level + 1) != 0) {
                    draw_grouped(scene, b, run.end, level + 1, picture);
                } else {
                    draw_batch(scene, static_cast<uint32_t>(b), FramePyramid::Background, apart);
                }
            }
        }
    }

    if (look.blend != static_cast<uint32_t>(BlendMode::Normal)) {
        FramePlanStep under = make_step(FrameStepKind::CopyTarget);
        under.src = static_cast<uint32_t>(into.target);
        under.dst = static_cast<uint32_t>(FrameTarget::GroupUnder);
        set_rect(under, place);
        steps_.push_back(under);
    }
    const GroupBlur blur = group_blur(scene, group);
    FrameTarget picture = groups_target(level);
    static constexpr FrameTarget kSmaller[GroupBlur::kMostLevels] = {FrameTarget::Half, FrameTarget::Quarter, FrameTarget::Eighth, FrameTarget::Sixteenth};
    for (uint32_t l = 1; l <= blur.levels; ++l) {
        FramePlanStep down = make_step(FrameStepKind::BlurDown);
        down.src = static_cast<uint32_t>(picture);
        picture = kSmaller[l - 1];
        down.dst = static_cast<uint32_t>(picture);
        down.blur_offset = GroupBlur::kDownOffset;
        PixelRect read = spread(place, blur.reach_into(l));
        const uint32_t round = (1u << l) - 1u;
        read.x0 >>= l;
        read.y0 >>= l;
        read.x1 = std::min((read.x1 + round) >> l, level_side(target_.w, l));
        read.y1 = std::min((read.y1 + round) >> l, level_side(target_.h, l));
        set_rect(down, read);
        steps_.push_back(down);
    }
    FramePlanStep draw = make_step(FrameStepKind::DrawGroup);
    draw.src = static_cast<uint32_t>(picture);
    draw.dst = static_cast<uint32_t>(into.target);
    draw.slot = group - 1;
    draw.blur_offset = static_cast<float>(blur.radius);
    set_rect(draw, place);
    steps_.push_back(draw);
    return true;
}

// Where instance `index` of a batch of kind `kind` can draw: its rectangle grown by what the
// vertex stage of its kind adds (the k*DrawPad* numbers), in pixels of the target; none when
// that is off the target or there is no such instance.
FramePlanner::PixelRect FramePlanner::instance_bounds(const GlassScene& scene, BatchKind kind, uint32_t index) const {
    // What lies in a tilted plane draws where the plane is seen.
    const auto seen = [&scene](uint32_t clip_id, const RectD& r) -> RectD {
        if (!scene.in_plane(clip_id)) return r;
        const Rect box = on_surface(scene.clips, clip_id, {static_cast<float>(r.x), static_cast<float>(r.y), static_cast<float>(r.w), static_cast<float>(r.h)});
        // An edge is smoothed over more of the plane where that is far away or steep.
        return padded(rect_of<RectD>(box), kQuadDrawPadPts);
    };
    switch (kind) {
        case BatchKind::GlassBg:
        case BatchKind::GlassFg:
            if (index >= scene.glasses.size()) return {};
            if (const GlassInstance& g = scene.glasses[index]; scene.in_plane(g.clip_id)) {
                return pixel_rect(scene, seen(g.clip_id, padded(rect_of<RectD>(g), std::max(kGlassDrawPadXPts, kGlassDrawPadYPts))), 0.0, 0.0);
            }
            return pixel_rect(scene, rect_of<RectD>(scene.glasses[index]), kGlassDrawPadXPts, kGlassDrawPadYPts);
        case BatchKind::JfaGlass:
            if (index >= scene.jfa_glasses.size()) return {};
            return pixel_rect(scene, rect_of<RectD>(scene.jfa_glasses[index]), kJfaDrawPadPts, kJfaDrawPadPts);
        case BatchKind::VariableBlur:
            if (index >= scene.var_blurs.size()) return {};
            return pixel_rect(scene, seen(scene.var_blurs[index].clip_id, rect_of<RectD>(scene.var_blurs[index])), 0.0, 0.0);
        case BatchKind::Quad: {
            if (index >= scene.quads.size()) return {};
            const QuadInstance& q = scene.quads[index];
            double pad = kQuadDrawPadPts;
            if (quad_mode(q) != QuadMode::Fill) {
                pad = static_cast<double>(q.edge_width) + kQuadGlowDrawPadPts;
            }
            return pixel_rect(scene, seen(q.clip_id, turned(padded(rect_of<RectD>(q), pad), q.rotation != 0.0f)), 0.0, 0.0);
        }
        case BatchKind::Shadow: {
            if (index >= scene.shadows.size()) return {};
            const ShadowInstance& sh = scene.shadows[index];
            const RectD r = rect_of<RectD>(sh);
            const RectD cast = padded(RectD{r.x + sh.offset_x, r.y + sh.offset_y, r.w, r.h}, static_cast<double>(sh.blur) * 2.5 + kShadowDrawPadPts);
            return pixel_rect(scene, seen(sh.clip_id, turned(cast, sh.rotation != 0.0f)), 0.0, 0.0);
        }
        case BatchKind::MonoSprite:
            if (index >= scene.mono_sprites.size()) return {};
            return pixel_rect(scene, seen(scene.mono_sprites[index].clip_id, turned(rect_of<RectD>(scene.mono_sprites[index]), scene.mono_sprites[index].rotation != 0.0f)), 0.0, 0.0);
        case BatchKind::PolySprite:
            if (index >= scene.poly_sprites.size()) return {};
            return pixel_rect(scene, seen(scene.poly_sprites[index].clip_id, turned(rect_of<RectD>(scene.poly_sprites[index]), scene.poly_sprites[index].rotation != 0.0f)), 0.0, 0.0);
        case BatchKind::MeshGradient:
            if (index >= scene.mesh_grads.size()) return {};
            return pixel_rect(scene, seen(scene.mesh_grads[index].clip_id, rect_of<RectD>(scene.mesh_grads[index])), 0.0, 0.0);
        case BatchKind::Gradient: {
            if (index >= scene.gradients.size()) return {};
            const GradientInstance& g = scene.gradients[index];
            return pixel_rect(scene, seen(g.clip_id, turned(padded(rect_of<RectD>(g), kQuadDrawPadPts), g.rotation != 0.0f)), 0.0, 0.0);
        }
        case BatchKind::Effect: {
            if (index >= scene.effects.size()) return {};
            const EffectInstance& e = scene.effects[index];
            return pixel_rect(scene, seen(e.clip_id, turned(padded(rect_of<RectD>(e), kQuadDrawPadPts), e.rotation != 0.0f)), 0.0, 0.0);
        }
    }
    return {};
}

// Whether an instance of the batch can draw in the target.
bool FramePlanner::batch_reaches_target(const GlassScene& scene, const DrawBatch& batch) const {
    for (uint32_t k = 0; k < batch.count; ++k) {
        if (instance_bounds(scene, batch.kind, batch.offset + k).any) return true;
    }
    return false;
}

// Fills batch_draws_ for the scene being planned. A batch on screen is settled by its first
// instance that is; only a batch that is wholly off it is looked through to its end.
void FramePlanner::find_batches_that_draw(const GlassScene& scene) {
    batch_draws_.assign(scene.batches.size(), 0);
    for (size_t bi = 0; bi < scene.batches.size(); ++bi) {
        batch_draws_[bi] = batch_reaches_target(scene, scene.batches[bi]) ? 1 : 0;
    }
    find_what_is_hidden(scene);
}

// The pixels that a rounded rectangle in its clips lies over with nothing let through, softened edges
// left out: what is between its left and right sides (`wide`) or its top and its bottom, without the
// strips that have a corner in them.
FramePlanner::PixelRect FramePlanner::opaque_part(const GlassScene& scene, const RectD& r, float radius, float squircle_n, uint32_t clip_id, bool wide) const {
    const double scale = scale_of(scene);
    double x0 = 0.0, y0 = 0.0, x1 = target_.w, y1 = target_.h;
    const auto cut = [&](const RectD& box, float corner, float n) {
        // A squircle leaves its side sooner than a circle does (sd_squircle_corner).
        const double side = std::max(0.0, static_cast<double>(corner)) * (n > 2.1f ? 1.5286649466 : 1.0);
        const double in_x = wide ? 0.0 : side, in_y = wide ? side : 0.0;
        // An edge is softened over a pixel, except where it lies on or beyond that of the target.
        const auto low = [&](double at, double in) { return at * scale <= 0.0 && in == 0.0 ? 0.0 : std::ceil((at + in) * scale + 1.0); };
        const auto high = [&](double at, double in, double most) { return at * scale >= most && in == 0.0 ? most : std::floor((at - in) * scale - 1.0); };
        x0 = std::max(x0, low(box.x, in_x));
        y0 = std::max(y0, low(box.y, in_y));
        x1 = std::min(x1, high(box.x + box.w, in_x, target_.w));
        y1 = std::min(y1, high(box.y + box.h, in_y, target_.h));
    };
    cut(r, radius, squircle_n);
    for (uint32_t id = clip_id; id != 0u; id = scene.clips[id].parent) {
        if (id >= scene.clips.size()) return {};
        const ClipRect& clip = scene.clips[id];
        if (clip.plane != 0u || clip.rotation != 0.0f) return {};
        // Where a clip fades, it lets what is behind through.
        const RectD whole{static_cast<double>(clip.x) + clip.fade_left, static_cast<double>(clip.y) + clip.fade_top,
                          static_cast<double>(clip.w) - clip.fade_left - clip.fade_right, static_cast<double>(clip.h) - clip.fade_top - clip.fade_bottom};
        cut(rect_of<RectD>(clip), clip.radius, clip.squircle_n);
        cut(whole, 0.0f, clip.squircle_n);
    }
    if (!(x1 > x0 && y1 > y0)) return {};
    return {static_cast<uint32_t>(x0), static_cast<uint32_t>(y0), static_cast<uint32_t>(x1), static_cast<uint32_t>(y1), true};
}

// Adds what a batch lies over with nothing let through to covers_: plain fills and gradients of colours that are all opaque.
void FramePlanner::add_covers(const GlassScene& scene, size_t batch_index) {
    const DrawBatch& b = scene.batches[batch_index];
    if (b.group != 0) return;
    const auto add = [&](const auto& i, float squircle_n) {
        for (const bool wide : {true, false}) {
            const PixelRect rect = opaque_part(scene, rect_of<RectD>(i), i.radius, squircle_n, i.clip_id, wide);
            // A small one hides little, and each costs a look at every instance before it.
            if (pixels_area(rect) * 16u < static_cast<uint64_t>(target_.w) * target_.h) continue;
            // One under another adds only what no capture between the two shows.
            const bool adds = std::none_of(covers_.begin(), covers_.end(), [&](const Cover& over) {
                return pixels_contain(over.rect, rect) && std::none_of(capture_reads_.begin(), capture_reads_.end(), [&](const CaptureRead& read) {
                    return batch_index < read.batch && read.batch <= over.batch;
                });
            });
            if (adds) covers_.push_back({rect, batch_index});
        }
    };
    if (b.kind == BatchKind::Quad) {
        for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.quads.size(); ++k) {
            const QuadInstance& q = scene.quads[k];
            if (q.fill_a >= 1.0f && q.fill2_a >= 1.0f && q.edge_width <= 0.0f && q.rotation == 0.0f && is_plain_fill(q)) add(q, q.squircle_n);
        }
    } else if (b.kind == BatchKind::Gradient) {
        for (size_t k = b.offset; k < static_cast<size_t>(b.offset) + b.count && k < scene.gradients.size(); ++k) {
            const GradientInstance& g = scene.gradients[k];
            if (g.opacity < 1.0f || g.rotation != 0.0f || g.stroke_width > 0.0f || (g.flags & kGradientMaskedBit) != 0u) continue;
            const uint32_t stops = std::max(1u, (g.flags >> kGradientStopsShift) & kGradientStopsMask);
            bool opaque = true;
            for (uint32_t s = 0; s < stops && s < std::size(g.stops); ++s) opaque = opaque && g.stops[s][3] >= 1.0f;
            if (opaque) add(g, g.squircle_n);
        }
    }
}

// Finds what of the Background and the Content layer is never seen because something opaque that is drawn later
// in the same layer lies over it, as the page behind a sheet does, and takes the batches that are hidden whole
// out of batch_draws_. (A layer is kept, whatever lies over it in the next one.)
// What only a capture shows, in a glass that is itself seen, is not hidden, unless the cover is in the capture too.
void FramePlanner::find_what_is_hidden(const GlassScene& scene) {
    hidden_.clear();
    covers_.clear();
    capture_reads_.clear();
    uint8_t highest = 0;
    size_t instances = 0;
    hidden_first_.resize(scene.batches.size());
    for (size_t bi = 0; bi < scene.batches.size(); ++bi) {
        const DrawBatch& b = scene.batches[bi];
        hidden_first_[bi] = static_cast<uint32_t>(instances);
        instances += b.count;
        if (b.count == 0) continue;
        // With layers that are not drawn one after the other, a capture has what is not looked at here.
        if (static_cast<uint8_t>(b.layer) < highest) return;
        highest = static_cast<uint8_t>(b.layer);
    }
    // From the last one back, so that all that lies over an instance is known when it is reached.
    const double reach = capture_reach_px(down_only_pyramid_, wide_blur_);
    CompositorLayer layer = CompositorLayer::Content;
    for (size_t bi = scene.batches.size(); bi-- > 0;) {
        const DrawBatch& b = scene.batches[bi];
        if (b.layer == CompositorLayer::Overlay || b.count == 0 || !batch_draws_[bi]) continue;
        if (b.layer != layer) {
            layer = b.layer;
            covers_.clear();
            capture_reads_.clear();
        }
        if (!covers_.empty() && b.group == 0) {
            bool seen = false;
            for (uint32_t k = 0; k < b.count; ++k) {
                const PixelRect bounds = instance_bounds(scene, b.kind, b.offset + k);
                const bool hides = !bounds.any || std::any_of(covers_.begin(), covers_.end(), [&](const Cover& cover) {
                    return pixels_contain(cover.rect, bounds) && std::none_of(capture_reads_.begin(), capture_reads_.end(), [&](const CaptureRead& read) {
                        return bi < read.batch && read.batch <= cover.batch && pixels_intersect(read.rect, bounds);
                    });
                });
                if (!hides) {
                    seen = true;
                    continue;
                }
                if (hidden_.empty()) hidden_.assign(instances, 0);
                hidden_[hidden_first_[bi] + k] = 1;
            }
            if (!seen) batch_draws_[bi] = 0;
        }
        if (batch_draws_[bi]) add_covers(scene, bi);
        // Where a content glass, and what is drawn up to its foreground, reads the capture that is taken for
        // it if it lies on something; any glass of the background; and a blur of the content (draw_in_order).
        const bool in_content = layer == CompositorLayer::Content;
        if (b.kind == BatchKind::GlassBg && b.offset < scene.glasses.size() && !(in_content && is_nested(scene.glasses[b.offset]))) {
            for (const PixelRect& rect : backdrop_read_region(scene, bi, in_content ? overlap_span_end(scene, bi) : bi + 1, layer)) {
                capture_reads_.push_back({bi, spread(rect, reach)});
            }
        } else if (b.kind == BatchKind::VariableBlur && in_content && scene.color_model == ColorModel::Display && batch_draws_[bi]) {
            for (const PixelRect& rect : backdrop_read_region(scene, bi, bi + 1, layer)) capture_reads_.push_back({bi, spread(rect, reach)});
        }
    }
}

// Whether a layer has anything that draws among batches [first, end).
bool FramePlanner::layer_draws(const GlassScene& scene, size_t first, size_t end, CompositorLayer layer) const {
    for (size_t bi = first; bi < end && bi < scene.batches.size(); ++bi) {
        if (scene.batches[bi].layer == layer && batch_draws_[bi]) return true;
    }
    return false;
}

// A wallpaper: one mesh gradient of the Background layer over the whole screen, without rounded
// corners. It has no detail that a quarter of the resolution loses.
bool FramePlanner::is_quarter_res_wallpaper(const GlassScene& scene, const DrawBatch& batch) const {
    if (batch.layer != CompositorLayer::Background || batch.kind != BatchKind::MeshGradient || batch.count != 1 || batch.group != 0 ||
        batch.offset >= scene.mesh_grads.size()) {
        return false;
    }
    const MeshGradientInstance& mg = scene.mesh_grads[batch.offset];
    return mg.x <= 0.5f && mg.y <= 0.5f && mg.w >= scene.viewport_w - 0.5f && mg.h >= scene.viewport_h - 0.5f && mg.radius <= 0.5f;
}

// Whether a glass of this Content batch lies over something drawn before it that it has to show and
// the background does not have: a content glass or an effect, and in a scene of ColorModel::Display
// whatever there is.
bool FramePlanner::overlaps_content_seen_through_glass(const GlassScene& scene, size_t batch_index) const {
    const DrawBatch& batch = scene.batches[batch_index];
    const size_t glasses_end = std::min(scene.glasses.size(), static_cast<size_t>(batch.offset) + batch.count);
    for (size_t k = batch.offset; k < glasses_end; ++k) {
        const Footprint seen = Footprint::of(scene.clips, scene.glasses[k]);
        for (const Footprint& earlier : seen_through_glass_) {
            if (meet(seen, earlier)) return true;
        }
    }
    return scene.color_model == ColorModel::Display && lies_on_content(scene, batch_index);
}

// Whether something of the Content layer that is drawn before this batch of glasses or variable blurs lies under it.
bool FramePlanner::lies_on_content(const GlassScene& scene, size_t batch_index) const {
    const DrawBatch& batch = scene.batches[batch_index];
    const size_t end = static_cast<size_t>(batch.offset) + batch.count;
    // From the last one down: what lies right under a glass is mostly what was drawn right before it.
    for (size_t bi = batch_index; bi-- > 0;) {
        const DrawBatch& b = scene.batches[bi];
        if (b.layer != CompositorLayer::Content || b.count == 0 || !batch_draws_[bi]) continue;
        for (uint32_t i = 0; i < b.count; ++i) {
            const PixelRect drawn = instance_bounds(scene, b.kind, b.offset + i);
            if (!drawn.any) continue;
            for (size_t k = batch.offset; k < end; ++k) {
                if (pixels_intersect(drawn, instance_bounds(scene, batch.kind, static_cast<uint32_t>(k)))) return true;
            }
        }
    }
    return false;
}

// Keeps where a Content batch is, if it is of what a glass over it has to show: a glass that is not
// nested, or an effect.
void FramePlanner::note_content_seen_through_glass(const GlassScene& scene, const DrawBatch& batch) {
    for (size_t k = batch.offset; k < static_cast<size_t>(batch.offset) + batch.count; ++k) {
        if (batch.kind == BatchKind::GlassBg && k < scene.glasses.size()) {
            seen_through_glass_.push_back(Footprint::of(scene.clips, scene.glasses[k]));
        } else if (batch.kind == BatchKind::Effect && k < scene.effects.size()) {
            const EffectInstance& e = scene.effects[k];
            seen_through_glass_.push_back(Footprint::of(scene.clips, e.clip_id, turned_bounds({e.x, e.y, e.w, e.h}, e.rotation)));
        }
    }
}

// Fills reads_own_capture_: the batches from each content glass that lies over content which it has to
// show, up to its foreground, read a capture of what is beneath it, taken before it is drawn. So does a
// variable blur of a scene of ColorModel::Display that lies on content, by itself, also inside of such a glass.
void FramePlanner::find_own_captures(const GlassScene& scene) {
    reads_own_capture_.assign(scene.batches.size(), 0);
    seen_through_glass_.clear();
    bool over_background = false; // Whether something was drawn over it: until then it is all there is to show.
    for (size_t bi = 0; bi < scene.batches.size(); ++bi) {
        const DrawBatch& b = scene.batches[bi];
        if (b.count == 0) continue;
        if (b.layer == CompositorLayer::Content) {
            const bool separate_glass = b.kind == BatchKind::GlassBg && b.offset < scene.glasses.size() && !is_nested(scene.glasses[b.offset]);
            if (separate_glass && batch_draws_[bi] && over_background && overlaps_content_seen_through_glass(scene, bi)) {
                std::fill_n(reads_own_capture_.begin() + static_cast<ptrdiff_t>(bi), overlap_span_end(scene, bi) - bi, uint8_t{1});
            }
            // One that is not seen shows nothing, and is still what a glass over it lies on.
            if (separate_glass || b.kind == BatchKind::Effect) note_content_seen_through_glass(scene, b);
            if (b.kind == BatchKind::VariableBlur && b.group == 0 && batch_draws_[bi] && over_background && scene.color_model == ColorModel::Display &&
                lies_on_content(scene, bi)) {
                reads_own_capture_[bi] = kBlurReadsOwnCapture;
            }
        }
        over_background = over_background || (b.layer != CompositorLayer::Background && batch_draws_[bi]);
    }
}

// Batches [0, end) in scene order into `target`, whole: the frame of a renderer without retained
// layers when `end` is the scene's last batch, and the Background and Content layers of one
// with them. `background` is the scene's background_hash(). Returns whether the Background
// pyramid holds this scene's background afterwards.
bool FramePlanner::draw_in_order(const GlassScene& scene,
                                 const FramePlanInputs& inputs,
                                 size_t end,
                                 FrameTarget target,
                                 uint64_t background,
                                 const PixelRegion& background_reads) {
    const DrawInto into{target, {}};
    groups_drawn_[0].forget();

    // The wallpaper rarely changes while everything above it animates. When the background is
    // the one whose picture and blur pyramid the renderer still holds, the frame starts from
    // that picture instead of drawing and blurring it again.
    PixelRegion whole;
    add_to(whole, {0, 0, target_.w, target_.h, true});
    const bool reuse_background = holds_background(background, whole);
    // Where the step that clears the target is, when it is the last step so far.
    size_t clear_step = std::numeric_limits<size_t>::max();
    if (reuse_background) {
        FramePlanStep restore = make_step(FrameStepKind::RestoreBackground);
        restore.pyramid = static_cast<uint32_t>(FramePyramid::Background);
        restore.dst = static_cast<uint32_t>(target);
        restore.x1 = target_.w;
        restore.y1 = target_.h;
        steps_.push_back(restore);
    } else {
        held_background_ = 0;
        FramePlanStep clear = make_step(FrameStepKind::ClearScene);
        clear.dst = static_cast<uint32_t>(target);
        clear_step = steps_.size();
        steps_.push_back(clear);
    }

    bool background_captured = reuse_background;
    // Whether anything has been drawn over the background since it was captured or restored.
    // Until then the target is level 0 of the Background pyramid, and a capture of it would be
    // that pyramid again: what would read the capture reads the background instead.
    bool drawn_over_background = false;
    const auto capture_or_background = [&](const PixelRegion& region) {
        if (!drawn_over_background) return FramePyramid::Background;
        capture(FramePyramid::Local, region, target);
        return FramePyramid::Local;
    };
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

    for (size_t bi = 0; bi < end; ++bi) {
        const DrawBatch& b = scene.batches[bi];
        if (bi == overlap_end) overlap_end = scene.batches.size() + 1;
        if (!is_drawn(b)) continue;
        const bool in_overlap_span = overlap_end <= scene.batches.size();

        if ((b.layer == CompositorLayer::Content || b.layer == CompositorLayer::Overlay) && !background_captured && batch_draws_[bi]) {
            // Before the first thing that is drawn over it, as far as the caller says it is read:
            // the whole of a background that is to be kept.
            if (background_reads.any()) {
                capture(FramePyramid::Background, background_reads, target);
                held_background_ = background;
                held_background_region_ = background_reads;
            }
            background_captured = true;
            drawn_over_background = false;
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
            const PixelRegion region = backdrop_read_region(scene, bi, run_end, CompositorLayer::Overlay);
            overlay_backdrop = region.any() ? capture_or_background(region) : FramePyramid::Background;
            overlay_capture_current = true;
        }
        if (b.layer == CompositorLayer::Background && b.kind == BatchKind::GlassBg && batch_draws_[bi]) {
            // Glass that is itself of the background reads what the background is so far. Its
            // foreground, whose batch follows, reads the same capture.
            capture(FramePyramid::Local, backdrop_read_region(scene, bi, bi + 1, CompositorLayer::Background), target);
        }
        FramePyramid backdrop = in_overlap_span
                                    ? FramePyramid::Local
                                    : b.layer == CompositorLayer::Background && (b.kind == BatchKind::GlassBg || b.kind == BatchKind::GlassFg)
                                          ? FramePyramid::Local
                                    : b.layer == CompositorLayer::Overlay ? overlay_backdrop : FramePyramid::Background;

        if (b.kind == BatchKind::GlassBg && b.offset < scene.glasses.size() && b.layer == CompositorLayer::Content &&
            !is_nested(scene.glasses[b.offset])) {
            if (reads_own_capture_[bi]) {
                // This glass lies over one already drawn, or an effect, so it must see that: what has
                // been drawn so far is captured, only where the batches up to this glass's
                // foreground read it, and those batches read the capture instead of the
                // layer's backdrop.
                overlap_end = overlap_span_end(scene, bi);
                capture(FramePyramid::Local, backdrop_read_region(scene, bi, overlap_end, CompositorLayer::Content), target);
                backdrop = FramePyramid::Local;
            }
        }
        if (!batch_draws_[bi]) continue;
        if (reads_own_capture_[bi] == kBlurReadsOwnCapture) {
            // It blurs what has been drawn so far. Inside the span of a glass, what follows reads that too, where it is.
            capture(FramePyramid::Local, backdrop_read_region(scene, bi, bi + 1, CompositorLayer::Content), target);
            backdrop = FramePyramid::Local;
        }
        if (quarter_res_wallpaper_ && clear_step == steps_.size() - 1 && is_quarter_res_wallpaper(scene, b)) {
            // The frame starts from the wallpaper: drawn small and scaled up, in place of the
            // clear and the draw.
            FramePlanStep& start = steps_.back();
            start = make_step(FrameStepKind::DrawBatchQuarterRes);
            start.batch = static_cast<uint32_t>(bi);
            start.src = static_cast<uint32_t>(FrameTarget::Quarter);
            start.dst = static_cast<uint32_t>(target);
            continue;
        }
        const bool drawn = b.group != 0 ? draw_grouped(scene, bi, end, 0, into)
                                        : draw_batch(scene, static_cast<uint32_t>(bi), backdrop, into);
        if (drawn) drawn_over_background = true;
    }
    return background_captured;
}

const std::vector<FramePlanStep>& FramePlanner::plan(const GlassScene& scene, const FramePlanInputs& inputs) {
    steps_.clear();
    target_ = target_size(scene);
    // What was kept from a frame planned for a renderer that does things another way is not
    // what this frame would have left: another blur chain, a background at another resolution,
    // quads from another pipeline.
    const bool levels_are_targets = inputs.down_only_pyramid && inputs.pyramid_levels_are_targets;
    const bool wide_blur = std::any_of(scene.glasses.begin(), scene.glasses.end(),
                                       [](const GlassInstance& g) { return g.blur_lod > kUsualBlurLod; });
    // A capture without the fourth level is none for a glass that reads it.
    if ((wide_blur && !wide_blur_) || inputs.down_only_pyramid != down_only_pyramid_ || inputs.simple_quad_pipeline != simple_quad_pipeline_ ||
        inputs.quarter_res_wallpaper != quarter_res_wallpaper_ || levels_are_targets != pyramid_levels_are_targets_) {
        held_background_ = 0;
        forget_layers();
    }
    wide_blur_ = wide_blur;
    down_only_pyramid_ = inputs.down_only_pyramid;
    simple_quad_pipeline_ = inputs.simple_quad_pipeline;
    quarter_res_wallpaper_ = inputs.quarter_res_wallpaper;
    pyramid_levels_are_targets_ = levels_are_targets;
    damage_tile_px_ = inputs.damage_tile_px;
    find_batches_that_draw(scene);
    find_own_captures(scene);
    if (inputs.lost & kFrameLostPyramids) {
        held_background_ = 0;
        // The kept layers go with the pyramids: they are redrawn from the Background pyramid
        // and the overlay reads the Local one.
        forget_layers();
    }
    if (inputs.lost & kFrameLostLayers) forget_layers();
    if (inputs.lost & kFrameLostJfaFields) jfa_fields_.clear();
    for (JfaField& field : jfa_fields_) field.used = false;
    jfa_spill_ = false;
    damage_comparisons_ = 0;

    if (inputs.retained_layers) {
        // Layers can be kept apart only when each is drawn wholly before the next.
        size_t overlay_first = scene.batches.size();
        uint8_t highest = static_cast<uint8_t>(CompositorLayer::Background);
        bool in_order = true;
        for (size_t bi = 0; bi < scene.batches.size(); ++bi) {
            const DrawBatch& b = scene.batches[bi];
            if (!is_drawn_batch(b)) continue;
            const uint8_t layer = static_cast<uint8_t>(b.layer);
            if (layer < highest) in_order = false;
            highest = std::max(highest, layer);
            if (b.layer == CompositorLayer::Overlay && overlay_first == scene.batches.size()) overlay_first = bi;
        }
        if (in_order) {
            plan_retained(scene, inputs, overlay_first);
            return steps_;
        }
    }

    // Whole, into the scene target. Nothing of this frame is kept but the background.
    forget_layers();
    PixelRegion whole;
    add_to(whole, {0, 0, target_.w, target_.h, true});
    draw_in_order(scene, inputs, scene.batches.size(), FrameTarget::Scene, scene.background_hash(), whole);
    steps_.push_back(make_step(FrameStepKind::Present));
    return steps_;
}

// ---------------------------------------------------------------------------------------------
// Retained layers (see the class comment in frame_plan.hpp).
// ---------------------------------------------------------------------------------------------

bool FramePlanner::quad_batch_is_simple(const GlassScene& scene, const DrawBatch& batch) {
    for (uint32_t k = 0; k < batch.count && (batch.offset + k) < scene.quads.size(); ++k) {
        const QuadInstance& q = scene.quads[batch.offset + k];
        const float dr = q.fill_r - q.fill2_r, dg = q.fill_g - q.fill2_g, db = q.fill_b - q.fill2_b, da = q.fill_a - q.fill2_a;
        if (!is_plain_fill(q) || (dr * dr + dg * dg + db * db + da * da) > 1e-4f) return false;
    }
    return true;
}

void FramePlanner::forget_layers() {
    content_held_ = false;
    content_background_ = 0;
    held_content_ = 0;
    content_items_.clear();
    background_items_.clear();
    items_known_ = false;
    drawn_through_ = false;
    composite_held_ = false;
    held_overlay_ = 0;
    overlay_items_.clear();
    local_capture_ = {};
    shown_ = FrameTarget::Scene;
}

// The pixels of the target a rectangle in points, grown by a pad on each side, can cover, and
// one more all round; none when that is off screen.
FramePlanner::PixelRect FramePlanner::pixel_rect(const GlassScene& scene, const RectD& r, double pad_x, double pad_y) const {
    const double scale = scale_of(scene);
    // A size below zero is a rectangle all the same, the other way round.
    const double left = std::min(r.x, r.x + r.w), right = std::max(r.x, r.x + r.w);
    const double top = std::min(r.y, r.y + r.h), bottom = std::max(r.y, r.y + r.h);
    const double x0 = std::floor((left - pad_x) * scale) - 1.0, y0 = std::floor((top - pad_y) * scale) - 1.0;
    const double x1 = std::ceil((right + pad_x) * scale) + 1.0, y1 = std::ceil((bottom + pad_y) * scale) + 1.0;
    const double w = static_cast<double>(target_.w), h = static_cast<double>(target_.h);
    PixelRect px;
    // A rectangle that is not a number may be anywhere.
    if (!(std::isfinite(x0) && std::isfinite(y0) && std::isfinite(x1) && std::isfinite(y1))) return {0, 0, target_.w, target_.h, true};
    if (!(x1 > 0.0 && y1 > 0.0 && x0 < w && y0 < h && x1 > x0 && y1 > y0)) return px;
    px.x0 = static_cast<uint32_t>(std::max(0.0, x0));
    px.y0 = static_cast<uint32_t>(std::max(0.0, y0));
    px.x1 = static_cast<uint32_t>(std::min(w, x1));
    px.y1 = static_cast<uint32_t>(std::min(h, y1));
    px.any = true;
    return px;
}

// What batches [first, end) of `layer` draw, in paint order.
void FramePlanner::collect_items(const GlassScene& scene,
                                 size_t first,
                                 size_t end,
                                 CompositorLayer layer,
                                 std::vector<LayerItem>& items) const {
    // What an instance of a group shares with the others of its run: how the groups in it look and
    // which of its batches are in them, by which a run is also told from the two it falls into when
    // something comes between.
    uint64_t run_key = 0;
    size_t run_end = 0;
    for (size_t bi = first; bi < end && bi < scene.batches.size(); ++bi) {
        const DrawBatch& b = scene.batches[bi];
        if (b.layer != layer || !is_drawn_batch(b)) continue;
        LayerItem item;
        item.batch = static_cast<uint32_t>(bi);
        if (b.group != 0 && bi >= run_end) {
            run_end = group_run_end(scene, bi, scene.batches.size(), 0);
            run_key = 0;
            for (size_t k = bi; k < run_end; ++k) {
                run_key = mix_key(run_key, scene.batches[k].count);
                run_key = mix_key(run_key, scene.group_hash(static_cast<uint32_t>(k)));
            }
        }
        const auto reads_around = [&](const auto& instances, uint32_t k, double pad) {
            return pixel_rect(scene, rect_of<RectD>(instances[k]), pad, pad);
        };
        if (b.kind == BatchKind::GlassBg || b.kind == BatchKind::GlassFg) {
            // One item: the variant the batch is drawn with is chosen from all its glasses.
            item.key = mix_key(static_cast<uint64_t>(b.kind), b.count);
            for (uint32_t k = b.offset; k < b.offset + b.count && k < scene.glasses.size(); ++k) {
                item.key = mix_key(item.key, scene.instance_hash(b.kind, k));
                if (is_hidden(bi, k - b.offset)) continue;
                pixels_add(item.bounds, instance_bounds(scene, b.kind, k));
                const double pad = backdrop_read_pad(scene.glasses[k]);
                pixels_add(item.reads, pixel_rect(scene, seen_rect<RectD>(scene, scene.glasses[k]), pad, pad));
            }
            items.push_back(item);
            continue;
        }
        // The pipeline a quad batch is drawn with is chosen from all its quads: when it changes,
        // every quad of the batch is drawn again.
        const bool simple = b.kind == BatchKind::Quad && simple_quad_pipeline_ && quad_batch_is_simple(scene, b);
        for (uint32_t k = b.offset; k < b.offset + b.count && k < instance_count(scene, b.kind); ++k) {
            item.key = mix_key(scene.instance_hash(b.kind, k), static_cast<uint64_t>(b.kind));
            if (b.group != 0) item.key = mix_key(item.key, run_key);
            item.changes_always = false;
            item.bounds = {};
            item.reads = {};
            if (is_hidden(bi, k - b.offset)) {
                // Nothing of it is seen, whatever it is drawn from. Where it comes into sight, what lay
                // over it went away.
                items.push_back(item);
                continue;
            }
            item.bounds = spread(instance_bounds(scene, b.kind, k), groups_spread(scene, b.group));
            switch (b.kind) {
                case BatchKind::JfaGlass:
                    item.reads = reads_around(scene.jfa_glasses, k, backdrop_read_pad(scene.jfa_glasses[k]));
                    break;
                case BatchKind::VariableBlur:
                    item.reads = pixel_rect(scene, seen_rect<RectD>(scene, scene.var_blurs[k]), kBackdropReadPadPts, kBackdropReadPadPts);
                    break;
                case BatchKind::Quad:
                    item.key = mix_key(item.key, simple ? 1u : 2u);
                    break;
                case BatchKind::MonoSprite:
                    if (scene.mono_sprites[k].vibrancy != kSpriteVibrancyNone) item.reads = item.bounds;
                    break;
                case BatchKind::PolySprite:
                    item.key = mix_key(item.key, b.texture_id);
                    // The picture of an external texture changes without the scene saying so.
                    item.changes_always = b.texture_id != 0;
                    break;
                default:
                    break;
            }
            items.push_back(item);
        }
    }
}

// Where a layer drawn from `now` can differ from the same layer drawn from `before`: where an
// item that is not in both, or that always changes, can draw. An item left out of the damage
// is drawn from the same thing and lies in the same order among the other items left out,
// which is what makes a pixel outside the damage the same as before. False when the two are the
// same item for item, so that nothing here accounts for a change.
bool FramePlanner::diff_items(const std::vector<LayerItem>& before, const std::vector<LayerItem>& now, std::vector<PixelRect>& damage) {
    const auto add = [&damage](const LayerItem& item) {
        if (item.bounds.any) damage.push_back(item.bounds);
    };
    if (before.size() == now.size()) {
        // Item for item: the usual case, a few instances that changed in place.
        bool differ = false;
        for (size_t i = 0; i < now.size(); ++i) {
            if (before[i].key == now[i].key && !now[i].changes_always && !before[i].changes_always) continue;
            differ = true;
            add(before[i]);
            add(now[i]);
        }
        return differ;
    }
    // Items came or went: everything between the items the two have in common at the start
    // and those they have in common at the end.
    size_t head = 0;
    while (head < before.size() && head < now.size() && before[head].key == now[head].key) ++head;
    size_t tail = 0;
    while (tail < before.size() - head && tail < now.size() - head &&
           before[before.size() - 1 - tail].key == now[now.size() - 1 - tail].key) {
        ++tail;
    }
    for (size_t i = 0; i < before.size(); ++i) {
        if (i >= head && i < before.size() - tail) add(before[i]);
    }
    for (size_t i = 0; i < now.size(); ++i) {
        if ((i >= head && i < now.size() - tail) || now[i].changes_always) add(now[i]);
    }
    return true;
}

// Makes `damage` at most kMaxDamageRects rectangles that do not come near each other. False
// when they cover so much of the target that it is redrawn whole instead.
bool FramePlanner::merge_damage(const GlassScene& scene, std::vector<PixelRect>& damage) {
    damage.erase(std::remove_if(damage.begin(), damage.end(), [](const PixelRect& r) { return !r.any; }), damage.end());
    if (damage.size() > kMaxDamageRectsToMerge) {
        // One pass: each rectangle goes to the cell its centre is in. What comes out covers
        // what went in, and is few enough to merge pair by pair.
        damage_cells_.assign(kMaxDamageRectsToMerge, PixelRect{});
        for (const PixelRect& r : damage) {
            const size_t cx = std::min<uint64_t>(kDamageGridSide - 1, (static_cast<uint64_t>(r.x0) + r.x1) / 2 * kDamageGridSide / target_.w);
            const size_t cy = std::min<uint64_t>(kDamageGridSide - 1, (static_cast<uint64_t>(r.y0) + r.y1) / 2 * kDamageGridSide / target_.h);
            pixels_add(damage_cells_[cy * kDamageGridSide + cx], r);
        }
        damage.clear();
        for (const PixelRect& cell : damage_cells_) {
            if (cell.any) damage.push_back(cell);
        }
    }
    if (damage_tile_px_ > 1) {
        // Out to whole tiles (FramePlanInputs::damage_tile_px). Rectangles of whole tiles stay so
        // when they are merged.
        const uint32_t tile = damage_tile_px_;
        for (PixelRect& r : damage) {
            r.x0 -= r.x0 % tile;
            r.y0 -= r.y0 % tile;
            r.x1 = static_cast<uint32_t>(std::min<uint64_t>(target_.w, (static_cast<uint64_t>(r.x1) + tile - 1) / tile * tile));
            r.y1 = static_cast<uint32_t>(std::min<uint64_t>(target_.h, (static_cast<uint64_t>(r.y1) + tile - 1) / tile * tile));
        }
    }
    const uint32_t gap = static_cast<uint32_t>(std::ceil(kDamageMergeGapPts * scale_of(scene)));
    const auto near = [gap, this](const PixelRect& a, const PixelRect& b) {
        ++damage_comparisons_;
        return a.x0 < b.x1 + gap && b.x0 < a.x1 + gap && a.y0 < b.y1 + gap && b.y0 < a.y1 + gap;
    };
    const auto merge = [&damage](size_t i, size_t j) {
        pixels_add(damage[i], damage[j]);
        damage.erase(damage.begin() + static_cast<ptrdiff_t>(j));
    };
    for (;;) {
        bool merged = false;
        for (size_t i = 0; i < damage.size() && !merged; ++i) {
            for (size_t j = i + 1; j < damage.size(); ++j) {
                if (near(damage[i], damage[j])) {
                    merge(i, j);
                    merged = true;
                    break;
                }
            }
        }
        if (merged) continue;
        if (damage.size() <= kMaxDamageRects) break;
        // Too many: the two whose union adds the least.
        size_t best_i = 0, best_j = 1;
        uint64_t best_cost = std::numeric_limits<uint64_t>::max();
        for (size_t i = 0; i < damage.size(); ++i) {
            for (size_t j = i + 1; j < damage.size(); ++j) {
                PixelRect sum = damage[i];
                pixels_add(sum, damage[j]);
                ++damage_comparisons_;
                const uint64_t cost = pixels_area(sum) - std::min(pixels_area(sum), pixels_area(damage[i]) + pixels_area(damage[j]));
                if (cost < best_cost) {
                    best_cost = cost;
                    best_i = i;
                    best_j = j;
                }
            }
        }
        merge(best_i, best_j);
    }
    uint64_t area = 0;
    for (const PixelRect& r : damage) area += pixels_area(r);
    return area * 4u < static_cast<uint64_t>(target_.w) * target_.h * 3u;
}

// Every batch of `layer` in [first, end) that can draw inside `into.rect`, held to it. `items`
// are those of the same batches.
void FramePlanner::redraw(const GlassScene& scene,
                          const std::vector<LayerItem>& items,
                          size_t first,
                          size_t end,
                          CompositorLayer layer,
                          FramePyramid backdrop,
                          const DrawInto& into) {
    groups_drawn_[0].forget();
    size_t next = 0;
    for (size_t bi = first; bi < end && bi < scene.batches.size(); ++bi) {
        const DrawBatch& b = scene.batches[bi];
        if (b.layer != layer || !is_drawn_batch(b)) continue;
        bool reaches = false;
        while (next < items.size() && items[next].batch < bi) ++next;
        for (; next < items.size() && items[next].batch == bi; ++next) {
            if (pixels_intersect(items[next].bounds, into.rect)) reaches = true;
        }
        if (!reaches) continue;
        if (b.group != 0) {
            draw_grouped(scene, bi, std::min(end, scene.batches.size()), 0, into);
        } else {
            draw_batch(scene, static_cast<uint32_t>(bi), backdrop, into);
        }
    }
}

// Whether the Background pyramid is a capture of this background everywhere in `region`.
bool FramePlanner::holds_background(uint64_t background, const PixelRegion& region) const {
    return background != 0 && held_background_ == background && held_background_region_.contains(region);
}

// Where the Background pyramid is read: by the Content layer, or by the overlay when nothing of
// the Content layer is drawn between the two.
FramePlanner::PixelRegion FramePlanner::background_read_region(const GlassScene& scene, size_t overlay_first) const {
    if (layer_draws(scene, 0, overlay_first, CompositorLayer::Content)) {
        return backdrop_read_region(scene, 0, overlay_first, CompositorLayer::Content, true);
    }
    return backdrop_read_region(scene, overlay_first, scene.batches.size(), CompositorLayer::Overlay);
}

// The last batch of the Background layer with an instance that hides everything beneath it in
// `rect`: an opaque fill or a wallpaper, unclipped, with no edge in the rectangle.
bool FramePlanner::background_cover(const GlassScene& scene, const PixelRect& rect, size_t end, size_t& batch) const {
    const double scale = scale_of(scene);
    // An edge is softened over a pixel, except where it lies on or beyond that of the target.
    const auto covers = [&](const auto& i) {
        const double x0 = i.x * scale, y0 = i.y * scale, x1 = (static_cast<double>(i.x) + i.w) * scale, y1 = (static_cast<double>(i.y) + i.h) * scale;
        return i.clip_id == 0u && (x0 <= 0.0 || x0 + 1.0 <= rect.x0) && (y0 <= 0.0 || y0 + 1.0 <= rect.y0) &&
               (x1 >= target_.w || x1 - 1.0 >= rect.x1) && (y1 >= target_.h || y1 - 1.0 >= rect.y1);
    };
    for (size_t bi = end; bi-- > 0;) {
        const DrawBatch& b = scene.batches[bi];
        if (b.layer != CompositorLayer::Background || b.group != 0 || !batch_draws_[bi]) continue;
        for (uint32_t k = 0; k < b.count; ++k) {
            bool hides = false;
            if (b.kind == BatchKind::Quad && b.offset + k < scene.quads.size()) {
                const QuadInstance& q = scene.quads[b.offset + k];
                hides = q.fill_a >= 1.0f && q.fill2_a >= 1.0f && q.radius <= 0.0f && q.edge_width <= 0.0f && covers(q) && is_plain_fill(q);
            } else if (b.kind == BatchKind::MeshGradient && b.offset + k < scene.mesh_grads.size()) {
                const MeshGradientInstance& m = scene.mesh_grads[b.offset + k];
                hides = m.radius <= 0.0f && covers(m);
            }
            if (hides) {
                batch = bi;
                return true;
            }
        }
    }
    return false;
}

// Brings the Content target from the scene planned last to this one, whose Background layer
// changed inside background_damage_ (nowhere, perhaps) and is not in the pyramid to start from.
// content_damage_ has where the Content layer changed, and gets everything that is drawn again.
// False, with nothing planned, when it has to be drawn whole.
bool FramePlanner::redraw_background_in_part(const GlassScene& scene, size_t overlay_first, uint64_t background) {
    for (size_t bi = 0; bi < overlay_first; ++bi) {
        const DrawBatch& b = scene.batches[bi];
        if (b.layer != CompositorLayer::Background || !batch_draws_[bi]) continue;
        // A glass of the background reads what is under it from a capture of its own.
        if (b.kind == BatchKind::GlassBg || b.kind == BatchKind::GlassFg) return false;
        // Drawn small, it is not what it would be inside a rectangle.
        if (quarter_res_wallpaper_ && is_quarter_res_wallpaper(scene, b)) return false;
    }
    const uint32_t reach = capture_reach_px(down_only_pyramid_, wide_blur_);
    const PixelRegion reads = background_read_region(scene, overlay_first);
    // (The pyramid still holds the background of the scene planned last, if it held that.)
    PixelRect stale;
    for (const PixelRect& rect : background_damage_) pixels_add(stale, spread(rect, reach));
    const bool holds_last = held_background_ != 0 && held_background_ == content_background_;
    const PixelRegion again = to_capture(reads, holds_last ? held_background_region_ : PixelRegion{}, stale);
    content_damage_.insert(content_damage_.end(), background_damage_.begin(), background_damage_.end());
    if (again.any() && layer_draws(scene, 0, overlay_first, CompositorLayer::Content)) {
        // The capture is taken from the target the content is in: it has to be the background
        // alone as far as the blur reads. And what reads the capture shows the change.
        for (const PixelRect& rect : again) content_damage_.push_back(spread(rect, reach));
        for (const LayerItem& item : items_scratch_) {
            const bool shows = std::any_of(again.begin(), again.end(), [&](const PixelRect& r) { return pixels_intersect(item.reads, r); });
            if (item.bounds.any && shows) content_damage_.push_back(item.bounds);
        }
    }
    if (!merge_damage(scene, content_damage_)) return false;
    size_t cover = 0;
    for (const PixelRect& rect : content_damage_) {
        if (!background_cover(scene, rect, overlay_first, cover)) return false;
    }

    for (const PixelRect& rect : content_damage_) {
        background_cover(scene, rect, overlay_first, cover);
        redraw(scene, background_items_, cover, overlay_first, CompositorLayer::Background, FramePyramid::Background,
               {FrameTarget::Content, rect});
    }
    capture(FramePyramid::Background, again, FrameTarget::Content);
    held_background_ = reads.any() ? background : 0;
    held_background_region_ = reads;
    for (const PixelRect& rect : content_damage_) {
        redraw(scene, items_scratch_, 0, overlay_first, CompositorLayer::Content, FramePyramid::Background, {FrameTarget::Content, rect});
    }
    return true;
}

// The frame of a renderer with retained layers, for a scene whose layers are in order: batches
// [0, overlay_first) are its Background and Content layers and the rest its Overlay layer.
void FramePlanner::plan_retained(const GlassScene& scene, const FramePlanInputs& inputs, size_t overlay_first) {
    const size_t batch_count = scene.batches.size();
    // A target of another size is another target.
    if (layers_target_.w != target_.w || layers_target_.h != target_.h) forget_layers();
    layers_target_ = target_;

    const PixelRect whole{0, 0, target_.w, target_.h, true};
    PixelRegion all;
    add_to(all, whole);
    const uint64_t background = scene.background_hash();
    const uint64_t content = scene.content_layer_hash();
    const auto step_with_rect = [this](FrameStepKind kind, const PixelRect& rect) -> FramePlanStep& {
        steps_.push_back(make_step(kind));
        set_rect(steps_.back(), rect);
        return steps_.back();
    };

    const bool background_same = items_known_ && background != 0 && content_background_ == background;
    const bool content_same = background_same && content != 0 && held_content_ == content;
    if (drawn_through_) {
        const uint64_t overlay = scene.overlay_layer_hash();
        if (content_same && overlay != 0 && held_overlay_ == overlay) {
            // The very scene the target holds, all of it.
            FramePlanStep present = make_step(FrameStepKind::Present);
            present.src = static_cast<uint32_t>(FrameTarget::Content);
            steps_.push_back(present);
            return;
        }
        drawn_through_ = false;
        held_overlay_ = 0;
    }

    // The Content target: the Background and Content layers.
    const bool content_changed = !(content_held_ && content_same);
    bool content_whole = false;
    // Whether the overlay is drawn into it too.
    bool through = false;
    content_damage_.clear();
    if (content_changed) {
        items_scratch_.clear();
        collect_items(scene, 0, overlay_first, CompositorLayer::Content, items_scratch_);
        // Where the scene differs from the one planned last, in each of the two layers; only
        // when the items account for it. They may all be off screen.
        background_damage_.clear();
        bool accounted = items_known_ && background != 0;
        if (!background_same) {
            background_items_scratch_.clear();
            collect_items(scene, 0, overlay_first, CompositorLayer::Background, background_items_scratch_);
            accounted = accounted && content_background_ != 0 && diff_items(background_items_, background_items_scratch_, background_damage_);
            background_items_.swap(background_items_scratch_);
        }
        if (accounted && !(content != 0 && held_content_ == content)) {
            accounted = diff_items(content_items_, items_scratch_, content_damage_);
        }
        if (accounted) {
            // Most of what is shown moves on from frame to frame.
            background_damage_.erase(std::remove_if(background_damage_.begin(), background_damage_.end(), [](const PixelRect& r) { return !r.any; }),
                                     background_damage_.end());
            if (!background_damage_.empty()) through = !merge_damage(scene, background_damage_);
            if (!through) through = !merge_damage(scene, content_damage_);
        }
        bool in_part = accounted && !through && content_held_ && 
                       std::none_of(reads_own_capture_.begin(), reads_own_capture_.end(), [](uint8_t own) { return own != 0; });
        if (in_part) {
            const bool holds_all = holds_background(background, background_read_region(scene, overlay_first)) &&
                                   std::all_of(content_damage_.begin(), content_damage_.end(), [this](const PixelRect& r) { return held_background_region_.contains(r); });
            if (background_same && holds_all) {
                for (const PixelRect& rect : content_damage_) {
                    FramePlanStep& restore = step_with_rect(FrameStepKind::RestoreBackground, rect);
                    restore.pyramid = static_cast<uint32_t>(FramePyramid::Background);
                    restore.dst = static_cast<uint32_t>(FrameTarget::Content);
                    redraw(scene, items_scratch_, 0, overlay_first, CompositorLayer::Content, FramePyramid::Background,
                           {FrameTarget::Content, rect});
                }
            } else {
                in_part = redraw_background_in_part(scene, overlay_first, background);
            }
        }
        if (!in_part) {
            content_whole = true;
            content_damage_.assign(1, whole);
            // A background seen for the first time is captured whole, to be kept. One that has
            // just changed may change again: what is read of it now is enough.
            const bool changes = accounted && !background_same;
            draw_in_order(scene, inputs, overlay_first, FrameTarget::Content, background,
                          changes ? background_read_region(scene, overlay_first) : all);
        }
        through = through && overlay_first < batch_count;
        content_items_.swap(items_scratch_);
        items_known_ = true;
        content_held_ = !through;
        content_background_ = background;
        held_content_ = content;
    }

    // What is presented, and where it differs from what the plan before presented.
    FrameTarget shown = FrameTarget::Content;
    const std::vector<PixelRect>* damage = &content_damage_;
    bool damage_whole = content_whole;

    // The overlay is the first thing to read the background when nothing of the Content layer is
    // drawn, and the Content target is then the background.
    const bool content_draws = layer_draws(scene, 0, overlay_first, CompositorLayer::Content);
    if (overlay_first < batch_count && !content_draws) {
        const PixelRegion needed = backdrop_read_region(scene, overlay_first, batch_count, CompositorLayer::Overlay);
        const PixelRegion reads = through ? needed : all;
        if (reads.any() && !(held_background_ != 0 && holds_background(background, needed))) {
            capture(FramePyramid::Background, reads, FrameTarget::Content);
            held_background_ = background;
            held_background_region_ = reads;
        }
    }

    if (overlay_first >= batch_count) {
        // No overlay: the content is the frame.
        if (content_changed) local_capture_ = {};
        composite_held_ = false;
        held_overlay_ = 0;
        overlay_items_.clear();
    } else if (through) {
        items_scratch_.clear();
        collect_items(scene, overlay_first, batch_count, CompositorLayer::Overlay, items_scratch_);
        FramePyramid backdrop = FramePyramid::Background;
        const PixelRegion reads = content_draws ? backdrop_read_region(scene, overlay_first, batch_count, CompositorLayer::Overlay) : PixelRegion{};
        if (reads.any()) {
            backdrop = FramePyramid::Local;
            capture(FramePyramid::Local, reads, FrameTarget::Content);
        }
        PixelRect reach_of_overlay;
        for (const LayerItem& item : items_scratch_) pixels_add(reach_of_overlay, item.bounds);
        if (reach_of_overlay.any) {
            redraw(scene, items_scratch_, overlay_first, batch_count, CompositorLayer::Overlay, backdrop,
                   {FrameTarget::Content, reach_of_overlay});
        }
        local_capture_ = {};
        composite_held_ = false;
        overlay_items_.clear();
        held_overlay_ = scene.overlay_layer_hash();
        drawn_through_ = true;
    } else {
        const uint64_t overlay = scene.overlay_layer_hash();
        const bool overlay_changed = !(composite_held_ && overlay != 0 && held_overlay_ == overlay);
        bool composite_whole = !composite_held_ || content_whole;
        composite_damage_.clear();
        FramePyramid backdrop = FramePyramid::Background;
        if (content_changed || overlay_changed) {
            items_scratch_.clear();
            collect_items(scene, overlay_first, batch_count, CompositorLayer::Overlay, items_scratch_);

            // A capture of the content is no longer one where the content changed, as far as
            // a blur pass carries a pixel.
            const uint32_t reach = capture_reach_px(down_only_pyramid_, wide_blur_);
            PixelRect stale;
            const auto grown = [&](const PixelRect& r) { return spread(r, reach); };
            for (const PixelRect& rect : content_damage_) pixels_add(stale, grown(rect));

            // The Local pyramid: the content where the overlay reads it.
            // Without anything drawn in the Content layer the Content target is the background,
            // and the overlay reads the Background pyramid, which holds just that.
            const PixelRegion region = content_draws
                                         ? backdrop_read_region(scene, overlay_first, batch_count, CompositorLayer::Overlay)
                                         : PixelRegion{};
            if (!region.any()) {
                if (content_changed) local_capture_ = {};
            } else {
                backdrop = FramePyramid::Local;
                capture(FramePyramid::Local, to_capture(region, content_whole ? PixelRegion{} : local_capture_, stale), FrameTarget::Content);
                // Beyond `region` nothing reads it, and it is no longer counted as captured there.
                local_capture_ = region;
            }

            if (!composite_whole) {
                if (overlay_changed && !diff_items(overlay_items_, items_scratch_, composite_damage_)) composite_whole = true;
                // The content shows through wherever it changed, and through everything that
                // reads a capture of it within reach of the change.
                for (const PixelRect& rect : content_damage_) {
                    composite_damage_.push_back(rect);
                    const PixelRect felt = grown(rect);
                    for (const LayerItem& item : items_scratch_) {
                        if (pixels_intersect(item.reads, felt) && item.bounds.any) composite_damage_.push_back(item.bounds);
                    }
                }
                if (!composite_whole && !merge_damage(scene, composite_damage_)) composite_whole = true;
            }

            if (composite_whole) {
                FramePlanStep& copy = step_with_rect(FrameStepKind::CopyTarget, whole);
                copy.src = static_cast<uint32_t>(FrameTarget::Content);
                copy.dst = static_cast<uint32_t>(FrameTarget::Composite);
                // The overlay is drawn inside what it can reach, so that a renderer that pays
                // by the tile pays for those tiles only.
                PixelRect reach_of_overlay;
                for (const LayerItem& item : items_scratch_) pixels_add(reach_of_overlay, item.bounds);
                if (reach_of_overlay.any) {
                    redraw(scene, items_scratch_, overlay_first, batch_count, CompositorLayer::Overlay, backdrop,
                           {FrameTarget::Composite, reach_of_overlay});
                }
                composite_damage_.assign(1, whole);
            } else {
                for (const PixelRect& rect : composite_damage_) {
                    FramePlanStep& copy = step_with_rect(FrameStepKind::CopyTarget, rect);
                    copy.src = static_cast<uint32_t>(FrameTarget::Content);
                    copy.dst = static_cast<uint32_t>(FrameTarget::Composite);
                    redraw(scene, items_scratch_, overlay_first, batch_count, CompositorLayer::Overlay, backdrop,
                           {FrameTarget::Composite, rect});
                }
            }
            overlay_items_.swap(items_scratch_);
            composite_held_ = true;
            held_overlay_ = overlay;
        }
        shown = FrameTarget::Composite;
        damage = &composite_damage_;
        damage_whole = composite_whole;
    }

    // A target other than the one presented before is new all over.
    if (shown_ != shown || damage_whole) {
        step_with_rect(FrameStepKind::Damage, whole);
    } else {
        for (const PixelRect& rect : *damage) step_with_rect(FrameStepKind::Damage, rect);
    }
    FramePlanStep present = make_step(FrameStepKind::Present);
    present.src = static_cast<uint32_t>(shown);
    steps_.push_back(present);
    shown_ = shown;
}

} // namespace valdi_glass
