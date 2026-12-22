#include "valdi_glass_backend/ValdiGlassViewTransaction.hpp"
#include "valdi_glass_backend/ValdiGlassView.hpp"
#include "valdi_glass_backend/ValdiGlassViewManager.hpp"

#include "valdi/runtime/Attributes/Animator.hpp"
#include "valdi_core/cpp/Views/Frame.hpp"

namespace valdi_glass::backend {

namespace {
ValdiGlassView* as_glass_view(const Valdi::Ref<Valdi::View>& v) {
    return (v != nullptr) ? dynamic_cast<ValdiGlassView*>(v.get()) : nullptr;
}
} // namespace

ValdiGlassViewTransaction::ValdiGlassViewTransaction(std::shared_ptr<ValdiGlassTree> tree,
                                                     RepaintCallback on_repaint)
    : tree_(std::move(tree)), on_repaint_(std::move(on_repaint)) {}

ValdiGlassViewTransaction::~ValdiGlassViewTransaction() = default;

void ValdiGlassViewTransaction::flush(bool /*sync*/) {
    // Official Valdi flushes a ViewTransaction whenever attributes OR layout changed.
    // Attribute delegates (meshPreset, value, backgroundColor, color) mutate GlassNode directly,
    // so always notify on_repaint_() on flush()!
    if (on_repaint_) {
        on_repaint_();
    }
    dirty_ = false;
    auto cbs = std::move(pending_on_next_draw_);
    pending_on_next_draw_.clear();
    for (auto& cb : cbs) {
        if (cb) cb();
    }
}

void ValdiGlassViewTransaction::willUpdateRootView(const Valdi::Ref<Valdi::View>& view) {
    if (auto* gv = as_glass_view(view); gv && tree_) {
        tree_->set_root(gv->node_id());
    }
}

void ValdiGlassViewTransaction::didUpdateRootView(const Valdi::Ref<Valdi::View>& view,
                                                  bool layoutDidBecomeDirty) {
    if (auto* gv = as_glass_view(view); gv && tree_) {
        tree_->set_root(gv->node_id());
    }
    if (layoutDidBecomeDirty) dirty_ = true;
}

void ValdiGlassViewTransaction::moveViewToTree(const Valdi::Ref<Valdi::View>& /*view*/,
                                               Valdi::ViewNodeTree* /*viewNodeTree*/,
                                               Valdi::ViewNode* /*viewNode*/) {
    dirty_ = true;
}

void ValdiGlassViewTransaction::insertChildView(const Valdi::Ref<Valdi::View>& view,
                                                const Valdi::Ref<Valdi::View>& childView,
                                                int index,
                                                const Valdi::Ref<Valdi::Animator>& /*animator*/) {
    auto* parent = as_glass_view(view);
    auto* child = as_glass_view(childView);
    if (parent && child && tree_) {
        tree_->insert_child_at(parent->node_id(), child->node_id(), index);
        dirty_ = true;
    }
}

void ValdiGlassViewTransaction::removeViewFromParent(const Valdi::Ref<Valdi::View>& view,
                                                     const Valdi::Ref<Valdi::Animator>& /*animator*/,
                                                     bool /*shouldClearViewNode*/) {
    auto* gv = as_glass_view(view);
    if (gv && tree_) {
        tree_->cancel_node_animations(gv->node_id());
        if (GlassNode* n = gv->node()) {
            n->has_layout_frame = false;
            if (n->parent_id != 0) {
                tree_->remove_child(n->parent_id, gv->node_id());
            }
            dirty_ = true;
        }
    }
}

void ValdiGlassViewTransaction::invalidateViewLayout(const Valdi::Ref<Valdi::View>& /*view*/) {
    dirty_ = true;
}

void ValdiGlassViewTransaction::setViewFrame(const Valdi::Ref<Valdi::View>& view,
                                             const Valdi::Frame& newFrame,
                                             bool /*isRightToLeft*/,
                                             const Valdi::Ref<Valdi::Animator>& animator) {
    auto* gv = as_glass_view(view);
    if (!gv) return;
    GlassNode* n = gv->node();
    if (!n) return;

    const ValdiGlassNativeAnimator* native_anim = nullptr;
    if (animator != nullptr && animator->getNativeAnimator() != nullptr) {
        native_anim = dynamic_cast<const ValdiGlassNativeAnimator*>(animator->getNativeAnimator().get());
    }

    if (n->has_layout_frame && tree_ && (native_anim != nullptr || n->spring_duration > 0.001f)) {
        uint64_t nid = gv->node_id();
        auto fire = [&](AnimProp p, float target) {
            if (native_anim != nullptr) {
                if (native_anim->use_stiffness()) {
                    tree_->animate_prop_spring(nid, p, target, native_anim->stiffness(), native_anim->damping());
                } else {
                    tree_->animate_prop_duration_bounce(nid, p, target, native_anim->duration(), 0.15);
                }
            } else {
                tree_->animate_prop_duration_bounce(nid, p, target, n->spring_duration, n->spring_bounce);
            }
        };
        fire(AnimProp::FrameX, newFrame.x);
        fire(AnimProp::FrameY, newFrame.y);
        fire(AnimProp::FrameW, newFrame.width);
        fire(AnimProp::FrameH, newFrame.height);
    } else {
        n->frame = {newFrame.x, newFrame.y, newFrame.width, newFrame.height};
        n->has_layout_frame = true;
    }
    dirty_ = true;
}

void ValdiGlassViewTransaction::setViewScrollSpecs(const Valdi::Ref<Valdi::View>& view,
                                                   const Valdi::Point& directionDependentContentOffset,
                                                   const Valdi::Size& contentSize,
                                                   bool /*animated*/) {
    auto* gv = as_glass_view(view);
    if (gv) {
        if (GlassNode* n = gv->node()) {
            n->content_width = contentSize.width;
            n->content_height = contentSize.height;
            if (!n->scroll_dragging && !n->scroll_coasting) {
                n->scroll_offset_x = directionDependentContentOffset.x;
                n->scroll_offset_y = directionDependentContentOffset.y;
            }
            dirty_ = true;
        }
    }
}

void ValdiGlassViewTransaction::setViewLoadedAsset(const Valdi::Ref<Valdi::View>& view,
                                                   const Valdi::Ref<Valdi::LoadedAsset>& /*loadedAsset*/,
                                                   bool shouldDrawFlipped) {
    auto* gv = as_glass_view(view);
    if (gv) {
        if (GlassNode* n = gv->node()) {
            n->external_texture.flipped_y = shouldDrawFlipped;
            dirty_ = true;
        }
    }
}

void ValdiGlassViewTransaction::layoutView(const Valdi::Ref<Valdi::View>& /*view*/) {}
void ValdiGlassViewTransaction::cancelAllViewAnimations(const Valdi::Ref<Valdi::View>& view) {
    if (auto* gv = as_glass_view(view); gv && tree_) {
        tree_->cancel_node_animations(gv->node_id());
    }
}

void ValdiGlassViewTransaction::willEnqueueViewToPool(const Valdi::Ref<Valdi::View>& view,
                                                      Valdi::Function<void(Valdi::View&)> onEnqueue) {
    if (auto* gv = as_glass_view(view); gv && tree_) {
        tree_->reset_node_for_pool(gv->node_id());
        dirty_ = true;
    }
    if (view != nullptr && onEnqueue) onEnqueue(*view);
}

void ValdiGlassViewTransaction::snapshotView(const Valdi::Ref<Valdi::View>& /*view*/,
                                             Valdi::Function<void(Valdi::Result<Valdi::BytesView>)> cb) {
    if (cb) cb(Valdi::Error("ValdiGlassViewTransaction::snapshotView uses GlassRenderer::render_to_png"));
}

void ValdiGlassViewTransaction::flushAnimator(const Valdi::Ref<Valdi::Animator>& /*animator*/,
                                              const Valdi::Value& /*completionCallback*/) {
    dirty_ = true;
}

void ValdiGlassViewTransaction::cancelAnimator(const Valdi::Ref<Valdi::Animator>& /*animator*/) {}

void ValdiGlassViewTransaction::scheduleOnNextDraw(const Valdi::Ref<Valdi::View>& /*rootView*/,
                                                   Valdi::DispatchFunction callback) {
    if (callback) pending_on_next_draw_.push_back(std::move(callback));
}

void ValdiGlassViewTransaction::executeInTransactionThread(Valdi::DispatchFunction executeFn) {
    if (executeFn) executeFn();
}

} // namespace valdi_glass::backend
