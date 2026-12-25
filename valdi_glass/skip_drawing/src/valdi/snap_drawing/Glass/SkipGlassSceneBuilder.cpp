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

#include "valdi_glass/aurora.hpp"
#include "valdi_glass/light_transport.hpp"
#include "valdi_glass/tilt.hpp"

#include "valdi_core/cpp/Interfaces/ILogger.hpp"
#include "valdi_core/cpp/Utils/LoggerUtils.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <span>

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

valdi_glass::Corners cornersOf(const BorderRadius& br, const Rect& bounds) {
    float radii[4] = {0, 0, 0, 0};
    resolveBorderRadii(br, bounds, radii);
    return {radii[0], radii[1], radii[2], radii[3]};
}

// The corners of a layer, in its own points.
valdi_glass::Corners cornersOf(const Layer& layer) {
    return cornersOf(layer.getBorderRadius(), Rect::makeXYWH(0, 0, layer.getFrame().width(), layer.getFrame().height()));
}

valdi_glass::Vec2 mapPoint(const SkMatrix& m, SkPoint p) {
    const SkPoint q = m.mapXY(p.fX, p.fY);
    return {q.fX, q.fY};
}

// The space of what is drawn with matrix `m` on a layer whose space is `space`.
valdi_glass::LayerSpace spaceUnder(const valdi_glass::LayerSpace& space, const SkMatrix& m) {
    if (m.isIdentity()) return space;
    return space.under({m.getScaleX(), m.getSkewY()}, {m.getSkewX(), m.getScaleY()}, {m.getTranslateX(), m.getTranslateY()});
}

const SkShader* gradientOf(const SkPaint& paint) {
    const SkShader* shader = paint.getShader();
    if (shader == nullptr || shader->colors().empty()) return nullptr;
    const bool isGradient = shader->kind() == SkShader::Kind::LinearGradient || shader->kind() == SkShader::Kind::RadialGradient;
    return isGradient ? shader : nullptr;
}

// Rectangle `r` of `space` filled with a gradient. `toSpace` takes the coordinates the gradient
// was made in to those of `space`.
valdi_glass::GradientInstance makeGradient(const SkShader& shader,
                                           const SkMatrix& toSpace,
                                           const valdi_glass::LayerSpace& space,
                                           const valdi_glass::Rect& r,
                                           float opacity,
                                           uint32_t clipId) {
    valdi_glass::GradientInstance g{};
    valdi_glass::set_place(g, space.place(r));
    g.opacity = opacity;
    g.clip_id = clipId;

    SkMatrix m = toSpace;
    m.preConcat(shader.localMatrix());
    if (shader.kind() == SkShader::Kind::RadialGradient) {
        const SkPoint c = shader.radialCenter();
        const auto center = space.in_box(r, mapPoint(m, c));
        const auto rim_x = space.in_box(r, mapPoint(m, {c.fX + shader.radialRadius(), c.fY}));
        const auto rim_y = space.in_box(r, mapPoint(m, {c.fX, c.fY + shader.radialRadius()}));
        g.line_x0 = center.x;
        g.line_y0 = center.y;
        g.line_x1 = std::hypot(rim_x.x - center.x, rim_x.y - center.y);
        g.line_y1 = std::hypot(rim_y.x - center.x, rim_y.y - center.y);
        g.flags |= valdi_glass::kGradientRadialBit;
    } else {
        const auto from = space.in_box(r, mapPoint(m, shader.linearPoints()[0]));
        const auto to = space.in_box(r, mapPoint(m, shader.linearPoints()[1]));
        g.line_x0 = from.x;
        g.line_y0 = from.y;
        g.line_x1 = to.x;
        g.line_y1 = to.y;
    }

    const auto& colors = shader.colors();
    const auto& positions = shader.positions();
    const size_t given = std::min(colors.size(), positions.size());
    const size_t count = std::min<size_t>(given, valdi_glass::kMaxGradientStops);
    const auto setStop = [&g](size_t i, float position, SkColor a, SkColor b, float t) {
        const auto mixed = [t](unsigned from, unsigned to) {
            return (static_cast<float>(from) + (static_cast<float>(to) - static_cast<float>(from)) * t) / 255.0f;
        };
        g.positions[i / 4][i % 4] = position;
        g.stops[i][0] = mixed(SkColorGetR(a), SkColorGetR(b));
        g.stops[i][1] = mixed(SkColorGetG(a), SkColorGetG(b));
        g.stops[i][2] = mixed(SkColorGetB(a), SkColorGetB(b));
        g.stops[i][3] = mixed(SkColorGetA(a), SkColorGetA(b));
    };
    if (given <= count) {
        for (size_t i = 0; i < count; ++i) setStop(i, positions[i], colors[i], colors[i], 0.0f);
    } else {
        // More stops than an instance holds: its colours at even steps between the ends.
        for (size_t i = 0; i < count; ++i) {
            const float at = positions.front() + (positions[given - 1] - positions.front()) * static_cast<float>(i) / static_cast<float>(count - 1);
            size_t next = 1;
            while (next + 1 < given && positions[next] < at) ++next;
            const float span = positions[next] - positions[next - 1];
            setStop(i, at, colors[next - 1], colors[next], span > 0.0f ? std::clamp((at - positions[next - 1]) / span, 0.0f, 1.0f) : 1.0f);
        }
    }
    g.flags |= static_cast<uint32_t>(count) << valdi_glass::kGradientStopsShift;
    return g;
}

// `mask`, drawn over rectangle `r` of `space`, filled with a gradient.
void pushMaskedGradient(valdi_glass::GlassScene& scene,
                        valdi_glass::GradientInstance g,
                        const valdi_glass::GlyphEntry& mask,
                        const valdi_glass::LayerSpace& space) {
    valdi_glass::set_atlas_place(g, mask);
    valdi_glass::mirror_picture(g, space);
    g.flags |= valdi_glass::kGradientMaskedBit;
    scene.push_gradient(g);
}

// The largest size, in pixels, a glyph is rasterised at to be sharp under a transform; text set
// larger than that is rasterised at its own size.
constexpr float kMaxGlyphPixelSize = 256.0f;

// The widest blur of a text shadow, in pixels: a blurred glyph is a picture in the atlas.
constexpr float kMaxGlyphBlurSigma = 24.0f;

// The coverage of a glyph blurred by `sigma` pixels, larger on every side by what the blur
// reaches. Blurred glyph by glyph, as Skia does with a mask filter on text.
const valdi_glass::GlyphEntry* blurredGlyph(const SkTypeface& typeface,
                                            SkGlyphID glyph,
                                            float pixelSize,
                                            float sigma,
                                            valdi_glass::TextAtlas& atlas) {
    const auto sizeQ4 = static_cast<uint64_t>(std::lround(pixelSize * 4.0f));
    const auto sigmaQ4 = static_cast<uint64_t>(std::lround(sigma * 4.0f));
    uint64_t hash = 1469598103934665603ULL;
    for (uint64_t part : {static_cast<uint64_t>(typeface.uniqueID()), static_cast<uint64_t>(glyph), sizeQ4, sigmaQ4, uint64_t{0xB1}}) {
        hash = (hash ^ part) * 1099511628211ULL;
    }
    const uint64_t key = valdi_glass::TextAtlas::hashed_key(hash);
    if (const auto* cached = atlas.use(key)) return cached;

    SkipRasterizedGlyph sharp;
    if (!typeface.rasterizeGlyph(glyph, pixelSize, sharp)) return nullptr;
    if (sharp.width <= 0 || sharp.height <= 0) return atlas.insert_r8_glyph(key, 0, 0, 0.0f, 0.0f, 0.0f, nullptr);

    const int reach = static_cast<int>(std::ceil(sigma * 3.0f));
    std::vector<float> kernel(static_cast<size_t>(reach) * 2 + 1);
    float total = 0.0f;
    for (int i = -reach; i <= reach; ++i) {
        const float weight = std::exp(-static_cast<float>(i * i) / (2.0f * sigma * sigma));
        kernel[static_cast<size_t>(i + reach)] = weight;
        total += weight;
    }
    const int w = sharp.width + reach * 2;
    const int h = sharp.height + reach * 2;
    std::vector<float> rows(static_cast<size_t>(w) * static_cast<size_t>(h), 0.0f);
    for (int y = 0; y < sharp.height; ++y) {
        for (int x = 0; x < sharp.width; ++x) {
            const float coverage = sharp.alpha[static_cast<size_t>(y * sharp.width + x)] / total;
            if (coverage == 0.0f) continue;
            float* out = &rows[static_cast<size_t>((y + reach) * w + x)];
            for (size_t k = 0; k < kernel.size(); ++k) out[k] += coverage * kernel[k];
        }
    }
    std::vector<uint8_t> blurred(rows.size());
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            float sum = 0.0f;
            for (int k = std::max(-reach, -y); k <= std::min(reach, h - 1 - y); ++k) {
                sum += rows[static_cast<size_t>((y + k) * w + x)] * kernel[static_cast<size_t>(k + reach)];
            }
            blurred[static_cast<size_t>(y * w + x)] = static_cast<uint8_t>(std::min(255.0f, sum / total + 0.5f));
        }
    }
    return atlas.insert_r8_glyph(key,
                                 w,
                                 h,
                                 static_cast<float>(sharp.bearingX - reach),
                                 static_cast<float>(sharp.bearingY + reach),
                                 0.0f,
                                 blurred.data());
}

// The group of the scene a faded layer and what is in it are pushed into, while this lives. Groups do
// not nest: inside one, the opacity of a layer goes to each thing in it.
struct FadingLayer {
    FadingLayer(valdi_glass::GlassScene& scene, float own, float inherited) : _scene(scene) {
        _opened = own < 0.999f && scene.open_group == 0;
        if (_opened) scene.begin_group(own);
        content = _opened ? inherited : inherited * own;
    }
    ~FadingLayer() {
        if (_opened) _scene.end_group();
    }
    FadingLayer(const FadingLayer&) = delete;
    FadingLayer& operator=(const FadingLayer&) = delete;

    // The opacity left for what is pushed to have of its own.
    float content = 1.0f;

private:
    valdi_glass::GlassScene& _scene;
    bool _opened = false;
};

// How a run of glyphs is drawn.
struct GlyphStyle {
    valdi_glass::Vec4 color;
    uint32_t clipId = 0;
    uint32_t vibrancy = 0;
    // In place of the colour, when set.
    const SkShader* gradient = nullptr;
    float gradientOpacity = 1.0f;
    // In the units of the blob; 0 for sharp glyphs.
    float blurSigma = 0.0f;
    bool snapToPixels = false;
};

// Draws the glyphs of a blob laid out in units of 1/`unitsPerPoint` of `space`'s points. Laid out
// once, whatever the transform: what a scale changes is the density the glyphs are rasterised at.
void pushTextBlob(const SkTextBlob& blob,
                  const valdi_glass::LayerSpace& space,
                  float unitsPerPoint,
                  const GlyphStyle& style,
                  valdi_glass::GlassScene& scene,
                  valdi_glass::TextAtlas& atlas) {
    const float pointsPerUnit = 1.0f / unitsPerPoint;
    // At that density a glyph is as many pixels as the layout's units say, times this.
    const float density = std::max(scene.scale_factor, 1.0f) * pointsPerUnit;
    const bool transformed = space.is_transformed();

    for (const auto& run : blob.runs()) {
        SkTypeface* tf = run.font.getTypeface();
        if (!tf) continue;
        const float unitSize = run.font.getSize();
        // 1 for text that is drawn at the size and density it was laid out for.
        float rasterScale = space.raster_scale() * density;
        if (std::fabs(rasterScale - 1.0f) < 0.01f) rasterScale = 1.0f;
        if (rasterScale > 1.0f) rasterScale = std::max(1.0f, std::min(rasterScale, kMaxGlyphPixelSize / std::max(unitSize, 1.0f)));
        const float pxSize = unitSize * rasterScale;
        const uint32_t pxSizeQ2 = static_cast<uint32_t>(std::clamp(static_cast<int>(std::round(pxSize * 4.0f)), 1, 65535));
        const float sigma = std::min(style.blurSigma * rasterScale, kMaxGlyphBlurSigma);
        const bool blurred = sigma >= 0.25f;
        // Points of the space for a pixel of the picture of a glyph.
        const float pointsPerPixel = pointsPerUnit / rasterScale;

        const size_t count = std::min(run.glyphs.size(), run.points.size());
        // The entries this run was last drawn with, unless one of the atlas's has gone since.
        // Asked for each run anew: a glyph of the run before may have taken the place of one of
        // this run's, which this frame has not used yet.
        const bool cacheValid = !blurred && run.cachedAtlasEpoch == atlas.eviction_epoch() &&
                                run.cachedRasterScale == rasterScale && run.cachedGlyphEntries.size() == count;
        if (!cacheValid && !blurred) {
            run.cachedGlyphEntries.assign(count, nullptr);
            run.cachedRasterScale = rasterScale;
        }
        // The atlas had no room for a glyph of this run: it is asked for again next frame.
        bool refused = false;

        for (size_t i = 0; i < count; ++i) {
            const SkGlyphID gid = run.glyphs[i];
            if (gid == 0) continue;
            const valdi_glass::GlyphEntry* ge = nullptr;
            if (blurred) {
                ge = blurredGlyph(*tf, gid, pxSize, sigma, atlas);
            } else if (cacheValid) {
                ge = static_cast<const valdi_glass::GlyphEntry*>(run.cachedGlyphEntries[i]);
                if (ge) atlas.touch(*ge);
            } else {
                const uint64_t gkey = valdi_glass::TextAtlas::glyph_key(tf->uniqueID(), pxSizeQ2, gid);
                ge = atlas.use(gkey);
                if (!ge) {
                    SkipRasterizedGlyph rast;
                    if (tf->rasterizeGlyph(gid, pxSize, rast)) {
                        ge = atlas.insert_r8_glyph(gkey,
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

            const valdi_glass::Rect box{run.points[i].fX * pointsPerUnit + ge->bearing_x * pointsPerPixel,
                                        run.points[i].fY * pointsPerUnit - ge->bearing_y * pointsPerPixel,
                                        static_cast<float>(ge->width) * pointsPerPixel,
                                        static_cast<float>(ge->height) * pointsPerPixel};
            if (style.gradient != nullptr) {
                pushMaskedGradient(scene,
                                   makeGradient(*style.gradient,
                                                SkMatrix::Scale(pointsPerUnit, pointsPerUnit),
                                                space,
                                                box,
                                                style.gradientOpacity,
                                                style.clipId),
                                   *ge,
                                   space);
                continue;
            }
            valdi_glass::MonoSpriteInstance ms{};
            valdi_glass::set_atlas_place(ms, *ge);
            if (transformed || rasterScale != 1.0f) {
                valdi_glass::set_place(ms, space.place(box));
                valdi_glass::mirror_picture(ms, space);
            } else {
                // In pixels, which the units of the layout are.
                float x = space.x * unitsPerPoint + run.points[i].fX + ge->bearing_x;
                float y = space.y * unitsPerPoint + run.points[i].fY - ge->bearing_y;
                if (style.snapToPixels) {
                    x = std::round(x);
                    y = std::round(y);
                }
                ms.x = x * pointsPerUnit;
                ms.y = y * pointsPerUnit;
                ms.w = box.w;
                ms.h = box.h;
            }
            ms.color_r = style.color.r;
            ms.color_g = style.color.g;
            ms.color_b = style.color.b;
            ms.color_a = style.color.a;
            ms.clip_id = style.clipId;
            ms.vibrancy = style.vibrancy;
            scene.push_mono_sprite(ms);
        }
        if (!cacheValid && !blurred) {
            run.cachedAtlasEpoch = refused ? 0 : atlas.eviction_epoch();
        }
    }
}

valdi_glass::ImageSource imageSource(const SkImage& image) {
    return {
        valdi_glass::TextAtlas::image_key(image.uniqueID()),
        static_cast<uint32_t>(std::max(image.width(), 0)),
        static_cast<uint32_t>(std::max(image.height(), 0)),
        image.pixelData() != nullptr ? image.pixelData()->bytes() : nullptr,
        image.rowBytes(),
    };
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
    valdi_glass::set_corners(g, space.corners(cornersOf(layer), bounds.w, bounds.h, true));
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
    g.roughness = std::clamp(opt.roughness, 0.0f, 1.0f) * effOpacity;
    g.body_inset = space.length(std::max(opt.body_inset, 0.0f));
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

namespace {

// The light of a LightLayer among the glasses that are in the scene by now. It is traced here, on
// the glasses of this very frame, so it keeps to them while they move, fuse and part.
void emitLight(const SkipOpticalState& opt,
               const valdi_glass::LayerSpace& space,
               const valdi_glass::Rect& bounds,
               float opacity,
               uint32_t clipId,
               valdi_glass::GlassScene& scene) {
    constexpr float kDegree = 3.14159265358979f / 180.0f;
    float power = opt.light_power * opacity;
    valdi_glass::Vec4 color = opt.light_color;
    if (opt.light_temperature > 0.0f) {
        const float kelvin = valdi_glass::cooled(opt.light_temperature, opt.light_age);
        const valdi_glass::Vec4 heat = valdi_glass::blackbody_color(kelvin);
        color = {color.r * heat.r, color.g * heat.g, color.b * heat.b, color.a};
        power *= valdi_glass::blackbody_brightness(kelvin);
    }
    if (power <= 0.002f || opt.light_reach <= 0.0f) return;

    const float angle = opt.light_angle * kDegree;
    const valdi_glass::Vec2 toward = space.vector({std::cos(angle), std::sin(angle)});
    valdi_glass::LightSource source;
    source.at = space.point({bounds.w * 0.5f, bounds.h * 0.5f});
    source.angle = std::atan2(toward.y, toward.x);
    source.aperture = space.length(opt.light_aperture);
    source.spread = opt.light_spread * kDegree;
    source.color = {color.r, color.g, color.b, opt.light_cover};
    source.power = power;
    source.rays = static_cast<uint32_t>(std::clamp(opt.light_rays, 1.0f, 64.0f));
    source.bands = static_cast<uint32_t>(std::clamp(opt.light_bands, 1.0f, 32.0f));
    source.index = std::clamp(opt.light_index, 1.0f, 3.0f);
    source.dispersion = opt.light_dispersion;
    source.absorption = opt.light_absorption * 0.01f / std::max(space.length(1.0f), 1e-3f);
    source.reach = space.length(opt.light_reach);
    source.length = space.length(opt.light_length);
    source.rayleigh = space.length(opt.light_rayleigh);

    constexpr float kBeyond = 40.0f;
    const valdi_glass::Rect seen = scene.clip_bounds(0);
    const valdi_glass::Rect region{seen.x - kBeyond, seen.y - kBeyond, seen.w + kBeyond * 2.0f, seen.h + kBeyond * 2.0f};
    const valdi_glass::GlassOutline glasses(opt.light_through_glass ? std::span<const valdi_glass::GlassInstance>(scene.glasses)
                                                                    : std::span<const valdi_glass::GlassInstance>());
    valdi_glass::push_light(scene, valdi_glass::trace_light(source, glasses, region), space.length(opt.light_waist), clipId);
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
    outScene.dissolve_groups();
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
    const float own = layer.getOpacity();
    if (inheritedOpacity * own * outScene.open_group_opacity() <= 0.001f) return;
    // A layer that is faded fades as one with what is in it.
    const FadingLayer fading(outScene, own, inheritedOpacity);
    const float effOpacity = fading.content;
    const float glassOpacity = effOpacity * outScene.open_group_opacity();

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

    // A tilted layer lies, with everything in it, in a plane of its own.
    const valdi_glass::Rect flat = space.bounds(bounds);
    const uint32_t outerClip = clipId;
    clipId = outScene.push_plane(clipId, flat, valdi_glass::Tilt::sine(opt.tilt_x), valdi_glass::Tilt::sine(opt.tilt_y));
    const bool isTilted = outScene.in_plane(clipId);

    // 0. Cull what lies outside the active clip. Clip 0 is the viewport, so this also drops
    // layers parked off screen, such as a closed sheet or banner. A layer that clips holds its
    // whole subtree inside its box, so the subtree goes with it; under any other layer the
    // children may reach past the box, and only what the layer draws itself is dropped.
    bool drawsOwnPrimitives = true;
    // A plane has no bounds, so the one who is tilted is held against what the plane is in.
    if (const auto box = clipId != outerClip ? valdi_glass::on_surface(outScene.clips, clipId, flat) : flat;
        box.w > 0.01f && box.h > 0.01f) {
        const valdi_glass::Rect cr = outScene.clip_bounds(outerClip);
        const float margin = std::max(kCullMargin, space.length(kCullMargin));
        if (box.x + box.w < cr.x - margin || box.x > cr.x + cr.w + margin ||
            box.y + box.h < cr.y - margin || box.y > cr.y + cr.h + margin) {
            if (layer.getChildrenSize() == 0 || layer.clipsToBounds() || scrollLayer != nullptr) {
                return;
            }
            drawsOwnPrimitives = false;
        }
    }

    const valdi_glass::Corners localCorners = cornersOf(layer);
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
    const valdi_glass::Corners corners = space.corners(localCorners, w, h, isUpright);
    // Text in a plane does not take its colour from what is behind it on the surface.
    uint32_t effVibrancy = isTilted ? 0u : opt.vibrancy != 0 ? opt.vibrancy : inheritedVibrancy;

    // 1. Direct GPU Dual-Layer ShadowInstance (from Valdi boxShadow OR Apple hasShadow props)
    if (!drawsOwnPrimitives) {
        // Culled: only the children are walked.
    } else if (opt.has_apple_shadow && opt.shadow_color.a * effOpacity > 0.001f) {
        valdi_glass::ShadowInstance ks{};
        valdi_glass::set_place(ks, surface);
        const valdi_glass::Vec2 offset = space.vector({0.0f, opt.shadow_offset_y});
        valdi_glass::set_corners(ks, corners);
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
        valdi_glass::set_corners(ks, corners);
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

    // A mesh gradient and a progressive blur have one radius: corners that differ are cut by a clip.
    const auto cornerClip = [&]() -> uint32_t {
        if (corners.shrink == 0) return clipId;
        return outScene.push_child_clip(clipId, surface.box, corners, opt.squircle_n);
    };

    if (!drawsOwnPrimitives) {
        // Culled: only the children are walked.
    } else if (isSubdued) {
        valdi_glass::QuadInstance q{};
        valdi_glass::set_place(q, surface);
        valdi_glass::set_corners(q, corners);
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
                layer, space, surfaceMode, glassDepth > 0, clipId, glassOpacity));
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
        jg.refract_strength = space.length(opt.refract_strength) * glassOpacity;
        jg.blur_lod = opt.blur_lod;
        jg.rim_intensity = opt.rim_intensity * glassOpacity;
        jg.tint_r = opt.glass_tint.r;
        jg.tint_g = opt.glass_tint.g;
        jg.tint_b = opt.glass_tint.b;
        jg.tint_a = opt.glass_tint.a * glassOpacity;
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
        mg.radius = corners.radius;
        mg.squircle_n = opt.squircle_n;
        mg.time_sec = opt.mesh_time;
        mg.clip_id = cornerClip();
        outScene.push_mesh_gradient(mg);
    } else if (opt.kind == SkipOpticalKind::Light) {
        emitLight(opt, space, bounds, effOpacity, clipId, outScene);
    } else if (opt.kind == SkipOpticalKind::Aurora) {
        valdi_glass::Aurora aurora;
        aurora.sky = space.place_upright(bounds);
        aurora.time = opt.aurora_time;
        aurora.energy = std::clamp(opt.aurora_energy, 0.0f, 1.0f) * effOpacity;
        aurora.touch = space.point({opt.aurora_touch_x, opt.aurora_touch_y});
        aurora.pull = std::clamp(opt.aurora_pull, 0.0f, 1.0f);
        valdi_glass::push_light(outScene, valdi_glass::aurora_curtain(aurora), valdi_glass::aurora_waist(aurora), clipId);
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
        vb.tint_a = opt.glass_tint.a * glassOpacity;
        vb.max_blur_lod = opt.var_blur_max_lod;
        vb.radius = corners.radius;
        vb.squircle_n = opt.squircle_n;
        vb.clip_id = cornerClip();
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
        valdi_glass::set_corners(ps, corners);
        ps.squircle_n = opt.squircle_n;
        ps.clip_id = clipId;
        outScene.push_poly_sprite(ps, opt.external_texture.texture_id);
    } else {
        // Background (a colour or a gradient), Border -> Direct GPU instances!
        auto& gw = layer.getGradientWrapper();
        const bool hasGradient = gw.hasGradient();
        const bool hasBg = !hasGradient && layer.getBackgroundColor().getAlpha() > 0;
        const bool hasBorder = layer.getBorderWidth() > 0.001f && layer.getBorderColor().getAlpha() > 0;
        if (hasGradient) {
            // In place of the background colour.
            Paint paint;
            gw.update(Rect::makeXYWH(0, 0, w, h));
            gw.applyToPaint(paint);
            if (const SkShader* shader = gradientOf(paint.getSkValue())) {
                auto g = makeGradient(*shader, SkMatrix::I(), space, bounds, effOpacity, clipId);
                valdi_glass::set_corners(g, corners);
                g.squircle_n = opt.squircle_n;
                outScene.push_gradient(g);
            }
        }
        if (hasBg || hasBorder) {
            valdi_glass::Vec4 c1 = hasBg ? snapColorToLinear(layer.getBackgroundColor(), effOpacity) : valdi_glass::Vec4{0, 0, 0, 0};
            valdi_glass::Vec4 c2 = hasBg && opt.has_bg_end ? opt.bg_color_end : c1;
            if (hasBg && opt.has_bg_end) c2.a *= effOpacity;
            valdi_glass::Vec4 bc = hasBorder ? snapColorToLinear(layer.getBorderColor(), effOpacity)
                                             : valdi_glass::Vec4{0, 0, 0, 0};

            valdi_glass::QuadInstance q{};
            valdi_glass::set_place(q, surface);
            valdi_glass::set_corners(q, corners);
            q.fill_r = c1.r; q.fill_g = c1.g; q.fill_b = c1.b; q.fill_a = c1.a;
            q.fill2_r = c2.r; q.fill2_g = c2.g; q.fill2_b = c2.b; q.fill2_a = c2.a;
            q.edge_r = bc.r; q.edge_g = bc.g; q.edge_b = bc.b; q.edge_a = bc.a;
            q.edge_width = hasBorder ? space.length(static_cast<float>(layer.getBorderWidth())) : 0.0f;
            q.squircle_n = opt.squircle_n;
            q.flags = surfaceQuadFlags | (opt.diagonal_gradient ? valdi_glass::kQuadDiagonalGradientBit : 0u);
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
        Rect localBounds = Rect::makeXYWH(0, 0, w, h);
        Rect fit = localBounds.makeFittingSize(
            Size::make(static_cast<Scalar>(skImg.width()), static_cast<Scalar>(skImg.height())),
            imageLayer->getFittingSizeMode());
        const auto shown = space.place({fit.x(), fit.y(), fit.width(), fit.height()});
        const valdi_glass::ImageSource source = imageSource(skImg);
        if (const auto picture = atlas.place_image(source, shown.box.w * outScene.scale_factor, shown.box.h * outScene.scale_factor)) {
            const auto placed = space.place(bounds);
            uint32_t imgClip = clipId;
            if (fit.x() < 0.0f || fit.y() < 0.0f || fit.width() > w || fit.height() > h) {
                imgClip = outScene.push_child_clip(clipId, placed.box, space.corners(localCorners, w, h), opt.squircle_n, placed.rotation);
            }
            valdi_glass::PolySpriteInstance ps{};
            valdi_glass::set_place(ps, shown);
            valdi_glass::set_atlas_place(ps, *picture);
            if (imageLayer->shouldFlip()) std::swap(ps.u0, ps.u1);
            valdi_glass::mirror_picture(ps, space);
            ps.opacity = effOpacity;
            valdi_glass::set_corners(ps, corners);
            ps.squircle_n = opt.squircle_n;
            ps.clip_id = imgClip;
            outScene.push_image_sprite(ps, picture->texture);
        }
    } else if (shapeLayer != nullptr || spinnerLayer != nullptr) {
        const auto& content = layer.ensureAndGetCachedContent();
        if (content.picture != nullptr) {
            emitRecordedPictureCommands(
                *content.picture, layer.getLogger(), space, effOpacity, clipId, opt.squircle_n, surfaceQuadFlags, outScene, atlas);
        }
    }

    // 4. Recurse Children (clipped to this layer's rounded box inside the clips above it, with
    // LiquidGlass merge_group smin co-grouping!)
    uint32_t childClip = clipId;
    if (layer.clipsToBounds() || scrollLayer != nullptr) {
        const auto placed = space.place(bounds);
        childClip = outScene.push_child_clip(clipId, placed.box, space.corners(localCorners, w, h), opt.squircle_n, placed.rotation);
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
        const auto pushBar = [&](const Rect& rect, float radius, Color color, float alpha) {
            valdi_glass::QuadInstance bar{};
            valdi_glass::set_place(bar, space.place({rect.x(), rect.y(), rect.width(), rect.height()}));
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
        for (const auto& rect : editableTextLayer->getComposingUnderlineRects()) {
            pushBar(rect, 0.75f, editableTextLayer->getTextLayer().getTextColor(), 0.9f);
        }
        for (const auto& rect : editableTextLayer->getSelectionRects()) {
            pushBar(rect, 3.0f, caretColor, 0.32f);
        }
        if (const auto caret = editableTextLayer->getCaretRect()) {
            pushBar(*caret, 1.0f, caretColor, 1.0f);
        }
    }

    // 6. Red Line #1 Sandwich Completion: Emit GlassFg OVER children!
    if (isLiquidGlass) {
        outScene.push_glass_fg(glassIdx, 1);
        if (layer.getBorderWidth() > 0.001f && layer.getBorderColor().getAlpha() > 0) {
            auto bc = snapColorToLinear(layer.getBorderColor(), effOpacity);
            valdi_glass::QuadInstance bq{};
            valdi_glass::set_place(bq, surface);
            valdi_glass::set_corners(bq, corners);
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
                float insetY = std::clamp(std::max(6.0f, localCorners.radius * 0.68f), 6.0f, h * 0.35f);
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
                float insetX = std::clamp(std::max(6.0f, localCorners.radius * 0.68f), 6.0f, w * 0.35f);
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
            kid->optical().merge_group > 0 && !outScene.in_plane(childClipId)) {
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
                        childClipId, childOpacity * gk->getOpacity() * outScene.open_group_opacity()));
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
                                                     kidSpace.corners(cornersOf(*gk), gw, gh),
                                                     gk->optical().squircle_n,
                                                     placed.rotation);
                }
                uint32_t gVib = gk->optical().vibrancy != 0 ? gk->optical().vibrancy : childVibrancy;
                const FadingLayer fading(outScene, gk->getOpacity(), childOpacity);
                emitChildrenWithGlassFusion(*gk, kidSpace, fading.content, gClip,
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
    // what is scaled is the drawn glyphs. An animated frame does not lay them out anew either.
    const float w = static_cast<float>(textLayer.getFrame().width());
    const float h = static_cast<float>(textLayer.getFrame().height());
    if (w <= 0.1f || h <= 0.1f) return;
    if (textLayer.getText().isEmpty() && textLayer.getAttributedText() == nullptr) return;

    auto origin = Point::makeEmpty();
    auto& layout = textLayer.resolveTextLayout(origin);
    const float displayScale = std::max(1.0f, textLayer.getResources()->getDisplayScale());
    const float invScale = 1.0f / displayScale;
    const Color defColor = textLayer.getTextColor();

    // Where the layout's units, pixels at the display's scale, land.
    const auto textSpace = space.moved({origin.x, origin.y});
    const SkMatrix unitsToText = SkMatrix::Scale(invScale, invScale);

    // The gradient that takes the place of the text's colour.
    Paint gradientPaint;
    const SkShader* gradient = nullptr;
    if (auto& wrapper = textLayer.getTextGradient(); wrapper.hasGradient()) {
        wrapper.update(layout.getBounds());
        wrapper.applyToPaint(gradientPaint);
        gradient = gradientOf(gradientPaint.getSkValue());
    }

    // The shadow of all of the text lies under all of it.
    const TextShadow shadow = textLayer.getTextShadow();
    const bool shadowShows = shadow.radius > 0 || shadow.offsetX != 0 || shadow.offsetY != 0;
    if (shadow.opacity > 0.0f && shadowShows) {
        const Color opaque = Color::makeARGB(0xFF, shadow.color.getRed(), shadow.color.getGreen(), shadow.color.getBlue());
        GlyphStyle style;
        style.color = snapColorToLinear(opaque, shadow.opacity * opacity);
        style.clipId = clipId;
        style.blurSigma = shadow.radius;
        const valdi_glass::Vec2 offset{shadow.offsetX * invScale, shadow.offsetY * invScale};
        for (const auto& ve : layout.getVisualEntries()) {
            if (ve.kind == TextLayoutVisualEntryKindBackground) continue;
            const float thickness = std::max(1.0f, ve.bounds.height() * invScale);
            valdi_glass::ShadowInstance line{};
            valdi_glass::set_place(line, textSpace.place({ve.bounds.x() * invScale, ve.bounds.y() * invScale, ve.bounds.width() * invScale, thickness}));
            const valdi_glass::Vec2 moved = textSpace.vector(offset);
            line.offset_x = moved.x;
            line.offset_y = moved.y;
            // The shader takes 0.58 of it as the sigma of the blur.
            line.blur = std::max(1.0f, textSpace.length(shadow.radius * invScale / 0.58f));
            line.color_r = style.color.r;
            line.color_g = style.color.g;
            line.color_b = style.color.b;
            line.color_a = style.color.a;
            line.squircle_n = 2.0f;
            line.clip_id = clipId;
            outScene.push_shadow(line);
        }
        for (const auto& entry : layout.getEntries()) {
            if (entry.textBlob != nullptr) {
                pushTextBlob(*entry.textBlob, textSpace.moved(offset), displayScale, style, outScene, atlas);
            }
        }
    }

    auto emitVisualEntries = [&](bool predraw) {
        for (const auto& ve : layout.getVisualEntries()) {
            if (ve.predraw != predraw) continue;
            Color vc = ve.color.value_or(defColor);
            const bool inGradient = gradient != nullptr && ve.kind != TextLayoutVisualEntryKindBackground;
            if (vc.getAlpha() == 0 && !inGradient) continue;
            auto lin = snapColorToLinear(vc, opacity);
            Rect ptsRect = Rect::makeXYWH(ve.bounds.x() * invScale + origin.x,
                                          ve.bounds.y() * invScale + origin.y,
                                          ve.bounds.width() * invScale,
                                          std::max(1.0f, ve.bounds.height() * invScale));
            if (inGradient) {
                outScene.push_gradient(makeGradient(*gradient,
                                                    unitsToText,
                                                    textSpace,
                                                    {ve.bounds.x() * invScale, ve.bounds.y() * invScale, ptsRect.width(), ptsRect.height()},
                                                    opacity,
                                                    clipId));
                continue;
            }
            valdi_glass::QuadInstance q{};
            valdi_glass::set_place(q, space.place({ptsRect.x(), ptsRect.y(), ptsRect.width(), ptsRect.height()}));
            valdi_glass::set_corners(q, space.corners(cornersOf(ve.borderRadius, ptsRect), ptsRect.width(), ptsRect.height()));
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
    const bool snapToDevicePx = (clipId == 0) && !textSpace.is_transformed();

    for (const auto& entry : layout.getEntries()) {
        if (entry.textBlob == nullptr) continue;
        Color runColor = entry.color.value_or(defColor);
        if (runColor.getAlpha() == 0 && gradient == nullptr) continue;
        GlyphStyle style;
        style.color = snapColorToLinear(runColor, opacity);
        style.clipId = clipId;
        style.vibrancy = vibrancy;
        style.gradient = gradient;
        style.gradientOpacity = opacity;
        style.snapToPixels = snapToDevicePx;
        pushTextBlob(*entry.textBlob, textSpace, displayScale, style, outScene, atlas);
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

void SkipGlassSceneBuilder::reportUnsupported(Valdi::ILogger& logger, Unsupported what, const char* description) {
    const uint32_t bit = 1u << static_cast<uint32_t>(what);
    if ((_reported & bit) != 0) return;
    _reported |= bit;
    VALDI_WARN(logger, "Drawing: {}. This is said once.", description);
}

void SkipGlassSceneBuilder::emitRecordedPictureCommands(const SkPicture& pic,
                                                        Valdi::ILogger& logger,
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
        uint32_t clip = 0;
    };
    std::vector<State> stack;
    stack.push_back({SkMatrix::I(), opacity, clipId});

    const auto cornersOfPath = [](const SkPath& path) -> valdi_glass::Corners {
        const auto& r = path.simpleRadii();
        return {r[0], r[2], r[4], r[6]};
    };
    // A rounded rectangle of `at`, in a colour or a gradient, filled or outlined.
    const auto pushBox = [&](const State& state,
                             const valdi_glass::LayerSpace& at,
                             const SkMatrix& paintToSpace,
                             const SkRect& r,
                             const valdi_glass::Corners& corners,
                             float curvature,
                             uint32_t flags,
                             const SkPaint& paint) {
        const valdi_glass::Rect box{r.fLeft, r.fTop, r.width(), r.height()};
        const valdi_glass::Corners placed = at.corners(corners, box.w, box.h);
        const bool isStroke = paint.getStyle() == SkPaint::kStroke_Style;
        if (const SkShader* gradient = isStroke ? nullptr : gradientOf(paint)) {
            auto g = makeGradient(*gradient, paintToSpace, at, box, paint.getAlphaf() * state.alpha, state.clip);
            valdi_glass::set_corners(g, placed);
            g.squircle_n = curvature;
            outScene.push_gradient(g);
            return;
        }
        const auto col = skColorToLinear(paint.getColor(), state.alpha);
        valdi_glass::QuadInstance q{};
        valdi_glass::set_place(q, at.place(box));
        valdi_glass::set_corners(q, placed);
        if (isStroke) {
            q.edge_r = col.r; q.edge_g = col.g; q.edge_b = col.b; q.edge_a = col.a;
            q.edge_width = at.length(paint.getStrokeWidth());
        } else {
            q.fill_r = q.fill2_r = col.r;
            q.fill_g = q.fill2_g = col.g;
            q.fill_b = q.fill2_b = col.b;
            q.fill_a = q.fill2_a = col.a;
        }
        q.squircle_n = curvature;
        q.flags = flags;
        q.clip_id = state.clip;
        outScene.push_quad(q);
    };

    for (const auto& cmd : pic.commands()) {
        State& state = stack.back();
        switch (cmd.kind) {
            case SkipDrawOpKind::Save:
                stack.push_back(State(state));
                break;
            case SkipDrawOpKind::SaveLayer: {
                State next = state;
                if (cmd.hasPaint) next.alpha *= cmd.paint.getAlphaf();
                stack.push_back(next);
                break;
            }
            case SkipDrawOpKind::Restore:
                if (stack.size() > 1) stack.pop_back();
                break;
            case SkipDrawOpKind::Concat:
                state.mat.preConcat(cmd.matrix);
                break;
            case SkipDrawOpKind::ClipRect: {
                const auto placed = spaceUnder(space, state.mat).place({cmd.rect.fLeft, cmd.rect.fTop, cmd.rect.width(), cmd.rect.height()});
                state.clip = outScene.push_child_clip(state.clip, placed.box, {}, 2.0f, placed.rotation);
                break;
            }
            case SkipDrawOpKind::ClipPath: {
                const auto at = spaceUnder(space, state.mat);
                const bool simple = cmd.path.simpleShape() != SkPath::SimpleShape::None;
                const SkRect r = simple ? cmd.path.simpleRect() : cmd.path.getBounds();
                const bool isOval = cmd.path.simpleShape() == SkPath::SimpleShape::Oval;
                if (!simple || (isOval && std::fabs(r.width() - r.height()) > 0.5f)) {
                    reportUnsupported(logger, Unsupported::ClipPath, "a clip that is neither a rounded rectangle nor a circle cuts to the box around it");
                }
                const auto placed = at.place({r.fLeft, r.fTop, r.width(), r.height()});
                const auto corners = simple ? at.corners(cornersOfPath(cmd.path), r.width(), r.height()) : valdi_glass::Corners{};
                state.clip = outScene.push_child_clip(state.clip, placed.box, corners, isOval ? 2.0f : squircleN, placed.rotation);
                break;
            }
            case SkipDrawOpKind::DrawRect:
                pushBox(state, spaceUnder(space, state.mat), SkMatrix::I(), cmd.rect, {}, squircleN, quadFlags, cmd.paint);
                break;
            case SkipDrawOpKind::DrawPath: {
                SkPath p = cmd.path;
                p.transform(state.mat);
                if (p.simpleShape() != SkPath::SimpleShape::None) {
                    const bool oval = p.simpleShape() == SkPath::SimpleShape::Oval;
                    pushBox(state, space, state.mat, p.simpleRect(), cornersOfPath(p), oval ? 2.0f : squircleN, oval ? 0u : quadFlags, cmd.paint);
                    break;
                }
                SkRect localB{};
                const auto* mask = rasterizeOrGetVectorPath(p, cmd.paint, outScene.scale_factor * space.raster_scale(), localB, atlas);
                if (mask == nullptr) break;
                const valdi_glass::Rect box{localB.fLeft, localB.fTop, localB.width(), localB.height()};
                if (const SkShader* gradient = gradientOf(cmd.paint)) {
                    pushMaskedGradient(outScene,
                                       makeGradient(*gradient, state.mat, space, box, cmd.paint.getAlphaf() * state.alpha, state.clip),
                                       *mask,
                                       space);
                    break;
                }
                const auto col = skColorToLinear(cmd.paint.getColor(), state.alpha);
                valdi_glass::MonoSpriteInstance ms{};
                valdi_glass::set_place(ms, space.place(box));
                valdi_glass::set_atlas_place(ms, *mask);
                valdi_glass::mirror_picture(ms, space);
                ms.color_r = col.r; ms.color_g = col.g; ms.color_b = col.b; ms.color_a = col.a;
                ms.clip_id = state.clip;
                outScene.push_mono_sprite(ms);
                break;
            }
            case SkipDrawOpKind::DrawImageRect: {
                const SkRect& src = cmd.srcRect;
                if (cmd.image == nullptr || src.width() <= 0.0f || src.height() <= 0.0f) break;
                const auto at = spaceUnder(space, state.mat);
                const auto shown = at.place({cmd.rect.fLeft, cmd.rect.fTop, cmd.rect.width(), cmd.rect.height()});
                const auto source = imageSource(*cmd.image);
                // All of the picture would be this much larger than the part of it that is shown.
                const float whole_w = static_cast<float>(source.width) / src.width();
                const float whole_h = static_cast<float>(source.height) / src.height();
                const auto picture = atlas.place_image(
                    source, shown.box.w * whole_w * outScene.scale_factor, shown.box.h * whole_h * outScene.scale_factor);
                if (!picture) break;
                valdi_glass::PolySpriteInstance ps{};
                valdi_glass::set_place(ps, shown);
                valdi_glass::set_atlas_place(ps, *picture);
                const auto within = [](float from, float to, float t) { return from + (to - from) * t; };
                const float u0 = ps.u0, u1 = ps.u1, v0 = ps.v0, v1 = ps.v1;
                ps.u0 = within(u0, u1, src.fLeft / static_cast<float>(source.width));
                ps.u1 = within(u0, u1, src.fRight / static_cast<float>(source.width));
                ps.v0 = within(v0, v1, src.fTop / static_cast<float>(source.height));
                ps.v1 = within(v0, v1, src.fBottom / static_cast<float>(source.height));
                valdi_glass::mirror_picture(ps, at);
                ps.opacity = state.alpha * (cmd.hasPaint ? cmd.paint.getAlphaf() : 1.0f);
                ps.squircle_n = 2.0f;
                ps.clip_id = state.clip;
                outScene.push_image_sprite(ps, picture->texture);
                break;
            }
            case SkipDrawOpKind::DrawTextBlob: {
                if (cmd.textBlob == nullptr) break;
                GlyphStyle style;
                style.color = skColorToLinear(cmd.paint.getColor(), state.alpha);
                style.clipId = state.clip;
                style.gradient = gradientOf(cmd.paint);
                style.gradientOpacity = cmd.paint.getAlphaf() * state.alpha;
                if (const auto* blur = cmd.paint.getMaskFilter()) style.blurSigma = blur->sigma();
                pushTextBlob(*cmd.textBlob, spaceUnder(space, state.mat).moved({cmd.point.fX, cmd.point.fY}), 1.0f, style, outScene, atlas);
                break;
            }
        }
    }
}

} // namespace snap::drawing
