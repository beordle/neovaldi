#include "valdi_glass/light_transport.hpp"

#include <algorithm>
#include <cmath>
#include <numbers>

namespace valdi_glass {

namespace {

constexpr float kPi = std::numbers::pi_v<float>;

Vec2 operator+(Vec2 a, Vec2 b) { return {a.x + b.x, a.y + b.y}; }
Vec2 operator-(Vec2 a, Vec2 b) { return {a.x - b.x, a.y - b.y}; }
Vec2 operator*(Vec2 a, float s) { return {a.x * s, a.y * s}; }
float dot(Vec2 a, Vec2 b) { return a.x * b.x + a.y * b.y; }
float length(Vec2 a) { return std::sqrt(dot(a, a)); }
Vec2 unit(Vec2 a, Vec2 fallback) {
    const float l = length(a);
    return l > 1e-6f ? a * (1.0f / l) : fallback;
}
Vec4 scaled(Vec4 c, float s) { return {c.r * s, c.g * s, c.b * s, c.a * s}; }
float strongest(Vec4 c) { return std::max({c.r, c.g, c.b}); }

// ---- the outline, as shaders/valdi_glass.wgsl has it -----------------------------------------

constexpr float kFusion = 28.0f; // smin_cubic_grad's k in eval_glass_group

// The distance of sd_squircle_corner.
float box_distance(Vec2 p, Vec2 hs, float r_in, float n, bool corners_differ) {
    const float r = std::min(std::fabs(r_in), std::min(hs.x, hs.y));
    const Vec2 ap{std::fabs(p.x), std::fabs(p.y)};
    if (r < 1e-4f) return std::max(ap.x - hs.x, ap.y - hs.y);
    if (n <= 2.1f) {
        const Vec2 q{ap.x - hs.x + r, ap.y - hs.y + r};
        return std::hypot(std::max(q.x, 0.0f), std::max(q.y, 0.0f)) + std::min(std::max(q.x, q.y), 0.0f) - r;
    }
    const float r_ext = r * 1.5286649466f;
    const Vec2 q_ext{ap.x - hs.x + r_ext, ap.y - hs.y + r_ext};
    if (hs.x >= r_ext && hs.y >= r_ext && (q_ext.x <= 0.0f || q_ext.y <= 0.0f)) return std::max(ap.x - hs.x, ap.y - hs.y);
    const float per = std::max(r * 0.5286650062f, 1e-4f);
    Vec2 lack{(r_ext - hs.x) / per, (r_ext - hs.y) / per};
    if (corners_differ) lack.x = lack.y = std::max(lack.x, lack.y) * 4.0f;
    const Vec2 ct{std::clamp(lack.x, 0.0f, 1.0f), std::clamp(lack.y, 0.0f, 1.0f)};
    const float r_blend = r_ext + (r - r_ext) * std::max(ct.x, ct.y);
    const Vec2 q_edge{ap.x - hs.x + r_blend, ap.y - hs.y + r_blend};
    const Vec2 u{std::max(0.0f, q_ext.x / r_ext), std::max(0.0f, q_ext.y / r_ext)};
    const float u_len = length(u);
    const float u_max = std::max(u.x, u.y);
    const float t = u_max == 0.0f ? 0.0f : std::clamp(std::min(u.x, u.y) / u_max, 0.0f, 1.0f);
    const float poly = (((-0.9260540009f * t + 3.1560099125f) * t - 3.6412200928f) * t + 1.2680300474f) * t + 0.2685309947f;
    const float d_super = (u_len + 1.0f) - 1.0f / (1.0f - t * t * std::clamp(u_len, 0.0f, 1.0f) * poly);
    const float d_circ = std::hypot(std::max(0.0f, u.x * 1.5286649466f - 0.5286650062f),
                                    std::max(0.0f, u.y * 1.5286649466f - 0.5286650062f)) * 0.6541655660f + 0.3458344340f;
    const float dx = d_super + (d_circ - d_super) * ct.x;
    const float dy = d_super + (d_circ - d_super) * ct.y;
    const float w = u.y > u.x ? 1.0f - 0.5f * t : 0.5f * t;
    return std::min(std::max(q_edge.x, q_edge.y), 0.0f) + (dx + (dy - dx) * w - 1.0f) * r_ext;
}

// smin_cubic_grad's distance.
float fused(float a, float b, float k) {
    const float h = std::max(k - std::fabs(a - b), 0.0f) / k;
    return std::min(a, b) - h * h * h * k * (1.0f / 6.0f);
}

// ---- tracing ---------------------------------------------------------------------------------

constexpr float kFaintest = 0.012f;     // of what a ray starts with; what is weaker is let go
constexpr int kMostBounces = 48;
constexpr size_t kMostSegments = 900;   // of one source
constexpr int kMostSteps = 220;         // of one straight piece
constexpr float kLeastStep = 0.8f;      // pt; no glass is thinner
constexpr float kPieceOfWideningBeam = 48.0f;
constexpr float kDrawnWavelength = 9.0f; // pt; the real one could not be seen to tunnel
constexpr float kTunnelReach = 12.0f;

struct Ray {
    Vec2 at;
    Vec2 dir;
    bool inside;
    Vec4 light;
    float path;   // optical, from the source
    float travelled; // geometric
    int bounces;
};

bool within(Vec2 p, const Rect& r) { return p.x >= r.x && p.y >= r.y && p.x <= r.x + r.w && p.y <= r.y + r.h; }

class Tracer {
public:
    Tracer(const LightSource& source, const GlassOutline& glasses, Rect region) : _source(source), _glasses(glasses), _region(region) {}

    void trace(Ray first, float index) {
        _index = index;
        const float faintest = strongest(first.light) * kFaintest;
        std::vector<Ray> open{first};
        while (!open.empty() && segments.size() < kMostSegments) {
            const Ray ray = open.back();
            open.pop_back();
            follow(ray, faintest, open);
        }
    }

    std::vector<LightSegment> segments;

private:
    // Goes to the next surface; whether there is one, and how far it is.
    std::pair<bool, float> next_surface(const Ray& ray) const {
        const float side = ray.inside ? -1.0f : 1.0f;
        float t = 0.0f;
        float step = 0.0f;
        for (int i = 0; i < kMostSteps; ++i) {
            const Vec2 p = ray.at + ray.dir * t;
            const float d = _glasses.distance(p) * side;
            if (d < 0.0f && i > 0) {
                float out = t, in = std::max(0.0f, t - step);
                for (int k = 0; k < 14; ++k) {
                    const float mid = (in + out) * 0.5f;
                    (_glasses.distance(ray.at + ray.dir * mid) * side < 0.0f ? out : in) = mid;
                }
                return {true, in};
            }
            if (!within(p, _region)) return {false, t};
            step = std::max(d * 0.95f, kLeastStep);
            t += step;
        }
        return {false, t};
    }

    void follow(const Ray& ray, float faintest, std::vector<Ray>& open) {
        const float n = ray.inside ? _index : 1.0f;
        const auto [hit, far] = next_surface(ray);
        const float lost = ray.inside ? _source.absorption : 0.0f;
        light_up(ray, far, n, lost);
        if (!hit || ray.path + far * n >= _source.reach || ray.bounces >= kMostBounces) return;

        const Vec2 at = ray.at + ray.dir * far;
        const Vec4 light = scaled(ray.light, std::exp(-lost * far));
        const Vec2 outward = _glasses.normal(at);
        const Vec2 against = ray.inside ? outward * -1.0f : outward;
        const Refraction r = refract(ray.dir, against, n, ray.inside ? 1.0f : _index);
        const auto go = [&](Vec2 from, Vec2 dir, bool inside, float share) {
            const Vec4 rest = scaled(light, share);
            if (strongest(rest) < faintest) return;
            open.push_back({from, dir, inside, rest, ray.path + far * n, ray.travelled + far, ray.bounces + 1});
        };
        constexpr float kClear = 0.06f;
        float reflected = r.reflected;
        if (!r.total) {
            go(at - against * kClear, r.through, !ray.inside, 1.0f - r.reflected);
        } else if (ray.inside) {
            for (float gap = 1.0f; gap <= kTunnelReach; gap += 1.0f) {
                if (_glasses.distance(at + outward * gap) < 0.0f) {
                    const float crossed = tunnelled(gap - 0.5f, -dot(ray.dir, against), _index, kDrawnWavelength);
                    go(at + outward * (gap + kClear), ray.dir, true, crossed);
                    reflected = 1.0f - crossed;
                    break;
                }
            }
        }
        go(at + against * kClear, reflect(ray.dir, against), ray.inside, reflected);
    }

    // Keeps the part of a straight piece the pulse is on.
    void light_up(const Ray& ray, float far, float n, float lost) {
        const float front = _source.reach;
        const float back = _source.length > 0.0f ? front - _source.length : 0.0f;
        const float t0 = std::clamp((back - ray.path) / n, 0.0f, far);
        const float t1 = std::clamp((front - ray.path) / n, 0.0f, far);
        if (t1 - t0 < 0.01f) return;
        const int pieces = _source.rayleigh > 0.0f ? static_cast<int>(std::ceil((t1 - t0) / kPieceOfWideningBeam)) : 1;
        const auto light_at = [&](float t) {
            // A pulse is brightest at its front and has a tail, straight along the path, so that
            // the colour the beam runs to between two ends is exact.
            const float pulse = _source.length > 0.0f ? std::clamp((ray.path + t * n - back) / _source.length, 0.0f, 1.0f) : 1.0f;
            return scaled(ray.light, pulse * std::exp(-lost * t));
        };
        for (int i = 0; i < pieces && segments.size() < kMostSegments; ++i) {
            const float a = t0 + (t1 - t0) * static_cast<float>(i) / static_cast<float>(pieces);
            const float b = t0 + (t1 - t0) * static_cast<float>(i + 1) / static_cast<float>(pieces);
            const float widening = beam_widening(ray.travelled + (a + b) * 0.5f, _source.rayleigh);
            // The same energy over a wider line.
            segments.push_back({ray.at + ray.dir * a, ray.at + ray.dir * b, scaled(light_at(a), 1.0f / widening), scaled(light_at(b), 1.0f / widening), widening});
        }
    }

    const LightSource& _source;
    const GlassOutline& _glasses;
    const Rect _region;
    float _index = 1.5f;
};

float lobe(float x, float mean, float below, float above) {
    const float t = (x - mean) / (x < mean ? below : above);
    return std::exp(-0.5f * t * t);
}

struct Xyz {
    float x = 0.0f, y = 0.0f, z = 0.0f;
};

// The CIE 1931 observer as sums of Gaussian lobes (Wyman, Sloan and Shirley, JCGT 2013). `nm` in nanometres.
Xyz observer(float nm) {
    return {1.056f * lobe(nm, 599.8f, 37.9f, 31.0f) + 0.362f * lobe(nm, 442.0f, 16.0f, 26.7f) - 0.065f * lobe(nm, 501.1f, 20.4f, 26.2f),
            0.821f * lobe(nm, 568.8f, 46.9f, 40.5f) + 0.286f * lobe(nm, 530.9f, 16.3f, 31.1f),
            1.217f * lobe(nm, 437.0f, 11.8f, 36.0f) + 0.681f * lobe(nm, 459.0f, 26.0f, 13.8f)};
}

Vec4 linear_srgb(Xyz c) {
    return {3.2406f * c.x - 1.5372f * c.y - 0.4986f * c.z, -0.9689f * c.x + 1.8758f * c.y + 0.0415f * c.z,
            0.0557f * c.x - 0.2040f * c.y + 1.0570f * c.z, 0.0f};
}

// What the eye makes of a body at `kelvin`: Planck's law through the observer.
Xyz glow_of(float kelvin) {
    constexpr float kStep = 10.0f;
    constexpr float kSecondRadiation = 1.4387769e7f; // hc/k in nm·K
    Xyz sum;
    for (float nm = 390.0f; nm <= 730.0f; nm += kStep) {
        const float x = nm / 560.0f;
        const float radiance = 1.0f / (x * x * x * x * x * std::expm1(kSecondRadiation / (nm * kelvin)));
        const Xyz o = observer(nm);
        sum.x += radiance * o.x;
        sum.y += radiance * o.y;
        sum.z += radiance * o.z;
    }
    return sum;
}

struct Band {
    float wavelength;
    Vec4 share;
};

// White cut into `count` wavelengths whose colours add up to white again.
std::vector<Band> bands_of(uint32_t count) {
    if (count <= 1) return {{kSodiumLine, {1, 1, 1, 1}}};
    std::vector<Band> bands;
    Vec4 sum{0, 0, 0, 0};
    for (uint32_t i = 0; i < count; ++i) {
        const float wavelength = 0.42f + 0.25f * (static_cast<float>(i) + 0.5f) / static_cast<float>(count);
        Vec4 c = wavelength_color(wavelength);
        c = {std::max(c.r, 0.0f), std::max(c.g, 0.0f), std::max(c.b, 0.0f), 1.0f};
        bands.push_back({wavelength, c});
        sum.r += c.r; sum.g += c.g; sum.b += c.b; sum.a += c.a;
    }
    for (Band& band : bands) {
        band.share = {band.share.r / std::max(sum.r, 1e-6f), band.share.g / std::max(sum.g, 1e-6f), band.share.b / std::max(sum.b, 1e-6f), band.share.a / sum.a};
    }
    return bands;
}

} // namespace

Refraction refract(Vec2 d, Vec2 n, float from, float to) {
    const float eta = from / to;
    const float cos_i = std::clamp(-dot(d, n), 0.0f, 1.0f);
    const float k = 1.0f - eta * eta * (1.0f - cos_i * cos_i);
    if (k <= 0.0f) return {true, {}, 1.0f};
    const float cos_t = std::sqrt(k);
    const float rs = (from * cos_i - to * cos_t) / (from * cos_i + to * cos_t);
    const float rp = (to * cos_i - from * cos_t) / (to * cos_i + from * cos_t);
    return {false, unit(d * eta + n * (eta * cos_i - cos_t), d), (rs * rs + rp * rp) * 0.5f};
}

Vec2 reflect(Vec2 d, Vec2 n) { return unit(d - n * (2.0f * dot(d, n)), d); }

float tunnelled(float gap, float cos_incidence, float index, float wavelength) {
    const float sin2 = 1.0f - cos_incidence * cos_incidence;
    const float kappa = 2.0f * kPi / wavelength * std::sqrt(std::max(index * index * sin2 - 1.0f, 0.0f));
    return std::exp(-2.0f * kappa * std::max(gap, 0.0f));
}

float cauchy_index(float index, float dispersion, float wavelength) {
    return index + dispersion * (1.0f / (wavelength * wavelength) - 1.0f / (kSodiumLine * kSodiumLine));
}

float beam_widening(float z, float rayleigh) {
    return rayleigh > 0.0f ? std::sqrt(1.0f + (z / rayleigh) * (z / rayleigh)) : 1.0f;
}

Vec4 wavelength_color(float wavelength) { return linear_srgb(observer(wavelength * 1000.0f)); }

Vec4 blackbody_color(float kelvin) {
    const Vec4 c = linear_srgb(glow_of(std::max(kelvin, 500.0f)));
    const float most = std::max(strongest(c), 1e-30f);
    return {std::max(c.r / most, 0.0f), std::max(c.g / most, 0.0f), std::max(c.b / most, 0.0f), 1.0f};
}

float blackbody_brightness(float kelvin) {
    static const float hottest = glow_of(kHottest).y;
    // The cube root of lightness: a thing an eighth as bright looks half as bright.
    return kelvin < 500.0f ? 0.0f : std::cbrt(glow_of(kelvin).y / hottest);
}

float cooled(float kelvin, float seconds) {
    constexpr float k3 = 5.4e-10f; // a white-hot edge is a dull red after a second
    return std::pow(1.0f / (kelvin * kelvin * kelvin) + k3 * std::max(seconds, 0.0f), -1.0f / 3.0f);
}

GlassOutline::GlassOutline(std::span<const GlassInstance> glasses) {
    uint32_t group = 0;
    for (const GlassInstance& g : glasses) {
        if ((g.is_nested & kGlassNestedBit) != 0u || g.w < 0.5f || g.h < 0.5f) continue;
        const float sx = 1.0f + std::clamp(std::fabs(g.vel_x) * 0.00016f - std::fabs(g.vel_y) * 0.00008f, -0.055f, 0.065f);
        if (g.merge_group == 0 || g.merge_group != group || _shapes.empty()) {
            if (!_shapes.empty()) _group_ends.push_back(_shapes.size());
            group = g.merge_group;
        }
        _shapes.push_back({{g.x + g.w * 0.5f, g.y + g.h * 0.5f}, {g.w * 0.5f * sx, g.h * 0.5f / sx}, g.radius, g.corners, std::max(g.squircle_n, 2.0f)});
    }
    if (!_shapes.empty()) _group_ends.push_back(_shapes.size());
}

float GlassOutline::distance(Vec2 p) const {
    float nearest = 1e6f;
    size_t i = 0;
    for (const size_t end : _group_ends) {
        float body = 1e6f;
        for (const size_t first = i; i < end; ++i) {
            const Shape& s = _shapes[i];
            const Vec2 q = p - s.center;
            // Too far to matter to the group, which is where the shader stops too.
            if (i > first && std::max(std::fabs(q.x) - s.half.x, std::fabs(q.y) - s.half.y) >= body + kFusion) continue;
            const Corners corners = [&] { Corners c(s.radius); c.shrink = s.corners; return c; }();
            const int corner = q.y >= 0.0f ? (q.x >= 0.0f ? 2 : 3) : (q.x >= 0.0f ? 1 : 0);
            const float d = box_distance(q, s.half, s.corners == 0u ? s.radius : corners.at(corner), s.squircle_n, s.corners != 0u);
            body = i == first ? d : fused(body, d, kFusion);
        }
        nearest = std::min(nearest, body);
    }
    return nearest;
}

Vec2 GlassOutline::normal(Vec2 p) const {
    constexpr float h = 0.35f;
    return unit({distance({p.x + h, p.y}) - distance({p.x - h, p.y}), distance({p.x, p.y + h}) - distance({p.x, p.y - h})}, {0.0f, -1.0f});
}

std::vector<LightSegment> trace_light(const LightSource& source, const GlassOutline& glasses, Rect region) {
    Tracer tracer(source, glasses, region);
    const uint32_t rays = std::max(source.rays, 1u);
    const auto place = [&](uint32_t i) { return rays == 1 ? 0.0f : (static_cast<float>(i) + 0.5f) / static_cast<float>(rays) * 2.0f - 1.0f; };
    // The rays share the light as the profile of a laser does: e^(-2u²) across the beam.
    float all = 0.0f;
    for (uint32_t i = 0; i < rays; ++i) all += std::exp(-2.0f * place(i) * place(i));
    const std::vector<Band> bands = bands_of(source.bands);
    for (uint32_t i = 0; i < rays; ++i) {
        const float u = place(i);
        const float angle = source.angle + u * source.spread * 0.5f;
        const Vec2 across{-std::sin(source.angle), std::cos(source.angle)};
        const Vec2 at = source.at + across * (u * source.aperture * 0.5f);
        const float share = source.power * std::exp(-2.0f * u * u) / all;
        const bool inside = glasses.distance(at) < 0.0f;
        for (const Band& band : bands) {
            const Vec4 light{source.color.r * band.share.r * share, source.color.g * band.share.g * share,
                             source.color.b * band.share.b * share, source.color.a * band.share.a * share};
            tracer.trace({at, {std::cos(angle), std::sin(angle)}, inside, light, 0.0f, 0.0f, 0},
                         cauchy_index(source.index, source.dispersion, band.wavelength));
        }
    }
    return std::move(tracer.segments);
}

void push_light(GlassScene& scene, std::span<const LightSegment> segments, float waist, uint32_t clip_id) {
    for (const LightSegment& s : segments) {
        const Vec2 along = s.to - s.from;
        const Vec2 middle = (s.from + s.to) * 0.5f;
        QuadInstance q{};
        set_quad_mode(q, QuadMode::Beam);
        q.w = length(along);
        q.h = 0.0f;
        q.x = middle.x - q.w * 0.5f;
        q.y = middle.y;
        q.rotation = std::atan2(along.y, along.x);
        q.edge_width = waist * s.widening * 6.0f; // the shader's core is a twelfth of it, half of the waist
        q.squircle_n = 2.0f;
        q.fill_r = s.start.r; q.fill_g = s.start.g; q.fill_b = s.start.b; q.fill_a = s.start.a;
        q.fill2_r = s.end.r; q.fill2_g = s.end.g; q.fill2_b = s.end.b; q.fill2_a = s.end.a;
        q.clip_id = clip_id;
        scene.push_quad(q);
    }
}

} // namespace valdi_glass
