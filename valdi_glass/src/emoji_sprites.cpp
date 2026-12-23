#include "valdi_glass/emoji_sprites.hpp"

#include <algorithm>
#include <cmath>

namespace valdi_glass {

namespace {

// Keys of the atlas's entry cache that nothing else uses: glyph keys start with a typeface id,
// vector paths set bit 63 and images bit 62 alone.
constexpr uint64_t kEmojiAtlasKeySpace = 3ULL << 61;

bool is_usable(const EmojiBitmap& bitmap) {
    return bitmap.width > 0 && bitmap.height > 0 && bitmap.width <= kMaxEmojiBitmapSide &&
           bitmap.height <= kMaxEmojiBitmapSide &&
           bitmap.rgba.size() == static_cast<size_t>(bitmap.width) * static_cast<size_t>(bitmap.height) * 4u &&
           std::isfinite(bitmap.advance) && bitmap.advance > 0.0f && std::isfinite(bitmap.left) &&
           std::isfinite(bitmap.top);
}

} // namespace

void bleed_emoji_edges(EmojiBitmap& bitmap) {
    const int w = bitmap.width;
    const int h = bitmap.height;
    if (w <= 0 || h <= 0 || bitmap.rgba.size() != static_cast<size_t>(w) * static_cast<size_t>(h) * 4u) {
        return;
    }
    // Read from a copy of the alpha, so that colour does not travel further than one pixel.
    std::vector<uint8_t> alpha(static_cast<size_t>(w) * static_cast<size_t>(h));
    for (size_t i = 0; i < alpha.size(); ++i) {
        alpha[i] = bitmap.rgba[i * 4 + 3];
    }
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            const size_t i = static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x);
            if (alpha[i] != 0) {
                continue;
            }
            uint32_t r = 0, g = 0, b = 0, weight = 0;
            for (int dy = -1; dy <= 1; ++dy) {
                for (int dx = -1; dx <= 1; ++dx) {
                    const int nx = x + dx, ny = y + dy;
                    if (nx < 0 || ny < 0 || nx >= w || ny >= h) {
                        continue;
                    }
                    const size_t n = static_cast<size_t>(ny) * static_cast<size_t>(w) + static_cast<size_t>(nx);
                    const uint32_t a = alpha[n];
                    r += bitmap.rgba[n * 4] * a;
                    g += bitmap.rgba[n * 4 + 1] * a;
                    b += bitmap.rgba[n * 4 + 2] * a;
                    weight += a;
                }
            }
            if (weight != 0) {
                bitmap.rgba[i * 4] = static_cast<uint8_t>(r / weight);
                bitmap.rgba[i * 4 + 1] = static_cast<uint8_t>(g / weight);
                bitmap.rgba[i * 4 + 2] = static_cast<uint8_t>(b / weight);
            }
        }
    }
}

void EmojiSprites::set_rasterizer(EmojiRasterizer* rasterizer) {
    std::lock_guard<std::mutex> lock(mutex_);
    rasterizer_ = rasterizer;
}

void EmojiSprites::begin_frame() {
    std::lock_guard<std::mutex> lock(mutex_);
    ++frame_;
    wants_frame_ = false;
}

bool EmojiSprites::wants_frame() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return wants_frame_;
}

uint64_t EmojiSprites::rasterize_count() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return rasterize_count_;
}

size_t EmojiSprites::cluster_count() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return clusters_.size();
}

size_t EmojiSprites::bitmap_bytes() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return bitmap_bytes_;
}

EmojiMetrics EmojiSprites::scaled_metrics(const Picture& picture, float scale) {
    EmojiMetrics metrics;
    metrics.advance = picture.bitmap.advance * scale;
    metrics.left = picture.bitmap.left * scale;
    metrics.top = picture.bitmap.top * scale;
    metrics.width = static_cast<float>(picture.bitmap.width) * scale;
    metrics.height = static_cast<float>(picture.bitmap.height) * scale;
    return metrics;
}

EmojiSprites::Picture* EmojiSprites::rasterize(Cluster& cluster, std::string_view utf8_cluster, uint32_t pixel_size) {
    EmojiBitmap bitmap;
    ++rasterize_count_;
    if (!rasterizer_->rasterize_emoji(utf8_cluster, static_cast<float>(pixel_size), bitmap) || !is_usable(bitmap)) {
        return nullptr;
    }
    bleed_emoji_edges(bitmap);

    if (cluster.pictures.size() >= kMaxSizesPerCluster) {
        auto oldest = std::min_element(
            cluster.pictures.begin(), cluster.pictures.end(), [](const Picture& a, const Picture& b) {
                return a.last_used_frame < b.last_used_frame;
            });
        bitmap_bytes_ -= oldest->bitmap.rgba.size();
        cluster.pictures.erase(oldest);
    }
    bitmap_bytes_ += bitmap.rgba.size();
    auto& picture = cluster.pictures.emplace_back();
    picture.pixel_size = pixel_size;
    picture.bitmap = std::move(bitmap);
    picture.last_used_frame = frame_;
    return &picture;
}

// Drops the clusters used longest ago until the cache is within its bounds. `keep`, the one
// being asked for, stays; so does everything used this frame, which a frame's sprites point at.
void EmojiSprites::evict(const Cluster* keep) {
    while (clusters_.size() > kMaxClusters || bitmap_bytes_ > kMaxBitmapBytes) {
        auto oldest = clusters_.end();
        for (auto it = clusters_.begin(); it != clusters_.end(); ++it) {
            if (&it->second == keep || it->second.last_used_frame >= frame_) {
                continue;
            }
            if (oldest == clusters_.end() || it->second.last_used_frame < oldest->second.last_used_frame) {
                oldest = it;
            }
        }
        if (oldest == clusters_.end()) {
            return;
        }
        for (const auto& picture : oldest->second.pictures) {
            bitmap_bytes_ -= picture.bitmap.rgba.size();
        }
        clusters_.erase(oldest);
    }
}

EmojiSprites::Resolved EmojiSprites::resolve(std::string_view utf8_cluster, float pixel_size) {
    if (rasterizer_ == nullptr || utf8_cluster.empty() || !std::isfinite(pixel_size) || pixel_size <= 0.0f) {
        return {};
    }
    const uint32_t size = static_cast<uint32_t>(
        std::clamp(std::lround(pixel_size), static_cast<long>(kMinPixelSize), static_cast<long>(kMaxPixelSize)));

    Cluster& cluster = clusters_.try_emplace(std::string(utf8_cluster)).first->second;
    cluster.last_used_frame = frame_;
    if (cluster.cannot) {
        return {};
    }

    Picture* exact = nullptr;
    Picture* nearest = nullptr;
    for (auto& picture : cluster.pictures) {
        if (picture.pixel_size == size) {
            exact = &picture;
            break;
        }
        const auto distance = [size](const Picture& p) {
            return p.pixel_size > size ? p.pixel_size - size : size - p.pixel_size;
        };
        if (nearest == nullptr || distance(picture) < distance(*nearest)) {
            nearest = &picture;
        }
    }

    bool stand_in = false;
    const bool failed_before =
        std::find(cluster.failed_sizes.begin(), cluster.failed_sizes.end(), size) != cluster.failed_sizes.end();
    if (exact == nullptr && !failed_before) {
        bool allowed = true;
        if (nearest != nullptr) {
            // Another size of a cluster that has pictures: drawn only if sizes are not coming
            // one after the other.
            if (frame_ - cluster.burst_start_frame > kSizeBurstFrames) {
                cluster.burst_start_frame = frame_;
                cluster.burst = 0;
            }
            allowed = cluster.burst < kSizeBurst;
            if (allowed) {
                ++cluster.burst;
            }
            stand_in = !allowed;
        }
        if (allowed) {
            // Adding a picture may move or drop the others, `nearest` among them.
            const uint32_t nearest_size = nearest != nullptr ? nearest->pixel_size : 0;
            exact = rasterize(cluster, utf8_cluster, size);
            nearest = nullptr;
            if (exact == nullptr) {
                for (auto& picture : cluster.pictures) {
                    if (picture.pixel_size == nearest_size) {
                        nearest = &picture;
                    }
                }
                if (nearest != nullptr && cluster.failed_sizes.size() < kMaxSizesPerCluster) {
                    cluster.failed_sizes.push_back(size);
                }
            }
            evict(&cluster);
        }
    }

    Picture* picture = exact != nullptr ? exact : nearest;
    if (picture == nullptr) {
        // The platform has no picture of it at any size. Remembered, so it is not asked again.
        cluster.cannot = true;
        return {};
    }
    picture->last_used_frame = frame_;
    // The scale is that of the size asked for, not of its rounding, so that a size between two
    // whole pixels is as wide as the text around it expects.
    return {picture, pixel_size / static_cast<float>(picture->pixel_size), stand_in};
}

std::optional<EmojiMetrics> EmojiSprites::measure(std::string_view utf8_cluster, float pixel_size) {
    std::lock_guard<std::mutex> lock(mutex_);
    const Resolved resolved = resolve(utf8_cluster, pixel_size);
    if (resolved.picture == nullptr) {
        return std::nullopt;
    }
    return scaled_metrics(*resolved.picture, resolved.scale);
}

std::optional<EmojiSprite> EmojiSprites::sprite(std::string_view utf8_cluster, float pixel_size, TextAtlas& atlas) {
    std::lock_guard<std::mutex> lock(mutex_);
    const Resolved resolved = resolve(utf8_cluster, pixel_size);
    if (resolved.picture == nullptr) {
        return std::nullopt;
    }
    Picture& picture = *resolved.picture;
    if (resolved.stand_in) {
        wants_frame_ = true;
    }
    if (picture.atlas_epoch != atlas.reset_epoch()) {
        // Not in the atlas, or the atlas was reset since: put the kept picture in.
        const auto* entry = atlas.insert_rgba_sprite(kEmojiAtlasKeySpace | next_atlas_key_++,
                                                     picture.bitmap.width,
                                                     picture.bitmap.height,
                                                     picture.bitmap.rgba.data(),
                                                     static_cast<size_t>(picture.bitmap.width) * 4u);
        if (entry == nullptr) {
            return std::nullopt;
        }
        picture.atlas_epoch = atlas.reset_epoch();
        picture.atlas_x = entry->atlas_x;
        picture.atlas_y = entry->atlas_y;
    }
    EmojiSprite sprite;
    sprite.atlas_x = picture.atlas_x;
    sprite.atlas_y = picture.atlas_y;
    sprite.atlas_width = static_cast<uint16_t>(picture.bitmap.width);
    sprite.atlas_height = static_cast<uint16_t>(picture.bitmap.height);
    sprite.metrics = scaled_metrics(picture, resolved.scale);
    return sprite;
}

void push_emoji_sprite(GlassScene& scene,
                       const EmojiSprite& sprite,
                       float pen_x_px,
                       float baseline_y_px,
                       float scale_factor,
                       float opacity,
                       uint32_t clip_id,
                       bool snap_to_pixels) {
    if (sprite.atlas_width == 0 || sprite.atlas_height == 0 || opacity <= 0.0f) {
        return;
    }
    const float inv_scale = 1.0f / std::max(scale_factor, 0.01f);
    const float inv_atlas = 1.0f / static_cast<float>(TextAtlas::kColorAtlasSize);
    float x_px = pen_x_px + sprite.metrics.left;
    float y_px = baseline_y_px - sprite.metrics.top;
    if (snap_to_pixels) {
        x_px = std::round(x_px);
        y_px = std::round(y_px);
    }
    PolySpriteInstance instance{};
    instance.x = x_px * inv_scale;
    instance.y = y_px * inv_scale;
    instance.w = sprite.metrics.width * inv_scale;
    instance.h = sprite.metrics.height * inv_scale;
    instance.u0 = static_cast<float>(sprite.atlas_x) * inv_atlas;
    instance.v0 = static_cast<float>(sprite.atlas_y) * inv_atlas;
    instance.u1 = static_cast<float>(sprite.atlas_x + sprite.atlas_width) * inv_atlas;
    instance.v1 = static_cast<float>(sprite.atlas_y + sprite.atlas_height) * inv_atlas;
    instance.opacity = opacity;
    instance.radius = 0.0f;
    instance.squircle_n = 4.0f;
    instance.clip_id = clip_id;
    scene.push_poly_sprite(instance, 0);
}

} // namespace valdi_glass
