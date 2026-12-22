#pragma once

#include "valdi/runtime/Views/View.hpp"
#include "valdi_glass/external_texture.hpp"
#include "valdi_glass/valdi_bridge.hpp"

#include <cstdint>
#include <memory>

namespace valdi_glass::backend {

// Official Snapchat Valdi View backed by a retained node in valdi_glass::ValdiGlassTree.
// Supports ALL Valdi standard views (View, Label, ScrollView, Image, TextField),
// Apple 26 Liquid Glass views (<glass-view>, <variable-blur-view>, <mesh-gradient-view>),
// AND zero-copy ExternalTexture views (Video / Camera / WebView / MapView bridged via bridgeViewFactory).
class ValdiGlassView : public Valdi::View {
public:
    ValdiGlassView(std::shared_ptr<ValdiGlassTree> tree,
                   uint64_t node_id,
                   NodeKind kind,
                   snap::valdi_core::Platform platform)
        : tree_(std::move(tree)), node_id_(node_id), kind_(kind), platform_(platform) {}

    ~ValdiGlassView() override {
        if (tree_ && node_id_ != 0) {
            tree_->destroy_node(node_id_);
        }
    }

    snap::valdi_core::Platform getPlatform() const override { return platform_; }

    uint64_t node_id() const { return node_id_; }
    NodeKind kind() const { return kind_; }
    const std::shared_ptr<ValdiGlassTree>& tree() const { return tree_; }
    GlassNode* node() { return tree_ ? tree_->get_node(node_id_) : nullptr; }

    void set_external_texture(const ExternalTextureDescriptor& desc) {
        if (GlassNode* n = node()) {
            n->kind = NodeKind::ExternalTextureView;
            n->external_texture = desc;
        }
    }

    // Optional bridged host view when wrapping a platform Video/WebView/Map into an ExternalTexture node.
    void set_bridged_host_view(const Valdi::Ref<Valdi::View>& host_view) { bridged_host_view_ = host_view; }
    const Valdi::Ref<Valdi::View>& bridged_host_view() const { return bridged_host_view_; }

    VALDI_CLASS_HEADER_IMPL(ValdiGlassView)

private:
    std::shared_ptr<ValdiGlassTree> tree_;
    uint64_t node_id_ = 0;
    NodeKind kind_ = NodeKind::View;
    snap::valdi_core::Platform platform_;
    Valdi::Ref<Valdi::View> bridged_host_view_;
};

} // namespace valdi_glass::backend
