#include "valdi_glass_backend/ValdiGlassViewManager.hpp"
#include "valdi_glass_backend/ValdiGlassView.hpp"
#include "valdi_glass_backend/ValdiGlassViewTransaction.hpp"

#include "valdi/runtime/Attributes/Animator.hpp"
#include "valdi/runtime/Attributes/AttributeHandlerDelegate.hpp"
#include "valdi/runtime/Attributes/AttributesBindingContext.hpp"
#include "valdi/runtime/Attributes/BorderRadius.hpp"
#include "valdi/runtime/Attributes/BoundAttributes.hpp"
#include "valdi_core/cpp/Interfaces/IBitmapFactory.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunction.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"

#include <cstring>

namespace valdi_glass::backend {

namespace {

snap::valdi_core::Platform to_valdi_platform(Valdi::PlatformType pt) {
    switch (pt) {
        case Valdi::PlatformTypeAndroid: return snap::valdi_core::Platform::Android;
        default:                         return snap::valdi_core::Platform::Ios;
    }
}

class ValdiGlassViewFactory : public Valdi::ViewFactory {
public:
    ValdiGlassViewFactory(Valdi::StringBox className,
                          Valdi::IViewManager& vm,
                          Valdi::Ref<Valdi::BoundAttributes> boundAttributes,
                          std::shared_ptr<ValdiGlassTree> tree,
                          NodeKind kind,
                          snap::valdi_core::Platform platform,
                          Valdi::Ref<Valdi::ViewFactory> bridged_factory = nullptr)
        : Valdi::ViewFactory(std::move(className), vm, std::move(boundAttributes)),
          tree_(std::move(tree)),
          kind_(kind),
          platform_(platform),
          bridged_factory_(std::move(bridged_factory)) {}

protected:
    Valdi::Ref<Valdi::View> doCreateView(Valdi::ViewNodeTree* tree, Valdi::ViewNode* node) override {
        uint64_t nid = tree_->create_node(kind_);
        auto v = Valdi::makeShared<ValdiGlassView>(tree_, nid, kind_, platform_);
        if (bridged_factory_ != nullptr) {
            // Host platform view (Video / WebView / MapView) wrapped as a zero-copy ExternalTextureView!
            auto host_view = bridged_factory_->createView(tree, node, /*allowPool=*/true);
            v->set_bridged_host_view(host_view);
        }
        return v;
    }

private:
    std::shared_ptr<ValdiGlassTree> tree_;
    NodeKind kind_;
    snap::valdi_core::Platform platform_;
    Valdi::Ref<Valdi::ViewFactory> bridged_factory_;
};

Vec4 rgba_valdi_int_to_linear(int64_t packed) {
    // Valdi ColorParser packs RGBA as (R<<24 | G<<16 | B<<8 | A)
    uint32_t u = static_cast<uint32_t>(packed);
    float r = static_cast<float>((u >> 24) & 0xFF) / 255.0f;
    float g = static_cast<float>((u >> 16) & 0xFF) / 255.0f;
    float b = static_cast<float>((u >> 8) & 0xFF) / 255.0f;
    float a = static_cast<float>(u & 0xFF) / 255.0f;
    return srgb_to_linear(r, g, b, a);
}

void apply_mesh_preset(GlassNode& n, std::string_view preset) {
    // OKLab Tahoe 26 3x3 bicubic mesh presets (sRGB -> Linear)
    auto set9 = [&](const float c[9][3]) {
        for (int i = 0; i < 9; ++i) {
            n.mesh_colors[i] = srgb_to_linear(c[i][0], c[i][1], c[i][2], 1.0f);
        }
    };
    if (preset == "midnight" || preset == "dark") {
        static constexpr float kDark[9][3] = {
            {0.05f, 0.06f, 0.14f}, {0.10f, 0.12f, 0.28f}, {0.04f, 0.08f, 0.18f},
            {0.18f, 0.08f, 0.26f}, {0.09f, 0.20f, 0.36f}, {0.06f, 0.14f, 0.28f},
            {0.04f, 0.05f, 0.10f}, {0.14f, 0.09f, 0.24f}, {0.05f, 0.07f, 0.14f},
        };
        set9(kDark);
    } else if (preset == "mist" || preset == "light") {
        static constexpr float kLight[9][3] = {
            {0.95f, 0.85f, 0.88f}, {0.84f, 0.90f, 0.99f}, {0.80f, 0.93f, 0.98f},
            {0.97f, 0.89f, 0.80f}, {0.88f, 0.86f, 0.98f}, {0.76f, 0.88f, 0.99f},
            {0.90f, 0.86f, 0.96f}, {0.84f, 0.92f, 0.98f}, {0.88f, 0.82f, 0.95f},
        };
        set9(kLight);
    } else {
        // Tahoe Aurora default
        static constexpr float kAurora[9][3] = {
            {0.95f, 0.33f, 0.42f}, {0.58f, 0.42f, 0.86f}, {0.16f, 0.44f, 0.96f},
            {0.92f, 0.46f, 0.50f}, {0.42f, 0.48f, 0.82f}, {0.18f, 0.50f, 0.94f},
            {0.44f, 0.24f, 0.72f}, {0.26f, 0.30f, 0.78f}, {0.36f, 0.22f, 0.84f},
        };
        set9(kAurora);
    }
}

class LambdaAttrDelegate : public Valdi::AttributeHandlerDelegate {
public:
    using ApplyFn = std::function<void(GlassNode&, const Valdi::Value&)>;
    using ResetFn = std::function<void(GlassNode&)>;

    LambdaAttrDelegate(ApplyFn apply, ResetFn reset, ValdiGlassViewManager::RepaintCallback on_repaint = {})
        : apply_(std::move(apply)), reset_(std::move(reset)), on_repaint_(std::move(on_repaint)) {}

    Valdi::Result<Valdi::Void> onApply(Valdi::ViewTransactionScope&,
                                       Valdi::ViewNode&,
                                       const Valdi::Ref<Valdi::View>& view,
                                       const Valdi::StringBox&,
                                       const Valdi::Value& value,
                                       const Valdi::Ref<Valdi::Animator>&) override {
        if (view != nullptr) {
            if (auto* gv = dynamic_cast<ValdiGlassView*>(view.get())) {
                if (GlassNode* n = gv->node()) {
                    apply_(*n, value);
                    if (on_repaint_) on_repaint_();
                }
            }
        }
        return Valdi::Void();
    }

    void onReset(Valdi::ViewTransactionScope&,
                 Valdi::ViewNode&,
                 const Valdi::Ref<Valdi::View>& view,
                 const Valdi::StringBox&,
                 const Valdi::Ref<Valdi::Animator>&) override {
        if (view != nullptr) {
            if (auto* gv = dynamic_cast<ValdiGlassView*>(view.get())) {
                if (GlassNode* n = gv->node()) {
                    reset_(*n);
                    if (on_repaint_) on_repaint_();
                }
            }
        }
    }

private:
    ApplyFn apply_;
    ResetFn reset_;
    ValdiGlassViewManager::RepaintCallback on_repaint_;
};

} // namespace

ValdiGlassViewManager::ValdiGlassViewManager(Valdi::PlatformType platform_type,
                                             float point_scale,
                                             RepaintCallback on_repaint)
    : platform_type_(platform_type),
      point_scale_(point_scale),
      tree_(std::make_shared<ValdiGlassTree>()),
      on_repaint_(std::move(on_repaint)) {}

ValdiGlassViewManager::~ValdiGlassViewManager() = default;

Valdi::PlatformType ValdiGlassViewManager::getPlatformType() const { return platform_type_; }

Valdi::RenderingBackendType ValdiGlassViewManager::getRenderingBackendType() const {
    return Valdi::RenderingBackendTypeSnapDrawing;
}

Valdi::StringBox ValdiGlassViewManager::getDefaultViewClass() {
    return STRING_LITERAL("ValdiGlassView");
}

NodeKind ValdiGlassViewManager::classify_view_class(std::string_view name) {
    if (name.find("JfaGlass") != std::string_view::npos) return NodeKind::JfaGlassView;
    if (name.find("Glass") != std::string_view::npos && name != "ValdiGlassView") return NodeKind::GlassView;
    if (name.find("VariableBlur") != std::string_view::npos) return NodeKind::VariableBlurView;
    if (name.find("MeshGradient") != std::string_view::npos) return NodeKind::MeshGradientView;
    if (name.find("ExternalTexture") != std::string_view::npos ||
        name.find("Video") != std::string_view::npos ||
        name.find("WebView") != std::string_view::npos ||
        name.find("MapView") != std::string_view::npos) {
        return NodeKind::ExternalTextureView;
    }
    if (name.find("Label") != std::string_view::npos ||
        name.find("TextView") != std::string_view::npos) {
        return NodeKind::Label;
    }
    if (name.find("Scroll") != std::string_view::npos) return NodeKind::ScrollView;
    if (name.find("Image") != std::string_view::npos) return NodeKind::PolyImageView;
    return NodeKind::View;
}

Valdi::Ref<Valdi::ViewFactory> ValdiGlassViewManager::createViewFactory(
    const Valdi::StringBox& className,
    const Valdi::Ref<Valdi::BoundAttributes>& boundAttributes) {
    NodeKind kind = classify_view_class(className.toStringView());
    return Valdi::makeShared<ValdiGlassViewFactory>(
        className, *this, boundAttributes, tree_, kind, to_valdi_platform(platform_type_));
}

Valdi::Ref<Valdi::ViewFactory> ValdiGlassViewManager::bridgeViewFactory(
    const Valdi::Ref<Valdi::ViewFactory>& viewFactory,
    const Valdi::Ref<Valdi::BoundAttributes>& startingAttributes) {
    // Bridges ANY foreign platform view (Video / WebView / MapView) into our self-drawing
    // Z-order as an ExternalTextureView so Liquid Glass can refract over it cleanly!
    return Valdi::makeShared<ValdiGlassViewFactory>(
        STRING_LITERAL("ValdiExternalTextureView"),
        *this,
        startingAttributes,
        tree_,
        NodeKind::ExternalTextureView,
        to_valdi_platform(platform_type_),
        viewFactory);
}

void ValdiGlassViewManager::callAction(Valdi::ViewNodeTree* /*viewNodeTree*/,
                                       const Valdi::StringBox& /*actionName*/,
                                       const Valdi::Ref<Valdi::ValueArray>& /*parameters*/) {}

Valdi::NativeAnimator ValdiGlassViewManager::createAnimator(
    snap::valdi_core::AnimationType /*type*/,
    const std::vector<double>& /*controlPoints*/,
    double duration,
    bool /*beginFromCurrentState*/,
    bool /*crossfade*/,
    double stiffness,
    double damping) {
    bool use_sd = (stiffness > 0.0 && damping > 0.0);
    double dur = (duration > 0.01) ? duration : 0.35;
    return std::make_shared<ValdiGlassNativeAnimator>(dur, stiffness, damping, use_sd);
}

std::vector<Valdi::StringBox> ValdiGlassViewManager::getClassHierarchy(const Valdi::StringBox& className) {
    std::vector<Valdi::StringBox> hierarchy;
    hierarchy.push_back(className);
    auto base = getDefaultViewClass();
    if (className != base) {
        hierarchy.push_back(base);
    }
    return hierarchy;
}

void ValdiGlassViewManager::bindAttributes(const Valdi::StringBox& className,
                                           Valdi::AttributesBindingContext& binder) {
    // Only bind Valdi's virtualizing scroll handler for Snap's built-in <scroll> classes;
    // "ValdiScrollView" uses our 120Hz C++ VSync inertial ScrollView + O(1) ClipRect frustum culler!
    if (classify_view_class(className.toStringView()) == NodeKind::ScrollView &&
        className.toStringView() != "ValdiScrollView") {
        binder.bindScrollAttributes();
    }

    // --- Core Visual / Quad Attributes ---
    binder.bindColorAttribute(
        STRING_LITERAL("backgroundColor"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.background_color = rgba_valdi_int_to_linear(v.toLong()); },
            [](GlassNode& n) { n.background_color = {0, 0, 0, 0}; }));

    binder.bindColorAttribute(
        STRING_LITERAL("backgroundColorEnd"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                n.background_color_end = rgba_valdi_int_to_linear(v.toLong());
                n.has_gradient = true;
            },
            [](GlassNode& n) { n.has_gradient = false; }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("gradAngle"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.grad_angle = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.grad_angle = 0.0f; }));

    binder.bindBorderAttribute(
        STRING_LITERAL("borderRadius"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                if (auto br = v.getTypedRef<Valdi::BorderRadius>(); br != nullptr) {
                    n.corner_radius = static_cast<float>(br->getTopLeftValue());
                } else {
                    n.corner_radius = static_cast<float>(v.toDouble());
                }
            },
            [](GlassNode& n) { n.corner_radius = 0.0f; }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("squircleN"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.squircle_n = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.squircle_n = 4.0f; }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("borderWidth"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.border_width = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.border_width = 0.0f; }));

    binder.bindColorAttribute(
        STRING_LITERAL("borderColor"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.border_color = rgba_valdi_int_to_linear(v.toLong()); },
            [](GlassNode& n) { n.border_color = {0, 0, 0, 0}; }));

    binder.bindBooleanAttribute(
        STRING_LITERAL("clipToBounds"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.clip_to_bounds = v.toBool(); },
            [](GlassNode& n) { n.clip_to_bounds = false; }));

    // --- Shadow Attributes ---
    binder.bindBooleanAttribute(
        STRING_LITERAL("hasShadow"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.has_shadow = v.toBool(); },
            [](GlassNode& n) { n.has_shadow = false; }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("shadowBlur"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                n.has_shadow = true;
                n.shadow_blur = static_cast<float>(v.toDouble());
            },
            [](GlassNode& n) { n.shadow_blur = 20.0f; }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("shadowOffsetY"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.shadow_offset_y = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.shadow_offset_y = 8.0f; }));

    binder.bindColorAttribute(
        STRING_LITERAL("shadowColor"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                n.has_shadow = true;
                n.shadow_color = rgba_valdi_int_to_linear(v.toLong());
            },
            [](GlassNode& n) { n.shadow_color = {0, 0, 0, 0.25f}; }));

    // --- Typography / Label Attributes ---
    binder.bindStringAttribute(
        STRING_LITERAL("value"), true,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                n.kind = NodeKind::Label;
                n.text = std::string(v.toStringBox().toStringView());
            },
            [](GlassNode& n) { n.text.clear(); }));

    binder.bindStringAttribute(
        STRING_LITERAL("font"), true,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                auto sv = v.toStringBox().toStringView();
                // Valdi systemFont(20) -> "system 20", systemBoldFont(26) -> "system-bold 26"
                if (sv.find("bold") != std::string_view::npos || sv.find("Bold") != std::string_view::npos) {
                    n.text_style.font_weight = 700;
                } else if (sv.find("semibold") != std::string_view::npos || sv.find("Semibold") != std::string_view::npos) {
                    n.text_style.font_weight = 600;
                } else if (sv.find("medium") != std::string_view::npos || sv.find("Medium") != std::string_view::npos) {
                    n.text_style.font_weight = 500;
                } else {
                    n.text_style.font_weight = 400;
                }
                auto sp = sv.rfind(' ');
                if (sp != std::string_view::npos && sp + 1 < sv.size()) {
                    float sz = std::strtof(std::string(sv.substr(sp + 1)).c_str(), nullptr);
                    if (sz > 1.0f) n.text_style.font_size = sz;
                }
            },
            [](GlassNode& n) {
                n.text_style.font_size = 16.0f;
                n.text_style.font_weight = 400;
            }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("fontSize"), true,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.text_style.font_size = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.text_style.font_size = 16.0f; }));

    binder.bindIntAttribute(
        STRING_LITERAL("fontWeight"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.text_style.font_weight = static_cast<int>(v.toInt()); },
            [](GlassNode& n) { n.text_style.font_weight = 400; }));

    binder.bindColorAttribute(
        STRING_LITERAL("color"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.text_style.color = rgba_valdi_int_to_linear(v.toLong()); },
            [](GlassNode& n) { n.text_style.color = {1, 1, 1, 1}; }));

    binder.bindStringAttribute(
        STRING_LITERAL("textAlign"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                auto sv = v.toStringBox().toStringView();
                n.text_style.align = (sv == "center") ? 1 : (sv == "right") ? 2 : 0;
            },
            [](GlassNode& n) { n.text_style.align = 0; }));

    // --- Tahoe 26 Liquid Glass Attributes (auto-animated on C++ VSync when springDuration > 0!) ---
    auto bind_glass_spring_double = [&](const char* name, AnimProp prop, float def_val, bool ensure_glass_kind = false) {
        auto tree_ref = tree_;
        binder.bindDoubleAttribute(
            Valdi::StringCache::getGlobal().makeStringFromLiteral(name), false,
            Valdi::makeShared<LambdaAttrDelegate>(
                [tree_ref, prop, ensure_glass_kind](GlassNode& n, const Valdi::Value& v) {
                    if (ensure_glass_kind && n.kind != NodeKind::JfaGlassView) n.kind = NodeKind::GlassView;
                    float target = static_cast<float>(v.toDouble());
                    if (n.has_layout_frame && n.spring_duration > 0.001f && tree_ref) {
                        tree_ref->animate_prop_duration_bounce(n.id, prop, target, n.spring_duration, n.spring_bounce);
                    } else {
                        switch (prop) {
                            case AnimProp::BlurLod:         n.blur_lod = target; break;
                            case AnimProp::BevelWidth:      n.bevel_width = target; break;
                            case AnimProp::RefractStrength: n.refract_strength = target; break;
                            case AnimProp::RimIntensity:    n.rim_intensity = target; break;
                            case AnimProp::EdrSpecularGain: n.edr_specular_gain = target; break;
                            default: break;
                        }
                    }
                },
                [prop, def_val](GlassNode& n) {
                    switch (prop) {
                        case AnimProp::BlurLod:         n.blur_lod = def_val; break;
                        case AnimProp::BevelWidth:      n.bevel_width = def_val; break;
                        case AnimProp::RefractStrength: n.refract_strength = def_val; break;
                        case AnimProp::RimIntensity:    n.rim_intensity = def_val; break;
                        case AnimProp::EdrSpecularGain: n.edr_specular_gain = def_val; break;
                        default: break;
                    }
                }));
    };
    bind_glass_spring_double("glassBlurRadius", AnimProp::BlurLod, 1.5f, true);

    binder.bindColorAttribute(
        STRING_LITERAL("glassTint"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.glass_tint = rgba_valdi_int_to_linear(v.toLong()); },
            [](GlassNode& n) { n.glass_tint = {1, 1, 1, 0.14f}; }));

    bind_glass_spring_double("bevelWidth", AnimProp::BevelWidth, 22.0f);
    bind_glass_spring_double("refractStrength", AnimProp::RefractStrength, 18.0f);
    bind_glass_spring_double("rimIntensity", AnimProp::RimIntensity, 0.90f);

    binder.bindDoubleAttribute(
        STRING_LITERAL("saturation"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.saturation = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.saturation = 1.38f; }));

    binder.bindIntAttribute(
        STRING_LITERAL("mergeGroup"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.merge_group = static_cast<uint32_t>(v.toInt()); },
            [](GlassNode& n) { n.merge_group = 0; }));

    binder.bindIntAttribute(
        STRING_LITERAL("materialFlags"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.material_flags = static_cast<uint32_t>(v.toInt()); },
            [](GlassNode& n) { n.material_flags = 0; }));

    bind_glass_spring_double("edrSpecularGain", AnimProp::EdrSpecularGain, 1.45f);

    binder.bindDoubleAttribute(
        STRING_LITERAL("velX"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.vel_x = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.vel_x = 0.0f; }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("velY"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.vel_y = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.vel_y = 0.0f; }));

    // --- MeshGradient / VariableBlur / JFA Glass Attributes ---
    binder.bindStringAttribute(
        STRING_LITERAL("meshPreset"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                n.kind = NodeKind::MeshGradientView;
                apply_mesh_preset(n, v.toStringBox().toStringView());
            },
            [](GlassNode& n) { apply_mesh_preset(n, "aurora"); }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("meshTime"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.mesh_time = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.mesh_time = 0.0f; }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("varBlurMaxLod"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                n.kind = NodeKind::VariableBlurView;
                n.var_blur_max_lod = static_cast<float>(v.toDouble());
            },
            [](GlassNode& n) { n.var_blur_max_lod = 1.85f; }));

    binder.bindIntAttribute(
        STRING_LITERAL("jfaShapeKind"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                n.kind = NodeKind::JfaGlassView;
                n.jfa_shape_kind = static_cast<uint32_t>(v.toInt());
            },
            [](GlassNode& n) { n.jfa_shape_kind = 1; }));

    // --- Declarative Apple Spring Attributes (SwiftUI .animation(.snappy/.bouncy) equivalent in C++!) ---
    binder.bindDoubleAttribute(
        STRING_LITERAL("springDuration"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.spring_duration = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.spring_duration = 0.0f; }));

    binder.bindDoubleAttribute(
        STRING_LITERAL("springBounce"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) { n.spring_bounce = static_cast<float>(v.toDouble()); },
            [](GlassNode& n) { n.spring_bounce = 0.15f; }));

    binder.bindStringAttribute(
        STRING_LITERAL("compositorLayer"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [](GlassNode& n, const Valdi::Value& v) {
                auto sv = v.toStringBox().toStringView();
                if (sv == "background") n.compositor_layer = CompositorLayer::Background;
                else if (sv == "content") n.compositor_layer = CompositorLayer::Content;
                else if (sv == "overlay") n.compositor_layer = CompositorLayer::Overlay;
                else n.compositor_layer = CompositorLayer::Auto;
            },
            [](GlassNode& n) { n.compositor_layer = CompositorLayer::Auto; }));

    // Programmatic C++ VSync inertial scroll impulse (for 1-tap Big-Canvas stress benchmark & Jump-to-Top):
    binder.bindDoubleAttribute(
        STRING_LITERAL("scrollImpulse"), false,
        Valdi::makeShared<LambdaAttrDelegate>(
            [tree = tree_](GlassNode& n, const Valdi::Value& v) {
                if (tree) {
                    tree->trigger_scroll_impulse(n, static_cast<float>(v.toDouble()));
                }
            },
            [](GlassNode& n) { n.scroll_vel_y = 0.0f; n.scroll_coasting = false; n.scroll_bouncing = false; }));

    // --- Interactive Gesture / Event Attributes (bridges back into Valdi QuickJS/Hermes TSX!) ---
    auto bind_pt_cb = [&](const char* attr_name, auto member_ptr) {
        binder.bindUntypedAttribute(
            Valdi::StringCache::getGlobal().makeStringFromLiteral(attr_name), false,
            Valdi::makeShared<LambdaAttrDelegate>(
                [member_ptr](GlassNode& n, const Valdi::Value& v) {
                    auto fn = v.getFunctionRef();
                    if (fn != nullptr) {
                        n.*member_ptr = [fn](float lx, float ly) {
                            auto evt = Valdi::makeShared<Valdi::ValueMap>();
                            (*evt)[STRING_LITERAL("x")] = Valdi::Value(static_cast<double>(lx));
                            (*evt)[STRING_LITERAL("y")] = Valdi::Value(static_cast<double>(ly));
                            Valdi::Value arg(evt);
                            (*fn)(&arg, 1);
                        };
                    } else {
                        n.*member_ptr = nullptr;
                    }
                },
                [member_ptr](GlassNode& n) { n.*member_ptr = nullptr; }));
    };
    bind_pt_cb("onTap", &GlassNode::on_tap);
    bind_pt_cb("onTouchStart", &GlassNode::on_touch_start);
    bind_pt_cb("onTouch", &GlassNode::on_touch_move);
    bind_pt_cb("onTouchMove", &GlassNode::on_touch_move);
    bind_pt_cb("onTouchEnd", &GlassNode::on_touch_end);
}

float ValdiGlassViewManager::getPointScale() const { return point_scale_; }

Valdi::Value ValdiGlassViewManager::createViewNodeWrapper(const Valdi::Ref<Valdi::ViewNode>& /*viewNode*/,
                                                          bool /*wrapInPlatformReference*/) {
    return Valdi::Value::undefined();
}

bool ValdiGlassViewManager::supportsClassNameNatively(const Valdi::StringBox& className) {
    // Handle all standard Valdi + Liquid Glass + ExternalTexture views natively.
    auto sv = className.toStringView();
    return sv.find("CustomNative") == std::string_view::npos;
}

Valdi::Ref<Valdi::IViewTransaction> ValdiGlassViewManager::createViewTransaction(
    const Valdi::Ref<Valdi::MainThreadManager>& /*mainThreadManager*/,
    bool /*shouldDefer*/) {
    return Valdi::makeShared<ValdiGlassViewTransaction>(tree_, on_repaint_);
}

Valdi::Ref<Valdi::IBitmapFactory> ValdiGlassViewManager::getViewRasterBitmapFactory() const {
    return nullptr;
}

} // namespace valdi_glass::backend
