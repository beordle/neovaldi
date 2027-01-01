#include "valdi/snap_drawing/Glass/SkipGlassLayers.hpp"

#include "snap_drawing/cpp/Animations/SpringAnimation.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Touches/TouchGestureRecognizer.hpp"
#include "valdi/runtime/Attributes/AttributesBindingContext.hpp"
#include "valdi/snap_drawing/Layers/Classes/ScrollLayerClass.hpp"
#include "valdi/snap_drawing/SnapDrawingViewManager.hpp"
#include "valdi/snap_drawing/Utils/AttributesBinderUtils.hpp"
#include "valdi_core/cpp/Utils/ValueTypedArray.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstring>
#include <optional>
#include <string_view>
#include <utility>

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

// The names of `blendMode`, as valdi_glass::BlendMode has them; a mask is `destinationIn`.
std::optional<valdi_glass::BlendMode> blendModeFromName(std::string_view name) {
    using valdi_glass::BlendMode;
    static constexpr std::pair<std::string_view, BlendMode> kNames[] = {
        {"normal", BlendMode::Normal},
        {"multiply", BlendMode::Multiply},
        {"screen", BlendMode::Screen},
        {"overlay", BlendMode::Overlay},
        {"darken", BlendMode::Darken},
        {"lighten", BlendMode::Lighten},
        {"colorDodge", BlendMode::ColorDodge},
        {"colorBurn", BlendMode::ColorBurn},
        {"softLight", BlendMode::SoftLight},
        {"hardLight", BlendMode::HardLight},
        {"difference", BlendMode::Difference},
        {"exclusion", BlendMode::Exclusion},
        {"hue", BlendMode::Hue},
        {"saturation", BlendMode::Saturation},
        {"color", BlendMode::Color},
        {"luminosity", BlendMode::Luminosity},
        {"sourceAtop", BlendMode::SourceAtop},
        {"destinationOver", BlendMode::DestinationOver},
        {"destinationOut", BlendMode::DestinationOut},
        {"destinationIn", BlendMode::DestinationIn},
        {"plusDarker", BlendMode::PlusDarker},
        {"plusLighter", BlendMode::PlusLighter},
    };
    for (const auto& [known, mode] : kNames) {
        if (known == name) return mode;
    }
    return std::nullopt;
}

// From an array of numbers, or from the bytes of doubles that a native tree hands over.
std::optional<std::array<double, 20>> twentyNumbers(const Valdi::Value& value) {
    std::array<double, 20> numbers;
    if (const auto* array = value.getArray(); array != nullptr && array->size() == numbers.size()) {
        for (size_t i = 0; i < numbers.size(); ++i) numbers[i] = (*array)[i].toDouble();
        return numbers;
    }
    if (const auto typed = value.getTypedArrayRef(); typed != nullptr && typed->getBuffer().size() == sizeof(numbers)) {
        std::memcpy(numbers.data(), typed->getBuffer().data(), sizeof(numbers));
        return numbers;
    }
    return std::nullopt;
}

constexpr std::array<float, 20> kSameColors = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0};

// Inside an animation the colors turn from what they are to what `target` makes of them. `recolors` is what
// holds once they have.
void animateOrSetRecolor(Layer& layer, const std::array<float, 20>& target, bool recolors, const AttributeContext& ctx) {
    auto& opt = layer.optical();
    const auto from = opt.recolors ? opt.recolor : kSameColors;
    const auto key = STRING_LITERAL("colorMatrix");
    const auto set = [recolors](Layer& v, const std::array<float, 20>& matrix, bool arrived) {
        v.optical().recolor = matrix;
        v.optical().recolors = recolors || !arrived;
        v.setNeedsDisplay();
    };
    if (ctx.animator == nullptr || from == target) {
        layer.removeAnimation(key);
        set(layer, target, true);
        return;
    }
    ctx.animator->createAndAppendAnimation(layer, key, 0.002, [set, from, target](Layer& v, double ratio) {
        std::array<float, 20> now;
        for (size_t i = 0; i < now.size(); ++i) now[i] = from[i] + (target[i] - from[i]) * static_cast<float>(ratio);
        set(v, now, ratio >= 1.0);
    });
}

// The named material tiers of the `glassMaterial` attribute.
valdi_glass::GlassProfile glassProfileFromTierName(std::string_view tier) {
    if (tier == "crystal") return valdi_glass::GlassProfile::Crystal;
    if (tier == "opal") return valdi_glass::GlassProfile::Opal;
    if (tier == "acrylic" || tier == "clear") return valdi_glass::GlassProfile::Acrylic;
    if (tier == "ice") return valdi_glass::GlassProfile::Ice;
    if (tier == "raindrop") return valdi_glass::GlassProfile::Raindrop;
    if (tier == "frost") return valdi_glass::GlassProfile::Frost;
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

// `at` says where the property is in the state: a function from a SkipOpticalState& to a float&.
template <typename At>
void animateOrSetFloatAt(Layer& layer, const Valdi::StringBox& key, At at, float target, const AttributeContext& ctx) {
    float from = at(layer.optical());
    auto set = [at](Layer& v, float value) {
        at(v.optical()) = value;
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

void animateOrSetFloat(Layer& layer,
                       const char* keyLiteral,
                       float SkipOpticalState::*member,
                       float target,
                       const AttributeContext& ctx) {
    animateOrSetFloatAt(layer,
                        Valdi::StringCache::getGlobal().makeStringFromLiteral(keyLiteral),
                        [member](SkipOpticalState& opt) -> float& { return opt.*member; },
                        target,
                        ctx);
}

// The same for a valdi_glass::Vec4.
template <typename At>
void animateOrSetVec4At(
    Layer& layer, const Valdi::StringBox& key, At at, valdi_glass::Vec4 target, const AttributeContext& ctx) {
    valdi_glass::Vec4 from = at(layer.optical());
    float diff = std::fabs(from.r - target.r) + std::fabs(from.g - target.g) +
                 std::fabs(from.b - target.b) + std::fabs(from.a - target.a);
    if (ctx.animator != nullptr && diff > 1e-4f && ctx.animator->isSpringAnimation()) {
        auto anim = Valdi::makeShared<SpringAnimation>(
            ctx.animator->getStiffness(),
            ctx.animator->getDamping(),
            0.002,
            SpringValues{from.r, from.g, from.b, from.a},
            SpringValues{target.r, target.g, target.b, target.a},
            [at](Layer& v, const SpringValues& values) {
                at(v.optical()) = {static_cast<float>(values[0]),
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
            [at, from, target](Layer& v, double ratio) {
                float r = static_cast<float>(ratio);
                at(v.optical()) = {
                    from.r + (target.r - from.r) * r,
                    from.g + (target.g - from.g) * r,
                    from.b + (target.b - from.b) * r,
                    from.a + (target.a - from.a) * r,
                };
                v.setNeedsDisplay();
            });
    } else {
        layer.removeAnimation(key);
        at(layer.optical()) = target;
        layer.setNeedsDisplay();
    }
}

void animateOrSetVec4(Layer& layer,
                      const char* keyLiteral,
                      valdi_glass::Vec4 SkipOpticalState::*member,
                      valdi_glass::Vec4 target,
                      const AttributeContext& ctx) {
    animateOrSetVec4At(layer,
                       Valdi::StringCache::getGlobal().makeStringFromLiteral(keyLiteral),
                       [member](SkipOpticalState& opt) -> valdi_glass::Vec4& { return opt.*member; },
                       target,
                       ctx);
}

// What every property is while no attribute sets it. An attribute that is reset goes back to this,
// so a default is written once, in SkipOpticalState.
const SkipOpticalState kUnset;

using ApplyFloat = void (*)(Layer& layer, const char* name, float SkipOpticalState::*member, float value, const AttributeContext& ctx);

// `request`, when given, is the request the attribute makes while it is set.
void bindFloatWith(ApplyFloat apply,
                   Valdi::AttributesBindingContext& binder,
                   const char* name,
                   float SkipOpticalState::*member,
                   bool SkipOpticalRequests::*request) {
    auto ask = [request](Layer& layer, bool asked) {
        if (request != nullptr) {
            layer.optical().requests.*request = asked;
            resolveOptical(layer);
        }
    };
    binder.bindDoubleAttribute(
        Valdi::StringCache::getGlobal().makeStringFromLiteral(name),
        false,
        makeDoubleAttribute(
            [=](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                ask(*view, true);
                apply(*view, name, member, static_cast<float>(v), ctx);
                return Valdi::Void();
            },
            [=](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                ask(*view, false);
                apply(*view, name, member, kUnset.*member, ctx);
            }));
}

// Set at once, inside an animation too.
void bindFloat(Valdi::AttributesBindingContext& binder,
               const char* name,
               float SkipOpticalState::*member,
               bool SkipOpticalRequests::*request = nullptr) {
    bindFloatWith(
        [](Layer& layer, const char*, float SkipOpticalState::*property, float value, const AttributeContext&) {
            layer.optical().*property = value;
            layer.setNeedsDisplay();
        },
        binder, name, member, request);
}

void bindAnimatedFloat(Valdi::AttributesBindingContext& binder,
                       const char* name,
                       float SkipOpticalState::*member,
                       bool SkipOpticalRequests::*request = nullptr) {
    bindFloatWith(animateOrSetFloat, binder, name, member, request);
}

// The blur of a glass: animated, and never past what it goes to.
void bindAnimatedBlur(Valdi::AttributesBindingContext& binder, const char* name) {
    bindFloatWith(
        [](Layer& layer, const char* key, float SkipOpticalState::*member, float value, const AttributeContext& ctx) {
            layer.optical().most_blur_lod = std::max(layer.optical().drawn_blur_lod(), value);
            animateOrSetFloat(layer, key, member, value, ctx);
        },
        binder, name, &SkipOpticalState::blur_lod, &SkipOpticalRequests::glass_blur_radius);
}

} // namespace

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

EffectLayer::EffectLayer(const Ref<Resources>& resources) : Layer(resources) {
    optical().kind = SkipOpticalKind::Effect;
}

EffectImageLayer::EffectImageLayer(const Ref<Resources>& resources) : ImageLayer(resources) {
    setTouchEnabled(false);
}

void EffectImageLayer::setSlot(uint32_t slot) {
    if (_slot == slot) return;
    _slot = slot;
    setNeedsDisplay();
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
    // A plain layer that sets a blur radius is a liquid glass.
    bindAnimatedBlur(binder, "glassBlurRadius");
    bindAnimatedFloat(binder, "bevelWidth", &SkipOpticalState::bevel_width);
    bindAnimatedFloat(binder, "refractStrength", &SkipOpticalState::refract_strength);
    bindAnimatedFloat(binder, "rimIntensity", &SkipOpticalState::rim_intensity);
    bindAnimatedFloat(binder, "edrSpecularGain", &SkipOpticalState::edr_specular_gain);
    bindAnimatedFloat(binder, "glassRoughness", &SkipOpticalState::roughness);
    bindAnimatedFloat(binder, "glassBodyInset", &SkipOpticalState::body_inset);
    bindAnimatedFloat(binder, "mergeRadius", &SkipOpticalState::merge_radius);

    binder.bindColorAttribute(
        STRING_LITERAL("glassTint"),
        false,
        makeColorAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                animateOrSetVec4(*view, "glassTint", &SkipOpticalState::glass_tint, valdiPackedColorToLinear(v), ctx);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                animateOrSetVec4(*view, "glassTint", &SkipOpticalState::glass_tint, kUnset.glass_tint, ctx);
            }));

    bindFloat(binder, "saturation", &SkipOpticalState::saturation);

    bindFloat(binder, "innerBevelWidth", &SkipOpticalState::inner_bevel_width);

    bindFloat(binder, "vibrancyLift", &SkipOpticalState::vibrancy_lift);

    bindFloat(binder, "innerShadowStrength", &SkipOpticalState::inner_shadow_strength);

    bindFloat(binder, "outerStrokeAlpha", &SkipOpticalState::outer_stroke_alpha);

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

    bindFloat(binder, "velX", &SkipOpticalState::vel_x);

    bindFloat(binder, "velY", &SkipOpticalState::vel_y);

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassRigid"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& value, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                auto& opt = view->optical();
                if (opt.rigid != value) {
                    opt.rigid = value;
                    opt.vel_x = 0.0f;
                    opt.vel_y = 0.0f;
                    view->setNeedsDisplay();
                }
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().rigid = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassNoBleed"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_no_bleed = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_no_bleed = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassConicSpecular"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_conic_specular = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_conic_specular = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassMotionBlur"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_motion_blur = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_motion_blur = false;
                view->setNeedsDisplay();
            }));

    bindAnimatedFloat(binder, "glassRipple", &SkipOpticalState::glass_ripple);

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassBloom"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_bloom = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_bloom = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassGloom"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_gloom = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_gloom = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassNoir"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_noir = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_noir = false;
                view->setNeedsDisplay();
            }));

    binder.bindStringAttribute(
        STRING_LITERAL("glassDistort"),
        false,
        makeStringAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::StringBox& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                const auto s = v.toStringView();
                uint32_t m = 0;
                if (s == "bump") m = 1;
                else if (s == "pinch") m = 2;
                else if (s == "twirl") m = 3;
                view->optical().glass_distort = m;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_distort = 0;
                view->setNeedsDisplay();
            }));

    binder.bindStringAttribute(
        STRING_LITERAL("glassMosaic"),
        false,
        makeStringAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::StringBox& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                const auto s = v.toStringView();
                uint32_t m = 0;
                if (s == "hex") m = 1;
                else if (s == "crystal") m = 2;
                else if (s == "kaleidoscope") m = 3;
                view->optical().glass_mosaic = m;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_mosaic = 0;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassZoomBlur"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_zoom_blur = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_zoom_blur = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassChromaticRim"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_chromatic_rim = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_chromatic_rim = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassFluted"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_fluted = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_fluted = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glassThermal"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glass_thermal = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glass_thermal = false;
                view->setNeedsDisplay();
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

    bindAnimatedFloat(binder, "contentBlur", &SkipOpticalState::content_blur);

    binder.bindStringAttribute(
        STRING_LITERAL("blendMode"),
        false,
        makeStringAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::StringBox& name, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                const auto mode = blendModeFromName(name.toStringView());
                if (!mode) return Valdi::Error("blendMode has no such mode");
                view->optical().blend_mode = *mode;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().blend_mode = valdi_glass::BlendMode::Normal;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("isolated"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().isolated = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().isolated = false;
                view->setNeedsDisplay();
            }));

    // Four rows, of what red, green, blue and alpha become, each of r, g, b, a and one more to add.
    binder.bindUntypedAttribute(
        STRING_LITERAL("colorMatrix"),
        false,
        makeUntypedAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::Value& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                const auto rows = twentyNumbers(v);
                if (!rows) return Valdi::Error("colorMatrix takes twenty numbers");
                std::array<float, 20> target;
                for (size_t row = 0; row < 4; ++row) {
                    for (size_t column = 0; column < 5; ++column) target[column * 4 + row] = static_cast<float>((*rows)[row * 5 + column]);
                }
                animateOrSetRecolor(*view, target, true, ctx);
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                animateOrSetRecolor(*view, kSameColors, false, ctx);
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("innerShadow"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().inner_shadow = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().inner_shadow = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("innerGlow"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().inner_glow = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().inner_glow = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("outerGlow"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().outer_glow = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().outer_glow = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("bevelEmboss"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().bevel_emboss = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().bevel_emboss = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("smoothEmboss"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().smooth_emboss = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().smooth_emboss = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("innerBevelEmboss"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().inner_bevel_emboss = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().inner_bevel_emboss = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("embossColorize"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().emboss_colorize = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().emboss_colorize = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("brushedMetal"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().brushed_metal = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().brushed_metal = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("conicGradient"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().conic_gradient = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().conic_gradient = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("lensFlare"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().lens_flare = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().lens_flare = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("spotVignette"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().spot_vignette = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().spot_vignette = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("atmosphereGlow"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().atmosphere_glow = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().atmosphere_glow = false;
                view->setNeedsDisplay();
            }));

    bindAnimatedFloat(binder, "dissolve", &SkipOpticalState::dissolve);
    bindAnimatedFloat(binder, "tapRipple", &SkipOpticalState::tap_ripple);

    binder.bindStringAttribute(
        STRING_LITERAL("pageFold"),
        false,
        makeStringAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::StringBox& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                const auto s = v.toStringView();
                uint32_t m = 0;
                if (s == "curl") m = 1;
                else if (s == "accordion") m = 2;
                view->optical().page_fold = m;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().page_fold = 0;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("sunbeams"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().sunbeams = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().sunbeams = false;
                view->setNeedsDisplay();
            }));

    auto bindSurfaceMat = [&](const Valdi::StringBox& name, uint32_t matId) {
        binder.bindBooleanAttribute(
            name,
            false,
            makeBooleanAttribute(
                [matId](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                    if (v) {
                        view->optical().surface_material = matId;
                    } else if (view->optical().surface_material == matId) {
                        view->optical().surface_material = 0;
                    }
                    view->setNeedsDisplay();
                    return Valdi::Void();
                },
                [matId](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                    if (view->optical().surface_material == matId) {
                        view->optical().surface_material = 0;
                    }
                    view->setNeedsDisplay();
                }));
    };
    bindSurfaceMat(STRING_LITERAL("iridescentFoil"), 1u);
    bindSurfaceMat(STRING_LITERAL("carbonWeave"), 2u);
    bindSurfaceMat(STRING_LITERAL("causticWater"), 3u);
    bindSurfaceMat(STRING_LITERAL("auroraSilk"), 4u);
    bindSurfaceMat(STRING_LITERAL("velvetSuede"), 5u);
    bindSurfaceMat(STRING_LITERAL("liquidMercury"), 6u);
    bindSurfaceMat(STRING_LITERAL("starfieldNebula"), 7u);
    bindSurfaceMat(STRING_LITERAL("woodGrain"), 8u);
    bindSurfaceMat(STRING_LITERAL("marbleVein"), 9u);
    bindSurfaceMat(STRING_LITERAL("guilloche"), 10u);
    bindSurfaceMat(STRING_LITERAL("brushedCopper"), 11u);
    bindSurfaceMat(STRING_LITERAL("pearlescentShell"), 12u);
    bindSurfaceMat(STRING_LITERAL("topoContour"), 13u);
    bindSurfaceMat(STRING_LITERAL("leatherGrain"), 14u);
    bindSurfaceMat(STRING_LITERAL("prismCrystal"), 15u);
    bindSurfaceMat(STRING_LITERAL("terrazzo"), 16u);
    bindSurfaceMat(STRING_LITERAL("ceramicGlaze"), 17u);
    bindSurfaceMat(STRING_LITERAL("damascusSteel"), 18u);
    bindSurfaceMat(STRING_LITERAL("hammeredMetal"), 19u);
    bindSurfaceMat(STRING_LITERAL("washiPaper"), 20u);
    bindSurfaceMat(STRING_LITERAL("linenFabric"), 21u);
    bindSurfaceMat(STRING_LITERAL("oilSlick"), 22u);
    bindSurfaceMat(STRING_LITERAL("sparkleGlitter"), 23u);
    bindSurfaceMat(STRING_LITERAL("bokehLights"), 24u);
    bindSurfaceMat(STRING_LITERAL("lavaMagma"), 25u);
    bindSurfaceMat(STRING_LITERAL("stainedGlass"), 26u);
    bindSurfaceMat(STRING_LITERAL("equalizerWave"), 27u);
    bindSurfaceMat(STRING_LITERAL("circuitBoard"), 28u);
    bindSurfaceMat(STRING_LITERAL("honeycombGrid"), 29u);
    bindSurfaceMat(STRING_LITERAL("sonarRadar"), 30u);
    bindSurfaceMat(STRING_LITERAL("blueprintGrid"), 31u);

    binder.bindBooleanAttribute(
        STRING_LITERAL("filmHalation"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().film_halation = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().film_halation = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("crtScanline"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().crt_scanline = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().crt_scanline = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("halftoneDots"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().halftone_dots = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().halftone_dots = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("glitchChroma"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().glitch_chroma = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().glitch_chroma = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("goldLeaf"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().gold_leaf = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().gold_leaf = false;
                view->setNeedsDisplay();
            }));

    binder.bindStringAttribute(
        STRING_LITERAL("imageFilter"),
        false,
        makeStringAttribute(
            [](const Valdi::Ref<Layer>& view, const Valdi::StringBox& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                const auto s = v.toStringView();
                uint32_t m = 0;
                if (s == "noir") m = 1;
                else if (s == "sepia") m = 2;
                else if (s == "duotone") m = 3;
                else if (s == "thermal") m = 4;
                else if (s == "halftone") m = 5;
                else if (s == "pixelate") m = 6;
                else if (s == "posterize") m = 7;
                else if (s == "crt") m = 8;
                view->optical().image_filter = m;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().image_filter = 0;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("imageVignette"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().image_vignette = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().image_vignette = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("imageChroma"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().image_chroma = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().image_chroma = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("imageGrain"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().image_grain = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().image_grain = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("imageHalation"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().image_halation = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().image_halation = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("imageBloom"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().image_bloom = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().image_bloom = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("imageSharpen"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().image_sharpen = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().image_sharpen = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("imageGlitch"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().image_glitch = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().image_glitch = false;
                view->setNeedsDisplay();
            }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("edgeLight"),
        false,
        makeBooleanAttribute(
            [](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                view->optical().edge_light = v;
                view->setNeedsDisplay();
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) {
                view->optical().edge_light = false;
                view->setNeedsDisplay();
            }));

    bindAnimatedFloat(binder, "edgeLightPhase", &SkipOpticalState::edge_light_phase);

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

    bindFloat(binder, "shadowBlur", &SkipOpticalState::shadow_blur, &SkipOpticalRequests::shadow_blur);

    bindFloat(binder, "shadowOffsetY", &SkipOpticalState::shadow_offset_y);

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
                view->optical().shadow_color = kUnset.shadow_color;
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

    // 6. Turned out of the surface, in perspective
    bindAnimatedFloat(binder, "tiltX", &SkipOpticalState::tilt_x);
    bindAnimatedFloat(binder, "tiltY", &SkipOpticalState::tilt_y);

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

    // 8. Has onHoverChange called for every move of the pointer over the element as well
    binder.bindBooleanAttribute(
        STRING_LITERAL("hoverMoves"),
        false,
        makeBooleanAttribute(
            [&baseLayerClass](const Valdi::Ref<Layer>& view, const bool& v, const AttributeContext& ctx)
                -> Valdi::Result<Valdi::Void> { return baseLayerClass.apply_hoverMoves(*view, v, ctx); },
            [&baseLayerClass](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) {
                baseLayerClass.reset_hoverMoves(*view, ctx);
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
                for (size_t i = 0; i < kMeshColorCount; ++i) {
                    view->optical().mesh_colors[i] = kUnset.mesh_colors[i];
                }
                view->optical().requests.mesh_colors = false;
                resolveOptical(*view);
            }));

    bindFloat(binder, "meshTime", &SkipOpticalState::mesh_time);

    bindAnimatedFloat(binder, "varBlurMaxLod", &SkipOpticalState::var_blur_max_lod, &SkipOpticalRequests::var_blur_max_lod);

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
                view->optical().jfa_shape_kind = kUnset.jfa_shape_kind;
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
                animateOrSetVec4(*view, "lightColor", &SkipOpticalState::light_color, kUnset.light_color, ctx);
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

EffectLayerClass::EffectLayerClass(const Ref<Resources>& resources, const Ref<LayerClass>& parentClass, const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> EffectLayerClass::instantiate() {
    return makeLayer<EffectLayer>(getResources());
}

void EffectLayerClass::bindAttributes(Valdi::AttributesBindingContext& binder) {
    // An id has 32 bits, more than a float holds.
    const auto setId = [](Layer& layer, uint32_t id) {
        layer.optical().effect_id = id;
        layer.setNeedsDisplay();
    };
    binder.bindDoubleAttribute(
        STRING_LITERAL("effectId"),
        false,
        makeDoubleAttribute(
            [setId](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                setId(*view, static_cast<uint32_t>(std::clamp(v, 0.0, 4294967295.0)));
                return Valdi::Void();
            },
            [setId](const Valdi::Ref<Layer>& view, const AttributeContext&) { setId(*view, 0u); }));
    bindFloat(binder, "effectTime", &SkipOpticalState::effect_time);
    bindAnimatedFloat(binder, "effectSpeed", &SkipOpticalState::effect_speed);

    const auto setSenses = [](Layer& layer, uint32_t senses) {
        auto& opt = layer.optical();
        opt.effect_senses = senses;
        if ((senses & valdi_glass::kEffectSensesTouch) == 0) opt.effect_touch_on = 0.0f;
        if ((senses & valdi_glass::kEffectSensesTilt) == 0) opt.effect_tilt = {0.0f, 0.0f};
        layer.setNeedsDisplay();
    };
    binder.bindIntAttribute(
        STRING_LITERAL("effectSenses"),
        false,
        makeIntAttribute(
            [setSenses](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                setSenses(*view, static_cast<uint32_t>(v));
                return Valdi::Void();
            },
            [setSenses](const Valdi::Ref<Layer>& view, const AttributeContext&) { setSenses(*view, 0u); }));

    // The parameters by where they are, as numbers and as colours. Which name of a package is where
    // is known to the component generated for it (tools/gen_effects.mjs).
    auto& strings = Valdi::StringCache::getGlobal();
    for (uint32_t i = 0; i < valdi_glass::kEffectParamVectors * 4; ++i) {
        const auto name = strings.makeString("effectParam" + std::to_string(i));
        const auto apply = [name, i](Layer& layer, float value, const AttributeContext& ctx) {
            const auto at = [i](SkipOpticalState& opt) -> float& {
                auto& v = opt.effect_params[i / 4];
                switch (i % 4) {
                    case 0: return v.r;
                    case 1: return v.g;
                    case 2: return v.b;
                    default: return v.a;
                }
            };
            animateOrSetFloatAt(layer, name, at, value, ctx);
        };
        binder.bindDoubleAttribute(
            name,
            false,
            makeDoubleAttribute(
                [apply](const Valdi::Ref<Layer>& view, const double& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                    apply(*view, static_cast<float>(v), ctx);
                    return Valdi::Void();
                },
                [apply](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) { apply(*view, 0.0f, ctx); }));
    }
    for (uint32_t i = 0; i < valdi_glass::kEffectParamVectors; ++i) {
        const auto name = strings.makeString("effectColor" + std::to_string(i));
        const auto apply = [name, i](Layer& layer, valdi_glass::Vec4 value, const AttributeContext& ctx) {
            animateOrSetVec4At(
                layer, name, [i](SkipOpticalState& opt) -> valdi_glass::Vec4& { return opt.effect_params[i]; }, value, ctx);
        };
        binder.bindColorAttribute(
            name,
            false,
            makeColorAttribute(
                [apply](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext& ctx) -> Valdi::Result<Valdi::Void> {
                    apply(*view, valdiPackedColorToLinear(v), ctx);
                    return Valdi::Void();
                },
                [apply](const Valdi::Ref<Layer>& view, const AttributeContext& ctx) { apply(*view, valdi_glass::Vec4{}, ctx); }));
    }
}

EffectImageLayerClass::EffectImageLayerClass(const Ref<Resources>& resources, const Ref<LayerClass>& parentClass, const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> EffectImageLayerClass::instantiate() {
    return makeLayer<EffectImageLayer>(getResources());
}

void EffectImageLayerClass::bindAttributes(Valdi::AttributesBindingContext& binder) {
    binder.bindAssetAttributes(snap::valdi_core::AssetOutputType::ImageSnapDrawing);
    binder.bindIntAttribute(
        STRING_LITERAL("effectImageSlot"),
        false,
        makeIntAttribute(
            [](const Valdi::Ref<Layer>& view, const int64_t& v, const AttributeContext&) -> Valdi::Result<Valdi::Void> {
                if (v < 0 || v >= static_cast<int64_t>(valdi_glass::kEffectImages)) return Valdi::Error("An effect has no such image");
                static_cast<EffectImageLayer&>(*view).setSlot(static_cast<uint32_t>(v));
                return Valdi::Void();
            },
            [](const Valdi::Ref<Layer>& view, const AttributeContext&) { static_cast<EffectImageLayer&>(*view).setSlot(0); }));
}

VariableBlurLayerClass::VariableBlurLayerClass(const Ref<Resources>& resources,
                                               const Ref<LayerClass>& parentClass,
                                               const char* className)
    : ILayerClass(resources, className, className, parentClass, false) {}

Valdi::Ref<Layer> VariableBlurLayerClass::instantiate() {
    return makeLayer<VariableBlurLayer>(getResources());
}

void VariableBlurLayerClass::bindAttributes(Valdi::AttributesBindingContext& binder) {
    bindFloat(binder, "varBlurGradX0", &SkipOpticalState::var_blur_grad_x0);
    bindFloat(binder, "varBlurGradY0", &SkipOpticalState::var_blur_grad_y0);
    bindFloat(binder, "varBlurGradX1", &SkipOpticalState::var_blur_grad_x1);
    bindFloat(binder, "varBlurGradY1", &SkipOpticalState::var_blur_grad_y1);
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
    viewManager.registerLayerClass(Valdi::makeShared<EffectLayerClass>(resources, baseLayerClass, "ValdiEffectView"));
    viewManager.registerLayerClass(Valdi::makeShared<EffectImageLayerClass>(resources, baseLayerClass, "ValdiEffectImageView"));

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
