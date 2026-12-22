#pragma once

#include "valdi/runtime/Interfaces/IViewManager.hpp"
#include "valdi/runtime/Interfaces/IViewTransaction.hpp"
#include "valdi/runtime/Views/View.hpp"
#include "valdi/runtime/Views/ViewFactory.hpp"

#include "valdi_glass/renderer.hpp"
#include "valdi_glass/text_atlas.hpp"
#include "valdi_glass/valdi_bridge.hpp"

#include <memory>
#include <mutex>

namespace valdi_glass {

// Lightweight Valdi::View wrapper backed by a single node ID inside ValdiGlassTree
// (creates ZERO platform NSView / android.view.View objects!).
class ValdiGlassView final : public Valdi::View {
public:
    ValdiGlassView(uint64_t node_id, NodeKind kind)
        : node_id_(node_id), kind_(kind) {}

    uint64_t node_id() const { return node_id_; }
    NodeKind kind() const { return kind_; }

private:
    uint64_t node_id_;
    NodeKind kind_;
};

// Native C++ Valdi::IViewManager implementation routing Valdi's Yoga Flexbox + QuickJS/Hermes
// ViewTransaction stream directly into Valdi-Glass's cross-platform Metal / Vulkan 1.1 GPU engine!
class ValdiGlassViewManager final : public Valdi::IViewManager {
public:
    explicit ValdiGlassViewManager(std::unique_ptr<IGlassRenderer> renderer,
                                   float point_scale = 2.0f,
                                   Valdi::PlatformType platform = Valdi::PlatformType::PlatformTypeMacOS);
    ~ValdiGlassViewManager() override = default;

    Valdi::PlatformType getPlatformType() const override { return platform_; }
    Valdi::RenderingBackendType getRenderingBackendType() const override {
        return Valdi::RenderingBackendType::RenderingBackendTypeNative;
    }
    Valdi::StringBox getDefaultViewClass() override;

    Valdi::Ref<Valdi::ViewFactory> createViewFactory(
        const Valdi::StringBox& className,
        const Valdi::Ref<Valdi::BoundAttributes>& boundAttributes) override;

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
    float getPointScale() const override { return point_scale_; }

    Valdi::Value createViewNodeWrapper(const Valdi::Ref<Valdi::ViewNode>& viewNode,
                                       bool wrapInPlatformReference) override;

    bool supportsClassNameNatively(const Valdi::StringBox& className) override;

    Valdi::Ref<Valdi::IViewTransaction> createViewTransaction(
        const Valdi::Ref<Valdi::MainThreadManager>& mainThreadManager,
        bool shouldDefer) override;

    Valdi::Ref<Valdi::IBitmapFactory> getViewRasterBitmapFactory() const override;

    // Accessors for the underlying GPU scene tree & flush hook
    ValdiGlassTree& tree() { return tree_; }
    void flush_frame(float viewport_w, float viewport_h);

private:
    std::unique_ptr<IGlassRenderer> renderer_;
    TextAtlas atlas_;
    GlassScene scene_;
    ValdiGlassTree tree_;
    float point_scale_ = 2.0f;
    Valdi::PlatformType platform_;
    std::mutex mu_;
};

} // namespace valdi_glass
