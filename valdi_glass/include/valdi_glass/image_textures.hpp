#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

namespace valdi_glass {

// `src` (w x h RGBA8 rows of `row_bytes`, sRGB with straight alpha) as dst_w x dst_h, neither
// larger: each pixel is the mean of the light of the area it covers, weighted by alpha.
std::vector<uint8_t> reduced_image(const uint8_t* src, uint32_t w, uint32_t h, size_t row_bytes, uint32_t dst_w, uint32_t dst_h);

// An image as whoever draws it holds it.
struct ImageSource {
    uint64_t key = 0; // Names the pixels: another picture has another key (TextAtlas::image_key).
    uint32_t width = 0;
    uint32_t height = 0;
    const uint8_t* rgba = nullptr; // sRGB, straight alpha. Read only during the call.
    size_t row_bytes = 0;
};

// Images that have a texture of their own, because they are shown larger than the sprite the
// colour atlas would hold of them, or because it had no room for that. Which image gets one is TextAtlas::place_image's to say; here
// is how detailed the texture is, how long it stays and what the renderer has to upload.
//
// A texture holds the image halved as often as leaves it no smaller than it is shown, so it is
// never enlarged unless the image itself is, and when it is made it has less than four times the
// pixels it covers on screen. The same image shown at two sizes can have two textures.
//
// All textures together stay within max_bytes(). For a new one, those unused for longest go; what
// has been used since begin_frame() never does. When that leaves too little room, the image is
// halved further, down to where the atlas would do as well.
class ImageTextures {
public:
    // Room for a photo that fills a phone at up to twice its resolution along either side, or for
    // a few at about the resolution they are shown at.
    static constexpr size_t kDefaultMaxBytes = size_t(64) << 20;
    // The largest side every device the renderers run on takes.
    static constexpr uint32_t kMaxSide = 4096;
    // A texture stays in use while it has less than this many times the texels needed along a
    // side. More than 2, which halving leaves at most, so that an image whose size hovers about a
    // boundary does not change textures back and forth.
    static constexpr float kKeepDetail = 2.5f;
    // An image may be enlarged by this much without counting as shown larger than its texture.
    static constexpr float kDetailSlack = 1.01f;

    struct Texture {
        // Which texture this is, among all pictures ever put into the atlas (GlyphEntry::serial).
        uint32_t id = 0;
        uint32_t width = 0;
        uint32_t height = 0;
        // Tightly packed RGBA8, until the renderer has uploaded it; empty from then on.
        std::vector<uint8_t> pixels;
        uint64_t key = 0;
        uint32_t halvings = 0;
        uint64_t last_used_frame = 0;

        size_t bytes() const { return size_t(width) * height * 4u; }
    };

    void begin_frame() { ++frame_; }

    // The texture to draw `image` from when `detail` of its pixels are shown per pixel along the
    // side that needs the most (1: all of them), now used in this frame. Null when the atlas's
    // sprite, which is `sprite_side` long, is as good as what there is room for, or when the image
    // has no pixels. A new texture takes ++last_serial for its id. The pointer is good until the
    // next call.
    const Texture* use(const ImageSource& image, float detail, uint32_t sprite_side, uint32_t& last_serial);

    // Whether there is a texture of the image called `key`, at any size.
    bool holds(uint64_t key) const;

    // Every texture a scene may refer to: a renderer holds these and no others, and creates those
    // that have pixels.
    const std::vector<Texture>& all() const { return textures_; }
    bool has_uploads() const;
    // The renderer has uploaded all of them. The pixels are let go: a renderer that loses its
    // textures needs clear().
    void uploaded();
    // Forgets every texture. The next frame that draws an image makes its texture anew.
    void clear() { textures_.clear(); }

    size_t bytes() const;
    size_t max_bytes() const { return max_bytes_; }
    // Applies to the next texture that is made.
    void set_max_bytes(size_t bytes) { max_bytes_ = bytes; }

private:
    bool make_room(size_t bytes);

    std::vector<Texture> textures_;
    size_t max_bytes_ = kDefaultMaxBytes;
    uint64_t frame_ = 1;
};

} // namespace valdi_glass
