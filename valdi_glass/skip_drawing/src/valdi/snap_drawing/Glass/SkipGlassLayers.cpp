#include "valdi/snap_drawing/Glass/SkipGlassLayers.hpp"

#include "snap_drawing/cpp/Animations/SpringAnimation.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Touches/TouchGestureRecognizer.hpp"
#include "valdi/runtime/Attributes/AttributesBindingContext.hpp"
#include "valdi/snap_drawing/Layers/Classes/ScrollLayerClass.hpp"
#include "valdi/snap_drawing/SnapDrawingViewManager.hpp"
#include "valdi/snap_drawing/Utils/AttributesBinderUtils.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>

namespace snap::drawing {

namespace {

std::atomic<uint32_t> g_nextGlassGroupId{1000};

valdi_glass::Vec4 valdiPackedColorToLinear(int64_t packed) {
    // Valdi ColorParser packs RGBA as (R<<24 | G<<16 | B<<8 | A)
    uint32_t u = static_cast<uint32_t>(packed);
    float r = static_cast<float>((u >> 24) & 0xFFu) / 255.0f;
    float g = static_cast<float>((u >> 16) & 0xFFu) / 255.0f;
    float b = static_cast<float>((u >> 8) & 0xFFu) / 255.0f;
    float a = static_cast<float>(u & 0xFFu) / 255.0f;
    return valdi_glass::srgb_to_linear(r, g, b, a);
}

constexpr size_t kMeshColorCount = 9;
using MeshColors = std::array<valdi_glass::Vec4, kMeshColorCount>;

// The nine control colours of a mesh gradient, row by row, each a 0xRRGGBB number. Inside an
// animation the gradient blends from the colours it shows to the new ones.
void animateOrSetMeshColors(Layer& layer, const MeshColors& target, const AttributeContext& ctx) {
    auto& opt = layer.optical();
    MeshColors from;
    float diff = 0.0f;
    for (size_t i = 0; i < kMeshColorCount; ++i) {
        from[i] = opt.mesh_colors[i];
        diff += std::fabs(from[i].r - target[i].r) + std::fabs(from[i].g - target[i].g) +
                std::fabs(from[i].b - target[i].b);
    }
    auto key = STRING_LITERAL("meshColors");
    if (ctx.animator != nullptr && diff > 1e-4f) {
        ctx.animator->createAndAppendAnimation(layer, key, 0.002, [from, target](Layer& v, double ratio) {
            float r = static_cast<float>(ratio);
            for (size_t i = 0; i < kMeshColorCount; ++i) {
                v.optical().mesh_colors[i] = {
                    from[i].r + (target[i].r - from[i].r) * r,
                    from[i].g + (target[i].g - from[i].g) * r,
                    from[i].b + (target[i].b - from[i].b) * r,
                    1.0f,
                };
            }
            v.setNeedsDisplay();
        });
    } else {
        layer.removeAnimation(key);
        for (size_t i = 0; i < kMeshColorCount; ++i) {
            opt.mesh_colors[i] = target[i];
        }
        layer.setNeedsDisplay();
    }
}

// The named material tiers of the `glassMaterial` attribute.
valdi_glass::GlassProfile glassProfileFromTierName(std::string_view tier) {
    if (tier == "crystal") return valdi_glass::GlassProfile::Crystal;
    if (tier == "opal") return valdi_glass::GlassProfile::Opal;
    if (tier == "acrylic" || tier == "clear") return valdi_glass::GlassProfile::Acrylic;
    if (tier == "ice") return valdi_glass::GlassProfile::Ice;
    if (tier == "vinyl" || tier == "pbt") return valdi_glass::GlassProfile::Vinyl;
    return valdi_glass::GlassProfile::Liquid;
}

// The values of the `glassMode` attribute. A surface asks for frosted glass or for a lens; a
// platter is where a frosted glass sits, which the scene builder decides. Any other value asks
// for nothing, and the glass keeps the legacy default (SkipOpticalState::is_lens).
std::optional<valdi_glass::GlassSurfaceMode> glassSurfaceModeFromName(std::string_view name) {
    if (name == "frosted") return valdi_glass::GlassSurfaceMode::Frosted;
    if (name == "lens") return valdi_glass::GlassSurfaceMode::Lens;
    return std::nullopt;
}

// Derives again what several attributes decide together. Every attribute that writes
// SkipOpticalState::requests ends with this.
void resolveOptical(Layer& layer) {
    layer.optical().resolve(layer.defaultOpticalKind());
    layer.setNeedsDisplay();
}

void animateOrSetFloat(Layer& layer,
                       const char* keyLiteral,
                       float SkipOpticalState::*member,
                       float target,
                       const AttributeContext& ctx) {
    auto& opt = layer.optical();
    float from = opt.*member;
    auto key = Valdi::StringCache::getGlobal().makeStringFromLiteral(keyLiteral);
    auto set = [member](Layer& v, float value) {
        v.optical().*member = value;
        v.setNeedsDisplay();
    };
    if (ctx.animator == nullptr) {
        if (!SpringAnimation::carry(layer, key, {target})) {
            layer.removeAnimation(key);
            set(layer, target);
        }
    } else if (std::fabs(from - target) <= 1e-4f) {
        layer.removeAnimation(key);
        set(layer, target);
    } else if (ctx.animator->isSpringAnimation()) {
        ctx.animator->appendAnimation(
            Valdi::strongSmallRef(&layer),
            Valdi::makeShared<SpringAnimation>(
                ctx.animator->getStiffness(),
                ctx.animator->getDamping(),
                0.002,
                SpringValues{from},
                SpringValues{target},
                [set](Layer& v, const SpringValues& values) { set(v, static_cast<float>(values[0])); }),
            key);
    } else {
        ctx.animator->createAndAppendAnimation(layer, key, 0.002, [set, from, target](Layer& v, double ratio) {
            set(v, static_cast<float>(from + (target - from) * ratio));
        });
    }
}

void animateOrSetVec4(Layer& layer,
                      const char* keyLiteral,
                      valdi_glass::Vec4 SkipOpticalState::*member,
                      valdi_glass::Vec4 target,
                      const AttributeContext& ctx) {
    auto& opt = layer.optical();
    valdi_glass::Vec4 from = opt.*member;
    float diff = std::fabs(from.r - target.r) + std::fabs(from.g - target.g) +
                 std::fabs(from.b - target.b) + std::fabs(from.a - target.a);
    auto key = Valdi::StringCache::getGlobal().makeStringFromLiteral(keyLiteral);
    if (ctx.animator != nullptr && diff > 1e-4f && ctx.animator->isSpringAnimation()) {
        auto anim = Valdi::makeShared<SpringAnimation>(
            ctx.animator->getStiffness(),
            ctx.animator->getDamping(),
            0.002,
            SpringValues{from.r, from.g, from.b, from.a},
            SpringValues{target.r, target.g, target.b, target.a},
            [member](Layer& v, const SpringValues& values) {
                v.optical().*member = {static_cast<float>(values[0]),
                                       static_cast<float>(values[1]),
                                       static_cast<float>(values[2]),
                                       static_cast<float>(values[3])};
                v.setNeedsDisplay();
            });
        ctx.animator->appendAnimation(Valdi::strongSmallRef(&layer), anim, key);
    } else if (ctx.animator != nullptr && diff > 1e-4f) {
        ctx.animator->createAndAppendAnimation(
            layer,
            key,
            0.002,
            [member, from, target](Layer& v, double ratio) {
                float r = static_cast<float>(ratio);
                v.optical().*member = {
                    from.r + (target.r - from.r) * r,
                    from.g + (target.g - from.g) * r,
                    from.b + (target.b - from.b) * r,
                    from.a + (target.a - from.a) * r,
                };
                v.setNeedsDisplay();
            });
    } else {
        layer.removeAnimation(key);
        opt.*member = target;
        layer.setNeedsDisplay();
    }
}

} // namespace

void computeAppleSpringStiffnessDamping(float durationSec, float bounce, double& outStiffness, double& outDamping) {
    double dur = std::clamp(static_cast<double>(durationSec), 0.04, 4.0);
    double b = std::clamp(static_cast<double>(bounce), -0.95, 0.95);
    constexpr double kTwoPi = 6.283185307179586;
    double omega0 = kTwoPi / dur;
    double zeta = (b >= 0.0) ? (1.0 - b) : (1.0 / (1.0 + b));
    zeta = std::clamp(zeta, 0.05, 4.0);
    // SnapDrawing SpringForce uses mass = 1.0 by default
    outStiffness = omega0 * omega0;
    outDamping = 2.0 * zeta * omega0;
}

// ============================================================================
// Layer Subclass Implementations
// ============================================================================

LiquidGlassLayer::LiquidGlassLayer(const Ref<Resources>& resources) : Layer(resources) {
    optical().kind = SkipOpticalKind::LiquidGlass;
}

void LiquidGlassLayer::onDraw(DrawingContext& /*drawingContext*/) {
    // Direct GPU Sandwich Hook (Before Children -> GlassBg emitted directly by SkipGlassSceneBuilder into RGBA16F!)
}

void LiquidGlassLayer::onDrawForeground(DrawingContext& /*drawingContext*/) {
    // Direct GPU Sandwich Hook (After Children -> GlassFg Fresnel specular rim & dispersion emitted over children!)
}

LiquidGlassGroupLayer::LiquidGlassGroupLayer(const Ref<Resources>& resources)
    : Layer(resources), _groupId(g_nextGlassGroupId.fetch_add(1, std::memory_order_relaxed)) {
    optical().kind = SkipOpticalKind::LiquidGlassGroup;
    optical().merge_group = _groupId;
}

void LiquidGlassGroupLayer::setGroupId(uint32_t gid) {
    _groupId = gid > 0 ? gid : g_nextGlassGroupId.fetch_add(1, std::memory_order_relaxed);
    optical().merge_group = _groupId;
    for (size_t i = 0; i < getChildrenSize(); ++i) {
        auto c = getChild(i);
        if (c != nullptr && c->optical().kind == SkipOpticalKind::LiquidGlass && c->optical().merge_group == 0) {
            c->optical().merge_group = _groupId;
        }
    }
    setNeedsDisplay();
}

bool LiquidGlassGroupLayer::prepareForReuse() {
    auto shouldReuse = Layer::prepareForReuse();
    optical().merge_group = _groupId;
    return shouldReuse;
}

void LiquidGlassGroupLayer::onChildInserted(Layer* childLayer, size_t index) {
    Layer::onChildInserted(childLayer, index);
    if (childLayer && childLayer->optical().kind == SkipOpticalKind::LiquidGlass &&
        childLayer->optical().merge_group == 0) {
        childLayer->optical().merge_group = _groupId;
    }
}

MeshGradientLayer::MeshGradientLayer(const Ref<Resources>& resources) : Layer(resources) {
    optical().kind = SkipOpticalKind::MeshGradient;
}

LightLayer::LightLayer(const Ref<Resources>& resources) : Layer(resources) {
    optical().kind = SkipOpticalKind::Light;
}

AuroraLayer::AuroraLayer(const Ref<Resources>& resources) : Layer(resources) {
    optical().kind = SkipOpticalKind::Aurora;
}

VariableBlurLayer::VariableBlurLayer(const Ref<Resources>& resources) : Layer(resources) {
    optical().kind = SkipOpticalKind::VariableBlur;
}

JfaGlassLayer::JfaGlassLayer(const Ref<Resources>& resources) : Layer(resources) {
    optical().kind = SkipOpticalKind::JfaGlass;
}

ExternalTextureLayer::ExternalTextureLayer(const Ref<Resources>& resources) : Layer(resources) {
    optical().kind = SkipOpticalKind::ExternalTexture;
}

// ============================================================================
// Shared Optical Attribute Binders
// ============================================================================

static void bindLiquidGlassOpticalProps(Valdi::AttributesBindingContext& binder) {
    // `request`, when given, is the request the attribute makes while it is set.
    auto bindAnimFloat = [&](const char* name,
                             float SkipOpticalState::*member,
                             float defVal,
                             bool SkipOpticalRequests::*request = nullptr) {
        binder.bindDoubleAttribute(
            Valdi::StringCache::getGlobal().makeStringFromLiteral(name),
            false,
            makeDoubleAttribute(
                [name, member, request](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                    if (request != nullptr) {
                        view->optical().requests.*request = true;
                        resolveOptical(*view);
                    }
                    animateOrSetFloat(*view, name, member, static_cast<float>(v), ctx);
                    return Valdi::Void();
                },
                [name, member, defVal, request](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                    if (request != nullptr) {
                        view->optical().requests.*request = false;
                        resolveOptical(*view);
                    }
                    animateOrSetFloat(*view, name, member, defVal, ctx);
                }));
    };

    // A plain layer that sets a blur radius is a liquid glass.
    bindAnimFloat("glassBlurRadius", &SkipOpticalState::blur_lod, 1.5f, &SkipOpticalRequests::glass_blur_radius);
    bindAnimFloat("bevelWidth", &SkipOpticalState::bevel_width, 10.0f);
    bindAnimFloat("refractStrength", &SkipOpticalState::refract_strength, 10.0f);
    bindAnimFloat("rimIntensity", &SkipOpticalState::rim_intensity, 0.80f);
    bindAnimFloat("edrSpecularGain", &SkipOpticalState::edr_specular_gain, 1.35f);
    bindAnimFloat("glassRoughness", &SkipOpticalState::roughness, 0.0f);
    bindAnimFloat("glassBodyInset", &SkipOpticalState::body_inset, 0.0f);

    binder.bindColorAttribute(
        STRING_LITERAL("glassTint"),
        false,
        makeColorAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                animateOrSetVec4(*view, "glassTint", &SkipOpticalState::glass_tint, valdiPackedColorToLinear(v), ctx);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                animateOrSetVec4(*view, "glassTint", &SkipOpticalState::glass_tint, {1.0f, 1.0f, 1.0f, 0.12f}, ctx);
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("saturation"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().saturation = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().saturation = 1.34f;
                view->setNeedsDisplay();
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("innerBevelWidth"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().inner_bevel_width = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().inner_bevel_width = 2.8f;
                view->setNeedsDisplay();
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("vibrancyLift"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().vibrancy_lift = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().vibrancy_lift = 0.014f;
                view->setNeedsDisplay();
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("innerShadowStrength"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().inner_shadow_strength = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().inner_shadow_strength = 0.06f;
                view->setNeedsDisplay();
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("outerStrokeAlpha"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().outer_stroke_alpha = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().outer_stroke_alpha = 0.0f;
                view->setNeedsDisplay();
            }));

    binder.bindIntAttribute(
        STRING_LITERAL("mergeGroup"),
        false,
        makeIntAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                uint32_t gid = static_cast<uint32_t>(std::max<int64_t>(0, v));
                if (auto* grp = dynamic_cast<LiquidGlassGroupLayer*>(view.get())) {
                    grp->setGroupId(gid);
                } else {
                    view->optical().merge_group = gid;
                    view->setNeedsDisplay();
                }
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                // A group always has an id of its own; only a plain layer goes back to none.
                auto* grp = dynamic_cast<LiquidGlassGroupLayer*>(view.get());
                view->optical().merge_group = grp != nullptr ? grp->groupId() : 0;
                view->setNeedsDisplay();
            }));

    binder.bindIntAttribute(
        STRING_LITERAL("materialFlags"),
        false,
        makeIntAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.material_flags = static_cast<uint32_t>(v);
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.material_flags.reset();
                resolveOptical(*view);
            }));

    binder.bindStringAttribute(
        STRING_LITERAL("glassMaterial"),
        false,
        makeStringAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::StringBox& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.glass_material = glassProfileFromTierName(v.toStringView());
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.glass_material.reset();
                resolveOptical(*view);
            }));

    binder.bindStringAttribute(
        STRING_LITERAL("glassMode"),
        false,
        makeStringAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::StringBox& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.glass_mode = glassSurfaceModeFromName(v.toStringView());
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.glass_mode.reset();
                resolveOptical(*view);
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("velX"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().vel_x = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().vel_x = 0.0f;
                view->setNeedsDisplay();
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("velY"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().vel_y = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().vel_y = 0.0f;
                view->setNeedsDisplay();
            }));
}

static void bindAnimatedFloat(Valdi::AttributesBindingContext& binder, const char* name, float SkipOpticalState::*member) {
    binder.bindDoubleAttribute(
        Valdi::StringCache::getGlobal().makeStringFromLiteral(name),
        false,
        makeDoubleAttribute(
            [name, member](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                animateOrSetFloat(*view, name, member, static_cast<float>(v), ctx);
                return Valdi::Void();
            },
            [name, member](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                animateOrSetFloat(*view, name, member, SkipOpticalState().*member, ctx);
            }));
}

void bindSkipBaseOpticalAttributes(LayerClass& baseLayerClass, Valdi::AttributesBindingContext& binder) {
    // 1. Continuous Superellipse Curvature Exponent
    binder.bindDoubleAttribute(
        STRING_LITERAL("squircleN"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.squircle_n = static_cast<float>(v);
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.squircle_n.reset();
                resolveOptical(*view);
            }));

    // 2. Vibrancy (MonoSpriteInstance.vibrancy -> samples backdropMip for adaptive contrast!)
    binder.bindUntypedAttribute(
        STRING_LITERAL("vibrancy"),
        false,
        makeUntypedAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::Value& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                if (v.isBool()) {
                    view->optical().vibrancy = v.toBool() ? valdi_glass::kSpriteVibrancyAdaptive : valdi_glass::kSpriteVibrancyNone;
                } else {
                    view->optical().vibrancy = static_cast<uint32_t>(std::max<int64_t>(0, v.toLong()));
                }
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().vibrancy = valdi_glass::kSpriteVibrancyNone;
                view->setNeedsDisplay();
            }));

    // 3. Quad Gradient End and its direction
    binder.bindColorAttribute(
        STRING_LITERAL("backgroundColorEnd"),
        false,
        makeColorAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().bg_color_end = valdiPackedColorToLinear(v);
                view->optical().has_bg_end = true;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().has_bg_end = false;
                view->setNeedsDisplay();
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("gradAngle"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                // The quad shader has two directions. Any angle above 0.5 has always meant the
                // diagonal, and the gallery writes its angles in degrees.
                view->optical().diagonal_gradient = v > 0.5;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().diagonal_gradient = false;
                view->setNeedsDisplay();
            }));

    // 4. Apple Dual-Layer Soft Shadow (ShadowInstance key + ambient)
    binder.bindBooleanAttribute(
        STRING_LITERAL("hasShadow"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.has_shadow = v;
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.has_shadow.reset();
                resolveOptical(*view);
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("shadowBlur"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.shadow_blur = true;
                view->optical().shadow_blur = static_cast<float>(v);
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.shadow_blur = false;
                view->optical().shadow_blur = 20.0f;
                resolveOptical(*view);
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("shadowOffsetY"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().shadow_offset_y = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().shadow_offset_y = 8.0f;
                view->setNeedsDisplay();
            }));

    binder.bindColorAttribute(
        STRING_LITERAL("shadowColor"),
        false,
        makeColorAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.shadow_color = true;
                view->optical().shadow_color = valdiPackedColorToLinear(v);
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.shadow_color = false;
                view->optical().shadow_color = {0.0f, 0.0f, 0.0f, 0.25f};
                resolveOptical(*view);
            }));

    // 5. Compositor3L 3-Layer Physical Backdrop Routing ("background" / "content" / "overlay")
    binder.bindStringAttribute(
        STRING_LITERAL("compositorLayer"),
        false,
        makeStringAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::StringBox& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                auto sv = v.toStringView();
                if (sv == "background") view->optical().compositor_layer = valdi_glass::CompositorLayer::Background;
                else if (sv == "content") view->optical().compositor_layer = valdi_glass::CompositorLayer::Content;
                else if (sv == "overlay") view->optical().compositor_layer = valdi_glass::CompositorLayer::Overlay;
                else view->optical().compositor_layer = valdi_glass::CompositorLayer::Auto;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().compositor_layer = valdi_glass::CompositorLayer::Auto;
                view->setNeedsDisplay();
            }));

    // 5b. Turned out of the surface, in perspective
    bindAnimatedFloat(binder, "tiltX", &SkipOpticalState::tilt_x);
    bindAnimatedFloat(binder, "tiltY", &SkipOpticalState::tilt_y);

    // 6. Declarative C++ VSync AppleSpring Config
    binder.bindDoubleAttribute(
        STRING_LITERAL("springDuration"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().spring_duration = static_cast<float>(v);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().spring_duration = 0.0f;
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("springBounce"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().spring_bounce = static_cast<float>(v);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().spring_bounce = 0.15f;
            }));

    // 7. Custom-view compatibility aliases (clipToBounds & onTouchMove + optical promotion on ValdiGlassView)
    binder.bindBooleanAttribute(
        STRING_LITERAL("clipToBounds"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->setClipsToBounds(v);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->setClipsToBounds(view->getClipsToBoundsDefaultValue());
            }));

    binder.bindUntypedAttribute(
        STRING_LITERAL("onTouchMove"),
        false,
        makeFunctionAttribute(
            [&baseLayerClass](const Valdi::Ref<Layer>& view,
                              const Valdi::Ref<Valdi::ValueFunction>& fn,
                              const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                return baseLayerClass.apply_onTouch(*view, fn, ctx);
            },
            [&baseLayerClass](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                baseLayerClass.reset_onTouch(*view, ctx);
            }));

    // Also allow any <custom-view iosClass="ValdiGlassView"> to carry LiquidGlass / Mesh / VarBlur / JFA props seamlessly:
    bindLiquidGlassOpticalProps(binder);

    binder.bindUntypedAttribute(
        STRING_LITERAL("meshColors"),
        false,
        makeUntypedAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::Value& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                const auto* colors = v.getArray();
                if (colors == nullptr || colors->size() != kMeshColorCount) {
                    return Valdi::Error("meshColors takes nine 0xRRGGBB numbers");
                }
                MeshColors target;
                for (size_t i = 0; i < kMeshColorCount; ++i) {
                    auto rgb = static_cast<uint32_t>((*colors)[i].toLong());
                    target[i] = valdi_glass::srgb_to_linear(static_cast<float>((rgb >> 16) & 0xFFu) / 255.0f,
                                                            static_cast<float>((rgb >> 8) & 0xFFu) / 255.0f,
                                                            static_cast<float>(rgb & 0xFFu) / 255.0f,
                                                            1.0f);
                }
                view->optical().requests.mesh_colors = true;
                resolveOptical(*view);
                animateOrSetMeshColors(*view, target, ctx);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->removeAnimation(STRING_LITERAL("meshColors"));
                const SkipOpticalState defaults;
                for (size_t i = 0; i < kMeshColorCount; ++i) {
                    view->optical().mesh_colors[i] = defaults.mesh_colors[i];
                }
                view->optical().requests.mesh_colors = false;
                resolveOptical(*view);
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("meshTime"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().mesh_time = static_cast<float>(v);
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().mesh_time = 0.0f;
                view->setNeedsDisplay();
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("varBlurMaxLod"),
        false,
        makeDoubleAttribute(
            [](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.var_blur_max_lod = true;
                view->optical().var_blur_max_lod = static_cast<float>(v);
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.var_blur_max_lod = false;
                view->optical().var_blur_max_lod = 1.85f;
                resolveOptical(*view);
            }));

    binder.bindIntAttribute(
        STRING_LITERAL("jfaShapeKind"),
        false,
        makeIntAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().requests.jfa_shape_kind = true;
                view->optical().jfa_shape_kind = static_cast<uint32_t>(v);
                resolveOptical(*view);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().requests.jfa_shape_kind = false;
                view->optical().jfa_shape_kind = valdi_glass::kJfaShapeStar;
                resolveOptical(*view);
            }));
}

void bindSkipTextOpticalAttributes(Valdi::AttributesBindingContext& binder, const Ref<Resources>& resources) {
    binder.bindDoubleAttribute(
        STRING_LITERAL("fontSize"),
        true,
        makeDoubleAttribute(
            [resources](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                if (auto tl = Valdi::castOrNull<TextLayer>(view); tl != nullptr) {
                    auto cur = tl->getTextFont();
                    if (cur != nullptr) {
                        auto res = cur->withSize(static_cast<Scalar>(v));
                        if (res) tl->setTextFont(res.value());
                    } else if (resources != nullptr && resources->getFontManager() != nullptr) {
                        auto res = resources->getFontManager()->getDefaultFont(static_cast<Scalar>(v), 1.0);
                        if (res) tl->setTextFont(res.value());
                    }
                }
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>&, const AttributeContext&) {}));
}

// ============================================================================
// 6 Dedicated Optical LayerClass Implementations
// ============================================================================

LiquidGlassLayerClass::LiquidGlassLayerClass(const Ref<Resources>& resources,
                                             const Ref<LayerClass>& parentClass,
                                             const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> LiquidGlassLayerClass::instantiate() {
    return makeLayer<LiquidGlassLayer>(getResources());
}

void LiquidGlassLayerClass::bindAttributes(Valdi::AttributesBindingContext& /*binder*/) {
    // Inherits full gesture arena, animations & liquid glass attributes from LayerClass parent hierarchy.
}

LiquidGlassGroupLayerClass::LiquidGlassGroupLayerClass(const Ref<Resources>& resources,
                                                       const Ref<LayerClass>& parentClass,
                                                       const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> LiquidGlassGroupLayerClass::instantiate() {
    return makeLayer<LiquidGlassGroupLayer>(getResources());
}

void LiquidGlassGroupLayerClass::bindAttributes(Valdi::AttributesBindingContext& /*binder*/) {}

MeshGradientLayerClass::MeshGradientLayerClass(const Ref<Resources>& resources,
                                               const Ref<LayerClass>& parentClass,
                                               const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> MeshGradientLayerClass::instantiate() {
    return makeLayer<MeshGradientLayer>(getResources());
}

void MeshGradientLayerClass::bindAttributes(Valdi::AttributesBindingContext& /*binder*/) {}

// A number of an optical layer, which moves with the animation it is changed in.
LightLayerClass::LightLayerClass(const Ref<Resources>& resources, const Ref<LayerClass>& parentClass, const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> LightLayerClass::instantiate() {
    return makeLayer<LightLayer>(getResources());
}

void LightLayerClass::bindAttributes(Valdi::AttributesBindingContext& binder) {
    bindAnimatedFloat(binder, "lightPower", &SkipOpticalState::light_power);
    bindAnimatedFloat(binder, "lightAngle", &SkipOpticalState::light_angle);
    bindAnimatedFloat(binder, "lightAperture", &SkipOpticalState::light_aperture);
    bindAnimatedFloat(binder, "lightSpread", &SkipOpticalState::light_spread);
    bindAnimatedFloat(binder, "lightWaist", &SkipOpticalState::light_waist);
    bindAnimatedFloat(binder, "lightRays", &SkipOpticalState::light_rays);
    bindAnimatedFloat(binder, "lightBands", &SkipOpticalState::light_bands);
    bindAnimatedFloat(binder, "lightIndex", &SkipOpticalState::light_index);
    bindAnimatedFloat(binder, "lightDispersion", &SkipOpticalState::light_dispersion);
    bindAnimatedFloat(binder, "lightAbsorption", &SkipOpticalState::light_absorption);
    bindAnimatedFloat(binder, "lightReach", &SkipOpticalState::light_reach);
    bindAnimatedFloat(binder, "lightLength", &SkipOpticalState::light_length);
    bindAnimatedFloat(binder, "lightRayleigh", &SkipOpticalState::light_rayleigh);
    bindAnimatedFloat(binder, "lightCover", &SkipOpticalState::light_cover);
    bindAnimatedFloat(binder, "lightTemperature", &SkipOpticalState::light_temperature);
    bindAnimatedFloat(binder, "lightAge", &SkipOpticalState::light_age);
    binder.bindColorAttribute(
        STRING_LITERAL("lightColor"),
        false,
        makeColorAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                animateOrSetVec4(*view, "lightColor", &SkipOpticalState::light_color, valdiPackedColorToLinear(v), ctx);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                animateOrSetVec4(*view, "lightColor", &SkipOpticalState::light_color, SkipOpticalState().light_color, ctx);
            }));
    binder.bindBooleanAttribute(
        STRING_LITERAL("lightThroughGlass"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().light_through_glass = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().light_through_glass = true;
                view->setNeedsDisplay();
            }));
}

AuroraLayerClass::AuroraLayerClass(const Ref<Resources>& resources, const Ref<LayerClass>& parentClass, const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> AuroraLayerClass::instantiate() {
    return makeLayer<AuroraLayer>(getResources());
}

void AuroraLayerClass::bindAttributes(Valdi::AttributesBindingContext& binder) {
    bindAnimatedFloat(binder, "auroraTime", &SkipOpticalState::aurora_time);
    bindAnimatedFloat(binder, "auroraEnergy", &SkipOpticalState::aurora_energy);
    bindAnimatedFloat(binder, "auroraTouchX", &SkipOpticalState::aurora_touch_x);
    bindAnimatedFloat(binder, "auroraTouchY", &SkipOpticalState::aurora_touch_y);
    bindAnimatedFloat(binder, "auroraPull", &SkipOpticalState::aurora_pull);
}

VariableBlurLayerClass::VariableBlurLayerClass(const Ref<Resources>& resources,
                                               const Ref<LayerClass>& parentClass,
                                               const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> VariableBlurLayerClass::instantiate() {
    return makeLayer<VariableBlurLayer>(getResources());
}

void VariableBlurLayerClass::bindAttributes(Valdi::AttributesBindingContext& binder) {
    auto bindCoord = [&](const char* name, float SkipOpticalState::*member, float defVal) {
        binder.bindDoubleAttribute(
            Valdi::StringCache::getGlobal().makeStringFromLiteral(name),
            false,
            makeDoubleAttribute(
                [member](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                    view->optical().*member = static_cast<float>(v);
                    view->setNeedsDisplay();
                    return Valdi::Void();
                },
                [member, defVal](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                    view->optical().*member = defVal;
                    view->setNeedsDisplay();
                }));
    };
    bindCoord("varBlurGradX0", &SkipOpticalState::var_blur_grad_x0, 0.0f);
    bindCoord("varBlurGradY0", &SkipOpticalState::var_blur_grad_y0, 0.0f);
    bindCoord("varBlurGradX1", &SkipOpticalState::var_blur_grad_x1, 0.0f);
    bindCoord("varBlurGradY1", &SkipOpticalState::var_blur_grad_y1, 1.0f);
}

JfaGlassLayerClass::JfaGlassLayerClass(const Ref<Resources>& resources,
                                       const Ref<LayerClass>& parentClass,
                                       const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> JfaGlassLayerClass::instantiate() {
    return makeLayer<JfaGlassLayer>(getResources());
}

void JfaGlassLayerClass::bindAttributes(Valdi::AttributesBindingContext& /*binder*/) {}

ExternalTextureLayerClass::ExternalTextureLayerClass(const Ref<Resources>& resources,
                                                     const Ref<LayerClass>& parentClass,
                                                     const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> ExternalTextureLayerClass::instantiate() {
    return makeLayer<ExternalTextureLayer>(getResources());
}

void ExternalTextureLayerClass::bindAttributes(Valdi::AttributesBindingContext& binder) {
    binder.bindIntAttribute(
        STRING_LITERAL("externalTextureId"),
        false,
        makeIntAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().external_texture.texture_id = static_cast<uint64_t>(std::max<int64_t>(0, v));
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().external_texture.texture_id = 0;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("flippedY"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().external_texture.flipped_y = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().external_texture.flipped_y = false;
                view->setNeedsDisplay();
            }));
}

// Lightweight alias class delegating instantiate & attributes to an existing ILayerClass under an extra TSX name:
class AliasLayerClass final : public ILayerClass {
public:
    AliasLayerClass(const Ref<Resources>& resources,
                    const char* aliasName,
                    const Ref<ILayerClass>& target)
        : ILayerClass(resources, aliasName, aliasName, target->getParent(), target->canBeMeasured()),
          _target(target) {}

    bool managesChildFrames() const override { return _target->managesChildFrames(); }

    Valdi::Ref<Layer> instantiate() override { return _target->instantiate(); }

    Size onMeasure(const Valdi::Value& attributes, Size maxSize, bool isRightToLeft) override {
        return _target->onMeasure(attributes, maxSize, isRightToLeft);
    }

    void bindAttributes(Valdi::AttributesBindingContext& binder) override {
        _target->bindAttributes(binder);
    }

private:
    Ref<ILayerClass> _target;
};

void registerSkipGlassLayerClasses(SnapDrawingViewManager& viewManager,
                                   const Ref<Resources>& resources,
                                   const Ref<LayerClass>& baseLayerClass) {
    // 1. LiquidGlassLayerClass (+ aliases)
    viewManager.registerLayerClass(Valdi::makeShared<LiquidGlassLayerClass>(resources, baseLayerClass, "LiquidGlassView"));
    viewManager.registerLayerClass(Valdi::makeShared<LiquidGlassLayerClass>(resources, baseLayerClass, "ValdiLiquidGlassView"));

    // 2. LiquidGlassGroupLayerClass (+ aliases)
    viewManager.registerLayerClass(Valdi::makeShared<LiquidGlassGroupLayerClass>(resources, baseLayerClass, "LiquidGlassGroupView"));
    viewManager.registerLayerClass(Valdi::makeShared<LiquidGlassGroupLayerClass>(resources, baseLayerClass, "ValdiLiquidGlassGroupView"));

    // 3. MeshGradientLayerClass (+ aliases)
    viewManager.registerLayerClass(Valdi::makeShared<MeshGradientLayerClass>(resources, baseLayerClass, "ValdiMeshGradientView"));
    viewManager.registerLayerClass(Valdi::makeShared<MeshGradientLayerClass>(resources, baseLayerClass, "MeshGradientView"));

    viewManager.registerLayerClass(Valdi::makeShared<LightLayerClass>(resources, baseLayerClass, "ValdiLightView"));
    viewManager.registerLayerClass(Valdi::makeShared<AuroraLayerClass>(resources, baseLayerClass, "ValdiAuroraView"));

    // 4. VariableBlurLayerClass (+ aliases)
    viewManager.registerLayerClass(Valdi::makeShared<VariableBlurLayerClass>(resources, baseLayerClass, "ValdiVariableBlurView"));
    viewManager.registerLayerClass(Valdi::makeShared<VariableBlurLayerClass>(resources, baseLayerClass, "VariableBlurView"));

    // 5. JfaGlassLayerClass (+ aliases)
    viewManager.registerLayerClass(Valdi::makeShared<JfaGlassLayerClass>(resources, baseLayerClass, "JfaGlassView"));
    viewManager.registerLayerClass(Valdi::makeShared<JfaGlassLayerClass>(resources, baseLayerClass, "ValdiJfaGlassView"));

    // 6. ExternalTextureLayerClass (+ aliases)
    viewManager.registerLayerClass(Valdi::makeShared<ExternalTextureLayerClass>(resources, baseLayerClass, "ValdiExternalTextureView"));
    viewManager.registerLayerClass(Valdi::makeShared<ExternalTextureLayerClass>(resources, baseLayerClass, "ExternalTextureView"));

    // 7. Custom-view optical Layer alias for ValdiGlassView (compositorLayer / gradient / optical container)
    viewManager.registerLayerClass(Valdi::makeShared<AliasLayerClass>(resources, "ValdiGlassView", baseLayerClass));
}

} // namespace snap::drawing
