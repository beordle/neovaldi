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
#include <array>
#include <cmath>
#include <numbers>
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

void setFill(valdi_glass::QuadInstance& q, const valdi_glass::Vec4& start, const valdi_glass::Vec4& end) {
    q.fill_r = start.r; q.fill_g = start.g; q.fill_b = start.b; q.fill_a = start.a;
    q.fill2_r = end.r; q.fill2_g = end.g; q.fill2_b = end.b; q.fill2_a = end.a;
}

void setFill(valdi_glass::QuadInstance& q, const valdi_glass::Vec4& color) {
    setFill(q, color, color);
}

void setEdge(valdi_glass::QuadInstance& q, const valdi_glass::Vec4& color, float width) {
    q.edge_r = color.r; q.edge_g = color.g; q.edge_b = color.b; q.edge_a = color.a;
    q.edge_width = width;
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
    const auto kind = shader->kind();
    const bool isGradient = kind == SkShader::Kind::LinearGradient || kind == SkShader::Kind::RadialGradient || kind == SkShader::Kind::SweepGradient;
    return isGradient ? shader : nullptr;
}

valdi_glass::GradientMixing mixingOf(const SkShader& shader) {
    using ColorSpace = SkGradientInterpolation::ColorSpace;
    switch (shader.interpolation().fColorSpace) {
        case ColorSpace::kOKLab: return valdi_glass::GradientMixing::Oklab;
        case ColorSpace::kSRGBLinear: return valdi_glass::GradientMixing::Light;
        case ColorSpace::kDestination: break;
    }
    return valdi_glass::GradientMixing::Encoded;
}

valdi_glass::Vec4 colorOf(SkColor color) {
    const auto c = SkColor4f::FromColor(color);
    return {c.fR, c.fG, c.fB, c.fA};
}

// Rectangle `r` of `space` filled with a gradient. `toSpace` takes the coordinates the gradient
// was made in to those of `space`.
valdi_glass::GradientInstance makeGradient(const SkShader& shader,
                                           const SkMatrix& toSpace,
                                           const valdi_glass::LayerSpace& space,
                                           const valdi_glass::Rect& r,
                                           float opacity,
                                           uint32_t clipId,
                                           valdi_glass::ColorModel colorModel) {
    valdi_glass::GradientInstance g{};
    valdi_glass::set_place(g, space.place(r));
    g.opacity = opacity;
    g.clip_id = clipId;
    const auto mixing = mixingOf(shader);
    g.flags = static_cast<uint32_t>(mixing) << valdi_glass::kGradientMixingShift;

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
    } else if (shader.kind() == SkShader::Kind::SweepGradient) {
        const SkPoint c = shader.radialCenter();
        const auto center = space.in_box(r, mapPoint(m, c));
        const auto start = space.in_box(r, mapPoint(m, {c.fX + 1.0f, c.fY}));
        g.line_x0 = center.x;
        g.line_y0 = center.y;
        const auto quarter = space.in_box(r, mapPoint(m, {c.fX, c.fY + 1.0f}));
        // Where the gradient's own axes lie in the box. An angle is that of a point as the gradient sees it:
        // stretched back, and turned by its start. (No box is seen askew, so nothing says how much.)
        const float ax = start.x - center.x, ay = start.y - center.y;
        const float bx = quarter.x - center.x, by = quarter.y - center.y;
        const float area = ax * by - ay * bx;
        const float turned = std::atan2(area < 0.0f ? ay : -ay, area < 0.0f ? -by : by);
        // The shader counts from the left, in turns.
        g.line_x1 = 0.5f + turned / (2.0f * std::numbers::pi_v<float>);
        g.line_y1 = area / std::max(ay * ay + by * by, 1e-6f);
        g.flags |= valdi_glass::kGradientConicBit;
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
    const auto stopOf = [&](size_t i) { return valdi_glass::gradient_stop(mixing, colorModel, colorOf(colors[i])); };
    if (given <= count) {
        for (size_t i = 0; i < count; ++i) valdi_glass::set_gradient_stop(g, static_cast<uint32_t>(i), positions[i], stopOf(i));
    } else {
        // More stops than an instance holds: its colours at even steps between the ends.
        for (size_t i = 0; i < count; ++i) {
            const float at = positions.front() + (positions[given - 1] - positions.front()) * static_cast<float>(i) / static_cast<float>(count - 1);
            size_t next = 1;
            while (next + 1 < given && positions[next] < at) ++next;
            const float span = positions[next] - positions[next - 1];
            const float t = span > 0.0f ? std::clamp((at - positions[next - 1]) / span, 0.0f, 1.0f) : 1.0f;
            const auto a = stopOf(next - 1), b = stopOf(next);
            valdi_glass::set_gradient_stop(g, static_cast<uint32_t>(i), at,
                                           {a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t});
        }
    }
    g.flags |= static_cast<uint32_t>(count) << valdi_glass::kGradientStopsShift;
    return g;
}

// One colour, as a gradient of a single stop: paint that no light falls on.
valdi_glass::GradientInstance makeFlatPaint(SkColor color,
                                            const valdi_glass::LayerSpace& space,
                                            const valdi_glass::Rect& r,
                                            float opacity,
                                            uint32_t clipId) {
    valdi_glass::GradientInstance g{};
    valdi_glass::set_place(g, space.place(r));
    g.opacity = opacity;
    g.clip_id = clipId;
    // Encoded, which is the same in any scene.
    valdi_glass::set_gradient_stop(g, 0, 0.0f, valdi_glass::gradient_stop(valdi_glass::GradientMixing::Encoded, {}, colorOf(color)));
    g.flags = 1u << valdi_glass::kGradientStopsShift;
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
    if (!typeface.rasterizeGlyph(glyph, pixelSize, 0.0f, sharp)) return nullptr;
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

// The look of a layer with what is in it, beside its opacity.
valdi_glass::GroupLook groupLookOf(const SkipOpticalState& opt) {
    valdi_glass::GroupLook look = valdi_glass::kPlainGroupLook;
    look.blur = opt.content_blur;
    look.blend = static_cast<uint32_t>(opt.blend_mode);
    look.recolors = opt.recolors ? 1u : 0u;
    static_assert(sizeof(look.recolor) == sizeof(opt.recolor));
    std::memcpy(look.recolor, opt.recolor.data(), sizeof(look.recolor));
    return look;
}

// Whether a layer has to be drawn as one picture, with no glass in it that parts it.
bool isSealed(const SkipOpticalState& opt) {
    return opt.isolated || opt.recolors || opt.blend_mode != valdi_glass::BlendMode::Normal;
}

// While it lives, what is pushed is in a group of the layer's, when the layer needs one. A layer that is only
// faded and is in a group that is only faded needs none: its opacity goes into what is pushed, which
// shows the same but where that lies over itself.
struct GroupedLayer {
    GroupedLayer(valdi_glass::GlassScene& scene, const Layer& layer, float inherited, uint32_t clipId) : clip(clipId), _scene(scene) {
        const float own = layer.getOpacity();
        const SkipOpticalState& opt = layer.optical();
        valdi_glass::GroupLook look = groupLookOf(opt);
        look.opacity = own;
        // The blur is of what is there, and the clip cuts the picture that has it. What is out of reach
        // of the clip still is not drawn.
        const bool cutsBlurred = clipId != 0 && look.blur > 0.0f && opt.blend_mode != valdi_glass::BlendMode::DestinationIn && scene.is_rect_clip(clipId);
        if (cutsBlurred) look.clip_id = clipId;
        const bool needs = isSealed(opt) || !valdi_glass::is_only_faded(look) || (own < 0.999f && scene.open_group == 0);
        _opened = needs && scene.begin_group(look);
        if (_opened && cutsBlurred) {
            constexpr float kReach = 2.0f;  // Of a blur, in its spreads: four standard deviations.
            const float reach = look.blur * kReach;
            const valdi_glass::Rect seen = scene.clip_bounds(clipId);
            clip = scene.push_clip({seen.x - reach, seen.y - reach, seen.w + 2.0f * reach, seen.h + 2.0f * reach});
        }
        content = _opened ? inherited : inherited * own;
        // A mask that cannot be one is not something to look at.
        drawn = _opened || opt.blend_mode != valdi_glass::BlendMode::DestinationIn;
    }
    ~GroupedLayer() {
        if (_opened) _scene.end_group();
    }
    GroupedLayer(const GroupedLayer&) = delete;
    GroupedLayer& operator=(const GroupedLayer&) = delete;

    // The opacity left for what is pushed to have of its own.
    float content = 1.0f;
    // The clip for what is in it.
    uint32_t clip = 0;
    bool drawn = true;

private:
    valdi_glass::GlassScene& _scene;
    bool _opened = false;
};

// In pixels. A glyph up to this size begins at a quarter of a pixel, a larger one at a half.
constexpr float kFineGlyphSize = 36.0f;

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
    // Whether it lies on the pixels of the surface: its baseline on the edge of one, and each glyph
    // begins at a quarter of one.
    bool onPixels = false;
    // Pixels drawn for one of the screen, in each direction.
    float pixelsPerScreenPixel = 1.0f;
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

        const bool onPixels = style.onPixels && rasterScale == 1.0f && !blurred;
        // Places are in quarters of a pixel, and a glyph is at each or at every other of them. Half a
        // pixel is as fine for a glyph of many pixels, and each quarter takes a picture of its own.
        const int phaseStep = pxSize > kFineGlyphSize ? 2 : 1;
        const auto toPhase = [phaseStep](float quarters) {
            return phaseStep * static_cast<int>(std::lround(quarters / static_cast<float>(phaseStep)));
        };
        const int originQ2 = onPixels ? toPhase(space.x * unitsPerPoint * 4.0f) : 0;
        // Off the pixels each glyph has one picture, which is none of the four.
        const uint32_t originPhase = onPixels ? static_cast<uint32_t>(originQ2) & 3u : 4u;
        const float baselineStep = std::max(style.pixelsPerScreenPixel, 1.0f);

        const size_t count = std::min(run.glyphs.size(), run.points.size());
        // The entries this run was last drawn with, unless one of the atlas's has gone since.
        // Asked for each run anew: a glyph of the run before may have taken the place of one of
        // this run's, which this frame has not used yet.
        const bool cacheValid = !blurred && run.cachedAtlasEpoch == atlas.eviction_epoch() &&
                                run.cachedRasterScale == rasterScale && run.cachedPhase == originPhase &&
                                run.cachedGlyphEntries.size() == count;
        if (!cacheValid && !blurred) {
            run.cachedGlyphEntries.assign(count, nullptr);
            run.cachedRasterScale = rasterScale;
            run.cachedPhase = originPhase;
        }
        // The atlas had no room for a glyph of this run: it is asked for again next frame.
        bool refused = false;

        for (size_t i = 0; i < count; ++i) {
            const SkGlyphID gid = run.glyphs[i];
            if (gid == 0) continue;
            const int glyphQ2 = onPixels ? originQ2 + toPhase(run.points[i].fX * 4.0f) : 0;
            const uint32_t phase = static_cast<uint32_t>(glyphQ2) & 3u;
            // Of the picture that is drawn.
            uint32_t drawnPhase = phase;
            const valdi_glass::GlyphEntry* ge = nullptr;
            if (blurred) {
                ge = blurredGlyph(*tf, gid, pxSize, sigma, atlas);
            } else if (cacheValid) {
                ge = static_cast<const valdi_glass::GlyphEntry*>(run.cachedGlyphEntries[i]);
                if (ge) atlas.touch(*ge);
            } else {
                const uint64_t gkey = valdi_glass::TextAtlas::glyph_key(tf->uniqueID(), pxSizeQ2, gid, phase);
                ge = atlas.use(gkey);
                const auto useOtherPhase = [&]() {
                    for (uint32_t other = 0; other < 4u && !ge && onPixels; ++other) {
                        ge = atlas.use(valdi_glass::TextAtlas::glyph_key(tf->uniqueID(), pxSizeQ2, gid, other));
                        if (ge) drawnPhase = other;
                    }
                    // Drawn less exactly, until there is room.
                    refused = refused || ge != nullptr;
                };
                if (!ge && atlas.is_crowded()) useOtherPhase();
                if (!ge) {
                    SkipRasterizedGlyph rast;
                    if (tf->rasterizeGlyph(gid, pxSize, static_cast<float>(phase) * 0.25f, rast)) {
                        ge = atlas.insert_r8_glyph(gkey,
                                                   rast.width,
                                                   rast.height,
                                                   static_cast<float>(rast.bearingX),
                                                   static_cast<float>(rast.bearingY),
                                                   0.0f,
                                                   rast.alpha.empty() ? nullptr : rast.alpha.data());
                        if (!ge) {
                            refused = true;
                            useOtherPhase();
                        }
                    }
                }
                run.cachedGlyphEntries[i] = ge;
            }
            if (!ge || ge->width == 0 || ge->height == 0) continue;

            valdi_glass::Rect box{run.points[i].fX * pointsPerUnit + ge->bearing_x * pointsPerPixel,
                                  run.points[i].fY * pointsPerUnit - ge->bearing_y * pointsPerPixel,
                                  static_cast<float>(ge->width) * pointsPerPixel,
                                  static_cast<float>(ge->height) * pointsPerPixel};
            if (onPixels) {
                const float x = std::round(static_cast<float>(glyphQ2 - static_cast<int>(drawnPhase)) / 4.0f);
                // A baseline halfway between two pixels goes to the same one however it came to be there.
                const float y = std::floor((space.y * unitsPerPoint + run.points[i].fY) / baselineStep + 0.5f + 1.0f / 64.0f) * baselineStep;
                box.x = (x + ge->bearing_x) * pointsPerUnit - space.x;
                box.y = (y - ge->bearing_y) * pointsPerUnit - space.y;
            }
            if (style.gradient != nullptr) {
                pushMaskedGradient(scene,
                                   makeGradient(*style.gradient,
                                                SkMatrix::Scale(pointsPerUnit, pointsPerUnit),
                                                space,
                                                box,
                                                style.gradientOpacity,
                                                style.clipId,
                                                scene.color_model),
                                   *ge,
                                   space);
                continue;
            }
            valdi_glass::MonoSpriteInstance ms{};
            valdi_glass::set_atlas_place(ms, *ge);
            valdi_glass::set_place(ms, space.place(box));
            valdi_glass::mirror_picture(ms, space);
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
    g.blur_lod = opt.drawn_blur_lod();
    g.tint_r = opt.glass_tint.r;
    g.tint_g = opt.glass_tint.g;
    g.tint_b = opt.glass_tint.b;
    g.tint_a = opt.glass_tint.a * effOpacity;
    g.rim_intensity = opt.rim_intensity * effOpacity;
    g.saturation = 1.0f + (opt.saturation - 1.0f) * effOpacity;
    g.squircle_n = opt.squircle_n;
    g.merge_group = opt.merge_group;
    g.merge_radius = space.length(std::max(opt.merge_radius, 0.0f));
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
    const uint32_t rippleQ = static_cast<uint32_t>(std::round(std::clamp(opt.glass_ripple, 0.0f, 1.0f) * 63.0f)) & valdi_glass::kGlassRippleMask;
    const uint32_t bloomGloom = opt.glass_noir ? 3u : (opt.glass_bloom ? 1u : (opt.glass_gloom ? 2u : 0u));
    g.flags = valdi_glass::pack_glass_flags(opt.material_flags, mode, isNested) |
                  valdi_glass::glass_magnitude_flags(bounds.w, bounds.h, g.edr_specular_gain) |
                  (opt.glass_no_bleed ? valdi_glass::kGlassNoBleedBit : 0u) |
                  (opt.glass_conic_specular ? valdi_glass::kGlassConicSpecularBit : 0u) |
                  (opt.glass_motion_blur ? valdi_glass::kGlassMotionBlurBit : 0u) |
                  (rippleQ << valdi_glass::kGlassRippleShift) |
                  ((bloomGloom & valdi_glass::kGlassBloomGloomMask) << valdi_glass::kGlassBloomGloomShift) |
                  ((opt.glass_distort & valdi_glass::kGlassDistortMask) << valdi_glass::kGlassDistortShift) |
                  ((opt.glass_mosaic & valdi_glass::kGlassMosaicMask) << valdi_glass::kGlassMosaicShift) |
                  (opt.glass_zoom_blur ? valdi_glass::kGlassZoomBlurBit : 0u) |
                  (opt.glass_chromatic_rim ? valdi_glass::kGlassChromaticRimBit : 0u) |
                  (opt.glass_fluted ? valdi_glass::kGlassFlutedBit : 0u) |
                  (opt.glass_thermal ? valdi_glass::kGlassThermalBit : 0u);
    g.clip_id = clipId;
    return g;
}

// Fast analytical polyline stroke/fill coverage rasterizer for rare vector paths (<spinner> arcs / <shape> icons)
bool isEvenOdd(const SkPath& path) { return path.getFillType() == SkPathFillType::kEvenOdd; }

uint64_t hashVectorPath(const SkPath& path, float strokeW, bool isStroke, int pxW, int pxH) {
    uint64_t h = 1469598103934665603ULL;
    auto mix = [&](uint64_t v) { h ^= v; h *= 1099511628211ULL; };
    mix(static_cast<uint64_t>(pxW));
    mix(static_cast<uint64_t>(pxH));
    mix(static_cast<uint64_t>(isStroke ? 1 : isEvenOdd(path) ? 2 : 0));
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
        if (v == SkPath::kConic_Verb) mix(static_cast<uint64_t>(static_cast<int64_t>(std::round(it.conicWeight() * 1024.0f))));
    }
    return valdi_glass::TextAtlas::hashed_key(h);
}

// Into how many straight parts a curve has to be cut to stay within a tenth of a pixel of itself. `bend` is the greatest
// second difference of its points, in pixels, and `factor` is n(n-1)/8 for a curve of degree n (Wang's formula).
int partsOfCurve(float bend, float factor) {
    constexpr float kTolerance = 0.1f;
    return std::clamp(static_cast<int>(std::ceil(std::sqrt(factor * bend / kTolerance))), 1, 256);
}

float secondDifference(SkPoint a, SkPoint b, SkPoint c) { return std::hypot(a.fX - 2 * b.fX + c.fX, a.fY - 2 * b.fY + c.fY); }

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
    // The room in the atlas is bounded: a larger path is drawn at a lower resolution and scaled up as a sprite.
    scaleFactor = std::min(scaleFactor, kMaxPathMaskSide / std::max(b.width(), b.height()));
    // Its pixels are those of its layer, wherever the path begins: between them, every edge would be drawn twice as soft.
    b.fLeft = std::floor(b.fLeft * scaleFactor) / scaleFactor;
    b.fTop = std::floor(b.fTop * scaleFactor) / scaleFactor;

    int pxW = std::max(1, static_cast<int>(std::ceil(b.width() * scaleFactor)));
    int pxH = std::max(1, static_cast<int>(std::ceil(b.height() * scaleFactor)));
    // What the whole pixels cover: in a box without the last part of one, the picture would be squeezed.
    outLocalBoundsPts =
        SkRect::MakeXYWH(b.fLeft, b.fTop, static_cast<float>(pxW) / scaleFactor, static_cast<float>(pxH) / scaleFactor);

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
            const int parts = partsOfCurve(secondDifference(pts[0], pts[1], pts[2]) * scaleFactor, 0.25f);
            for (int k = 1; k <= parts; ++k) {
                float t = static_cast<float>(k) / static_cast<float>(parts), mt = 1.0f - t;
                SkPoint cur = toPx({mt * mt * pts[0].fX + 2 * mt * t * pts[1].fX + t * t * pts[2].fX,
                                    mt * mt * pts[0].fY + 2 * mt * t * pts[1].fY + t * t * pts[2].fY});
                segs.push_back({prev.fX, prev.fY, cur.fX, cur.fY});
                prev = cur;
            }
        } else if (v == SkPath::kConic_Verb) {
            // Part of a circle or an ellipse: a quadratic whose middle point has a weight.
            SkPoint prev = toPx(pts[0]);
            const float w = it.conicWeight();
            const int parts = partsOfCurve(secondDifference(pts[0], pts[1], pts[2]) * scaleFactor * std::max(1.0f, w), 0.25f);
            for (int k = 1; k <= parts; ++k) {
                float t = static_cast<float>(k) / static_cast<float>(parts), mt = 1.0f - t;
                const float a = mt * mt, m = 2 * mt * t * w, c = t * t, sum = a + m + c;
                SkPoint cur = toPx({(a * pts[0].fX + m * pts[1].fX + c * pts[2].fX) / sum,
                                    (a * pts[0].fY + m * pts[1].fY + c * pts[2].fY) / sum});
                segs.push_back({prev.fX, prev.fY, cur.fX, cur.fY});
                prev = cur;
            }
        } else if (v == SkPath::kCubic_Verb) {
            SkPoint prev = toPx(pts[0]);
            const float bend = std::max(secondDifference(pts[0], pts[1], pts[2]), secondDifference(pts[1], pts[2], pts[3]));
            const int parts = partsOfCurve(bend * scaleFactor, 0.75f);
            for (int k = 1; k <= parts; ++k) {
                float t = static_cast<float>(k) / static_cast<float>(parts), mt = 1.0f - t;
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
    const bool evenOdd = isEvenOdd(path);
    // A pixel is changed by the segments this near to it, and what is filled also by those that its row crosses.
    const float reach = isStroke ? strokeRadiusPx + 0.5f : 0.5f;
    std::vector<Seg> row;
    for (int y = 0; y < pxH; ++y) {
        float py = y + 0.5f;
        row.clear();
        for (const auto& s : segs) {
            if (std::min(s.y0, s.y1) <= py + reach && std::max(s.y0, s.y1) >= py - reach) row.push_back(s);
        }
        if (row.empty()) continue;
        for (int x = 0; x < pxW; ++x) {
            float px = x + 0.5f;
            float minDist2 = 1e18f;
            int winding = 0;
            for (const auto& s : row) {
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
                const bool inside = evenOdd ? (winding & 1) != 0 : winding != 0;
                float sd = inside ? -dist : dist;
                cov = std::clamp(0.5f - sd, 0.0f, 1.0f);
            }
            buf[static_cast<size_t>(y * pxW + x)] = static_cast<uint8_t>(cov * 255.0f + 0.5f);
        }
    }
    return atlas.insert_r8_glyph(key, pxW, pxH, 0.0f, 0.0f, 0.0f, buf.data());
}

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

// What a layer hands down to what is in it: the space its points are in, and what of the layers
// above still applies there.
struct Place {
    valdi_glass::LayerSpace space;
    // The opacity what is pushed has to have of its own (see GroupedLayer).
    float opacity = 1.0f;
    uint32_t clip = 0;
    // How many surfaces that show the backdrop this is on top of.
    uint32_t glassDepth = 0;
    uint32_t vibrancy = 0;
    // In a picture that nothing may part (isSealed). What shows the backdrop cannot be in it: a glass is its tint, as on
    // another glass, and a progressive blur and a shaped glass are left out.
    bool sealed = false;
};

// One layer being drawn, measured once. `w`, `h` and `bounds` are in its own points; `surface` and
// `corners` are where its box lands.
struct DrawnLayer {
    DrawnLayer(Layer& drawn, const Place& place, float openGroupOpacity)
        : layer(drawn),
          opt(drawn.optical()),
          at(place),
          w(static_cast<float>(drawn.getFrame().width())),
          h(static_cast<float>(drawn.getFrame().height())),
          bounds{0.0f, 0.0f, w, h},
          localCorners(cornersOf(drawn)),
          glassOpacity(place.opacity * openGroupOpacity),
          isGlass(opt.kind == SkipOpticalKind::LiquidGlass),
          // This is where the mode of the glass is decided, from what the surface asked for and
          // where it sits.
          mode(place.sealed ? valdi_glass::GlassSurfaceMode::Platter : valdi_glass::place_glass_surface(opt.is_lens(), place.glassDepth > 0)),
          quadFlags((opt.keycap ? valdi_glass::kQuadKeycapBit : 0u) |
                    (opt.inner_shadow ? valdi_glass::kQuadInnerShadowBit : 0u) |
                    (opt.inner_glow ? valdi_glass::kQuadInnerGlowBit : 0u) |
                    (opt.bevel_emboss ? valdi_glass::kQuadBevelEmbossBit : 0u) |
                    (opt.smooth_emboss ? valdi_glass::kQuadSmoothEmbossBit : 0u) |
                    (opt.inner_bevel_emboss ? valdi_glass::kQuadInnerBevelEmbossBit : 0u) |
                    (opt.emboss_colorize ? valdi_glass::kQuadEmbossColorizeBit : 0u) |
                    (opt.brushed_metal ? valdi_glass::kQuadBrushedMetalBit : 0u) |
                    (opt.conic_gradient ? valdi_glass::kQuadConicGradientBit : 0u) |
                    (opt.lens_flare ? valdi_glass::kQuadLensFlareBit : 0u) |
                    (opt.spot_vignette ? valdi_glass::kQuadSpotVignetteBit : 0u) |
                    (opt.atmosphere_glow ? valdi_glass::kQuadAtmosphereBit : 0u) |
                    ((static_cast<uint32_t>(std::round(std::clamp(opt.dissolve, 0.0f, 1.0f) * 15.0f)) & valdi_glass::kQuadDissolveMask) << valdi_glass::kQuadDissolveShift) |
                    (((opt.page_fold != 0u ? opt.page_fold : (opt.tap_ripple > 0.001f ? 3u : 0u)) & valdi_glass::kQuadPageFoldMask) << valdi_glass::kQuadPageFoldShift) |
                    (opt.sunbeams ? valdi_glass::kQuadSunbeamsBit : 0u) |
                    ((opt.surface_material & valdi_glass::kQuadSurfaceMaterialMask) << valdi_glass::kQuadSurfaceMaterialShift) |
                    (opt.film_halation ? valdi_glass::kQuadFilmHalationBit : 0u) |
                    (opt.crt_scanline ? valdi_glass::kQuadCrtScanlineBit : 0u) |
                    (opt.halftone_dots ? valdi_glass::kQuadHalftoneDotsBit : 0u) |
                    (opt.glitch_chroma ? valdi_glass::kQuadGlitchChromaBit : 0u) |
                    (opt.gold_leaf ? valdi_glass::kQuadGoldLeafBit : 0u) |
                    (opt.edge_light ? (static_cast<uint32_t>(valdi_glass::QuadMode::EdgeLight) << valdi_glass::kQuadModeShift) : 0u)) {
        // Glass, a mesh gradient and a progressive blur are drawn upright
        // (LayerSpace::place_upright), and the shadow and the border of such a layer go with it. Where
        // it was turned, it is upright in a plane that is turned (SceneWriter::drawLayer).
        const bool upright = drawsGlass() || opt.kind == SkipOpticalKind::JfaGlass ||
                             opt.kind == SkipOpticalKind::MeshGradient || opt.kind == SkipOpticalKind::VariableBlur;
        surface = upright ? valdi_glass::PlacedRect{at.space.place_upright(bounds), 0.0f} : at.space.place(bounds);
        corners = at.space.corners(localCorners, w, h, upright);
    }

    // Glass does not sample other glass. A glass inside a glass would sample the wallpaper again
    // and paint over its parent, so it is a platter: its tint as a fill on the parent's surface,
    // with no backdrop and bend of its own, and over that the edge of liquid glass. The exception is
    // a clear lens (a selection droplet on a frosted track), which is meant to show the backdrop sharply.
    // So is a flat pane whose tint lets nothing through: that is all there is to see of it.
    bool drawsPlatter() const { return isGlass && (mode == valdi_glass::GlassSurfaceMode::Platter || showsOnlyTint()); }
    bool showsOnlyTint() const {
        const bool lit = opt.rim_intensity > 0.0f || opt.inner_shadow_strength > 0.0f || opt.outer_stroke_alpha > 0.0f || opt.edr_specular_gain > 0.0f;
        return mode != valdi_glass::GlassSurfaceMode::Lens && opt.glass_tint.a * glassOpacity >= 1.0f && !lit && opt.roughness <= 0.0f && opt.body_inset <= 0.0f && opt.glass_ripple <= 0.0f &&
               !opt.glass_no_bleed && !opt.glass_conic_specular && !opt.glass_motion_blur && !opt.glass_bloom && !opt.glass_gloom && !opt.glass_noir &&
               opt.glass_distort == 0 && opt.glass_mosaic == 0 && !opt.glass_zoom_blur && !opt.glass_chromatic_rim && !opt.glass_fluted && !opt.glass_thermal &&
               opt.material_flags == static_cast<uint32_t>(valdi_glass::GlassProfile::Liquid) << valdi_glass::kGlassProfileShift;
    }
    // An edge has no angle, so a platter that is turned has none.
    bool drawsPlatterEdge() const {
        constexpr uint32_t kProfile = valdi_glass::kGlassProfileMask << valdi_glass::kGlassProfileShift;
        return drawsPlatter() && !at.sealed && opt.rim_intensity * glassOpacity > 0.001f && surface.rotation == 0.0f &&
               (opt.material_flags & kProfile) ==
                   static_cast<uint32_t>(valdi_glass::GlassProfile::Liquid) << valdi_glass::kGlassProfileShift;
    }
    bool drawsGlass() const { return isGlass && !drawsPlatter(); }

    bool hasBorder() const { return layer.getBorderWidth() > 0.001f && layer.getBorderColor().getAlpha() > 0; }

    // Its box, with nothing in it yet.
    valdi_glass::QuadInstance box() const {
        valdi_glass::QuadInstance q{};
        valdi_glass::set_place(q, surface);
        valdi_glass::set_corners(q, corners);
        q.squircle_n = opt.squircle_n;
        q.flags = quadFlags;
        q.clip_id = at.clip;
        return q;
    }

    void addBorder(valdi_glass::QuadInstance& q) const {
        setEdge(q, snapColorToLinear(layer.getBorderColor(), at.opacity), at.space.length(static_cast<float>(layer.getBorderWidth())));
    }

    Layer& layer;
    const SkipOpticalState& opt;
    Place at;
    float w;
    float h;
    valdi_glass::Rect bounds;
    valdi_glass::Corners localCorners;
    // Glass reads what is behind it, so it is never drawn in a group: the opacity of an open one is
    // its own to apply.
    float glassOpacity;
    bool isGlass;
    valdi_glass::GlassSurfaceMode mode;
    // The flags of the rectangles it draws as its own surface.
    uint32_t quadFlags;
    valdi_glass::PlacedRect surface;
    valdi_glass::Corners corners;
};

// Puts another compositor layer in force, if one is asked for, while this lives.
struct InCompositorLayer {
    InCompositorLayer(valdi_glass::GlassScene& scene, valdi_glass::CompositorLayer layer)
        : _scene(scene), _before(scene.active_layer) {
        if (layer != valdi_glass::CompositorLayer::Auto) scene.active_layer = layer;
    }
    ~InCompositorLayer() { _scene.active_layer = _before; }
    InCompositorLayer(const InCompositorLayer&) = delete;
    InCompositorLayer& operator=(const InCompositorLayer&) = delete;

private:
    valdi_glass::GlassScene& _scene;
    valdi_glass::CompositorLayer _before;
};

// Writes one scene: walks a tree of layers and pushes what each draws, in painter's order.
class SceneWriter {
public:
    SceneWriter(valdi_glass::GlassScene& scene, valdi_glass::TextAtlas& atlas, valdi_glass::EmojiSprites* emojiSprites, uint32_t& reported)
        : _scene(scene), _atlas(atlas), _emojiSprites(emojiSprites), _reported(reported) {}

    void drawLayer(Layer& layer, const Place& parent);

    // Whether a scroll among the layers drawn was moving.
    bool scrollIsMoving() const {
        return _scrollIsMoving;
    }

private:
    bool _scrollIsMoving = false;

    void drawChildren(Layer& parent, const Place& inside);
    void drawFusedGlass(Layer& parent, size_t first, size_t end, const Place& inside);

    bool isOutsideClip(const DrawnLayer& d, uint32_t within) const;
    uint32_t clipToBox(Layer& layer, const Place& at);
    uint32_t clipToFadingEdges(const ScrollLayer& layer, const Place& at, uint32_t box);

    // What a layer draws itself, in the order it is drawn; drawChildren comes after drawContent.
    void drawShadow(const DrawnLayer& d);
    uint32_t drawSurface(const DrawnLayer& d);
    void drawBox(const DrawnLayer& d);
    void drawJfaGlass(const DrawnLayer& d);
    void drawMeshGradient(const DrawnLayer& d);
    void drawVariableBlur(const DrawnLayer& d);
    void drawAurora(const DrawnLayer& d);
    void drawEffect(const DrawnLayer& d);
    void drawExternalTexture(const DrawnLayer& d);
    void drawContent(const DrawnLayer& d);
    void drawImage(const DrawnLayer& d, const ImageLayer& imageLayer);
    void drawText(TextLayer& textLayer, const Place& at);
    void drawPicture(const SkPicture& picture, const DrawnLayer& d);
    void drawEditing(EditableTextLayer& field, const Place& inside);
    void drawScrollIndicator(ScrollLayer& scrollLayer, const DrawnLayer& d, uint32_t clip);

    // What a recorded picture can ask for that is not drawn as asked.
    enum class Unsupported : uint32_t { ClipPath };
    // Says so in the log, once for each kind.
    void reportUnsupported(Valdi::ILogger& logger, Unsupported what, const char* description);

    valdi_glass::GlassScene& _scene;
    valdi_glass::TextAtlas& _atlas;
    valdi_glass::EmojiSprites* _emojiSprites;
    uint32_t& _reported; // Bits by Unsupported.
};

// Whether what the layer draws itself with cannot be turned: a glass that is one, a progressive blur
// and a mesh gradient are upright boxes.
bool hasNoAngle(const Layer& layer, const Place& parent) {
    const auto& opt = layer.optical();
    switch (opt.kind) {
        case SkipOpticalKind::LiquidGlass:
            return !parent.sealed &&
                   valdi_glass::place_glass_surface(opt.is_lens(), parent.glassDepth > 0) != valdi_glass::GlassSurfaceMode::Platter;
        case SkipOpticalKind::MeshGradient:
        case SkipOpticalKind::VariableBlur:
            return true;
        default:
            return false;
    }
}

void SceneWriter::drawLayer(Layer& layer, const Place& parent) {
    const float own = layer.getOpacity();
    if (parent.opacity * _scene.open_group_opacity() <= 0.001f) return;
    const bool shows = layer.isVisible() && parent.opacity * own * _scene.open_group_opacity() > 0.001f;
    const bool masks = layer.optical().blend_mode == valdi_glass::BlendMode::DestinationIn;
    if (!shows && !masks) return;
    // A layer that is faded fades as one with what is in it.
    const GroupedLayer grouped(_scene, layer, parent.opacity, parent.clip);
    if (!grouped.drawn) return;
    if (masks) {
        // There is a mask also where nothing is drawn in it: it leaves nothing.
        valdi_glass::QuadInstance nothing{};
        valdi_glass::set_place(nothing, parent.space.place({0.0f, 0.0f, 1.0f, 1.0f}));
        nothing.clip_id = grouped.clip;
        _scene.push_quad(nothing);
        if (!shows) return;
    }
    // One picture is in one compositor layer.
    const InCompositorLayer in(_scene, parent.sealed ? valdi_glass::CompositorLayer::Auto : layer.optical().compositor_layer);

    Place at = parent;
    at.space = skipLayerSpace(layer, parent.space);
    at.clip = grouped.clip;
    at.opacity = grouped.content;
    at.sealed = parent.sealed || isSealed(layer.optical());
    if (layer.optical().vibrancy != 0) at.vibrancy = layer.optical().vibrancy;
    // A tilted layer lies, with everything in it, in a plane of its own. So does a turned one whose
    // instances have no angle: the plane is turned for it. At a quarter turn those are exact as they are.
    const valdi_glass::Rect frame{0.0f, 0.0f, layer.getFrame().width(), layer.getFrame().height()};
    float turn = 0.0f;
    if (hasNoAngle(layer, parent) && !at.space.is_square_on() && !_scene.in_plane(grouped.clip)) {
        turn = at.space.rotation;
        at.space = at.space.unturned(frame);
    }
    at.clip = _scene.push_plane(grouped.clip,
                                at.space.bounds(frame),
                                valdi_glass::Tilt::sine(layer.optical().tilt_x),
                                valdi_glass::Tilt::sine(layer.optical().tilt_y),
                                turn);
    // Text in a plane does not take its colour from what is behind it on the surface.
    if (_scene.in_plane(at.clip) || at.sealed) at.vibrancy = 0;
    const DrawnLayer d(layer, at, _scene.open_group_opacity());

    auto* scrollLayer = dynamic_cast<ScrollLayer*>(&layer);
    const bool clips = layer.clipsToBounds() || scrollLayer != nullptr;

    // A layer that clips holds its whole subtree inside its box, so the subtree goes with it; under
    // any other layer the children may reach past the box, and only what the layer draws itself is
    // dropped.
    const bool culled = isOutsideClip(d, grouped.clip);
    if (culled && (clips || layer.getChildrenSize() == 0)) return;
    if (scrollLayer != nullptr && scrollLayer->isActivelyScrolling()) _scrollIsMoving = true;

    uint32_t glass = 0;
    if (!culled) {
        drawShadow(d);
        glass = drawSurface(d);
        drawContent(d);
    }

    Place inside = at;
    if (clips) inside.clip = clipToBox(layer, at);
    const uint32_t box = inside.clip;
    if (scrollLayer != nullptr) inside.clip = clipToFadingEdges(*scrollLayer, at, inside.clip);
    if (d.isGlass || d.opt.kind == SkipOpticalKind::VariableBlur) ++inside.glassDepth;
    // A glass on an effect shows the effect, not what the glass the effect is on shows.
    if (d.opt.kind == SkipOpticalKind::Effect) inside.glassDepth = 0;
    drawChildren(layer, inside);

    if (!culled) {
        if (auto* field = dynamic_cast<EditableTextLayer*>(&layer); field != nullptr && field->isFocused()) {
            drawEditing(*field, inside);
        }
        // The rim and the highlights of a glass lie over what is in it, and its border over those.
        if (d.drawsGlass()) {
            _scene.push_glass_fg(glass, 1);
            if (d.hasBorder()) {
                auto border = d.box();
                d.addBorder(border);
                _scene.push_quad(border);
            }
        }
    }
    if (scrollLayer != nullptr) drawScrollIndicator(*scrollLayer, d, box);
}

// Glasses that share a merge group and follow one another are drawn as one, so that the shader can
// fuse them.
void SceneWriter::drawChildren(Layer& parent, const Place& inside) {
    const bool tilted = _scene.in_plane(inside.clip);
    const auto fuses = [tilted, &inside](Layer* kid) {
        return !tilted && !inside.sealed && kid != nullptr && kid->isVisible() && kid->optical().kind == SkipOpticalKind::LiquidGlass && kid->optical().merge_group > 0;
    };
    const bool inEffect = parent.optical().kind == SkipOpticalKind::Effect;
    const size_t count = parent.getChildrenSize();
    for (size_t i = 0; i < count;) {
        const auto kid = parent.getChild(i);
        // Its images are for the effect to draw (drawEffect).
        if (inEffect && dynamic_cast<const EffectImageLayer*>(kid.get()) != nullptr) {
            ++i;
            continue;
        }
        if (!fuses(kid.get())) {
            if (kid != nullptr) drawLayer(*kid, inside);
            ++i;
            continue;
        }
        size_t end = i + 1;
        for (; end < count; ++end) {
            const auto next = parent.getChild(end);
            if (!fuses(next.get()) || next->optical().merge_group != kid->optical().merge_group ||
                next->optical().compositor_layer != kid->optical().compositor_layer) {
                break;
            }
        }
        drawFusedGlass(parent, i, end, inside);
        i = end;
    }
}

void SceneWriter::drawFusedGlass(Layer& parent, size_t first, size_t end, const Place& inside) {
    const InCompositorLayer in(_scene, parent.getChild(first)->optical().compositor_layer);
    // A fused group on another glass stays glass, so that it can fuse: its frosted members are
    // platters that keep their body, with a weaker bend and no shadow.
    const bool nested = inside.glassDepth > 0;
    uint32_t firstGlass = 0;
    for (size_t i = first; i < end; ++i) {
        const auto member = parent.getChild(i);
        const uint32_t glass = _scene.push_glass_bg(
            makeGlassInstanceFromLayer(*member,
                                       skipLayerSpace(*member, inside.space),
                                       valdi_glass::place_glass_surface(member->optical().is_lens(), nested),
                                       nested,
                                       inside.clip,
                                       inside.opacity * member->getOpacity() * _scene.open_group_opacity()));
        if (i == first) firstGlass = glass;
    }
    for (size_t i = first; i < end; ++i) {
        const auto member = parent.getChild(i);
        Place within = inside;
        within.space = skipLayerSpace(*member, inside.space);
        ++within.glassDepth;
        if (member->optical().vibrancy != 0) within.vibrancy = member->optical().vibrancy;
        const GroupedLayer grouped(_scene, *member, inside.opacity, inside.clip);
        within.opacity = grouped.content;
        within.clip = grouped.clip;
        if (member->clipsToBounds()) within.clip = clipToBox(*member, within);
        drawChildren(*member, within);
    }
    _scene.push_glass_fg(firstGlass, static_cast<uint32_t>(end - first));
}

// Clip 0 is the viewport, so this also tells layers parked off screen, such as a closed sheet or
// banner. `within` is the clip the layer is drawn in: a plane has no bounds, so a layer that is
// tilted is held, where it is seen, against what its plane is in.
bool SceneWriter::isOutsideClip(const DrawnLayer& d, uint32_t within) const {
    const auto flat = d.at.space.bounds(d.bounds);
    const auto box = d.at.clip != within ? valdi_glass::on_surface(_scene.clips, d.at.clip, flat) : flat;
    if (box.w <= 0.01f || box.h <= 0.01f) return false;
    const valdi_glass::Rect clip = _scene.clip_bounds(within);
    const float margin = std::max(kCullMargin, d.at.space.length(kCullMargin));
    return box.x + box.w < clip.x - margin || box.x > clip.x + clip.w + margin ||
           box.y + box.h < clip.y - margin || box.y > clip.y + clip.h + margin;
}

// The clip that cuts to the layer's rounded box, inside the one in force. `at.space` is the layer's.
uint32_t SceneWriter::clipToBox(Layer& layer, const Place& at) {
    const float w = static_cast<float>(layer.getFrame().width());
    const float h = static_cast<float>(layer.getFrame().height());
    const auto placed = at.space.place({0.0f, 0.0f, w, h});
    return _scene.push_child_clip(at.clip, placed.box, at.space.corners(cornersOf(layer), w, h), layer.optical().squircle_n, placed.rotation);
}

// What scrolls fades towards the edges of its layer that ask for it, inside `box`, the clip to the layer.
uint32_t SceneWriter::clipToFadingEdges(const ScrollLayer& layer, const Place& at, uint32_t box) {
    const auto edges = layer.getFadingEdges();
    if (edges.leading <= 0.0f && edges.trailing <= 0.0f) return box;
    const bool across = layer.isHorizontal();
    const float w = static_cast<float>(layer.getFrame().width()), h = static_cast<float>(layer.getFrame().height());
    const auto placed = at.space.place({0.0f, 0.0f, w, h});
    const float leading = at.space.length(edges.leading), trailing = at.space.length(edges.trailing);
    const auto fade = across ? valdi_glass::ClipFade{leading, 0.0f, trailing, 0.0f} : valdi_glass::ClipFade{0.0f, leading, 0.0f, trailing};
    return _scene.push_child_clip(box, placed.box, {}, 4.0f, placed.rotation, fade);
}

void SceneWriter::drawShadow(const DrawnLayer& d) {
    const auto shadow = [&](valdi_glass::Vec4 color, valdi_glass::Vec2 offset, float blur) {
        valdi_glass::ShadowInstance s{};
        valdi_glass::set_place(s, d.surface);
        valdi_glass::set_corners(s, d.corners);
        const valdi_glass::Vec2 moved = d.at.space.vector(offset);
        s.offset_x = moved.x;
        s.offset_y = moved.y;
        s.blur = blur;
        s.color_r = color.r;
        s.color_g = color.g;
        s.color_b = color.b;
        s.color_a = color.a;
        s.squircle_n = d.opt.squircle_n;
        s.clip_id = d.at.clip;
        return s;
    };
    if (d.opt.has_apple_shadow && d.opt.shadow_color.a * d.at.opacity > 0.001f) {
        // Two: a wide one, and a tight one close under the edge.
        valdi_glass::Vec4 color = d.opt.shadow_color;
        color.a *= d.at.opacity;
        const auto wide = shadow(color, {0.0f, d.opt.shadow_offset_y}, d.at.space.length(d.opt.shadow_blur));
        _scene.push_shadow(wide);
        auto tight = wide;
        tight.blur = wide.blur * 0.28f;
        tight.offset_x = wide.offset_x * 0.25f;
        tight.offset_y = wide.offset_y * 0.25f;
        tight.color_a = wide.color_a * 0.45f;
        _scene.push_shadow(tight);
    } else if (const auto& box = d.layer.getBoxShadow(); box != nullptr && box->getColor().getAlpha() > 0) {
        _scene.push_shadow(shadow(snapColorToLinear(box->getColor(), d.at.opacity),
                                  {box->getOffset().width, box->getOffset().height},
                                  std::max(1.0f, d.at.space.length(box->getBlurAmount() * 2.0f))));
    }
}

// The index of the glass, when that is what it draws.
uint32_t SceneWriter::drawSurface(const DrawnLayer& d) {
    switch (d.opt.kind) {
        case SkipOpticalKind::LiquidGlass:
            if (d.drawsGlass()) {
                return _scene.push_glass_bg(
                    makeGlassInstanceFromLayer(d.layer, d.at.space, d.mode, d.at.glassDepth > 0, d.at.clip, d.glassOpacity));
            } else {
                auto platter = d.box();
                valdi_glass::Vec4 tint = d.opt.glass_tint;
                tint.a *= d.at.opacity;
                setFill(platter, tint);
                _scene.push_quad(platter);
                if (d.drawsPlatterEdge()) {
                    _scene.push_glass_edge(
                        makeGlassInstanceFromLayer(d.layer, d.at.space, d.mode, true, d.at.clip, d.glassOpacity));
                }
            }
            break;
        case SkipOpticalKind::JfaGlass:
            if (!d.at.sealed) drawJfaGlass(d);
            break;
        case SkipOpticalKind::MeshGradient: drawMeshGradient(d); break;
        case SkipOpticalKind::VariableBlur:
            if (!d.at.sealed) drawVariableBlur(d);
            break;
        case SkipOpticalKind::ExternalTexture: drawExternalTexture(d); break;
        case SkipOpticalKind::Light: emitLight(d.opt, d.at.space, d.bounds, d.at.opacity, d.at.clip, _scene); break;
        case SkipOpticalKind::Aurora: drawAurora(d); break;
        case SkipOpticalKind::Effect: drawEffect(d); break;
        default: drawBox(d); break;
    }
    return 0;
}

// The background, a colour or a gradient, and the border of a plain layer.
void SceneWriter::drawBox(const DrawnLayer& d) {
    Layer& layer = d.layer;
    auto& gradient = layer.getGradientWrapper();
    if (gradient.hasGradient()) {
        // In place of the background colour.
        Paint paint;
        gradient.update(Rect::makeXYWH(0, 0, d.w, d.h));
        gradient.applyToPaint(paint);
        if (const SkShader* shader = gradientOf(paint.getSkValue())) {
            auto g = makeGradient(*shader, SkMatrix::I(), d.at.space, d.bounds, d.at.opacity, d.at.clip, _scene.color_model);
            valdi_glass::set_corners(g, d.corners);
            g.squircle_n = d.opt.squircle_n;
            _scene.push_gradient(g);
        }
    }
    // CoreUI CUIOuterGlowKernel: emit a Gaussian outer glow pass behind the fill/border when `outerGlow` is set.
    if (d.opt.outer_glow) {
        auto glow = d.box();
        glow.flags = static_cast<uint32_t>(valdi_glass::QuadMode::Glow) << valdi_glass::kQuadModeShift;
        if (d.hasBorder()) {
            setEdge(glow, snapColorToLinear(layer.getBorderColor(), d.at.opacity),
                    d.at.space.length(std::max(static_cast<float>(layer.getBorderWidth()) * 2.5f, 8.0f)));
        } else {
            setEdge(glow, {0.86f, 0.93f, 1.0f, 0.65f * d.at.opacity}, d.at.space.length(12.0f));
        }
        _scene.push_quad(glow);
    }
    // A fill may begin with nothing and end in a colour.
    const bool endsInFill = d.opt.has_bg_end && d.opt.bg_color_end.a > 0.0f;
    const bool hasFill = !gradient.hasGradient() && (layer.getBackgroundColor().getAlpha() > 0 || endsInFill);
    const bool isEdgeLight = d.opt.edge_light;
    if (!hasFill && !d.hasBorder() && !isEdgeLight) return;
    auto q = d.box();
    q.phase = (d.opt.page_fold == 0u && d.opt.tap_ripple > 0.001f) ? std::clamp(d.opt.tap_ripple, 0.0f, 1.0f) : d.opt.edge_light_phase;
    if (d.opt.diagonal_gradient) q.flags |= valdi_glass::kQuadDiagonalGradientBit;
    if (hasFill) {
        const auto start = snapColorToLinear(layer.getBackgroundColor(), d.at.opacity);
        auto end = start;
        if (d.opt.has_bg_end) {
            end = d.opt.bg_color_end;
            end.a *= d.at.opacity;
        }
        setFill(q, start, end);
    } else if (isEdgeLight) {
        // Default Apple Intelligence tri-color ribbon (violet -> magenta -> cyan) when caller omits fill colors.
        setFill(q, {0.26f, 0.11f, 0.92f, d.at.opacity}, {0.90f, 0.16f, 0.48f, d.at.opacity});
    }
    if (d.hasBorder()) {
        d.addBorder(q);
    } else if (layer.getBorderColor().getAlpha() > 0) {
        // Carry borderColor as edge_color tint for optical shaders (conicGradient, embossColorize,
        // innerGlow, dissolve, sunbeams) while keeping edge_width = 0 so no outline is stroked.
        setEdge(q, snapColorToLinear(layer.getBorderColor(), d.at.opacity), 0.0f);
    } else if (isEdgeLight) {
        setEdge(q, {0.04f, 0.52f, 0.94f, d.at.opacity}, d.at.space.length(10.0f));
    }
    _scene.push_quad(q);
}

void SceneWriter::drawAurora(const DrawnLayer& d) {
    valdi_glass::Aurora aurora;
    aurora.sky = d.at.space.place_upright(d.bounds);
    aurora.time = d.opt.aurora_time;
    aurora.energy = std::clamp(d.opt.aurora_energy, 0.0f, 1.0f) * d.at.opacity;
    aurora.touch = d.at.space.point({d.opt.aurora_touch_x, d.opt.aurora_touch_y});
    aurora.pull = std::clamp(d.opt.aurora_pull, 0.0f, 1.0f);
    valdi_glass::push_light(_scene, valdi_glass::aurora_curtain(aurora), valdi_glass::aurora_waist(aurora), d.at.clip);
}

void SceneWriter::drawEffect(const DrawnLayer& d) {
    const auto& opt = d.opt;
    if (opt.effect_id == 0) return;
    valdi_glass::EffectInstance e{};
    valdi_glass::set_place(e, d.surface);
    valdi_glass::set_corners(e, d.corners);
    e.squircle_n = opt.squircle_n;
    e.opacity = d.at.opacity;
    e.clip_id = d.at.clip;
    e.effect = opt.effect_id;
    e.time_sec = opt.effect_time;
    e.touch_on = opt.effect_touch_on;
    e.touch_x = opt.effect_touch.x;
    e.touch_y = opt.effect_touch.y;
    e.tilt_x = opt.effect_tilt.x;
    e.tilt_y = opt.effect_tilt.y;
    for (uint32_t i = 0; i < valdi_glass::kEffectParamVectors; ++i) {
        const auto& v = opt.effect_params[i];
        e.params[i][0] = v.r;
        e.params[i][1] = v.g;
        e.params[i][2] = v.b;
        e.params[i][3] = v.a;
    }
    std::array<uint32_t, valdi_glass::kEffectImages> textures{};
    for (size_t i = 0; i < d.layer.getChildrenSize(); ++i) {
        const auto child = d.layer.getChild(i);
        const auto* source = dynamic_cast<const EffectImageLayer*>(child.get());
        if (source == nullptr || source->getImage() == nullptr || source->getImage()->getSkValue() == nullptr) continue;
        const auto& image = *source->getImage()->getSkValue();
        // It covers the effect, cut where it reaches past it.
        const Rect fit = Rect::makeXYWH(0, 0, d.w, d.h)
                             .makeFittingSize(Size::make(static_cast<Scalar>(image.width()), static_cast<Scalar>(image.height())),
                                              FittingSizeModeCenterScaleFill);
        if (fit.width() <= 0.0f || fit.height() <= 0.0f) continue;
        const auto shown = d.at.space.place({fit.x(), fit.y(), fit.width(), fit.height()});
        auto picture =
            _atlas.place_image(imageSource(image), shown.box.w * _scene.scale_factor, shown.box.h * _scene.scale_factor);
        if (!picture) continue;
        const float du = (picture->u1 - picture->u0) / fit.width(), dv = (picture->v1 - picture->v0) / fit.height();
        const float left = picture->u0 - fit.x() * du, top = picture->v0 - fit.y() * dv;
        picture->u0 = left;
        picture->v0 = top;
        picture->u1 = left + d.w * du;
        picture->v1 = top + d.h * dv;
        if (source->shouldFlip()) std::swap(picture->u0, picture->u1);
        valdi_glass::mirror_picture(*picture, d.at.space);
        const uint32_t slot = source->getSlot();
        auto& place = e.image_places[slot];
        place[0] = picture->u0;
        place[1] = picture->v0;
        place[2] = picture->u1;
        place[3] = picture->v1;
        (slot == 0 ? e.image_serial : e.image2_serial) = picture->atlas_serial;
        textures[slot] = picture->texture;
    }
    _scene.push_effect(e, textures);
}

void SceneWriter::drawJfaGlass(const DrawnLayer& d) {
    const auto& opt = d.opt;
    valdi_glass::JfaGlassInstance jg{};
    valdi_glass::set_bounds(jg, d.surface.box);
    jg.u0 = opt.image_u0; jg.v0 = opt.image_v0; jg.u1 = opt.image_u1; jg.v1 = opt.image_v1;
    if (opt.jfa_shape_kind == valdi_glass::kJfaShapeGlyphMask) {
        // The attributes name a place in the atlas, not a picture: what is there now is what is meant.
        const auto* mask = _atlas.use_glyph_at((jg.u0 + jg.u1) * 0.5f, (jg.v0 + jg.v1) * 0.5f);
        jg.atlas_serial = mask != nullptr ? mask->serial : 0u;
    }
    jg.bevel_width = d.at.space.length(opt.bevel_width);
    jg.refract_strength = d.at.space.length(opt.refract_strength) * d.glassOpacity;
    jg.blur_lod = opt.drawn_blur_lod();
    jg.rim_intensity = opt.rim_intensity * d.glassOpacity;
    jg.tint_r = opt.glass_tint.r;
    jg.tint_g = opt.glass_tint.g;
    jg.tint_b = opt.glass_tint.b;
    jg.tint_a = opt.glass_tint.a * d.glassOpacity;
    jg.saturation = opt.saturation;
    jg.edr_specular_gain = opt.edr_specular_gain;
    jg.vibrancy_lift = opt.vibrancy_lift;
    jg.shape_kind = opt.jfa_shape_kind;
    jg.clip_id = d.at.clip;
    _scene.push_jfa_glass(jg);
}

// A mesh gradient and a progressive blur have one radius: corners that differ are cut by a clip.
uint32_t clipForCorners(valdi_glass::GlassScene& scene, const DrawnLayer& d) {
    if (d.corners.shrink == 0) return d.at.clip;
    return scene.push_child_clip(d.at.clip, d.surface.box, d.corners, d.opt.squircle_n);
}

void SceneWriter::drawMeshGradient(const DrawnLayer& d) {
    const auto& opt = d.opt;
    valdi_glass::MeshGradientInstance mg{};
    valdi_glass::set_bounds(mg, d.surface.box);
    for (int i = 0; i < 9; ++i) {
        mg.colors[i][0] = opt.mesh_colors[i].r;
        mg.colors[i][1] = opt.mesh_colors[i].g;
        mg.colors[i][2] = opt.mesh_colors[i].b;
        mg.colors[i][3] = opt.mesh_colors[i].a * d.at.opacity;
        mg.points[i][0] = opt.mesh_points[i].x;
        mg.points[i][1] = opt.mesh_points[i].y;
    }
    mg.radius = d.corners.radius;
    mg.squircle_n = opt.squircle_n;
    mg.time_sec = opt.mesh_time;
    mg.clip_id = clipForCorners(_scene, d);
    _scene.push_mesh_gradient(mg);
}

void SceneWriter::drawVariableBlur(const DrawnLayer& d) {
    const auto& opt = d.opt;
    valdi_glass::VariableBlurInstance vb{};
    valdi_glass::set_bounds(vb, d.surface.box);
    vb.grad_x0 = opt.var_blur_grad_x0;
    vb.grad_y0 = opt.var_blur_grad_y0;
    vb.grad_x1 = opt.var_blur_grad_x1;
    vb.grad_y1 = opt.var_blur_grad_y1;
    vb.tint_r = opt.glass_tint.r;
    vb.tint_g = opt.glass_tint.g;
    vb.tint_b = opt.glass_tint.b;
    vb.tint_a = opt.glass_tint.a * d.glassOpacity;
    vb.max_blur_lod = opt.var_blur_max_lod;
    vb.radius = d.corners.radius;
    vb.squircle_n = opt.squircle_n;
    vb.clip_id = clipForCorners(_scene, d);
    _scene.push_variable_blur(vb);
}

void SceneWriter::drawExternalTexture(const DrawnLayer& d) {
    const auto& texture = d.opt.external_texture;
    valdi_glass::PolySpriteInstance ps{};
    valdi_glass::set_place(ps, d.surface);
    valdi_glass::set_corners(ps, d.corners);
    ps.u0 = texture.u0;
    ps.v0 = texture.v0;
    ps.u1 = texture.u1;
    ps.v1 = texture.v1;
    if (texture.flipped_y) std::swap(ps.v0, ps.v1);
    valdi_glass::mirror_picture(ps, d.at.space);
    ps.opacity = texture.opacity * d.at.opacity;
    ps.squircle_n = d.opt.squircle_n;
    ps.clip_id = d.at.clip;
    ps.flags = ((d.opt.image_filter & valdi_glass::kPolySpriteFilterMask) << valdi_glass::kPolySpriteFilterShift) |
               (d.opt.image_vignette ? valdi_glass::kPolySpriteVignetteBit : 0u) |
               (d.opt.image_chroma ? valdi_glass::kPolySpriteChromaBit : 0u) |
               (d.opt.image_grain ? valdi_glass::kPolySpriteGrainBit : 0u) |
               (d.opt.image_halation ? valdi_glass::kPolySpriteHalationBit : 0u) |
               (d.opt.image_bloom ? valdi_glass::kPolySpriteBloomBit : 0u) |
               (d.opt.image_sharpen ? valdi_glass::kPolySpriteSharpenBit : 0u) |
               (d.opt.image_glitch ? valdi_glass::kPolySpriteGlitchBit : 0u);
    _scene.push_poly_sprite(ps, texture.texture_id);
}

// What a layer of a kind of its own shows on its surface.
void SceneWriter::drawContent(const DrawnLayer& d) {
    if (auto* text = dynamic_cast<TextLayer*>(&d.layer)) {
        drawText(*text, d.at);
    } else if (auto* image = dynamic_cast<ImageLayer*>(&d.layer)) {
        drawImage(d, *image);
    } else if (dynamic_cast<ShapeLayer*>(&d.layer) != nullptr || dynamic_cast<SpinnerLayer*>(&d.layer) != nullptr) {
        const auto& content = d.layer.ensureAndGetCachedContent();
        if (content.picture != nullptr) drawPicture(*content.picture, d);
    }
}

void SceneWriter::drawImage(const DrawnLayer& d, const ImageLayer& imageLayer) {
    if (imageLayer.getImage() == nullptr || imageLayer.getImage()->getSkValue() == nullptr) return;
    const auto& image = *imageLayer.getImage()->getSkValue();
    const Rect fit = Rect::makeXYWH(0, 0, d.w, d.h)
                         .makeFittingSize(Size::make(static_cast<Scalar>(image.width()), static_cast<Scalar>(image.height())),
                                          imageLayer.getFittingSizeMode());
    const auto shown = d.at.space.place({fit.x(), fit.y(), fit.width(), fit.height()});
    const auto picture =
        _atlas.place_image(imageSource(image), shown.box.w * _scene.scale_factor, shown.box.h * _scene.scale_factor);
    if (!picture) return;
    const bool overflows = fit.x() < 0.0f || fit.y() < 0.0f || fit.width() > d.w || fit.height() > d.h;
    valdi_glass::PolySpriteInstance ps{};
    valdi_glass::set_place(ps, shown);
    valdi_glass::set_atlas_place(ps, *picture);
    if (imageLayer.shouldFlip()) std::swap(ps.u0, ps.u1);
    valdi_glass::mirror_picture(ps, d.at.space);
    ps.opacity = d.at.opacity;
    valdi_glass::set_corners(ps, d.corners);
    ps.squircle_n = d.opt.squircle_n;
    ps.clip_id = overflows ? clipToBox(d.layer, d.at) : d.at.clip;
    ps.flags = ((d.opt.image_filter & valdi_glass::kPolySpriteFilterMask) << valdi_glass::kPolySpriteFilterShift) |
               (d.opt.image_vignette ? valdi_glass::kPolySpriteVignetteBit : 0u) |
               (d.opt.image_chroma ? valdi_glass::kPolySpriteChromaBit : 0u) |
               (d.opt.image_grain ? valdi_glass::kPolySpriteGrainBit : 0u) |
               (d.opt.image_halation ? valdi_glass::kPolySpriteHalationBit : 0u) |
               (d.opt.image_bloom ? valdi_glass::kPolySpriteBloomBit : 0u) |
               (d.opt.image_sharpen ? valdi_glass::kPolySpriteSharpenBit : 0u) |
               (d.opt.image_glitch ? valdi_glass::kPolySpriteGlitchBit : 0u);
    _scene.push_image_sprite(ps, picture->texture);
}

// A focused field's selection, the underline of what its input method is composing, and its caret.
void SceneWriter::drawEditing(EditableTextLayer& field, const Place& inside) {
    const auto pushBar = [&](const Rect& rect, float radius, Color color, float alpha) {
        valdi_glass::QuadInstance bar{};
        valdi_glass::set_place(bar, inside.space.place({rect.x(), rect.y(), rect.width(), rect.height()}));
        bar.radius = inside.space.length(radius);
        setFill(bar, snapColorToLinear(color, inside.opacity * alpha));
        bar.squircle_n = 2.0f;
        bar.clip_id = inside.clip;
        _scene.push_quad(bar);
    };
    const auto pushKnob = [&](float cx, float cy, float diameter, Color color) {
        const float r = diameter * 0.5f;
        valdi_glass::QuadInstance knob{};
        valdi_glass::set_place(knob, inside.space.place({cx - r, cy - r, diameter, diameter}));
        knob.radius = inside.space.length(r);
        setFill(knob, snapColorToLinear(color, inside.opacity));
        knob.squircle_n = 2.0f;
        knob.clip_id = 0;
        _scene.push_quad(knob);
    };
    const Color caretColor = field.getCaretColor().value_or(Color::makeARGB(0xFF, 0x0A, 0x84, 0xFF));
    for (const auto& rect : field.getComposingUnderlineRects()) {
        pushBar(rect, 0.75f, field.getTextLayer().getTextColor(), 0.9f);
    }
    const auto selectionRects = field.getSelectionRects();
    for (const auto& rect : selectionRects) {
        pushBar(rect, 3.0f, caretColor, 0.32f);
    }
    if (!selectionRects.empty()) {
        constexpr float kStemW = 2.0f;
        constexpr float kKnobD = 10.0f;
        constexpr float kKnobR = kKnobD * 0.5f;
        const Rect& first = selectionRects.front();
        const Rect& last = selectionRects.back();
        // Start stem + top lollipop knob
        pushBar(Rect::makeXYWH(first.x() - kStemW * 0.5f, first.y(), kStemW, first.height()), 1.0f, caretColor, 1.0f);
        pushKnob(first.x(), first.y() - kKnobR + 1.0f, kKnobD, caretColor);
        // End stem + bottom lollipop knob
        pushBar(Rect::makeXYWH(last.right - kStemW * 0.5f, last.y(), kStemW, last.height()), 1.0f, caretColor, 1.0f);
        pushKnob(last.right, last.bottom + kKnobR - 1.0f, kKnobD, caretColor);
    }
    if (const auto caret = field.getCaretRect()) {
        pushBar(*caret, 1.0f, caretColor, 1.0f);
    }
}

// The bar at the right of what scrolls up and down, or at the bottom of what scrolls sideways.
void SceneWriter::drawScrollIndicator(ScrollLayer& scrollLayer, const DrawnLayer& d, uint32_t clip) {
    constexpr float kThickness = 3.5f;
    constexpr float kFromEdge = 7.0f;
    const bool sideways = scrollLayer.isHorizontal();
    if (!(sideways ? scrollLayer.showsHorizontalScrollIndicator() : scrollLayer.showsVerticalScrollIndicator())) return;
    const float whole = sideways ? d.w : d.h;
    const float length = whole - scrollLayer.getScrollIndicatorEndInset();
    if (length <= 28.0f) return;
    const float range = sideways ? scrollLayer.resolveMaxScrollX() : scrollLayer.resolveMaxScrollY();
    if (range <= 4.0f) return;
    const float offset = sideways ? scrollLayer.getContentOffset().x : scrollLayer.getContentOffset().y;

    // The track ends past the arc of the corners, so that the rounded clip never cuts the bar.
    const float inset = std::clamp(std::max(6.0f, d.localCorners.radius * 0.68f), 6.0f, length * 0.35f);
    const float track = std::max(12.0f, length - inset * 2.0f);
    const float shown = std::clamp(whole / (whole + range), 0.06f, 0.90f);
    // Past either end the bar is pressed together.
    const float over = std::max(0.0f, std::max(-offset, offset - range));
    const float bar = std::max(10.0f, std::max(22.0f, track * shown) - over * 0.35f);
    const float along = std::clamp(offset / range, 0.0f, 1.0f) * std::max(0.0f, track - bar);

    valdi_glass::QuadInstance q{};
    valdi_glass::set_place(q,
                           sideways ? d.at.space.moved({inset, d.h}).place({along, -kFromEdge, bar, kThickness})
                                    : d.at.space.moved({d.w, inset}).place({-kFromEdge, along, kThickness, bar}));
    q.radius = d.at.space.length(kThickness * 0.5f);
    const float alpha = (scrollLayer.isActivelyScrolling() ? 0.44f : 0.16f) * d.at.opacity;
    setFill(q, {1.0f, 1.0f, 1.0f, alpha});
    q.squircle_n = 2.0f;
    q.clip_id = clip;
    _scene.push_quad(q);
}

void SceneWriter::drawText(TextLayer& textLayer, const Place& at) {
    const auto& space = at.space;
    const float opacity = at.opacity;
    const uint32_t clipId = at.clip;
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

    // Under a transform and in a plane that is tilted there are none of the surface's pixels to lie on.
    const bool onPixels = !textSpace.is_transformed() && !_scene.in_plane(clipId);
    const float pixelsPerScreenPixel = textLayer.getResources()->getPixelsPerScreenPixel();

    // The shadow of all of the text lies under all of it.
    const TextShadow shadow = textLayer.getTextShadow();
    const bool shadowShows = shadow.radius > 0 || shadow.offsetX != 0 || shadow.offsetY != 0;
    if (shadow.opacity > 0.0f && shadowShows) {
        const Color opaque = Color::makeARGB(0xFF, shadow.color.getRed(), shadow.color.getGreen(), shadow.color.getBlue());
        GlyphStyle style;
        style.color = snapColorToLinear(opaque, shadow.opacity * opacity);
        style.clipId = clipId;
        style.blurSigma = shadow.radius;
        style.onPixels = onPixels;
        style.pixelsPerScreenPixel = pixelsPerScreenPixel;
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
            _scene.push_shadow(line);
        }
        for (const auto& entry : layout.getEntries()) {
            if (entry.textBlob != nullptr) {
                pushTextBlob(*entry.textBlob, textSpace.moved(offset), displayScale, style, _scene, _atlas);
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
                _scene.push_gradient(makeGradient(*gradient,
                                                    unitsToText,
                                                    textSpace,
                                                    {ve.bounds.x() * invScale, ve.bounds.y() * invScale, ptsRect.width(), ptsRect.height()},
                                                    opacity,
                                                    clipId,
                                                    _scene.color_model));
                continue;
            }
            valdi_glass::QuadInstance q{};
            valdi_glass::set_place(q, space.place({ptsRect.x(), ptsRect.y(), ptsRect.width(), ptsRect.height()}));
            valdi_glass::set_corners(q, space.corners(cornersOf(ve.borderRadius, ptsRect), ptsRect.width(), ptsRect.height()));
            setFill(q, lin);
            q.squircle_n = 4.0f;
            q.clip_id = clipId;
            _scene.push_quad(q);
        }
    };

    emitVisualEntries(true);

    for (const auto& entry : layout.getEntries()) {
        if (entry.textBlob == nullptr) continue;
        Color runColor = entry.color.value_or(defColor);
        if (runColor.getAlpha() == 0 && gradient == nullptr) continue;
        GlyphStyle style;
        style.color = snapColorToLinear(runColor, opacity);
        style.clipId = clipId;
        style.vibrancy = at.vibrancy;
        style.gradient = gradient;
        style.gradientOpacity = opacity;
        style.onPixels = onPixels;
        style.pixelsPerScreenPixel = pixelsPerScreenPixel;
        pushTextBlob(*entry.textBlob, textSpace, displayScale, style, _scene, _atlas);
    }

    // Emoji the host platform drew: one sprite of the colour _atlas for each cluster the layout
    // reserved room for, from the pen position on the baseline. The text's opacity applies, and
    // its colour's alpha, as it would to a glyph; its colour does not.
    if (_emojiSprites != nullptr) {
        const float emojiOpacity = opacity * (static_cast<float>(defColor.getAlpha()) / 255.0f);
        for (const auto& attachment : layout.getAttachments()) {
            const auto* emoji = dynamic_cast<const EmojiAttachment*>(attachment.attachment.get());
            if (emoji == nullptr || emojiOpacity <= 0.001f) continue;
            const auto sprite = _emojiSprites->sprite(emoji->getCluster(), emoji->getPixelSize(), _atlas);
            if (!sprite) continue;
            valdi_glass::push_emoji_sprite(_scene,
                                           *sprite,
                                           textSpace,
                                           attachment.bounds.left,
                                           attachment.bounds.bottom,
                                           displayScale,
                                           emojiOpacity,
                                           clipId,
                                           onPixels);
        }
    }

    emitVisualEntries(false);
}

void SceneWriter::reportUnsupported(Valdi::ILogger& logger, Unsupported what, const char* description) {
    const uint32_t bit = 1u << static_cast<uint32_t>(what);
    if ((_reported & bit) != 0) return;
    _reported |= bit;
    VALDI_WARN(logger, "Drawing: {}. This is said once.", description);
}

void SceneWriter::drawPicture(const SkPicture& picture, const DrawnLayer& d) {
    const auto& space = d.at.space;
    const float squircleN = d.opt.squircle_n;
    struct State {
        SkMatrix mat;
        float alpha = 1.0f;
        uint32_t clip = 0;
    };
    std::vector<State> stack;
    stack.push_back({SkMatrix::I(), d.at.opacity, d.at.clip});

    const auto radiiOfPath = [](const SkPath& path) -> std::array<float, 4> {
        const auto& r = path.simpleRadii();
        return {r[0], r[2], r[4], r[6]};
    };
    const auto cornersOfPath = [&](const SkPath& path) -> valdi_glass::Corners {
        const auto r = radiiOfPath(path);
        return {r[0], r[1], r[2], r[3]};
    };
    // Whether it is a box whose corners are parts of circles, as the boxes of a scene have them. Those of an ellipse are not, nor those that were
    // stretched one way.
    const auto isRoundedBox = [](const SkPath& path) {
        if (path.simpleShape() == SkPath::SimpleShape::None) return false;
        const auto& r = path.simpleRadii();
        for (size_t corner = 0; corner < 8; corner += 2) {
            if (std::fabs(r[corner] - r[corner + 1]) > 0.1f) return false;
        }
        return true;
    };
    // A rounded rectangle of `at`, in a colour or a gradient, filled or outlined.
    const auto pushBox = [&](const State& state,
                             const valdi_glass::LayerSpace& at,
                             const SkMatrix& paintToSpace,
                             const SkRect& r,
                             const std::array<float, 4>& radii,
                             float curvature,
                             uint32_t flags,
                             const SkPaint& paint) {
        const bool isStroke = paint.getStyle() == SkPaint::kStroke_Style;
        // A stroke lies on the outline, half of it outside.
        const float outside = isStroke ? paint.getStrokeWidth() * 0.5f : 0.0f;
        const valdi_glass::Rect box{r.fLeft - outside, r.fTop - outside, r.width() + outside * 2.0f, r.height() + outside * 2.0f};
        const auto grown = [&](size_t i) { return radii[i] > 0.0f ? radii[i] + outside : 0.0f; };
        const valdi_glass::Corners placed = at.corners({grown(0), grown(1), grown(2), grown(3)}, box.w, box.h);
        const SkShader* gradient = gradientOf(paint);
        // A stroke is flat paint. The border of a quad is a lit rim, so a stroke is not one.
        if (gradient != nullptr || isStroke) {
            auto g = gradient != nullptr
                ? makeGradient(*gradient, paintToSpace, at, box, paint.getAlphaf() * state.alpha, state.clip, _scene.color_model)
                : makeFlatPaint(paint.getColor(), at, box, state.alpha, state.clip);
            if (isStroke) g.stroke_width = at.length(paint.getStrokeWidth());
            valdi_glass::set_corners(g, placed);
            g.squircle_n = curvature;
            _scene.push_gradient(g);
            return;
        }
        const auto col = skColorToLinear(paint.getColor(), state.alpha);
        valdi_glass::QuadInstance q{};
        valdi_glass::set_place(q, at.place(box));
        valdi_glass::set_corners(q, placed);
        setFill(q, col);
        q.squircle_n = curvature;
        q.flags = flags;
        q.clip_id = state.clip;
        _scene.push_quad(q);
    };

    // A ShapeLayer paints its fill and its stroke whether it has a colour for them or not.
    const auto isInvisible = [&](const SkPaint& paint) { return gradientOf(paint) == nullptr && paint.getAlphaf() <= 0.0f; };

    for (const auto& cmd : picture.commands()) {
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
                state.clip = _scene.push_child_clip(state.clip, placed.box, {}, 2.0f, placed.rotation);
                break;
            }
            case SkipDrawOpKind::ClipPath: {
                const auto at = spaceUnder(space, state.mat);
                const bool simple = cmd.path.simpleShape() != SkPath::SimpleShape::None;
                const SkRect r = simple ? cmd.path.simpleRect() : cmd.path.getBounds();
                const bool isOval = cmd.path.simpleShape() == SkPath::SimpleShape::Oval;
                if (!isRoundedBox(cmd.path)) {
                    reportUnsupported(d.layer.getLogger(), Unsupported::ClipPath, "a clip that is neither a rounded rectangle nor a circle cuts to the box around it");
                }
                const auto placed = at.place({r.fLeft, r.fTop, r.width(), r.height()});
                const auto corners = simple ? at.corners(cornersOfPath(cmd.path), r.width(), r.height()) : valdi_glass::Corners{};
                state.clip = _scene.push_child_clip(state.clip, placed.box, corners, isOval ? 2.0f : squircleN, placed.rotation);
                break;
            }
            case SkipDrawOpKind::DrawRect:
                if (isInvisible(cmd.paint)) break;
                pushBox(state, spaceUnder(space, state.mat), SkMatrix::I(), cmd.rect, {}, squircleN, d.quadFlags, cmd.paint);
                break;
            case SkipDrawOpKind::DrawPath: {
                if (isInvisible(cmd.paint)) break;
                SkPath p = cmd.path;
                p.transform(state.mat);
                if (isRoundedBox(p)) {
                    const bool oval = p.simpleShape() == SkPath::SimpleShape::Oval;
                    pushBox(state, space, state.mat, p.simpleRect(), radiiOfPath(p), oval ? 2.0f : squircleN, oval ? 0u : d.quadFlags, cmd.paint);
                    break;
                }
                SkRect localB{};
                const auto* mask = rasterizeOrGetVectorPath(p, cmd.paint, _scene.scale_factor * space.raster_scale(), localB, _atlas);
                if (mask == nullptr) break;
                const valdi_glass::Rect box{localB.fLeft, localB.fTop, localB.width(), localB.height()};
                if (const SkShader* gradient = gradientOf(cmd.paint)) {
                    pushMaskedGradient(_scene,
                                       makeGradient(*gradient,
                                                    state.mat,
                                                    space,
                                                    box,
                                                    cmd.paint.getAlphaf() * state.alpha,
                                                    state.clip,
                                                    _scene.color_model),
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
                _scene.push_mono_sprite(ms);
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
                const auto shownPicture = _atlas.place_image(
                    source, shown.box.w * whole_w * _scene.scale_factor, shown.box.h * whole_h * _scene.scale_factor);
                if (!shownPicture) break;
                valdi_glass::PolySpriteInstance ps{};
                valdi_glass::set_place(ps, shown);
                valdi_glass::set_atlas_place(ps, *shownPicture);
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
                _scene.push_image_sprite(ps, shownPicture->texture);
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
                pushTextBlob(*cmd.textBlob, spaceUnder(space, state.mat).moved({cmd.point.fX, cmd.point.fY}), 1.0f, style, _scene, _atlas);
                break;
            }
        }
    }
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
    _scrollIsMoving = false;
    if (content != nullptr) {
        SceneWriter writer(outScene, atlas, _emojiSprites.get(), _reported);
        writer.drawLayer(*content, Place{});
        _scrollIsMoving = writer.scrollIsMoving();
    }
    outScene.dissolve_groups();
    outScene.coalesce_disjoint_batches();
}

} // namespace snap::drawing
