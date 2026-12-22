#pragma once

#include "valdi/runtime/Interfaces/IViewManager.hpp"
#include "valdi/runtime/Views/ViewFactory.hpp"
#include "valdi_core/Animator.hpp"
#include "valdi_glass/valdi_bridge.hpp"

#include <functional>
#include <memory>

namespace valdi_glass::backend {

// Native C++ Valdi Animator backed by Apple's Closed-Form Analytical Spring Solver.
class ValdiGlassNativeAnimator final : public snap::valdi_core::Animator {
public:
    ValdiGlassNativeAnimator(double duration_sec, double stiffness, double damping, bool use_stiffness)
        : duration_(duration_sec), stiffness_(stiffness), damping_(damping), use_stiffness_(use_stiffness) {}

    void flushAnimations(const Valdi::Value& completion) override {
        if (auto fn = completion.getFunctionRef(); fn != nullptr) {
            (*fn)(nullptr, 0);
        }
    }
    void cancel() override {}

    double duration() const { return duration_; }
    double stiffness() const { return stiffness_; }
    double damping() const { return damping_; }
    bool use_stiffness() const { return use_stiffness_; }

private:
    double duration_ = 0.35;
    double stiffness_ = 0.0;
    double damping_ = 0.0;
    bool use_stiffness_ = false;
};

// Official Snapchat Valdi IViewManager Backend for Valdi-Glass:
//   - Drops straight into Snapchat Valdi's C++ Runtime (ViewManagerContext / RuntimeManager)
//     alongside SnapDrawingViewManager & Android/iOS ViewManagers.
//   - Registers BOTH iOS (SCValdi*) and Android (com.snap.valdi.views.*) class names so
//     unmodified Valdi TSX apps render 100% through valdi-glass (Metal / Vulkan 1.1 / WebGPU).
//   - Bridges platform-native views (Video / Camera / WebView / MapView) via bridgeViewFactory()
//     into zero-copy ExternalTextureView nodes so they sandwich cleanly with Liquid Glass!
class ValdiGlassViewManager : public Valdi::IViewManager, public Valdi::SimpleRefCountable {
public:
    using RepaintCallback = std::function<void()>;

    explicit ValdiGlassViewManager(Valdi::PlatformType platform_type,
                                   float point_scale = 2.0f,
                                   RepaintCallback on_repaint = {});
    ~ValdiGlassViewManager() override;

    const std::shared_ptr<ValdiGlassTree>& tree() const { return tree_; }
    void set_point_scale(float scale) { point_scale_ = scale; }

    // --- Valdi::IViewManager ---
    Valdi::PlatformType getPlatformType() const override;
    Valdi::RenderingBackendType getRenderingBackendType() const override;
    Valdi::StringBox getDefaultViewClass() override;

    Valdi::Ref<Valdi::ViewFactory> createViewFactory(
        const Valdi::StringBox& className,
        const Valdi::Ref<Valdi::BoundAttributes>& boundAttributes) override;

    Valdi::Ref<Valdi::ViewFactory> bridgeViewFactory(
        const Valdi::Ref<Valdi::ViewFactory>& viewFactory,
        const Valdi::Ref<Valdi::BoundAttributes>& startingAttributes) override;

    void callAction(Valdi::ViewNodeTree* viewNodeTree,
                    const Valdi::StringBox& actionName,
                    const Valdi::Ref<Valdi::ValueArray>& parameters) override;

    Valdi::NativeAnimator createAnimator(snap::valdi_core::AnimationType type,
                                         const std::vector<double>& controlPoints,
                                         double duration,
                                         bool beginFromCurrentState,
                                         bool crossfade,
                                         double stiffness,
                                         double damping) override;

    std::vector<Valdi::StringBox> getClassHierarchy(const Valdi::StringBox& className) override;
    void bindAttributes(const Valdi::StringBox& className, Valdi::AttributesBindingContext& binder) override;
    float getPointScale() const override;

    Valdi::Value createViewNodeWrapper(const Valdi::Ref<Valdi::ViewNode>& viewNode,
                                       bool wrapInPlatformReference) override;

    bool supportsClassNameNatively(const Valdi::StringBox& className) override;

    Valdi::Ref<Valdi::IViewTransaction> createViewTransaction(
        const Valdi::Ref<Valdi::MainThreadManager>& mainThreadManager,
        bool shouldDefer) override;

    Valdi::Ref<Valdi::IBitmapFactory> getViewRasterBitmapFactory() const override;

    // Maps any iOS/Android/Valdi-Glass class name to our core NodeKind.
    static NodeKind classify_view_class(std::string_view class_name);

private:
    Valdi::PlatformType platform_type_;
    float point_scale_ = 2.0f;
    std::shared_ptr<ValdiGlassTree> tree_;
    RepaintCallback on_repaint_;
};

} // namespace valdi_glass::backend
