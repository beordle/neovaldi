#include "valdi/snap_drawing/Glass/SkipGlassSceneBuilder.hpp"
#include "valdi/snap_drawing/Glass/SkipGlassLayers.hpp"

#include "snap_drawing/cpp/Drawing/BoxShadow.hpp"
#include "snap_drawing/cpp/Layers/EditableTextLayer.hpp"
#include "snap_drawing/cpp/Layers/ImageLayer.hpp"
#include "snap_drawing/cpp/Layers/ScrollLayer.hpp"
#include "snap_drawing/cpp/Layers/ShapeLayer.hpp"
#include "snap_drawing/cpp/Layers/SkipGlassGeometry.hpp"
#include "snap_drawing/cpp/Layers/SpinnerLayer.hpp"
#include "snap_drawing/cpp/Layers/TextLayer.hpp"
#include "snap_drawing/cpp/Text/EmojiAttachment.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace snap::drawing {

namespace {

valdi_glass::Vec4 snapColorToLinear(Color c, float extraOpacity = 1.0f) {
    float r = static_cast<float>(c.getRed()) / 255.0f;
    float g = static_cast<float>(c.getGreen()) / 255.0f;
    float b = static_cast<float>(c.getBlue()) / 255.0f;
    float a = (static_cast<float>(c.getAlpha()) / 255.0f) * extraOpacity;
    return valdi_glass::srgb_to_linear(r, g, b, a);
}

valdi_glass::Vec4 skColorToLinear(SkColor c, float extraOpacity = 1.0f) {
    float r = static_cast<float>(SkColorGetR(c)) / 255.0f;
    float g = static_cast<float>(SkColorGetG(c)) / 255.0f;
    float b = static_cast<float>(SkColorGetB(c)) / 255.0f;
    float a = (static_cast<float>(SkColorGetA(c)) / 255.0f) * extraOpacity;
    return valdi_glass::srgb_to_linear(r, g, b, a);
}

void resolveBorderRadii(const BorderRadius& br, const Rect& bounds, float outR[4]) {
    if (br.isEmpty()) {
        outR[0] = outR[1] = outR[2] = outR[3] = 0.0f;
        return;
    }
    Scalar side = BorderRadius::sideLengthForPercentages(bounds);
    auto eval = [&](Scalar val, bool isPct) -> float {
        float r = isPct ? static_cast<float>((val / 100.0f) * side) : static_cast<float>(val);
        float maxR = 0.5f * std::min(static_cast<float>(bounds.width()), static_cast<float>(bounds.height()));
        return std::clamp(r, 0.0f, std::max(0.0f, maxR));
    };
    outR[0] = eval(br.topLeft(), br.topLeftIsPercent());
    outR[1] = eval(br.topRight(), br.topRightIsPercent());
    outR[2] = eval(br.bottomRight(), br.bottomRightIsPercent());
    outR[3] = eval(br.bottomLeft(), br.bottomLeftIsPercent());
}

// The one radius an instance takes: the largest of the layer's corners. In the layer's own points.
float uniformBorderRadius(const Layer& layer) {
    float radii[4] = {0, 0, 0, 0};
    resolveBorderRadii(layer.getBorderRadius(), Rect::makeXYWH(0, 0, layer.getFrame().width(), layer.getFrame().height()), radii);
    return std::max({radii[0], radii[1], radii[2], radii[3]});
}

// How far outside the active clip a box may lie before it is culled. It covers what a layer
// draws beyond its box: a shadow, the pad around a glass. In the layer's own points.
constexpr float kCullMargin = 48.0f;

valdi_glass::GlassInstance makeGlassInstanceFromLayer(const Layer& layer,
                                                      const valdi_glass::LayerSpace& space,
                                                      valdi_glass::GlassSurfaceMode mode,
                                                      bool isNested,
                                                      uint32_t clipId,
                                                      float effOpacity) {
    const auto& opt = layer.optical();
    const valdi_glass::Rect bounds{0.0f, 0.0f, layer.getFrame().width(), layer.getFrame().height()};
    valdi_glass::GlassInstance g{};
    valdi_glass::set_bounds(g, space.place_upright(bounds));
    g.radius = space.corner_radius(uniformBorderRadius(layer), bounds.w, bounds.h);
    // The bevel, the bend and the edges are lengths of the glass and grow with it. The blur is a
    // level of the backdrop's pyramid, how frosted the material is, and stays.
    g.bevel_width = space.length(opt.bevel_width);
    // Glass has no single alpha: it is made of what it does to the backdrop. Fading it means
    // scaling each of those effects by the layer's effective opacity (its own times its
    // ancestors'). Blur and specular gain are left alone: the press bloom starts above a gain
    // of kPressBloomOnsetGain, and a glass that states no glassMode is a lens or not by its
    // blur, so scaling either could change the material partway through a fade. A fade that
    // ends at the bare backdrop needs an opacity field in the instance; until then the tint,
    // bend and edge lighting fade and the blur holds.
    g.refract_strength = space.length(opt.refract_strength) * effOpacity;
    g.blur_lod = opt.blur_lod;
    g.tint_r = opt.glass_tint.r;
    g.tint_g = opt.glass_tint.g;
    g.tint_b = opt.glass_tint.b;
    g.tint_a = opt.glass_tint.a * effOpacity;
    g.rim_intensity = opt.rim_intensity * effOpacity;
    g.saturation = 1.0f + (opt.saturation - 1.0f) * effOpacity;
    g.squircle_n = opt.squircle_n;
    g.merge_group = opt.merge_group;
    g.inner_bevel_width = space.length(opt.inner_bevel_width);
    g.vibrancy_lift = opt.vibrancy_lift * effOpacity;
    g.edr_specular_gain = opt.edr_specular_gain;
    g.inner_shadow_strength = opt.inner_shadow_strength * effOpacity;
    g.outer_stroke_alpha = opt.outer_stroke_alpha * effOpacity;
    g.vel_x = opt.vel_x;
    g.vel_y = opt.vel_y;
    // What a glass is made of follows the size it was laid out at, so that it does not turn into
    // another material partway through being scaled.
    g.is_nested = valdi_glass::pack_glass_flags(opt.material_flags, mode, isNested) |
                  valdi_glass::glass_magnitude_flags(bounds.w, bounds.h, g.edr_specular_gain);
    g.clip_id = clipId;
    return g;
}

// Fast analytical polyline stroke/fill coverage rasterizer for rare vector paths (<spinner> arcs / <shape> icons)
uint64_t hashVectorPath(const SkPath& path, float strokeW, bool isStroke, int pxW, int pxH) {
    uint64_t h = 1469598103934665603ULL;
    auto mix = [&](uint64_t v) { h ^= v; h *= 1099511628211ULL; };
    mix(static_cast<uint64_t>(pxW));
    mix(static_cast<uint64_t>(pxH));
    mix(static_cast<uint64_t>(isStroke ? 1 : 0));
    mix(static_cast<uint64_t>(std::round(strokeW * 16.0f)));
    SkPath::Iter it(path, false);
    SkPoint pts[4];
    for (;;) {
        auto v = it.next(pts);
        if (v == SkPath::kDone_Verb) break;
        mix(static_cast<uint64_t>(v));
        int n = (v == SkPath::kMove_Verb) ? 1 : (v == SkPath::kLine_Verb ? 2 : (v == SkPath::kCubic_Verb ? 4 : 3));
        for (int i = 0; i < n; ++i) {
            mix(static_cast<uint64_t>(static_cast<int32_t>(std::round(pts[i].fX * 8.0f))));
            mix(static_cast<uint64_t>(static_cast<int32_t>(std::round(pts[i].fY * 8.0f))));
        }
    }
    return valdi_glass::TextAtlas::hashed_key(h);
}

// The longest side, in pixels, a vector path is rasterised at.
constexpr float kMaxPathMaskSide = 512.0f;

const valdi_glass::GlyphEntry* rasterizeOrGetVectorPath(const SkPath& path,
                                                        const SkPaint& paint,
                                                        float scaleFactor,
                                                        SkRect& outLocalBoundsPts,
                                                        valdi_glass::TextAtlas& atlas) {
    SkRect b = path.getBounds();
    bool isStroke = paint.getStyle() != SkPaint::kFill_Style;
    float halfStroke = isStroke ? std::max(0.5f, paint.getStrokeWidth() * 0.5f) : 0.0f;
    b.outset(halfStroke + 1.0f, halfStroke + 1.0f);
    if (b.isEmpty()) return nullptr;
    outLocalBoundsPts = b;
    // The rasteriser below visits every segment for every pixel, so what it draws is bounded: a
    // larger path is drawn at a lower resolution and scaled up as a sprite.
    scaleFactor = std::min(scaleFactor, kMaxPathMaskSide / std::max(b.width(), b.height()));

    int pxW = std::max(1, static_cast<int>(std::ceil(b.width() * scaleFactor)));
    int pxH = std::max(1, static_cast<int>(std::ceil(b.height() * scaleFactor)));

    uint64_t key = hashVectorPath(path, paint.getStrokeWidth() * scaleFactor, isStroke, pxW, pxH);
    if (const auto* cached = atlas.use(key)) {
        return cached;
    }

    // Flatten path into polyline segments in pixel space
    struct Seg { float x0, y0, x1, y1; };
    std::vector<Seg> segs;
    auto toPx = [&](SkPoint p) -> SkPoint {
        return {(p.fX - b.fLeft) * scaleFactor, (p.fY - b.fTop) * scaleFactor};
    };
    SkPath::Iter it(path, !isStroke);
    SkPoint pts[4];
    for (;;) {
        auto v = it.next(pts);
        if (v == SkPath::kDone_Verb) break;
        if (v == SkPath::kLine_Verb || v == SkPath::kClose_Verb) {
            SkPoint a = toPx(pts[0]), c = toPx(pts[1]);
            segs.push_back({a.fX, a.fY, c.fX, c.fY});
        } else if (v == SkPath::kQuad_Verb) {
            SkPoint prev = toPx(pts[0]);
            for (int k = 1; k <= 8; ++k) {
                float t = k / 8.0f, mt = 1.0f - t;
                SkPoint cur = toPx({mt * mt * pts[0].fX + 2 * mt * t * pts[1].fX + t * t * pts[2].fX,
                                    mt * mt * pts[0].fY + 2 * mt * t * pts[1].fY + t * t * pts[2].fY});
                segs.push_back({prev.fX, prev.fY, cur.fX, cur.fY});
                prev = cur;
            }
        } else if (v == SkPath::kCubic_Verb) {
            SkPoint prev = toPx(pts[0]);
            for (int k = 1; k <= 10; ++k) {
                float t = k / 10.0f, mt = 1.0f - t;
                SkPoint cur = toPx({mt * mt * mt * pts[0].fX + 3 * mt * mt * t * pts[1].fX +
                                        3 * mt * t * t * pts[2].fX + t * t * t * pts[3].fX,
                                    mt * mt * mt * pts[0].fY + 3 * mt * mt * t * pts[1].fY +
                                        3 * mt * t * t * pts[2].fY + t * t * t * pts[3].fY});
                segs.push_back({prev.fX, prev.fY, cur.fX, cur.fY});
                prev = cur;
            }
        }
    }

    std::vector<uint8_t> buf(static_cast<size_t>(pxW * pxH), 0);
    float strokeRadiusPx = halfStroke * scaleFactor;
    for (int y = 0; y < pxH; ++y) {
        float py = y + 0.5f;
        for (int x = 0; x < pxW; ++x) {
            float px = x + 0.5f;
            float minDist2 = 1e18f;
            int winding = 0;
            for (const auto& s : segs) {
                float vx = s.x1 - s.x0, vy = s.y1 - s.y0;
                float len2 = vx * vx + vy * vy;
                float t = (len2 > 1e-6f) ? std::clamp(((px - s.x0) * vx + (py - s.y0) * vy) / len2, 0.0f, 1.0f) : 0.0f;
                float dx = px - (s.x0 + t * vx), dy = py - (s.y0 + t * vy);
                minDist2 = std::min(minDist2, dx * dx + dy * dy);
                if (!isStroke) {
                    if ((s.y0 <= py && s.y1 > py) || (s.y1 <= py && s.y0 > py)) {
                        float xInt = s.x0 + (py - s.y0) * vx / (s.y1 - s.y0);
                        if (px < xInt) winding += (s.y1 > s.y0) ? 1 : -1;
                    }
                }
            }
            float dist = std::sqrt(minDist2);
            float cov = 0.0f;
            if (isStroke) {
                cov = std::clamp(strokeRadiusPx + 0.5f - dist, 0.0f, 1.0f);
            } else {
                float sd = (winding != 0) ? -dist : dist;
                cov = std::clamp(0.5f - sd, 0.0f, 1.0f);
            }
            buf[static_cast<size_t>(y * pxW + x)] = static_cast<uint8_t>(cov * 255.0f + 0.5f);
        }
    }
    return atlas.insert_r8_glyph(key, pxW, pxH, 0.0f, 0.0f, 0.0f, buf.data());
}

} // namespace

void SkipGlassSceneBuilder::buildScene(LayerRoot& root,
                                       valdi_glass::GlassScene& outScene,
                                       valdi_glass::TextAtlas& atlas,
                                       float viewportW,
                                       float viewportH,
                                       float scaleFactor) {
    outScene.reset(viewportW, viewportH, scaleFactor, {0.0f, 0.0f, 0.0f, 1.0f});
    outScene.pointer_x = _pointerX;
    outScene.pointer_y = _pointerY;

    const auto& content = root.getContentLayer();
    if (content != nullptr) {
        emitLayer(*content, valdi_glass::LayerSpace{}, 1.0f, 0u, 0u, 0u, outScene, atlas);
    }
    outScene.coalesce_disjoint_batches();
}

void SkipGlassSceneBuilder::emitLayer(Layer& layer,
                                      const valdi_glass::LayerSpace& parentSpace,
                                      float inheritedOpacity,
                                      uint32_t clipId,
                                      uint32_t glassDepth,
                                      uint32_t inheritedVibrancy,
                                      valdi_glass::GlassScene& outScene,
                                      valdi_glass::TextAtlas& atlas) {
    if (!layer.isVisible()) return;
    float effOpacity = inheritedOpacity * layer.getOpacity();
    if (effOpacity <= 0.001f) return;

    auto& opt = layer.optical();
    const valdi_glass::CompositorLayer savedLayer = outScene.active_layer;
    if (opt.compositor_layer != valdi_glass::CompositorLayer::Auto) {
        outScene.active_layer = opt.compositor_layer;
    }
    struct LayerRestore {
        valdi_glass::GlassScene& sc;
        valdi_glass::CompositorLayer prev;
        ~LayerRestore() { sc.active_layer = prev; }
    } restore{outScene, savedLayer};

    // `w`, `h` and everything else measured below are the layer's own points; `space` takes them
    // to the surface.
    const auto space = skipLayerSpace(layer, parentSpace);
    const float w = static_cast<float>(layer.getFrame().width());
    const float h = static_cast<float>(layer.getFrame().height());
    const valdi_glass::Rect bounds{0.0f, 0.0f, w, h};

    auto* scrollLayer = dynamic_cast<ScrollLayer*>(&layer);
    auto* textLayer = dynamic_cast<TextLayer*>(&layer);
    auto* editableTextLayer = dynamic_cast<EditableTextLayer*>(&layer);
    auto* imageLayer = dynamic_cast<ImageLayer*>(&layer);
    auto* shapeLayer = dynamic_cast<ShapeLayer*>(&layer);
    auto* spinnerLayer = dynamic_cast<SpinnerLayer*>(&layer);

    // 0. Cull what lies outside the active clip. Clip 0 is the viewport, so this also drops
    // layers parked off screen, such as a closed sheet or banner. A layer that clips holds its
    // whole subtree inside its box, so the subtree goes with it; under any other layer the
    // children may reach past the box, and only what the layer draws itself is dropped.
    bool drawsOwnPrimitives = true;
    if (const auto box = space.bounds(bounds); box.w > 0.01f && box.h > 0.01f) {
        const valdi_glass::Rect cr = outScene.clip_bounds(clipId);
        const float margin = std::max(kCullMargin, space.length(kCullMargin));
        if (box.x + box.w < cr.x - margin || box.x > cr.x + cr.w + margin ||
            box.y + box.h < cr.y - margin || box.y > cr.y + cr.h + margin) {
            if (layer.getChildrenSize() == 0 || layer.clipsToBounds() || scrollLayer != nullptr) {
                return;
            }
            drawsOwnPrimitives = false;
        }
    }

    const float localRadius = uniformBorderRadius(layer);
    const float uniformRadius = space.corner_radius(localRadius, w, h);
    // Glass, a mesh gradient and a progressive blur are drawn upright (LayerSpace::place_upright),
    // and the shadow and the border of such a layer go with it.
    const bool isGlassLayer = (opt.kind == SkipOpticalKind::LiquidGlass);
    // This is where the mode of the glass is decided, from what the surface asked for and where
    // it sits.
    const auto surfaceMode = valdi_glass::place_glass_surface(opt.is_lens(), glassDepth > 0);
    const bool isUpright = (isGlassLayer && surfaceMode != valdi_glass::GlassSurfaceMode::Platter) ||
                           opt.kind == SkipOpticalKind::JfaGlass || opt.kind == SkipOpticalKind::MeshGradient ||
                           opt.kind == SkipOpticalKind::VariableBlur;
    const valdi_glass::PlacedRect surface =
        isUpright ? valdi_glass::PlacedRect{space.place_upright(bounds), 0.0f} : space.place(bounds);
    uint32_t effVibrancy = opt.vibrancy != 0 ? opt.vibrancy : inheritedVibrancy;

    // 1. Direct GPU Dual-Layer ShadowInstance (from Valdi boxShadow OR Apple hasShadow props)
    if (!drawsOwnPrimitives) {
        // Culled: only the children are walked.
    } else if (opt.has_apple_shadow && opt.shadow_color.a * effOpacity > 0.001f) {
        valdi_glass::ShadowInstance ks{};
        valdi_glass::set_place(ks, surface);
        const valdi_glass::Vec2 offset = space.vector({0.0f, opt.shadow_offset_y});
        ks.radius = uniformRadius;
        ks.blur = space.length(opt.shadow_blur);
        ks.offset_x = offset.x;
        ks.offset_y = offset.y;
        ks.color_r = opt.shadow_color.r;
        ks.color_g = opt.shadow_color.g;
        ks.color_b = opt.shadow_color.b;
        ks.color_a = opt.shadow_color.a * effOpacity;
        ks.squircle_n = opt.squircle_n;
        ks.clip_id = clipId;
        outScene.push_shadow(ks);

        valdi_glass::ShadowInstance as = ks;
        as.blur = ks.blur * 0.28f;
        as.offset_x = ks.offset_x * 0.25f;
        as.offset_y = ks.offset_y * 0.25f;
        as.color_a = ks.color_a * 0.45f;
        outScene.push_shadow(as);
    } else if (const auto& bs = layer.getBoxShadow(); bs != nullptr && bs->getColor().getAlpha() > 0) {
        auto sc = snapColorToLinear(bs->getColor(), effOpacity);
        valdi_glass::ShadowInstance ks{};
        valdi_glass::set_place(ks, surface);
        const valdi_glass::Vec2 offset = space.vector({bs->getOffset().width, bs->getOffset().height});
        ks.radius = uniformRadius;
        ks.blur = std::max(1.0f, space.length(bs->getBlurAmount() * 2.0f));
        ks.offset_x = offset.x;
        ks.offset_y = offset.y;
        ks.color_r = sc.r; ks.color_g = sc.g; ks.color_b = sc.b; ks.color_a = sc.a;
        ks.squircle_n = opt.squircle_n;
        ks.clip_id = clipId;
        outScene.push_shadow(ks);
    }

    // 2. Primary Surface / Optical Primitive (BEFORE children -> Red Line #1 Sandwich!)
    // Glass does not sample other glass. A glass inside a glass would sample the wallpaper again
    // and paint over its parent, so it is drawn subdued instead: its tint as a fill on the
    // parent's surface, with no backdrop, bend or rim of its own. The exception is a clear lens
    // (a selection droplet on a frosted track), which is meant to show the backdrop sharply.
    // What the rectangles this layer draws as its own surface have in their flags.
    const uint32_t surfaceQuadFlags = opt.keycap ? valdi_glass::kQuadKeycapBit : 0u;
    // A platter that stands alone is the subdued fill.
    const bool isSubdued = drawsOwnPrimitives && isGlassLayer && surfaceMode == valdi_glass::GlassSurfaceMode::Platter;
    const bool isLiquidGlass = drawsOwnPrimitives && isGlassLayer && !isSubdued;
    const bool isBlurParent = (isGlassLayer || opt.kind == SkipOpticalKind::VariableBlur);
    const uint32_t nextGlassDepth = glassDepth + (isBlurParent ? 1u : 0u);
    uint32_t glassIdx = 0;

    if (!drawsOwnPrimitives) {
        // Culled: only the children are walked.
    } else if (isSubdued) {
        valdi_glass::QuadInstance q{};
        valdi_glass::set_place(q, surface);
        q.radius = uniformRadius;
        q.flags = surfaceQuadFlags;
        q.fill_r = opt.glass_tint.r; q.fill_g = opt.glass_tint.g; q.fill_b = opt.glass_tint.b;
        q.fill_a = opt.glass_tint.a * effOpacity;
        q.fill2_r = q.fill_r; q.fill2_g = q.fill_g; q.fill2_b = q.fill_b; q.fill2_a = q.fill_a;
        q.squircle_n = opt.squircle_n;
        q.clip_id = clipId;
        outScene.push_quad(q);
    } else if (isLiquidGlass) {
        glassIdx = outScene.push_glass_bg(
            makeGlassInstanceFromLayer(
                layer, space, surfaceMode, glassDepth > 0, clipId, effOpacity));
    } else if (opt.kind == SkipOpticalKind::JfaGlass) {
        valdi_glass::JfaGlassInstance jg{};
        valdi_glass::set_bounds(jg, space.place_upright(bounds));
        jg.u0 = opt.image_u0; jg.v0 = opt.image_v0; jg.u1 = opt.image_u1; jg.v1 = opt.image_v1;
        if (opt.jfa_shape_kind == valdi_glass::kJfaShapeGlyphMask) {
            // The attributes name a place in the atlas, not a picture: what is there now is what is meant.
            const auto* mask = atlas.use_glyph_at((jg.u0 + jg.u1) * 0.5f, (jg.v0 + jg.v1) * 0.5f);
            jg.atlas_serial = mask != nullptr ? mask->serial : 0u;
        }
        jg.bevel_width = space.length(opt.bevel_width);
        jg.refract_strength = space.length(opt.refract_strength) * effOpacity;
        jg.blur_lod = opt.blur_lod;
        jg.rim_intensity = opt.rim_intensity * effOpacity;
        jg.tint_r = opt.glass_tint.r;
        jg.tint_g = opt.glass_tint.g;
        jg.tint_b = opt.glass_tint.b;
        jg.tint_a = opt.glass_tint.a * effOpacity;
        jg.saturation = opt.saturation;
        jg.edr_specular_gain = opt.edr_specular_gain;
        jg.vibrancy_lift = opt.vibrancy_lift;
        jg.shape_kind = opt.jfa_shape_kind;
        jg.clip_id = clipId;
        outScene.push_jfa_glass(jg);
    } else if (opt.kind == SkipOpticalKind::MeshGradient) {
        valdi_glass::MeshGradientInstance mg{};
        valdi_glass::set_bounds(mg, space.place_upright(bounds));
        for (int i = 0; i < 9; ++i) {
            mg.colors[i][0] = opt.mesh_colors[i].r;
            mg.colors[i][1] = opt.mesh_colors[i].g;
            mg.colors[i][2] = opt.mesh_colors[i].b;
            mg.colors[i][3] = opt.mesh_colors[i].a * effOpacity;
            mg.points[i][0] = opt.mesh_points[i].x;
            mg.points[i][1] = opt.mesh_points[i].y;
        }
        mg.radius = uniformRadius;
        mg.squircle_n = opt.squircle_n;
        mg.time_sec = opt.mesh_time;
        mg.clip_id = clipId;
        outScene.push_mesh_gradient(mg);
    } else if (opt.kind == SkipOpticalKind::VariableBlur) {
        valdi_glass::VariableBlurInstance vb{};
        valdi_glass::set_bounds(vb, space.place_upright(bounds));
        vb.grad_x0 = opt.var_blur_grad_x0;
        vb.grad_y0 = opt.var_blur_grad_y0;
        vb.grad_x1 = opt.var_blur_grad_x1;
        vb.grad_y1 = opt.var_blur_grad_y1;
        vb.tint_r = opt.glass_tint.r;
        vb.tint_g = opt.glass_tint.g;
        vb.tint_b = opt.glass_tint.b;
        vb.tint_a = opt.glass_tint.a * effOpacity;
        vb.max_blur_lod = opt.var_blur_max_lod;
        vb.radius = uniformRadius;
        vb.squircle_n = opt.squircle_n;
        vb.clip_id = clipId;
        outScene.push_variable_blur(vb);
    } else if (opt.kind == SkipOpticalKind::ExternalTexture) {
        valdi_glass::PolySpriteInstance ps{};
        valdi_glass::set_place(ps, surface);
        ps.u0 = opt.external_texture.u0;
        ps.v0 = opt.external_texture.flipped_y ? opt.external_texture.v1 : opt.external_texture.v0;
        ps.u1 = opt.external_texture.u1;
        ps.v1 = opt.external_texture.flipped_y ? opt.external_texture.v0 : opt.external_texture.v1;
        valdi_glass::mirror_picture(ps, space);
        ps.opacity = opt.external_texture.opacity * effOpacity;
        ps.radius = uniformRadius;
        ps.squircle_n = opt.squircle_n;
        ps.clip_id = clipId;
        outScene.push_poly_sprite(ps, opt.external_texture.texture_id);
    } else {
        // Standard Layer Background / LinearGradient / AI Aura / Border -> Direct GPU QuadInstance!
        auto& gw = layer.getGradientWrapper();
        bool hasBg = layer.getBackgroundColor().getAlpha() > 0 || gw.hasGradient() || opt.ai_aura;
        bool hasBorder = layer.getBorderWidth() > 0.001f && layer.getBorderColor().getAlpha() > 0;
        if (hasBg || hasBorder) {
            valdi_glass::Vec4 c1 = snapColorToLinear(layer.getBackgroundColor(), effOpacity);
            valdi_glass::Vec4 c2 = opt.has_bg_end ? opt.bg_color_end : c1;
            if (opt.has_bg_end) c2.a *= effOpacity;
            bool diagonalGradient = opt.diagonal_gradient;
            if (gw.hasGradient()) {
                if (auto lg = gw.getLinearGradient(); lg != nullptr && !lg->getColors().empty()) {
                    c1 = snapColorToLinear(lg->getColors().front(), effOpacity);
                    c2 = snapColorToLinear(lg->getColors().back(), effOpacity);
                    auto ori = lg->getOrientation();
                    if (ori == LinearGradientOrientationLeftRight || ori == LinearGradientOrientationTopLeftBottomRight) {
                        diagonalGradient = true;
                    }
                }
            }
            valdi_glass::Vec4 bc = hasBorder ? snapColorToLinear(layer.getBorderColor(), effOpacity)
                                             : valdi_glass::Vec4{0, 0, 0, 0};

            valdi_glass::QuadInstance q{};
            valdi_glass::set_place(q, surface);
            q.radius = uniformRadius;
            q.fill_r = c1.r; q.fill_g = c1.g; q.fill_b = c1.b; q.fill_a = c1.a;
            q.fill2_r = c2.r; q.fill2_g = c2.g; q.fill2_b = c2.b; q.fill2_a = c2.a;
            q.edge_r = bc.r; q.edge_g = bc.g; q.edge_b = bc.b; q.edge_a = bc.a;
            q.edge_width = hasBorder ? space.length(static_cast<float>(layer.getBorderWidth())) : 0.0f;
            q.squircle_n = opt.squircle_n;
            q.flags = surfaceQuadFlags | (diagonalGradient ? valdi_glass::kQuadDiagonalGradientBit : 0u);
            q.clip_id = clipId;
            outScene.push_quad(q);
        }
    }

    // 3. Content of Specialized SnapDrawing Layers (TextLayer / ImageLayer / ShapeLayer / SpinnerLayer)
    if (!drawsOwnPrimitives) {
        // Culled: only the children are walked.
    } else if (textLayer != nullptr) {
        emitTextLayer(*textLayer, space, effOpacity, clipId, effVibrancy, outScene, atlas);
    } else if (imageLayer != nullptr && imageLayer->getImage() != nullptr && imageLayer->getImage()->getSkValue() != nullptr) {
        const auto& skImg = *imageLayer->getImage()->getSkValue();
        const uint64_t spriteKey = valdi_glass::TextAtlas::image_key(skImg.uniqueID());
        const valdi_glass::GlyphEntry* ge = atlas.use(spriteKey);
        if (!ge && skImg.pixelData() != nullptr) {
            ge = atlas.insert_rgba_sprite(spriteKey, skImg.width(), skImg.height(), skImg.pixelData()->bytes(), skImg.rowBytes());
        }
        if (ge != nullptr && ge->width > 0 && ge->height > 0) {
            Rect localBounds = Rect::makeXYWH(0, 0, w, h);
            Rect fit = localBounds.makeFittingSize(
                Size::make(static_cast<Scalar>(skImg.width()), static_cast<Scalar>(skImg.height())),
                imageLayer->getFittingSizeMode());
            const auto placed = space.place(bounds);
            uint32_t imgClip = clipId;
            if (fit.x() < 0.0f || fit.y() < 0.0f || fit.width() > w || fit.height() > h) {
                imgClip = outScene.push_child_clip(clipId, placed.box, uniformRadius, opt.squircle_n, placed.rotation);
            }
            valdi_glass::PolySpriteInstance ps{};
            valdi_glass::set_place(ps, space.place({fit.x(), fit.y(), fit.width(), fit.height()}));
            valdi_glass::set_atlas_place(ps, *ge);
            if (imageLayer->shouldFlip()) std::swap(ps.u0, ps.u1);
            valdi_glass::mirror_picture(ps, space);
            ps.opacity = effOpacity;
            ps.radius = uniformRadius;
            ps.squircle_n = opt.squircle_n;
            ps.clip_id = imgClip;
            outScene.push_poly_sprite(ps, 0);
        }
    } else if (shapeLayer != nullptr || spinnerLayer != nullptr) {
        const auto& content = layer.ensureAndGetCachedContent();
        if (content.picture != nullptr) {
            emitRecordedPictureCommands(
                *content.picture, space, effOpacity, clipId, opt.squircle_n, surfaceQuadFlags, outScene, atlas);
        }
    }

    // 4. Recurse Children (clipped to this layer's rounded box inside the clips above it, with
    // LiquidGlass merge_group smin co-grouping!)
    uint32_t childClip = clipId;
    if (layer.clipsToBounds() || scrollLayer != nullptr) {
        const auto placed = space.place(bounds);
        childClip = outScene.push_child_clip(clipId, placed.box, uniformRadius, opt.squircle_n, placed.rotation);
    }

    if (scrollLayer != nullptr) {
        float syOff = scrollLayer->getContentOffset().y * space.scale_y;
        if (std::fabs(syOff) > std::fabs(outScene.blur_scroll_y)) {
            outScene.blur_scroll_y = syOff;
        }
    }

    emitChildrenWithGlassFusion(
        layer, space, effOpacity, childClip, nextGlassDepth, effVibrancy, outScene, atlas);

    // 5. A focused field's selection, the underline of what its input method is composing, and its caret.
    if (drawsOwnPrimitives && editableTextLayer != nullptr && editableTextLayer->isFocused()) {
        const float lineH = std::clamp(h * 0.68f, 14.0f, 24.0f);
        const float lineY = (h - lineH) * 0.5f;
        const float maxX = std::max(2.0f, w - 3.0f);
        const auto offsetX = [&](int32_t offset) {
            return std::min(static_cast<float>(editableTextLayer->getOffsetX(offset)), maxX);
        };
        // `rect` is measured from the top of the line at `offset`.
        const auto pushBar = [&](float offset, valdi_glass::Rect rect, float radius, Color color, float alpha) {
            valdi_glass::QuadInstance bar{};
            valdi_glass::set_place(bar, space.moved({offset, lineY}).place(rect));
            bar.radius = space.length(radius);
            auto fill = snapColorToLinear(color, effOpacity * alpha);
            bar.fill_r = bar.fill2_r = fill.r;
            bar.fill_g = bar.fill2_g = fill.g;
            bar.fill_b = bar.fill2_b = fill.b;
            bar.fill_a = bar.fill2_a = fill.a;
            bar.squircle_n = 2.0f;
            bar.clip_id = childClip;
            outScene.push_quad(bar);
        };
        const Color caretColor = editableTextLayer->getCaretColor().value_or(Color::makeARGB(0xFF, 0x0A, 0x84, 0xFF));
        const auto selection = editableTextLayer->getSelection();
        const auto composing = editableTextLayer->getComposingRange();
        if (!composing.isEmpty()) {
            const float left = offsetX(composing.start);
            pushBar(left, {0.0f, lineH - 1.0f, std::max(0.0f, offsetX(composing.end) - left), 1.5f}, 0.75f,
                    editableTextLayer->getTextLayer().getTextColor(), 0.9f);
        }
        if (selection.isEmpty()) {
            pushBar(offsetX(selection.end), {0.5f, 0.0f, 2.0f, lineH}, 1.0f, caretColor, 1.0f);
        } else {
            const float left = offsetX(selection.start);
            pushBar(left, {0.0f, 0.0f, std::max(0.0f, offsetX(selection.end) - left), lineH}, 3.0f, caretColor, 0.32f);
        }
    }

    // 6. Red Line #1 Sandwich Completion: Emit GlassFg OVER children!
    if (isLiquidGlass) {
        outScene.push_glass_fg(glassIdx, 1);
        if (layer.getBorderWidth() > 0.001f && layer.getBorderColor().getAlpha() > 0) {
            auto bc = snapColorToLinear(layer.getBorderColor(), effOpacity);
            valdi_glass::QuadInstance bq{};
            valdi_glass::set_place(bq, surface);
            bq.radius = uniformRadius;
            bq.edge_r = bc.r; bq.edge_g = bc.g; bq.edge_b = bc.b; bq.edge_a = bc.a;
            bq.edge_width = space.length(static_cast<float>(layer.getBorderWidth()));
            bq.squircle_n = opt.squircle_n;
            bq.flags = surfaceQuadFlags;
            bq.clip_id = clipId;
            outScene.push_quad(bq);
        }
    }

    // 7. Official Valdi <scroll> Indicator (showsVerticalScrollIndicator / showsHorizontalScrollIndicator)
    if (scrollLayer != nullptr) {
        const float alpha = (scrollLayer->isActivelyScrolling() ? 0.44f : 0.16f) * effOpacity;
        if (!scrollLayer->isHorizontal() && scrollLayer->showsVerticalScrollIndicator() && h > 28.0f) {
            float maxS = scrollLayer->resolveMaxScrollY();
            if (maxS > 4.0f) {
                // Inset track ends past squircle corner arc so rounded clip never slices the pill diagonally!
                float insetY = std::clamp(std::max(6.0f, localRadius * 0.68f), 6.0f, h * 0.35f);
                float trackH = std::max(12.0f, h - insetY * 2.0f);
                float offY = scrollLayer->getContentOffset().y;
                float visRatio = std::clamp(h / (h + maxS), 0.06f, 0.90f);
                float thumbH = std::max(22.0f, trackH * visRatio);
                float over = std::max(0.0f, std::max(-offY, offY - maxS));
                thumbH = std::max(10.0f, thumbH - over * 0.35f);
                float norm = std::clamp(offY / maxS, 0.0f, 1.0f);
                float thumbY = norm * std::max(0.0f, trackH - thumbH);

                valdi_glass::QuadInstance sb{};
                valdi_glass::set_place(sb, space.moved({w, insetY}).place({-7.0f, thumbY, 3.5f, thumbH}));
                sb.radius = space.length(1.75f);
                sb.fill_r = sb.fill2_r = 1.0f;
                sb.fill_g = sb.fill2_g = 1.0f;
                sb.fill_b = sb.fill2_b = 1.0f;
                sb.fill_a = sb.fill2_a = alpha;
                sb.squircle_n = 2.0f;
                sb.clip_id = childClip;
                outScene.push_quad(sb);
            }
        } else if (scrollLayer->isHorizontal() && scrollLayer->showsHorizontalScrollIndicator() && w > 28.0f) {
            float maxS = scrollLayer->resolveMaxScrollX();
            if (maxS > 4.0f) {
                float insetX = std::clamp(std::max(6.0f, localRadius * 0.68f), 6.0f, w * 0.35f);
                float trackW = std::max(12.0f, w - insetX * 2.0f);
                float offX = scrollLayer->getContentOffset().x;
                float visRatio = std::clamp(w / (w + maxS), 0.06f, 0.90f);
                float thumbW = std::max(22.0f, trackW * visRatio);
                float over = std::max(0.0f, std::max(-offX, offX - maxS));
                thumbW = std::max(10.0f, thumbW - over * 0.35f);
                float norm = std::clamp(offX / maxS, 0.0f, 1.0f);
                float thumbX = norm * std::max(0.0f, trackW - thumbW);

                valdi_glass::QuadInstance sb{};
                valdi_glass::set_place(sb, space.moved({insetX, h}).place({thumbX, -7.0f, thumbW, 3.5f}));
                sb.radius = space.length(1.75f);
                sb.fill_r = sb.fill2_r = 1.0f;
                sb.fill_g = sb.fill2_g = 1.0f;
                sb.fill_b = sb.fill2_b = 1.0f;
                sb.fill_a = sb.fill2_a = alpha;
                sb.squircle_n = 2.0f;
                sb.clip_id = childClip;
                outScene.push_quad(sb);
            }
        }
    }
}

void SkipGlassSceneBuilder::emitChildrenWithGlassFusion(Layer& parent,
                                                        const valdi_glass::LayerSpace& space,
                                                        float childOpacity,
                                                        uint32_t childClipId,
                                                        uint32_t nextGlassDepth,
                                                        uint32_t childVibrancy,
                                                        valdi_glass::GlassScene& outScene,
                                                        valdi_glass::TextAtlas& atlas) {
    size_t nKids = parent.getChildrenSize();
    size_t ci = 0;
    while (ci < nKids) {
        auto kid = parent.getChild(ci);
        if (kid != nullptr && kid->isVisible() &&
            kid->optical().kind == SkipOpticalKind::LiquidGlass &&
            kid->optical().merge_group > 0) {
            uint32_t mg = kid->optical().merge_group;
            auto mgCompLayer = kid->optical().compositor_layer;
            size_t groupStart = ci;
            while (ci < nKids) {
                auto nk = parent.getChild(ci);
                if (nk == nullptr || !nk->isVisible() ||
                    nk->optical().kind != SkipOpticalKind::LiquidGlass ||
                    nk->optical().merge_group != mg ||
                    nk->optical().compositor_layer != mgCompLayer) {
                    break;
                }
                ++ci;
            }
            const auto savedComp = outScene.active_layer;
            if (mgCompLayer != valdi_glass::CompositorLayer::Auto) outScene.active_layer = mgCompLayer;

            uint32_t firstGidx = 0;
            uint32_t gcount = static_cast<uint32_t>(ci - groupStart);
            // A fused group on another glass stays glass, so that it can fuse: its frosted members
            // are platters that keep their body, with a weaker bend and no shadow.
            const bool groupNested = nextGlassDepth > 0;
            // Pass A: Emit all fused GlassBg instances in ONE contiguous DrawBatch so WGSL smin_cubic fuses them!
            for (size_t k = groupStart; k < ci; ++k) {
                auto gk = parent.getChild(k);
                uint32_t idx = outScene.push_glass_bg(
                    makeGlassInstanceFromLayer(
                        *gk, skipLayerSpace(*gk, space),
                        valdi_glass::place_glass_surface(gk->optical().is_lens(), groupNested), groupNested,
                        childClipId, childOpacity * gk->getOpacity()));
                if (k == groupStart) firstGidx = idx;
            }
            // Pass B: Emit all interior children of the fused droplets!
            for (size_t k = groupStart; k < ci; ++k) {
                auto gk = parent.getChild(k);
                const auto kidSpace = skipLayerSpace(*gk, space);
                uint32_t gClip = childClipId;
                if (gk->clipsToBounds()) {
                    const float gw = static_cast<float>(gk->getFrame().width());
                    const float gh = static_cast<float>(gk->getFrame().height());
                    const auto placed = kidSpace.place({0.0f, 0.0f, gw, gh});
                    gClip = outScene.push_child_clip(childClipId,
                                                     placed.box,
                                                     kidSpace.corner_radius(uniformBorderRadius(*gk), gw, gh),
                                                     gk->optical().squircle_n,
                                                     placed.rotation);
                }
                uint32_t gVib = gk->optical().vibrancy != 0 ? gk->optical().vibrancy : childVibrancy;
                emitChildrenWithGlassFusion(*gk, kidSpace, childOpacity * gk->getOpacity(), gClip,
                                            nextGlassDepth + 1u, gVib, outScene, atlas);
            }
            // Pass C: Emit ONE fused GlassFg Fresnel specular & dispersion pass over all droplets!
            outScene.push_glass_fg(firstGidx, gcount);
            outScene.active_layer = savedComp;
        } else {
            if (kid != nullptr) {
                emitLayer(*kid, space, childOpacity, childClipId,
                          nextGlassDepth, childVibrancy, outScene, atlas);
            }
            ++ci;
        }
    }
}

void SkipGlassSceneBuilder::emitTextLayer(TextLayer& textLayer,
                                          const valdi_glass::LayerSpace& space,
                                          float opacity,
                                          uint32_t clipId,
                                          uint32_t vibrancy,
                                          valdi_glass::GlassScene& outScene,
                                          valdi_glass::TextAtlas& atlas) {
    // Laid out at the layer's own size, whatever transform is on it: the lines hold still, and
    // what is scaled is the drawn glyphs.
    const float w = static_cast<float>(textLayer.getFrame().width());
    const float h = static_cast<float>(textLayer.getFrame().height());
    if (w <= 0.1f || h <= 0.1f) return;
    if (textLayer.getText().isEmpty() && textLayer.getAttributedText() == nullptr) return;

    Scalar vOffsetPts = 0.0f;
    auto& layout = textLayer.resolveTextLayoutForGlass(Size::make(w, h), vOffsetPts);
    const float displayScale = std::max(1.0f, textLayer.getResources()->getDisplayScale());
    const float invScale = 1.0f / displayScale;
    const Color defColor = textLayer.getTextColor();

    auto emitVisualEntries = [&](bool predraw) {
        for (const auto& ve : layout.getVisualEntries()) {
            if (ve.predraw != predraw) continue;
            Color vc = ve.color.value_or(defColor);
            if (vc.getAlpha() == 0) continue;
            auto lin = snapColorToLinear(vc, opacity);
            Rect ptsRect = Rect::makeXYWH(ve.bounds.x() * invScale,
                                          ve.bounds.y() * invScale + vOffsetPts,
                                          ve.bounds.width() * invScale,
                                          std::max(1.0f, ve.bounds.height() * invScale));
            float vr[4] = {0, 0, 0, 0};
            resolveBorderRadii(ve.borderRadius, ptsRect, vr);
            valdi_glass::QuadInstance q{};
            valdi_glass::set_place(q, space.place({ptsRect.x(), ptsRect.y(), ptsRect.width(), ptsRect.height()}));
            q.radius = space.corner_radius(std::max({vr[0], vr[1], vr[2], vr[3]}), ptsRect.width(), ptsRect.height());
            q.fill_r = q.fill2_r = lin.r;
            q.fill_g = q.fill2_g = lin.g;
            q.fill_b = q.fill2_b = lin.b;
            q.fill_a = q.fill2_a = lin.a;
            q.squircle_n = 4.0f;
            q.clip_id = clipId;
            outScene.push_quad(q);
        }
    };

    emitVisualEntries(true);

    // Subpixel y inside active scrolling clip prevents 1px vertical step-jitter during slow overscroll!
    // Under a transform a glyph is no longer the size it was rasterised at and has no pixels to fall on.
    const auto textSpace = space.moved({0.0f, vOffsetPts});
    const bool transformed = textSpace.is_transformed();
    const bool snapToDevicePx = (clipId == 0) && !transformed;

    for (const auto& entry : layout.getEntries()) {
        if (entry.textBlob == nullptr) continue;
        Color runColor = entry.color.value_or(defColor);
        if (runColor.getAlpha() == 0) continue;
        valdi_glass::Vec4 linColor = snapColorToLinear(runColor, opacity);

        for (const auto& run : entry.textBlob->runs()) {
            SkTypeface* tf = run.font.getTypeface();
            if (!tf) continue;
            float pxSize = run.font.getSize();
            uint32_t pxSizeQ2 = static_cast<uint32_t>(std::clamp(static_cast<int>(std::round(pxSize * 4.0f)), 1, 65535));

            size_t count = std::min(run.glyphs.size(), run.points.size());
            // The entries this run was last drawn with, unless one of the atlas's has gone since.
            // Asked for each run anew: a glyph of the run before may have taken the place of one of
            // this run's, which this frame has not used yet.
            const bool cacheValid = (run.cachedAtlasEpoch == atlas.eviction_epoch() && run.cachedGlyphEntries.size() == count);
            if (!cacheValid) {
                run.cachedGlyphEntries.assign(count, nullptr);
            }
            // The atlas had no room for a glyph of this run: it is asked for again next frame.
            bool refused = false;

            for (size_t i = 0; i < count; ++i) {
                SkGlyphID gid = run.glyphs[i];
                if (gid == 0) continue;
                const valdi_glass::GlyphEntry* ge =
                    cacheValid ? static_cast<const valdi_glass::GlyphEntry*>(run.cachedGlyphEntries[i]) : nullptr;
                if (ge) {
                    atlas.touch(*ge);
                } else if (!cacheValid) {
                    const uint64_t gkey = valdi_glass::TextAtlas::glyph_key(tf->uniqueID(), pxSizeQ2, gid);
                    ge = atlas.use(gkey);
                    if (!ge) {
                        SkipRasterizedGlyph rast;
                        if (tf->rasterizeGlyph(gid, pxSize, rast)) {
                            ge = atlas.insert_r8_glyph(
                                gkey,
                                rast.width,
                                rast.height,
                                static_cast<float>(rast.bearingX),
                                static_cast<float>(rast.bearingY),
                                0.0f,
                                rast.alpha.empty() ? nullptr : rast.alpha.data());
                            refused = refused || ge == nullptr;
                        }
                    }
                    run.cachedGlyphEntries[i] = ge;
                }
                if (!ge || ge->width == 0 || ge->height == 0) continue;

                // run.points[i] is already in physical pixels (scaled by displayScale in TextLayer)!
                valdi_glass::MonoSpriteInstance ms{};
                ms.w = static_cast<float>(ge->width) * invScale;
                ms.h = static_cast<float>(ge->height) * invScale;
                valdi_glass::set_atlas_place(ms, *ge);
                if (transformed) {
                    const float localX = (run.points[i].fX + ge->bearing_x) * invScale;
                    const float localY = (run.points[i].fY - ge->bearing_y) * invScale;
                    valdi_glass::set_place(ms, textSpace.place({localX, localY, ms.w, ms.h}));
                    valdi_glass::mirror_picture(ms, textSpace);
                } else {
                    float gxPx = textSpace.x * displayScale + run.points[i].fX + ge->bearing_x;
                    float gyPx = textSpace.y * displayScale + run.points[i].fY - ge->bearing_y;
                    if (snapToDevicePx) {
                        gxPx = std::round(gxPx);
                        gyPx = std::round(gyPx);
                    }
                    ms.x = gxPx * invScale;
                    ms.y = gyPx * invScale;
                }
                ms.color_r = linColor.r;
                ms.color_g = linColor.g;
                ms.color_b = linColor.b;
                ms.color_a = linColor.a;
                ms.clip_id = clipId;
                ms.vibrancy = vibrancy;
                outScene.push_mono_sprite(ms);
            }
            if (!cacheValid) {
                run.cachedAtlasEpoch = refused ? 0 : atlas.eviction_epoch();
            }
        }
    }

    // Emoji the host platform drew: one sprite of the colour atlas for each cluster the layout
    // reserved room for, from the pen position on the baseline. The text's opacity applies, and
    // its colour's alpha, as it would to a glyph; its colour does not.
    if (_emojiSprites != nullptr) {
        const float emojiOpacity = opacity * (static_cast<float>(defColor.getAlpha()) / 255.0f);
        for (const auto& attachment : layout.getAttachments()) {
            const auto* emoji = dynamic_cast<const EmojiAttachment*>(attachment.attachment.get());
            if (emoji == nullptr || emojiOpacity <= 0.001f) continue;
            const auto sprite = _emojiSprites->sprite(emoji->getCluster(), emoji->getPixelSize(), atlas);
            if (!sprite) continue;
            valdi_glass::push_emoji_sprite(outScene,
                                           *sprite,
                                           textSpace,
                                           attachment.bounds.left,
                                           attachment.bounds.bottom,
                                           displayScale,
                                           emojiOpacity,
                                           clipId,
                                           snapToDevicePx);
        }
    }

    emitVisualEntries(false);
}

void SkipGlassSceneBuilder::emitRecordedPictureCommands(const SkPicture& pic,
                                                        const valdi_glass::LayerSpace& space,
                                                        float opacity,
                                                        uint32_t clipId,
                                                        float squircleN,
                                                        uint32_t quadFlags,
                                                        valdi_glass::GlassScene& outScene,
                                                        valdi_glass::TextAtlas& atlas) {
    struct State {
        SkMatrix mat;
        float alpha = 1.0f;
    };
    std::vector<State> stack;
    stack.push_back({SkMatrix::I(), opacity});

    for (const auto& cmd : pic.commands()) {
        switch (cmd.kind) {
            case SkipDrawOpKind::Save:
                stack.push_back(stack.back());
                break;
            case SkipDrawOpKind::SaveLayer: {
                State next = stack.back();
                if (cmd.hasPaint) next.alpha *= cmd.paint.getAlphaf();
                stack.push_back(next);
                break;
            }
            case SkipDrawOpKind::Restore:
                if (stack.size() > 1) stack.pop_back();
                break;
            case SkipDrawOpKind::Concat:
                stack.back().mat.preConcat(cmd.matrix);
                break;
            case SkipDrawOpKind::DrawRect: {
                SkRect r = stack.back().mat.mapRect(cmd.rect);
                auto col = skColorToLinear(cmd.paint.getColor(), stack.back().alpha);
                bool isStroke = cmd.paint.getStyle() == SkPaint::kStroke_Style;
                valdi_glass::QuadInstance q{};
                valdi_glass::set_place(q, space.place({r.fLeft, r.fTop, r.width(), r.height()}));
                if (isStroke) {
                    q.edge_r = col.r; q.edge_g = col.g; q.edge_b = col.b; q.edge_a = col.a;
                    q.edge_width = space.length(cmd.paint.getStrokeWidth());
                } else {
                    q.fill_r = q.fill2_r = col.r;
                    q.fill_g = q.fill2_g = col.g;
                    q.fill_b = q.fill2_b = col.b;
                    q.fill_a = q.fill2_a = col.a;
                }
                q.squircle_n = squircleN;
                q.flags = quadFlags;
                q.clip_id = clipId;
                outScene.push_quad(q);
                break;
            }
            case SkipDrawOpKind::DrawPath: {
                SkPath p = cmd.path;
                p.transform(stack.back().mat);
                auto col = skColorToLinear(cmd.paint.getColor(), stack.back().alpha);
                if (p.simpleShape() != SkPath::SimpleShape::None) {
                    SkRect r = p.simpleRect();
                    const auto& sr = p.simpleRadii();
                    bool isStroke = cmd.paint.getStyle() == SkPaint::kStroke_Style;
                    valdi_glass::QuadInstance q{};
                    valdi_glass::set_place(q, space.place({r.fLeft, r.fTop, r.width(), r.height()}));
                    q.radius = space.corner_radius(std::max({sr[0], sr[2], sr[4], sr[6]}), r.width(), r.height());
                    if (isStroke) {
                        q.edge_r = col.r; q.edge_g = col.g; q.edge_b = col.b; q.edge_a = col.a;
                        q.edge_width = space.length(cmd.paint.getStrokeWidth());
                    } else {
                        q.fill_r = q.fill2_r = col.r;
                        q.fill_g = q.fill2_g = col.g;
                        q.fill_b = q.fill2_b = col.b;
                        q.fill_a = q.fill2_a = col.a;
                    }
                    const bool oval = p.simpleShape() == SkPath::SimpleShape::Oval;
                    q.squircle_n = oval ? 2.0f : squircleN;
                    q.flags = oval ? 0u : quadFlags;
                    q.clip_id = clipId;
                    outScene.push_quad(q);
                } else {
                    SkRect localB{};
                    if (const auto* ge = rasterizeOrGetVectorPath(p, cmd.paint, outScene.scale_factor, localB, atlas)) {
                        valdi_glass::MonoSpriteInstance ms{};
                        valdi_glass::set_place(ms, space.place({localB.fLeft, localB.fTop, localB.width(), localB.height()}));
                        valdi_glass::set_atlas_place(ms, *ge);
                        valdi_glass::mirror_picture(ms, space);
                        ms.color_r = col.r; ms.color_g = col.g; ms.color_b = col.b; ms.color_a = col.a;
                        ms.clip_id = clipId;
                        outScene.push_mono_sprite(ms);
                    }
                }
                break;
            }
            default:
                break;
        }
    }
}

} // namespace snap::drawing
