// What every platform's TextAtlas shares: the entries, their places and what gives way to what.
// draw_text and draw_svg_icon, which rasterise with the platform's own text system, are defined
// by the platform's file (text_atlas_macos.mm, android/jni/text_atlas_android.cpp,
// text_atlas_wasm.cpp).
#include "valdi_glass/text_atlas.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>

namespace valdi_glass {

// ---------------------------------------------------------------------------------------------
// AtlasPacker
// ---------------------------------------------------------------------------------------------

namespace {

// The height of the shelf opened for a picture of `h` texels, gap included: rounded up, so that
// glyphs of a pixel more or less share one.
uint32_t shelf_height(uint32_t h, uint32_t most) {
    const uint32_t step = h <= 64 ? 4u : 16u;
    return std::min((h + step - 1u) / step * step, most);
}

// Whether a shelf of height `shelf` is a good home for a picture of `h`: high enough, and not so
// high that it would be mostly wasted.
bool fits_shelf(uint32_t shelf, uint32_t h) {
    return shelf >= h && shelf <= h + h / 4u + 4u;
}

} // namespace

uint64_t AtlasPacker::last_used(const Shelf& shelf) {
    uint64_t latest = 0;
    for (const Slot& slot : shelf.slots) latest = std::max(latest, last_used(slot));
    return latest;
}

void AtlasPacker::clear() {
    shelves_.assign(1, Shelf{kGap, usable(), {}});
}

// Of the runs of neighbours that together are at least `need` long and not in use in `frame`,
// the one whose latest use is longest ago; the shortest of those that tie.
template <typename Item, typename Extent>
std::optional<AtlasPacker::Run> AtlasPacker::oldest_run(const std::vector<Item>& items, Extent extent, uint32_t need, uint64_t frame) {
    std::vector<uint64_t> used(items.size());
    for (size_t i = 0; i < items.size(); ++i) used[i] = last_used(items[i]);
    std::optional<Run> best;
    uint32_t best_extent = 0;
    for (size_t first = 0; first < items.size(); ++first) {
        Run run{first, first, 0};
        uint32_t sum = 0;
        while (run.end < items.size() && sum < need && used[run.end] < frame) {
            sum += extent(items[run.end]);
            run.last_used = std::max(run.last_used, used[run.end]);
            if (best && run.last_used > best->last_used) break;
            ++run.end;
        }
        if (sum < need || (best && run.last_used > best->last_used)) continue;
        if (!best || run.last_used < best->last_used || sum < best_extent) {
            best = run;
            best_extent = sum;
        }
    }
    return best;
}

// Makes the shelves of `run` one shelf of height `h` with nothing in it, and a free one of what
// is left. Returns the new shelf's index.
size_t AtlasPacker::open_shelf(const Run& run, uint32_t h, std::vector<uint64_t>& evicted) {
    uint32_t total = 0;
    for (size_t i = run.first; i < run.end; ++i) {
        total += shelves_[i].h;
        for (const Slot& slot : shelves_[i].slots) {
            if (slot.entry) evicted.push_back(slot.key);
        }
    }
    const uint32_t y = shelves_[run.first].y;
    const auto at = shelves_.erase(shelves_.begin() + static_cast<std::ptrdiff_t>(run.first),
                                   shelves_.begin() + static_cast<std::ptrdiff_t>(run.end));
    const size_t index = static_cast<size_t>(at - shelves_.begin());
    shelves_.insert(at, Shelf{y, h, {Slot{kGap, usable(), 0, nullptr}}});
    if (total > h) {
        const size_t next = index + 1;
        if (next < shelves_.size() && shelves_[next].slots.empty()) {
            shelves_[next].y -= total - h;
            shelves_[next].h += total - h;
        } else {
            shelves_.insert(shelves_.begin() + static_cast<std::ptrdiff_t>(next), Shelf{y + h, total - h, {}});
        }
    }
    return index;
}

// Gives the left end of `run` to `entry` and leaves the rest free.
AtlasPacker::Place AtlasPacker::take(Shelf& shelf, const Run& run, uint64_t key, const GlyphEntry& entry, std::vector<uint64_t>& evicted) {
    std::vector<Slot>& slots = shelf.slots;
    uint32_t total = 0;
    for (size_t i = run.first; i < run.end; ++i) {
        total += slots[i].w;
        if (slots[i].entry) evicted.push_back(slots[i].key);
    }
    const uint32_t x = slots[run.first].x;
    const uint32_t w = entry.width + kGap;
    slots[run.first] = Slot{x, w, key, &entry};
    slots.erase(slots.begin() + static_cast<std::ptrdiff_t>(run.first + 1), slots.begin() + static_cast<std::ptrdiff_t>(run.end));
    if (total > w) {
        const size_t next = run.first + 1;
        if (next < slots.size() && !slots[next].entry) {
            slots[next].x -= total - w;
            slots[next].w += total - w;
        } else {
            slots.insert(slots.begin() + static_cast<std::ptrdiff_t>(next), Slot{x + w, total - w, 0, nullptr});
        }
    }
    return {x, shelf.y, x, shelf.y, w, shelf.h};
}

std::optional<AtlasPacker::Place> AtlasPacker::place(uint64_t key, const GlyphEntry& entry, uint64_t frame, std::vector<uint64_t>& evicted) {
    const uint32_t w = entry.width + kGap;
    const uint32_t h = entry.height + kGap;
    if (w > usable() || h > usable()) return std::nullopt;
    const auto width_of = [](const Slot& slot) { return slot.w; };
    const auto height_of = [](const Shelf& shelf) { return shelf.h; };

    // 1. A free place on the lowest shelf that is high enough: one of about its height first, then
    // a new shelf, then any that is higher.
    const auto on_a_shelf = [&](bool any_height) -> std::optional<Place> {
        Shelf* home = nullptr;
        size_t at = 0;
        for (Shelf& shelf : shelves_) {
            if (shelf.slots.empty() || shelf.h < h || (!any_height && !fits_shelf(shelf.h, h)) || (home && shelf.h >= home->h)) continue;
            for (size_t i = 0; i < shelf.slots.size(); ++i) {
                if (shelf.slots[i].entry || shelf.slots[i].w < w) continue;
                home = &shelf;
                at = i;
                break;
            }
        }
        if (!home) return std::nullopt;
        return take(*home, {at, at + 1, 0}, key, entry, evicted);
    };
    const auto on_new_shelf = [&](const Run& run) {
        uint32_t total = 0;
        for (size_t i = run.first; i < run.end; ++i) total += shelves_[i].h;
        const size_t index = open_shelf(run, shelf_height(h, total), evicted);
        Place place = take(shelves_[index], {0, 1, 0}, key, entry, evicted);
        // The whole shelf is blank to begin with: what lay across these rows was divided another
        // way, and what is left of it would be next to the shelves above and below.
        place.clear_x = 0;
        place.clear_w = size_;
        return place;
    };

    if (auto place = on_a_shelf(false)) return place;
    for (size_t i = 0; i < shelves_.size(); ++i) {
        if (shelves_[i].slots.empty() && shelves_[i].h >= h) return on_new_shelf({i, i + 1, 0});
    }
    if (auto place = on_a_shelf(true)) return place;

    // 2. Something gives way: neighbours on one shelf, or whole shelves, whichever is older.
    for (const bool any_height : {false, true}) {
        Shelf* home = nullptr;
        std::optional<Run> places;
        for (Shelf& shelf : shelves_) {
            if (shelf.slots.empty() || shelf.h < h || (!any_height && !fits_shelf(shelf.h, h))) continue;
            const auto run = oldest_run(shelf.slots, width_of, w, frame);
            if (run && (!places || run->last_used < places->last_used)) {
                places = run;
                home = &shelf;
            }
        }
        const auto whole = any_height ? std::nullopt : oldest_run(shelves_, height_of, h, frame);
        if (whole && (!places || whole->last_used < places->last_used)) return on_new_shelf(*whole);
        if (places) return take(*home, *places, key, entry, evicted);
    }
    return std::nullopt;
}

const GlyphEntry* AtlasPacker::at(uint32_t x, uint32_t y) const {
    for (const Shelf& shelf : shelves_) {
        if (y < shelf.y || y >= shelf.y + shelf.h) continue;
        for (const Slot& slot : shelf.slots) {
            if (slot.entry && x >= slot.x && x < slot.x + slot.entry->width && y < shelf.y + slot.entry->height) return slot.entry;
        }
    }
    return nullptr;
}

uint64_t AtlasPacker::texels_used_since(uint64_t frame) const {
    uint64_t texels = 0;
    for (const Shelf& shelf : shelves_) {
        for (const Slot& slot : shelf.slots) {
            if (slot.entry && slot.entry->last_used_frame >= frame) texels += uint64_t(slot.w) * (slot.entry->height + kGap);
        }
    }
    return texels;
}

// ---------------------------------------------------------------------------------------------
// Reducing an image
// ---------------------------------------------------------------------------------------------

namespace {

const std::array<float, 256>& srgb_decode_table() {
    static const std::array<float, 256> table = [] {
        std::array<float, 256> t{};
        for (size_t i = 0; i < t.size(); ++i) {
            const float c = static_cast<float>(i) / 255.0f;
            t[i] = c <= 0.04045f ? c / 12.92f : std::pow((c + 0.055f) / 1.055f, 2.4f);
        }
        return t;
    }();
    return table;
}

uint8_t srgb_encode(float linear) {
    const float c = std::clamp(linear, 0.0f, 1.0f);
    const float s = c <= 0.0031308f ? c * 12.92f : 1.055f * std::pow(c, 1.0f / 2.4f) - 0.055f;
    return static_cast<uint8_t>(std::lround(s * 255.0f));
}

// `src` (w x h, sRGB with straight alpha) as dst_w x dst_h, neither larger: each pixel is the mean
// of the light of the area it covers, weighted by alpha. Holds one row of the source's light at a
// time besides the result.
std::vector<uint8_t> reduced_image(const uint8_t* src, uint32_t w, uint32_t h, size_t row_bytes, uint32_t dst_w, uint32_t dst_h) {
    const std::array<float, 256>& decode = srgb_decode_table();
    std::vector<uint8_t> out(size_t(dst_w) * dst_h * 4u);
    // Light and alpha summed over the part of the source rows seen so far that dst row y covers.
    std::vector<float> row(size_t(dst_w) * 4u);
    std::vector<float> sum(size_t(dst_w) * 4u, 0.0f);
    const double step_x = static_cast<double>(w) / dst_w;
    const double step_y = static_cast<double>(h) / dst_h;
    const auto reduce_row = [&](const uint8_t* p) {
        std::fill(row.begin(), row.end(), 0.0f);
        for (uint32_t x = 0; x < dst_w; ++x) {
            const double x0 = x * step_x, x1 = std::min((x + 1) * step_x, static_cast<double>(w));
            float* to = &row[size_t(x) * 4u];
            for (uint32_t sx = static_cast<uint32_t>(x0); sx < w && sx < x1; ++sx) {
                const float cover = static_cast<float>(std::min(x1, sx + 1.0) - std::max(x0, static_cast<double>(sx)));
                const uint8_t* s = p + size_t(sx) * 4u;
                const float a = cover * static_cast<float>(s[3]) / 255.0f;
                to[0] += decode[s[0]] * a;
                to[1] += decode[s[1]] * a;
                to[2] += decode[s[2]] * a;
                to[3] += a;
            }
        }
    };
    const float area = static_cast<float>(step_x * step_y);
    uint32_t reduced = h; // The source row `row` holds; h for none.
    for (uint32_t y = 0; y < dst_h; ++y) {
        const double y0 = y * step_y, y1 = std::min((y + 1) * step_y, static_cast<double>(h));
        std::fill(sum.begin(), sum.end(), 0.0f);
        for (uint32_t sy = static_cast<uint32_t>(y0); sy < h && sy < y1; ++sy) {
            if (reduced != sy) {
                reduce_row(src + size_t(sy) * row_bytes);
                reduced = sy;
            }
            const float cover = static_cast<float>(std::min(y1, sy + 1.0) - std::max(y0, static_cast<double>(sy)));
            for (size_t i = 0; i < row.size(); ++i) sum[i] += row[i] * cover;
        }
        uint8_t* to = &out[size_t(y) * dst_w * 4u];
        for (uint32_t x = 0; x < dst_w; ++x) {
            const float* s = &sum[size_t(x) * 4u];
            const float a = s[3];
            for (int c = 0; c < 3; ++c) to[size_t(x) * 4u + c] = a > 0.0f ? srgb_encode(s[c] / a) : 0;
            to[size_t(x) * 4u + 3] = static_cast<uint8_t>(std::lround(std::clamp(a / area, 0.0f, 1.0f) * 255.0f));
        }
    }
    return out;
}

} // namespace

// ---------------------------------------------------------------------------------------------
// TextAtlas
// ---------------------------------------------------------------------------------------------

TextAtlas::TextAtlas() {
    mark_all_dirty();
}

TextAtlas::~TextAtlas() = default;

bool TextAtlas::Page::wants_repack(uint64_t frame) const {
    return refused_texels != 0 && !repacked && !repack_failed &&
           packer.texels_used_since(frame) + refused_texels <= packer.texels();
}

void TextAtlas::begin_page(Page& page) {
    const bool repack = page.wants_repack(frame_);
    if (page.refused_texels == 0) {
        page.repack_failed = false;
    } else if (page.repacked) {
        page.repack_failed = true;
    }
    page.repacked = repack;
    page.refused_texels = 0;
    if (!repack) return;
    page.packer.clear();
    const bool color = &page == &color_;
    std::erase_if(entries_, [color](const auto& item) { return item.second.is_color == color && item.second.width != 0; });
    ++eviction_epoch_;
}

void TextAtlas::begin_frame() {
    begin_page(mono_);
    begin_page(color_);
    shortfall_ = {};
    if (blank_entries_ > kMaxBlankEntries) {
        const size_t dropped = std::erase_if(entries_, [this](const auto& item) {
            return item.second.width == 0 && item.second.last_used_frame < frame_;
        });
        blank_entries_ -= dropped;
        if (dropped != 0) ++eviction_epoch_;
    }
    ++frame_;
}

void TextAtlas::mark_all_dirty() {
    mono_.dirty = {0, kAtlasSize};
    if (has_color_glyphs_) color_.dirty = {0, kColorAtlasSize};
}

const GlyphEntry* TextAtlas::use(uint64_t key) {
    const auto it = entries_.find(key);
    if (it == entries_.end()) return nullptr;
    touch(it->second);
    return &it->second;
}

const GlyphEntry* TextAtlas::use_glyph_at(float u, float v) {
    if (!(u >= 0.0f && u < 1.0f && v >= 0.0f && v < 1.0f)) return nullptr;
    const GlyphEntry* entry = mono_.packer.at(static_cast<uint32_t>(u * kAtlasSize), static_cast<uint32_t>(v * kAtlasSize));
    if (entry) touch(*entry);
    return entry;
}

void TextAtlas::forget(const std::vector<uint64_t>& keys) {
    if (keys.empty()) return;
    for (const uint64_t key : keys) entries_.erase(key);
    ++eviction_epoch_;
}

const GlyphEntry* TextAtlas::insert(Page& page, uint64_t key, GlyphEntry entry, const uint8_t* src, size_t src_row_bytes) {
    if (const GlyphEntry* held = use(key)) return held;
    entry.last_used_frame = frame_;
    entry.serial = ++last_serial_;
    GlyphEntry& stored = entries_.emplace(key, entry).first->second;
    if (stored.width == 0 || stored.height == 0) {
        stored.width = stored.height = 0;
        ++blank_entries_;
        return &stored;
    }

    evicted_.clear();
    const auto place = page.packer.place(key, stored, frame_, evicted_);
    forget(evicted_);
    if (!place) {
        ++shortfall_.count;
        if (uint64_t(stored.width) * stored.height > uint64_t(shortfall_.width) * shortfall_.height) {
            shortfall_.width = stored.width;
            shortfall_.height = stored.height;
        }
        const uint32_t w = stored.width + AtlasPacker::kGap, h = stored.height + AtlasPacker::kGap;
        if (w + AtlasPacker::kGap <= page.size && h + AtlasPacker::kGap <= page.size) page.refused_texels += uint64_t(w) * h;
        entries_.erase(key);
        return nullptr;
    }
    stored.atlas_x = static_cast<uint16_t>(place->x);
    stored.atlas_y = static_cast<uint16_t>(place->y);
    const auto texel = [&page](uint32_t x, uint32_t y) {
        return page.pixels.data() + (size_t(y) * page.size + x) * page.bytes_per_pixel;
    };
    for (uint32_t row = 0; row < place->clear_h; ++row) {
        std::memset(texel(place->clear_x, place->clear_y + row), 0, size_t(place->clear_w) * page.bytes_per_pixel);
    }
    for (uint32_t row = 0; row < stored.height; ++row) {
        std::memcpy(texel(place->x, place->y + row), src + size_t(row) * src_row_bytes, size_t(stored.width) * page.bytes_per_pixel);
    }
    page.dirty.add(place->clear_y, place->clear_y + place->clear_h);
    return &stored;
}

const GlyphEntry* TextAtlas::insert_r8_glyph(uint64_t key, int w, int h, float bearing_x, float bearing_y, float advance,
                                             const uint8_t* r8_pixels) {
    GlyphEntry entry;
    entry.bearing_x = bearing_x;
    entry.bearing_y = bearing_y;
    entry.advance = advance;
    if (w > 0 && h > 0 && r8_pixels != nullptr) {
        // A side beyond what the packer could ever place is refused by it, not cut to 16 bits here.
        entry.width = static_cast<uint16_t>(std::min(w, 0xFFFF));
        entry.height = static_cast<uint16_t>(std::min(h, 0xFFFF));
    }
    return insert(mono_, key, entry, r8_pixels, static_cast<size_t>(std::max(w, 0)));
}

const GlyphEntry* TextAtlas::insert_rgba_sprite(uint64_t key, int w, int h, const uint8_t* rgba_pixels, size_t src_row_bytes,
                                                float bearing_x, float bearing_y) {
    if (w <= 0 || h <= 0 || rgba_pixels == nullptr) return nullptr;
    if (const GlyphEntry* held = use(key)) return held;
    uint32_t width = static_cast<uint32_t>(w), height = static_cast<uint32_t>(h);
    std::vector<uint8_t> reduced;
    GlyphEntry entry;
    if (const uint32_t side = std::max(width, height); side > kMaxImageSide) {
        const auto scaled = [side](uint32_t length) {
            return std::max(1u, static_cast<uint32_t>((uint64_t(length) * kReducedImageSide + side / 2u) / side));
        };
        width = scaled(width);
        height = scaled(height);
        reduced = reduced_image(rgba_pixels, static_cast<uint32_t>(w), static_cast<uint32_t>(h), src_row_bytes, width, height);
        entry.reduction = static_cast<float>(side) / static_cast<float>(kReducedImageSide);
        rgba_pixels = reduced.data();
        src_row_bytes = size_t(width) * 4u;
    }
    entry.bearing_x = bearing_x;
    entry.bearing_y = bearing_y;
    entry.width = static_cast<uint16_t>(width);
    entry.height = static_cast<uint16_t>(height);
    entry.is_color = true;
    const GlyphEntry* stored = insert(color_, key, entry, rgba_pixels, src_row_bytes);
    if (stored && !has_color_glyphs_) {
        // The renderer makes its texture now: all of it, so that no part of it is undefined.
        has_color_glyphs_ = true;
        color_.dirty = {0, kColorAtlasSize};
    }
    return stored;
}

} // namespace valdi_glass
