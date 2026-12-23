//
//  EmojiAttachment.hpp
//  snap_drawing (glass backend)
//

#pragma once

#include "snap_drawing/cpp/Utils/Aliases.hpp"
#include "snap_drawing/cpp/Utils/Scalar.hpp"
#include "valdi_core/cpp/Utils/Shared.hpp"

#include <string>
#include <utility>

namespace snap::drawing {

/**
 * One emoji cluster in a text layout that the host platform draws a picture of. The layout reserves the cluster's
 * advance the way it reserves room for an inline view, and emits no glyphs for it; in TextLayout::getAttachments() the
 * attachment's bounds have the pen position as their left edge, the baseline as their bottom edge and the advance as
 * their width, in the layout's pixels. Whoever draws the layout draws the picture there.
 */
class EmojiAttachment : public Valdi::SimpleRefCountable {
public:
    EmojiAttachment(std::string cluster, Scalar pixelSize, Ref<Valdi::RefCountable> inner)
        : _cluster(std::move(cluster)), _pixelSize(pixelSize), _inner(std::move(inner)) {}
    ~EmojiAttachment() override = default;

    /** The cluster, in UTF-8. */
    const std::string& getCluster() const {
        return _cluster;
    }

    /** The size it is set at, in pixels per em. */
    Scalar getPixelSize() const {
        return _pixelSize;
    }

    /** What the text around the cluster had attached to it, such as an attributed text's tap handler. */
    const Ref<Valdi::RefCountable>& getInner() const {
        return _inner;
    }

private:
    std::string _cluster;
    Scalar _pixelSize;
    Ref<Valdi::RefCountable> _inner;
};

} // namespace snap::drawing
