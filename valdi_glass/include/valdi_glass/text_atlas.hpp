#pragma once

#include "valdi_glass/image_textures.hpp"
#include "valdi_glass/scene.hpp"

#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace valdi_glass {

struct TextStyle {
    std::string font_family = ".AppleSystemUIFont";
    float font_size = 16.0f;
    int font_weight = 400; // 400 regular, 500 medium, 600 semibold, 700 bold
    Vec4 color = {1.0f, 1.0f, 1.0f, 1.0f}; // linear RGBA
    int align = 0; // 0 = left, 1 = center, 2 = right
    int number_of_lines = 1; // 1 = single line + ellipsis, 0 = unlimited multiline wrap
};

// One picture in the atlas: a glyph, a rasterised path, an image, an emoji.
struct GlyphEntry {
    uint16_t atlas_x = 0;
    uint16_t atlas_y = 0;
    uint16_t width = 0;
    uint16_t height = 0;
    float bearing_x = 0.0f;
    float bearing_y = 0.0f;
    float advance = 0.0f;
    // Pixels of the picture as it was given per texel here, along either side: more than 1 when
    // it was reduced to fit (TextAtlas::insert_rgba_sprite).
    float reduction = 1.0f;
    bool is_color = false;
    // Which picture this is, among all that were ever put into this atlas; never 0. A place in
    // the atlas is reused, a serial is not. An instance states it beside its atlas coordinates
    // (set_atlas_place), so that what a renderer kept from the place's last occupant does not
    // pass for this one.
    uint32_t serial = 0;
    // The frame it was last used in: the atlas's bookkeeping, which using an entry changes and
    // the entry's users do not read.
    mutable uint64_t last_used_frame = 0;
};

// Where the picture of an image is (TextAtlas::place_image).
struct ImagePlace {
    float u0 = 0.0f, v0 = 0.0f, u1 = 1.0f, v1 = 1.0f;
    uint32_t atlas_serial = 0; // For the instance.
    uint32_t texture = 0;      // For GlassScene::push_image_sprite: 0 for the colour atlas.
};

// How a texture of the atlas is divided: into shelves from top to bottom, and each shelf into
// places from left to right. Bookkeeping only, without pixels.
//
// A shelf is as high as what it was opened for and takes pictures up to that height. When there
// is no free place, the run of neighbouring places, or the run of whole shelves, that has gone
// unused for longest gives way: as many as the new picture needs and no more. What was used in
// the current frame never does.
class AtlasPacker {
public:
    // Between two pictures, and around the edge of the texture: linear filtering reads one texel
    // past a picture.
    static constexpr uint32_t kGap = 2;

    explicit AtlasPacker(uint32_t size) : size_(size) { clear(); }

    struct Place {
        uint32_t x = 0;
        uint32_t y = 0;
        // Rows [clear_y, clear_y + clear_h), columns [clear_x, clear_x + clear_w): what has to be
        // blank before the picture is written, so that nothing of an earlier one is left beside it.
        uint32_t clear_x = 0, clear_y = 0, clear_w = 0, clear_h = 0;
    };

    // A place for `entry`, which is width x height, in frame `frame`; or none when everything that
    // would have to give way is in use in this frame, or the picture is larger than the texture.
    // The keys of what gave way are added to `evicted`. `entry` is kept and read until its key is
    // reported evicted or clear() is called.
    std::optional<Place> place(uint64_t key, const GlyphEntry& entry, uint64_t frame, std::vector<uint64_t>& evicted);

    // Every place is free again.
    void clear();

    // The entry that covers texel (x, y), if any.
    const GlyphEntry* at(uint32_t x, uint32_t y) const;

    // Texels in places used in `frame` or later, gaps included, and the texels there are.
    uint64_t texels_used_since(uint64_t frame) const;
    uint64_t texels() const { return uint64_t(usable()) * usable(); }

private:
    struct Slot {
        uint32_t x = 0;
        uint32_t w = 0;
        uint64_t key = 0;
        const GlyphEntry* entry = nullptr; // Null: free.
    };
    struct Shelf {
        uint32_t y = 0;
        uint32_t h = 0;
        std::vector<Slot> slots; // Left to right, over the whole width. Empty: the shelf is free.
    };
    // Neighbours that could give way together: [first, end) and the latest use of any of them.
    struct Run {
        size_t first = 0;
        size_t end = 0;
        uint64_t last_used = 0;
    };

    uint32_t usable() const { return size_ - kGap; }
    static uint64_t last_used(const Slot& slot) { return slot.entry ? slot.entry->last_used_frame : 0; }
    static uint64_t last_used(const Shelf& shelf);
    template <typename Item, typename Extent>
    static std::optional<Run> oldest_run(const std::vector<Item>& items, Extent extent, uint32_t need, uint64_t frame);

    size_t open_shelf(const Run& run, uint32_t h, std::vector<uint64_t>& evicted);
    Place take(Shelf& shelf, const Run& run, uint64_t key, const GlyphEntry& entry, std::vector<uint64_t>& evicted);

    uint32_t size_;
    std::vector<Shelf> shelves_; // Top to bottom, over the whole height.
};

// The rows of a texture that differ from what was last uploaded.
struct AtlasDirtyRows {
    uint32_t y0 = 0;
    uint32_t y1 = 0; // y1 <= y0: none.
    bool any() const { return y1 > y0; }
    void add(uint32_t first, uint32_t end) {
        if (end <= first) return;
        y0 = any() ? (first < y0 ? first : y0) : first;
        y1 = end > y1 ? end : y1;
    }
};

// What did not fit into the atlas in a frame and so is missing from that frame's picture.
struct AtlasShortfall {
    uint32_t count = 0;
    // The largest of them, in pixels.
    uint32_t width = 0;
    uint32_t height = 0;
};

// The pictures sprites are drawn from, in two textures of fixed size:
//   1. monochrome R8 (2048x2048, 4 MB): glyphs, one picture for each quarter of a pixel that
//      they begin at, and vector paths;
//   2. colour RGBA8 sRGB, straight alpha (1024x1024, 4 MB): images and colour emoji.
// An image that is shown larger than the sprite it would have there gets a texture of its own
// (place_image, ImageTextures), within a bound for all of those together.
//
// Entries are cached by key and stay until their place is needed for something else; then those
// unused for longest go (AtlasPacker). Every use of an entry in a frame must be told to the
// atlas, by use() or touch(): what was used since begin_frame() is not evicted, because the
// scene being built points at it. A renderer may keep pixels it drew from an entry that has been
// evicted since; it recognises a place that has changed hands by the serial in the instance.
//
// What is larger than the atlas takes in is reduced (insert_rgba_sprite) or refused, and
// what finds no room because this frame already uses all of it is refused. Refusals are counted
// in shortfall(), for the host to report.
class TextAtlas {
public:
    static constexpr uint32_t kAtlasSize = 2048;
    static constexpr uint32_t kColorAtlasSize = 1024;
    // An image with a longer side than this is reduced to kReducedImageSide on that side, so
    // that four such images fit beside each other in the colour texture.
    static constexpr uint32_t kMaxImageSide = 512;
    static constexpr uint32_t kReducedImageSide = 508;
    // Entries without pixels (a space, a glyph with no outline) take no place, so no place running
    // out evicts them. More than this many are dropped when they have gone unused.
    static constexpr size_t kMaxBlankEntries = 4096;

    TextAtlas();
    ~TextAtlas();

    // Once per frame, before the scene is built. No entry obtained in the frame before may be
    // used after it without use() or touch().
    void begin_frame();

    // Rasterize a UTF-8 text run (cached per-glyph) and emit MonoSprite / PolySprite (Color Emoji) into scene.
    void draw_text(GlassScene& scene,
                   const std::string& text,
                   Rect box,
                   const TextStyle& style,
                   float scale_factor,
                   uint32_t clip_id = 0);

    // Rasterize an SVG Data URI (data:image/svg+xml,...) into the R8 atlas and emit a tinted MonoSprite.
    void draw_svg_icon(GlassScene& scene,
                       const std::string& svg_data_uri,
                       Rect box,
                       Vec4 tint,
                       float scale_factor,
                       uint32_t clip_id = 0);

    // --- Keys. The top bits say what an entry is, so that the kinds cannot meet. ---
    // A glyph of a typeface at a size in quarter pixels, which begins `phase` quarters after the
    // edge of a pixel.
    static constexpr uint64_t glyph_key(uint32_t typeface, uint32_t size_q2, uint32_t glyph, uint32_t phase = 0) {
        return (uint64_t(phase & 3u) << 59) | (uint64_t(typeface & 0x07FFFFFFu) << 32) | (uint64_t(size_q2 & 0xFFFFu) << 16) | (glyph & 0xFFFFu);
    }
    static constexpr uint64_t image_key(uint32_t image) { return (2ULL << 61) | image; }
    static constexpr uint64_t emoji_key(uint64_t picture) { return (3ULL << 61) | (picture & ((1ULL << 61) - 1)); }
    // Anything named by a hash of its own.
    static constexpr uint64_t hashed_key(uint64_t hash) { return (1ULL << 63) | hash; }

    // --- Entries ---
    // The entry of `key`, now used in this frame, or null when there is none.
    const GlyphEntry* use(uint64_t key);
    // The entry that covers the texel at (u, v) of the R8 texture, now used in this frame.
    const GlyphEntry* use_glyph_at(float u, float v);
    // Notes that `entry` is used in this frame, for one who kept the pointer. A pointer is good
    // as long as eviction_epoch() is what it was when it was obtained.
    void touch(const GlyphEntry& entry) const { entry.last_used_frame = frame_; }
    uint64_t eviction_epoch() const { return eviction_epoch_; }

    // Puts a coverage mask into the R8 texture. Null when it does not fit (see shortfall()).
    const GlyphEntry* insert_r8_glyph(uint64_t key, int w, int h, float bearing_x, float bearing_y, float advance,
                                      const uint8_t* r8_pixels);
    // Puts an image into the colour texture, reduced if it is larger than kMaxImageSide: the
    // entry's width and height are those of the picture in the atlas. Null when there is no room.
    const GlyphEntry* insert_rgba_sprite(uint64_t key, int w, int h, const uint8_t* rgba_pixels, size_t src_row_bytes,
                                         float bearing_x = 0.0f, float bearing_y = 0.0f);
    // Where to draw `image` from when all of it covers shown_w_px x shown_h_px pixels on screen:
    // the one place that says whether an image is a sprite of the atlas or has a texture of its
    // own. An image up to kMaxImageSide, and any that is shown no larger than its reduced sprite,
    // is in the atlas; each goes to the other place when its own has no room. None when it has no
    // pixels or there is room in neither.
    std::optional<ImagePlace> place_image(const ImageSource& image, float shown_w_px, float shown_h_px);
    // What all textures of single images may take together.
    void set_max_image_texture_bytes(size_t bytes) { images_.set_max_bytes(bytes); }

    // What this frame asked for and did not get.
    const AtlasShortfall& shortfall() const { return shortfall_; }
    // Whether a glyph found no room in this frame. Another that is held in a like picture had better
    // be drawn from that.
    bool is_crowded() const { return mono_.refused_texels != 0; }
    // Whether the next frame may put right what is missing from this one: by its area everything in
    // use would fit, and it may be only how it lies that prevents it. begin_frame() then lets go
    // of all of it and the frame puts what it uses back side by side. That is tried once, until
    // there has been a frame with room for everything. The host should build another frame.
    bool wants_frame() const { return mono_.wants_repack(frame_) || color_.wants_repack(frame_); }

    // --- What a renderer uploads ---
    const uint8_t* pixels() const { return mono_.pixels.data(); }
    uint32_t size() const { return kAtlasSize; }
    bool is_dirty() const { return mono_.dirty.any(); }
    const AtlasDirtyRows& dirty_rows() const { return mono_.dirty; }
    void clear_dirty() { mono_.dirty = {}; }

    const uint8_t* color_pixels() const { return color_.pixels.data(); }
    uint32_t color_size() const { return kColorAtlasSize; }
    // Whether there are colour pixels to upload: rows of the colour texture, or a single image's.
    bool is_color_dirty() const { return color_.dirty.any() || images_.has_uploads(); }
    const AtlasDirtyRows& color_dirty_rows() const { return color_.dirty; }
    const ImageTextures& image_textures() const { return images_; }
    // The renderer has uploaded the rows and the single images.
    void clear_color_dirty() {
        color_.dirty = {};
        images_.uploaded();
    }
    // Whether the colour texture has ever held anything. A renderer draws from another until then.
    bool has_color_glyphs() const { return has_color_glyphs_; }

    // For a renderer that lost its textures. Both atlas textures are to be uploaded whole again, as
    // they are: nothing moves, so entries stay as they are. The textures of single images are
    // forgotten, and the scene has to be built again before it is drawn.
    void mark_all_dirty();

private:
    // One texture.
    struct Page {
        Page(uint32_t page_size, uint32_t bytes) : size(page_size), bytes_per_pixel(bytes), packer(page_size) {}

        bool wants_repack(uint64_t frame) const;

        uint32_t size;
        uint32_t bytes_per_pixel;
        AtlasPacker packer;
        std::vector<uint8_t> pixels = std::vector<uint8_t>(size_t(size) * size * bytes_per_pixel, 0);
        AtlasDirtyRows dirty;
        // Texels this frame asked for and did not get, though each would fit an empty texture.
        uint64_t refused_texels = 0;
        // The texture was packed again and things did not fit all the same. Not tried again until
        // a frame has gone by with room for all.
        bool repack_failed = false;
        bool repacked = false;
    };

    // The entry of `key`, `entry` with a place in `page` and `src` (rows of `src_row_bytes`)
    // written to it. Null when there is no place.
    const GlyphEntry* insert(Page& page, uint64_t key, GlyphEntry entry, const uint8_t* src, size_t src_row_bytes);
    void begin_page(Page& page);
    void forget(const std::vector<uint64_t>& keys);

    Page mono_{kAtlasSize, 1};
    Page color_{kColorAtlasSize, 4};
    // Images that have a texture because the colour texture had no room for them.
    std::unordered_set<uint64_t> crowded_out_;
    ImageTextures images_;
    std::unordered_map<uint64_t, GlyphEntry> entries_;
    size_t blank_entries_ = 0;
    std::vector<uint64_t> evicted_; // Storage of insert().
    uint64_t frame_ = 1;
    uint32_t last_serial_ = 0;
    uint64_t eviction_epoch_ = 1;
    AtlasShortfall shortfall_;
    bool has_color_glyphs_ = false;
};

// Where `entry` is, on an instance that has atlas coordinates: the coordinates and the serial.
template <typename Instance>
void set_atlas_place(Instance& instance, const GlyphEntry& entry) {
    const float inv = 1.0f / static_cast<float>(entry.is_color ? TextAtlas::kColorAtlasSize : TextAtlas::kAtlasSize);
    instance.u0 = static_cast<float>(entry.atlas_x) * inv;
    instance.v0 = static_cast<float>(entry.atlas_y) * inv;
    instance.u1 = static_cast<float>(entry.atlas_x + entry.width) * inv;
    instance.v1 = static_cast<float>(entry.atlas_y + entry.height) * inv;
    instance.atlas_serial = entry.serial;
}

template <typename Instance>
void set_atlas_place(Instance& instance, const ImagePlace& place) {
    instance.u0 = place.u0;
    instance.v0 = place.v0;
    instance.u1 = place.u1;
    instance.v1 = place.v1;
    instance.atlas_serial = place.atlas_serial;
}

} // namespace valdi_glass
