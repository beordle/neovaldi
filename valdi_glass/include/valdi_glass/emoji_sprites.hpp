#pragma once

#include "valdi_glass/layer_space.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <cstddef>
#include <cstdint>
#include <mutex>
#include <optional>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

// Colour emoji. The fonts the engine rasterises itself have none, and an emoji is a picture, not
// a shape to tint: so the platform the engine runs on draws each emoji cluster once, off screen,
// with its own emoji font, and from then on the engine draws that picture itself, as a sprite of
// the colour atlas. Clips, opacity, glass and animation apply to it as to any sprite, and no
// platform text is ever on screen.
namespace valdi_glass {

// One emoji cluster as the platform drew it.
struct EmojiBitmap {
    // The picture's size in pixels, cropped to what was drawn. At most kMaxEmojiBitmapSide.
    int width = 0;
    int height = 0;
    // width * height * 4 bytes, rows top to bottom without padding: R, G, B, A in sRGB with
    // straight (not premultiplied) alpha, which is how the colour atlas holds every sprite and
    // what the poly-sprite shader multiplies out itself.
    std::vector<uint8_t> rgba;
    // How far the pen moves past the cluster, in pixels.
    float advance = 0.0f;
    // From the pen position to the picture's left edge, in pixels; positive is to the right.
    float left = 0.0f;
    // From the baseline up to the picture's top edge, in pixels.
    float top = 0.0f;
};

constexpr int kMaxEmojiBitmapSide = 512;

// What draws them: the platform. See valdi_glass::host::IHostPlatform::rasterizeEmoji.
class EmojiRasterizer {
public:
    virtual ~EmojiRasterizer() = default;
    // Draws `utf8_cluster` with the platform's emoji font at `pixel_size` pixels per em. False
    // when the platform has no colour picture for it; `out` is then ignored.
    virtual bool rasterize_emoji(std::string_view utf8_cluster, float pixel_size, EmojiBitmap& out) = 0;
};

// How much room a cluster takes at a size, in pixels, the baseline being y = 0.
struct EmojiMetrics {
    float advance = 0.0f;
    float left = 0.0f;
    float top = 0.0f;
    float width = 0.0f;
    float height = 0.0f;
};

// A cluster's picture in the colour atlas, as it is in this frame, and how large to draw it.
struct EmojiSprite {
    GlyphEntry entry;
    EmojiMetrics metrics;
};

// The pictures the platform has drawn, by cluster and pixel size, and their place in the
// colour atlas.
//
// A size is the pixel size rounded to a whole pixel. A cluster asked for at a size it has no
// picture for is drawn again by the platform, unless the platform drew it at kSizeBurst other
// sizes within the last kSizeBurstFrames frames: a size that keeps changing is an animation,
// and then the nearest picture is scaled instead, and wants_frame() asks for frames until the
// size has settled and is drawn exactly.
//
// Bounded: at most kMaxClusters clusters, kMaxSizesPerCluster pictures of each and
// kMaxBitmapBytes of pictures; the least recently used go first. Pictures are kept so that they
// can be put back after the atlas has let go of them.
//
// Text is measured on whichever thread lays it out, so every method may be called from any
// thread, and so may the rasteriser.
class EmojiSprites {
public:
    static constexpr size_t kMaxClusters = 512;
    static constexpr size_t kMaxSizesPerCluster = 6;
    static constexpr size_t kMaxBitmapBytes = 12u * 1024u * 1024u;
    static constexpr uint32_t kMinPixelSize = 4;
    static constexpr uint32_t kMaxPixelSize = 256;
    static constexpr uint32_t kSizeBurst = 2;
    static constexpr uint64_t kSizeBurstFrames = 12;

    // Not owned. Null, the default, means no platform draws emoji: nothing is measured or drawn
    // and text behaves as if this class did not exist.
    void set_rasterizer(EmojiRasterizer* rasterizer);

    // Once per frame, before text is drawn.
    void begin_frame();

    // The room `utf8_cluster` takes at `pixel_size`, or nothing when the platform cannot draw
    // it: the caller then treats the cluster as ordinary text.
    std::optional<EmojiMetrics> measure(std::string_view utf8_cluster, float pixel_size);

    // The cluster's picture in `atlas`, put there if it is not. Nothing when the platform cannot
    // draw it or the atlas has no room left this frame.
    std::optional<EmojiSprite> sprite(std::string_view utf8_cluster, float pixel_size, TextAtlas& atlas);

    // Whether, since begin_frame(), a sprite stood in for a size that has not been drawn yet. The
    // next frame should then be built even if nothing else changed.
    bool wants_frame() const;

    // How many times the platform was asked to draw, for tests and diagnostics.
    uint64_t rasterize_count() const;
    size_t cluster_count() const;
    size_t bitmap_bytes() const;

private:
    struct Picture {
        uint32_t pixel_size = 0;
        EmojiBitmap bitmap;
        // What the atlas knows it by.
        uint64_t atlas_key = 0;
        uint64_t last_used_frame = 0;
    };
    struct Cluster {
        // The platform has no picture for it.
        bool cannot = false;
        std::vector<Picture> pictures;
        uint64_t last_used_frame = 0;
        uint64_t burst_start_frame = 0;
        uint32_t burst = 0;
        // Sizes the platform drew nothing for although it has drawn others; not asked for again.
        std::vector<uint32_t> failed_sizes;
    };
    // The picture to use for a size, and how much to scale it by.
    struct Resolved {
        Picture* picture = nullptr;
        float scale = 1.0f;
        // The picture stands in for a size that is still to be drawn.
        bool stand_in = false;
    };

    Resolved resolve(std::string_view utf8_cluster, float pixel_size);
    Picture* rasterize(Cluster& cluster, std::string_view utf8_cluster, uint32_t pixel_size);
    void evict(const Cluster* keep);
    static EmojiMetrics scaled_metrics(const Picture& picture, float scale);

    mutable std::mutex mutex_;
    EmojiRasterizer* rasterizer_ = nullptr;
    std::unordered_map<std::string, Cluster> clusters_;
    size_t bitmap_bytes_ = 0;
    uint64_t frame_ = 1;
    uint64_t rasterize_count_ = 0;
    uint64_t next_atlas_key_ = 0;
    bool wants_frame_ = false;
};

// Makes the transparent pixels next to a picture's edge take their neighbours' colour, so that
// a picture drawn scaled does not darken along its edge. Alpha is left alone.
void bleed_emoji_edges(EmojiBitmap& bitmap);

// Draws a sprite into `scene`: the pen is at (`pen_x_px`, `baseline_y_px`) from the origin of
// `space`, in pixels before its transform, and `scale_factor` is pixels per point. `opacity` is
// the text's; the text's colour is not applied.
// With `snap_to_pixels` the picture lands on whole pixels, which a sprite at its own size needs
// to stay sharp; it is not done under a transform, where the picture has another size.
void push_emoji_sprite(GlassScene& scene,
                       const EmojiSprite& sprite,
                       const LayerSpace& space,
                       float pen_x_px,
                       float baseline_y_px,
                       float scale_factor,
                       float opacity,
                       uint32_t clip_id,
                       bool snap_to_pixels);

} // namespace valdi_glass
