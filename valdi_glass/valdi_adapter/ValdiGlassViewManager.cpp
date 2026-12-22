#include "ValdiGlassViewManager.hpp"

#include "valdi/runtime/Attributes/AttributesBindingContext.hpp"
#include "valdi/runtime/Views/Frame.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"

#include <algorithm>

namespace valdi_glass {

namespace {

static NodeKind class_name_to_kind(const Valdi::StringBox& className) {
    auto s = className.toStringView();
    if (s == "label" || s == "SCValdiLabel" || s == "ValdiLabel") return NodeKind::Label;
    if (s == "glass-view" || s == "ValdiGlassView") return NodeKind::GlassView;
    if (s == "variable-blur-view") return NodeKind::VariableBlurView;
    if (s == "mesh-gradient-view") return NodeKind::MeshGradientView;
    if (s == "image" || s == "poly-image-view") return NodeKind::PolyImageView;
    return NodeKind::View;
}

class ValdiGlassViewFactory final : public Valdi::ViewFactory {
public:
    ValdiGlassViewFactory(Valdi::StringBox viewClassName,
                          ValdiGlassViewManager& manager,
                          Valdi::Ref<Valdi::BoundAttributes> boundAttributes)
        : Valdi::ViewFactory(std::move(viewClassName), manager, std::move(boundAttributes)),
          manager_(manager),
          kind_(class_name_to_kind(getViewClassName())) {}

    Valdi::Ref<Valdi::View> doCreateView(Valdi::ViewNodeTree* /*viewNodeTree*/,
                                         Valdi::ViewNode* /*viewNode*/) override {
        uint64_t nid = manager_.tree().create_node(kind_);
        return Valdi::makeShared<ValdiGlassView>(nid, kind_);
    }

private:
    ValdiGlassViewManager& manager_;
    NodeKind kind_;
};

class ValdiGlassViewTransaction final : public Valdi::IViewTransaction {
public:
    explicit ValdiGlassViewTransaction(ValdiGlassViewManager& manager) : manager_(manager) {}

    void flush(bool /*sync*/) override {
        if (dirty_ && root_w_ > 0.0f && root_h_ > 0.0f) {
            manager_.flush_frame(root_w_, root_h_);
            dirty_ = false;
        }
    }

    void willUpdateRootView(const Valdi::Ref<Valdi::View>& view) override {
        if (auto* gv = dynamic_cast<ValdiGlassView*>(view.get())) {
            manager_.tree().set_root(gv->node_id());
        }
    }

    void didUpdateRootView(const Valdi::Ref<Valdi::View>& view, bool layoutDidBecomeDirty) override {
        if (auto* gv = dynamic_cast<ValdiGlassView*>(view.get())) {
            if (auto* n = manager_.tree().get_node(gv->node_id())) {
                root_w_ = n->frame.w;
                root_h_ = n->frame.h;
            }
        }
        if (layoutDidBecomeDirty) dirty_ = true;
    }

    void moveViewToTree(const Valdi::Ref<Valdi::View>&, Valdi::ViewNodeTree*, Valdi::ViewNode*) override {}

    void insertChildView(const Valdi::Ref<Valdi::View>& view,
                         const Valdi::Ref<Valdi::View>& childView,
                         int index,
                         const Valdi::Ref<Valdi::Animator>& /*animator*/) override {
        auto* parent = dynamic_cast<ValdiGlassView*>(view.get());
        auto* child = dynamic_cast<ValdiGlassView*>(childView.get());
        if (!parent || !child) return;
        if (auto* pn = manager_.tree().get_node(parent->node_id())) {
            auto& ch = pn->children;
            ch.erase(std::remove(ch.begin(), ch.end(), child->node_id()), ch.end());
            size_t pos = (index < 0 || static_cast<size_t>(index) > ch.size()) ? ch.size() : static_cast<size_t>(index);
            ch.insert(ch.begin() + static_cast<std::ptrdiff_t>(pos), child->node_id());
            dirty_ = true;
        }
    }

    void removeViewFromParent(const Valdi::Ref<Valdi::View>& view,
                              const Valdi::Ref<Valdi::Animator>& /*animator*/,
                              bool /*shouldClearViewNode*/) override {
        (void)view;
        dirty_ = true;
    }

    void invalidateViewLayout(const Valdi::Ref<Valdi::View>&) override { dirty_ = true; }

    void setViewFrame(const Valdi::Ref<Valdi::View>& view,
                      const Valdi::Frame& newFrame,
                      bool /*isRightToLeft*/,
                      const Valdi::Ref<Valdi::Animator>& /*animator*/) override {
        if (auto* gv = dynamic_cast<ValdiGlassView*>(view.get())) {
            if (auto* n = manager_.tree().get_node(gv->node_id())) {
                n->frame = {newFrame.x, newFrame.y, newFrame.width, newFrame.height};
                dirty_ = true;
            }
        }
    }

    void setViewScrollSpecs(const Valdi::Ref<Valdi::View>&, const Valdi::Point&, const Valdi::Size&, bool) override {}
    void setViewLoadedAsset(const Valdi::Ref<Valdi::View>&, const Valdi::Ref<Valdi::LoadedAsset>&, bool) override {}
    void layoutView(const Valdi::Ref<Valdi::View>&) override {}
    void cancelAllViewAnimations(const Valdi::Ref<Valdi::View>&) override {}
    void willEnqueueViewToPool(const Valdi::Ref<Valdi::View>& view, Valdi::Function<void(Valdi::View&)> onEnqueue) override {
        if (view && onEnqueue) onEnqueue(*view);
    }
    void snapshotView(const Valdi::Ref<Valdi::View>&, Valdi::Function<void(Valdi::Result<Valdi::BytesView>)> cb) override {
        if (cb) cb(Valdi::Error("snapshotView not implemented yet"));
    }
    void flushAnimator(const Valdi::Ref<Valdi::Animator>&, const Valdi::Value&) override {}
    void cancelAnimator(const Valdi::Ref<Valdi::Animator>&) override {}
    void scheduleOnNextDraw(const Valdi::Ref<Valdi::View>&, Valdi::DispatchFunction callback) override {
        if (callback) callback();
    }
    void executeInTransactionThread(Valdi::DispatchFunction executeFn) override {
        if (executeFn) executeFn();
    }

private:
    ValdiGlassViewManager& manager_;
    bool dirty_ = false;
    float root_w_ = 0.0f;
    float root_h_ = 0.0f;
};

} // namespace

ValdiGlassViewManager::ValdiGlassViewManager(std::unique_ptr<IGlassRenderer> renderer,
                                             float point_scale,
                                             Valdi::PlatformType platform)
    : renderer_(std::move(renderer)), point_scale_(point_scale), platform_(platform) {}

Valdi::StringBox ValdiGlassViewManager::getDefaultViewClass() {
    return STRING_LITERAL("view");
}

Valdi::Ref<Valdi::ViewFactory> ValdiGlassViewManager::createViewFactory(
    const Valdi::StringBox& className,
    const Valdi::Ref<Valdi::BoundAttributes>& boundAttributes) {
    return Valdi::makeShared<ValdiGlassViewFactory>(className, *this, boundAttributes);
}

void ValdiGlassViewManager::callAction(Valdi::ViewNodeTree*, const Valdi::StringBox&, const Valdi::Ref<Valdi::ValueArray>&) {}

Valdi::NativeAnimator ValdiGlassViewManager::createAnimator(snap::valdi_core::AnimationType,
                                                            const std::vector<double>&,
                                                            double,
                                                            bool,
                                                            bool,
                                                            double,
                                                            double) {
    return nullptr;
}

std::vector<Valdi::StringBox> ValdiGlassViewManager::getClassHierarchy(const Valdi::StringBox& className) {
    if (className == STRING_LITERAL("view")) return {className};
    return {className, STRING_LITERAL("view")};
}

void ValdiGlassViewManager::bindAttributes(const Valdi::StringBox& /*className*/,
                                           Valdi::AttributesBindingContext& /*binder*/) {
    // Attribute bindings (<view> backgroundColor/borderRadius, <label> value/font/color,
    // <glass-view> glassTint/bevelWidth/refractStrength/blurLod/mergeGroup) wire into ValdiGlassTree::get_node().
}

Valdi::Value ValdiGlassViewManager::createViewNodeWrapper(const Valdi::Ref<Valdi::ViewNode>&, bool) {
    return Valdi::Value::undefined();
}

bool ValdiGlassViewManager::supportsClassNameNatively(const Valdi::StringBox& className) {
    auto s = className.toStringView();
    return s == "view" || s == "layout" || s == "label" || s == "glass-view" ||
           s == "variable-blur-view" || s == "mesh-gradient-view" || s == "image";
}

Valdi::Ref<Valdi::IViewTransaction> ValdiGlassViewManager::createViewTransaction(
    const Valdi::Ref<Valdi::MainThreadManager>& /*mainThreadManager*/,
    bool /*shouldDefer*/) {
    return Valdi::makeShared<ValdiGlassViewTransaction>(*this);
}

Valdi::Ref<Valdi::IBitmapFactory> ValdiGlassViewManager::getViewRasterBitmapFactory() const {
    return nullptr;
}

void ValdiGlassViewManager::flush_frame(float viewport_w, float viewport_h) {
    std::lock_guard<std::mutex> lk(mu_);
    if (!renderer_) return;
    tree_.build_scene(scene_, atlas_, viewport_w, viewport_h, point_scale_);
    renderer_->render_to_surface(scene_, atlas_);
}

} // namespace valdi_glass
