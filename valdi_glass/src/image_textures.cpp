#include "valdi_glass/image_textures.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>

namespace valdi_glass {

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

uint8_t srgb_encode_exact(float c) {
    const float s = c <= 0.0031308f ? c * 12.92f : 1.055f * std::pow(c, 1.0f / 2.4f) - 0.055f;
    return static_cast<uint8_t>(std::lround(s * 255.0f));
}

// The same without a power for every pixel, which is most of the time a large image takes: from a
// table, where the light at both ends of a step of it encodes alike, as it nearly always does.
class SrgbEncoder {
public:
    SrgbEncoder() {
        for (size_t i = 0; i < codes_.size(); ++i) codes_[i] = srgb_encode_exact(static_cast<float>(i) / kSteps);
    }
    uint8_t operator()(float linear) const {
        const float c = std::clamp(linear, 0.0f, 1.0f);
        const size_t step = std::min(static_cast<size_t>(c * kSteps), size_t(kSteps) - 1u);
        return codes_[step] == codes_[step + 1u] ? codes_[step] : srgb_encode_exact(c);
    }

private:
    static constexpr int kSteps = 1 << 14;
    std::array<uint8_t, kSteps + 1> codes_;
};

} // namespace

// Holds one row of the source's light at a time besides the result.
std::vector<uint8_t> reduced_image(const uint8_t* src, uint32_t w, uint32_t h, size_t row_bytes, uint32_t dst_w, uint32_t dst_h) {
    const std::array<float, 256>& decode = srgb_decode_table();
    static const SrgbEncoder srgb_encode;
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

namespace {

uint32_t halved(uint32_t side, uint32_t halvings) {
    return std::max(1u, (side + ((1u << halvings) >> 1u)) >> halvings);
}

} // namespace

const ImageTextures::Texture* ImageTextures::use(const ImageSource& image, float detail, uint32_t sprite_side, uint32_t& last_serial) {
    const uint32_t side = std::max(image.width, image.height);
    if (image.width == 0 || image.height == 0) return nullptr;
    uint32_t halvings = 0;
    while (halved(side, halvings) > kMaxSide) ++halvings;
    while (halvings < 16u && std::ldexp(kDetailSlack, -static_cast<int>(halvings) - 1) >= detail) ++halvings;

    const auto held = [&](uint32_t times) -> Texture* {
        for (Texture& t : textures_) {
            if (t.key == image.key && t.halvings == times) return &t;
        }
        return nullptr;
    };
    for (uint32_t times = halvings; halved(side, times) > sprite_side; ++times) {
        Texture* texture = held(times);
        // One that is a little more detailed than need be, from when the image was shown larger.
        if (!texture && times > 0 && std::ldexp(1.0f, 1 - static_cast<int>(times)) < kKeepDetail * detail) texture = held(times - 1);
        if (texture) {
            texture->last_used_frame = frame_;
            return texture;
        }
        const uint32_t w = halved(image.width, times), h = halved(image.height, times);
        if (!image.rgba || !make_room(size_t(w) * h * 4u)) continue;
        Texture made;
        made.id = ++last_serial;
        made.width = w;
        made.height = h;
        made.key = image.key;
        made.halvings = times;
        made.last_used_frame = frame_;
        if (times == 0) {
            made.pixels.resize(made.bytes());
            for (uint32_t y = 0; y < h; ++y) {
                std::memcpy(made.pixels.data() + size_t(y) * w * 4u, image.rgba + size_t(y) * image.row_bytes, size_t(w) * 4u);
            }
        } else {
            made.pixels = reduced_image(image.rgba, image.width, image.height, image.row_bytes, w, h);
        }
        textures_.push_back(std::move(made));
        return &textures_.back();
    }
    return nullptr;
}

// Lets go of what has gone unused for longest until `bytes` more fit. False, with everything still
// there, when what this frame uses does not leave that much.
bool ImageTextures::make_room(size_t bytes) {
    size_t in_use = 0;
    for (const Texture& t : textures_) {
        if (t.last_used_frame >= frame_) in_use += t.bytes();
    }
    if (in_use + bytes > max_bytes_) return false;
    for (size_t total = this->bytes(); total + bytes > max_bytes_;) {
        const auto oldest = std::min_element(textures_.begin(), textures_.end(), [](const Texture& a, const Texture& b) {
            return a.last_used_frame < b.last_used_frame;
        });
        total -= oldest->bytes();
        textures_.erase(oldest);
    }
    return true;
}

bool ImageTextures::holds(uint64_t key) const {
    return std::any_of(textures_.begin(), textures_.end(), [key](const Texture& t) { return t.key == key; });
}

bool ImageTextures::has_uploads() const {
    return std::any_of(textures_.begin(), textures_.end(), [](const Texture& t) { return !t.pixels.empty(); });
}

void ImageTextures::uploaded() {
    for (Texture& t : textures_) t.pixels = {};
}

size_t ImageTextures::bytes() const {
    size_t total = 0;
    for (const Texture& t : textures_) total += t.bytes();
    return total;
}

} // namespace valdi_glass
