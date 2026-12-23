//
//  GlassFontManager.hpp
//  snap_drawing (glass backend)
//

#pragma once

#include "snap_drawing/cpp/Text/FontManager.hpp"

#include "valdi_glass/emoji_sprites.hpp"

#include <memory>
#include <utility>

namespace snap::drawing {

/**
 * The font manager of the glass backend: the upstream one, and with it the pictures the host platform draws of emoji
 * clusters. Text layout finds them through the font manager it is given, which is the one object every layout already
 * has; a plain FontManager has none, and text then lays out as it does upstream.
 */
class GlassFontManager : public FontManager {
public:
    GlassFontManager(Valdi::ILogger& logger,
                     bool enableTextShaperCache,
                     std::shared_ptr<valdi_glass::EmojiSprites> emojiSprites)
        : FontManager(logger, enableTextShaperCache), _emojiSprites(std::move(emojiSprites)) {}
    ~GlassFontManager() override = default;

    /** Null when the host draws no emoji. */
    valdi_glass::EmojiSprites* getEmojiSprites() const {
        return _emojiSprites.get();
    }

private:
    std::shared_ptr<valdi_glass::EmojiSprites> _emojiSprites;
};

} // namespace snap::drawing
