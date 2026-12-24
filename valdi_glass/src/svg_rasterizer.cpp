#include "valdi_glass/svg_rasterizer.hpp"

#include <algorithm>
#include <array>
#include <cctype>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unordered_map>

namespace valdi_glass::svg {
namespace {

constexpr float kPi = 3.14159265358979323846f;
constexpr int kMaxDim = 2048;

struct Vec2 {
    float x = 0.0f;
    float y = 0.0f;
};

struct Matrix {
    float a = 1.0f, b = 0.0f;
    float c = 0.0f, d = 1.0f;
    float e = 0.0f, f = 0.0f;

    Vec2 map(Vec2 p) const { return {a * p.x + c * p.y + e, b * p.x + d * p.y + f}; }

    float scale_factor() const {
        float sx = std::hypot(a, b);
        float sy = std::hypot(c, d);
        return 0.5f * (sx + sy);
    }

    static Matrix multiply(const Matrix& m1, const Matrix& m2) {
        return {
            m1.a * m2.a + m1.c * m2.b,
            m1.b * m2.a + m1.d * m2.b,
            m1.a * m2.c + m1.c * m2.d,
            m1.b * m2.c + m1.d * m2.d,
            m1.a * m2.e + m1.c * m2.f + m1.e,
            m1.b * m2.e + m1.d * m2.f + m1.f,
        };
    }
};

struct Color {
    float r = 0.0f, g = 0.0f, b = 0.0f, a = 1.0f;
};

enum class PaintKind { None, Solid, Gradient };

struct Paint {
    PaintKind kind = PaintKind::None;
    Color color{};
    std::string grad_id;
};

enum class LineCap { Butt, Round, Square };
enum class LineJoin { Miter, Round, Bevel };
enum class FillRule { NonZero, EvenOdd };

struct Style {
    Paint fill{PaintKind::Solid, {0.0f, 0.0f, 0.0f, 1.0f}, {}};
    Paint stroke{PaintKind::None, {0.0f, 0.0f, 0.0f, 1.0f}, {}};
    Color current_color{0.0f, 0.0f, 0.0f, 1.0f};
    float stroke_width = 1.0f;
    LineCap line_cap = LineCap::Butt;
    LineJoin line_join = LineJoin::Miter;
    float miter_limit = 4.0f;
    FillRule fill_rule = FillRule::NonZero;
    float opacity = 1.0f;
    float fill_opacity = 1.0f;
    float stroke_opacity = 1.0f;
    Matrix transform{};
};

struct GradientStop {
    float offset = 0.0f;
    Color color{0.0f, 0.0f, 0.0f, 1.0f};
};

struct Gradient {
    bool is_radial = false;
    bool user_space = false;
    float x1 = 0.0f, y1 = 0.0f, x2 = 1.0f, y2 = 0.0f;
    float cx = 0.5f, cy = 0.5f, r = 0.5f;
    std::vector<GradientStop> stops;
};

struct Subpath {
    std::vector<Vec2> pts;
    bool closed = false;
};

// ---------------- String & Number Helpers ----------------

std::string_view trim(std::string_view sv) {
    while (!sv.empty() && std::isspace(static_cast<unsigned char>(sv.front()))) sv.remove_prefix(1);
    while (!sv.empty() && std::isspace(static_cast<unsigned char>(sv.back()))) sv.remove_suffix(1);
    return sv;
}

bool iequals(std::string_view a, std::string_view b) {
    if (a.size() != b.size()) return false;
    for (size_t i = 0; i < a.size(); ++i) {
        if (std::tolower(static_cast<unsigned char>(a[i])) != std::tolower(static_cast<unsigned char>(b[i]))) {
            return false;
        }
    }
    return true;
}

bool parse_float(std::string_view sv, float& out, bool* is_percent = nullptr) {
    sv = trim(sv);
    if (sv.empty()) return false;
    if (is_percent) *is_percent = false;
    std::string tmp(sv);
    char* end = nullptr;
    float v = std::strtof(tmp.c_str(), &end);
    if (end == tmp.c_str() || !std::isfinite(v)) return false;
    if (end && *end == '%') {
        if (is_percent) *is_percent = true;
        v *= 0.01f;
    }
    out = v;
    return true;
}

int hex_digit(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

bool parse_color(std::string_view sv, const Color& current_color, Color& out) {
    sv = trim(sv);
    if (sv.empty()) return false;
    if (iequals(sv, "currentColor")) {
        out = current_color;
        return true;
    }
    if (iequals(sv, "transparent")) {
        out = {0.0f, 0.0f, 0.0f, 0.0f};
        return true;
    }
    if (sv[0] == '#') {
        sv.remove_prefix(1);
        if (sv.size() == 3 || sv.size() == 4) {
            int r = hex_digit(sv[0]);
            int g = hex_digit(sv[1]);
            int b = hex_digit(sv[2]);
            int a = sv.size() == 4 ? hex_digit(sv[3]) : 15;
            if (r < 0 || g < 0 || b < 0 || a < 0) return false;
            out = {r / 15.0f, g / 15.0f, b / 15.0f, a / 15.0f};
            return true;
        }
        if (sv.size() == 6 || sv.size() == 8) {
            auto byte_at = [&](size_t idx) -> int {
                int hi = hex_digit(sv[idx]);
                int lo = hex_digit(sv[idx + 1]);
                return (hi < 0 || lo < 0) ? -1 : ((hi << 4) | lo);
            };
            int r = byte_at(0), g = byte_at(2), b = byte_at(4);
            int a = sv.size() == 8 ? byte_at(6) : 255;
            if (r < 0 || g < 0 || b < 0 || a < 0) return false;
            out = {r / 255.0f, g / 255.0f, b / 255.0f, a / 255.0f};
            return true;
        }
        return false;
    }
    if ((sv.size() > 4 && (iequals(sv.substr(0, 4), "rgb(") || iequals(sv.substr(0, 5), "rgba("))) &&
        sv.back() == ')') {
        size_t lp = sv.find('(');
        std::string_view inner = sv.substr(lp + 1, sv.size() - lp - 2);
        float vals[4] = {0.0f, 0.0f, 0.0f, 1.0f};
        bool pct[4] = {false, false, false, false};
        int count = 0;
        size_t pos = 0;
        while (pos < inner.size() && count < 4) {
            while (pos < inner.size() && (inner[pos] == ' ' || inner[pos] == ',' || inner[pos] == '/')) ++pos;
            size_t start = pos;
            while (pos < inner.size() && inner[pos] != ',' && inner[pos] != ' ' && inner[pos] != '/') ++pos;
            if (pos > start) {
                if (parse_float(inner.substr(start, pos - start), vals[count], &pct[count])) {
                    ++count;
                }
            }
        }
        if (count >= 3) {
            for (int i = 0; i < 3; ++i) {
                if (!pct[i]) vals[i] /= 255.0f;
                vals[i] = std::clamp(vals[i], 0.0f, 1.0f);
            }
            out = {vals[0], vals[1], vals[2], std::clamp(vals[3], 0.0f, 1.0f)};
            return true;
        }
        return false;
    }

    struct NamedColor {
        const char* name;
        uint32_t rgb;
    };
    static constexpr NamedColor kNamed[] = {
        {"black", 0x000000},   {"white", 0xFFFFFF},  {"red", 0xFF0000},     {"green", 0x008000},
        {"blue", 0x0000FF},    {"yellow", 0xFFFF00}, {"cyan", 0x00FFFF},    {"magenta", 0xFF00FF},
        {"gray", 0x808080},    {"grey", 0x808080},   {"silver", 0xC0C0C0},  {"orange", 0xFFA500},
        {"purple", 0x800080},  {"pink", 0xFFC0CB},   {"navy", 0x000080},    {"teal", 0x008080},
        {"lime", 0x00FF00},    {"maroon", 0x800000}, {"olive", 0x808000},   {"aqua", 0x00FFFF},
        {"fuchsia", 0xFF00FF}, {"indigo", 0x4B0082}, {"violet", 0xEE82EE},  {"gold", 0xFFD700},
    };
    for (const auto& nc : kNamed) {
        if (iequals(sv, nc.name)) {
            out = {((nc.rgb >> 16) & 0xFF) / 255.0f,
                   ((nc.rgb >> 8) & 0xFF) / 255.0f,
                   (nc.rgb & 0xFF) / 255.0f,
                   1.0f};
            return true;
        }
    }
    return false;
}

bool parse_paint(std::string_view sv, const Color& current_color, Paint& out) {
    sv = trim(sv);
    if (sv.empty()) return false;
    if (iequals(sv, "none")) {
        out.kind = PaintKind::None;
        return true;
    }
    if (sv.size() > 5 && iequals(sv.substr(0, 4), "url(")) {
        size_t hash = sv.find('#');
        size_t rp = sv.find(')', hash == std::string_view::npos ? 4 : hash);
        if (hash != std::string_view::npos && rp != std::string_view::npos && rp > hash + 1) {
            std::string_view id = trim(sv.substr(hash + 1, rp - hash - 1));
            if (!id.empty() && (id.back() == '\'' || id.back() == '"')) id.remove_suffix(1);
            out.kind = PaintKind::Gradient;
            out.grad_id = std::string(id);
            return true;
        }
        return false;
    }
    Color c{};
    if (parse_color(sv, current_color, c)) {
        out.kind = PaintKind::Solid;
        out.color = c;
        return true;
    }
    return false;
}

Matrix parse_transform(std::string_view sv) {
    Matrix res{};
    size_t i = 0;
    while (i < sv.size()) {
        while (i < sv.size() && (std::isspace(static_cast<unsigned char>(sv[i])) || sv[i] == ',')) ++i;
        size_t name_start = i;
        while (i < sv.size() && std::isalpha(static_cast<unsigned char>(sv[i]))) ++i;
        std::string_view name = sv.substr(name_start, i - name_start);
        while (i < sv.size() && std::isspace(static_cast<unsigned char>(sv[i]))) ++i;
        if (i >= sv.size() || sv[i] != '(') break;
        ++i;
        size_t args_start = i;
        while (i < sv.size() && sv[i] != ')') ++i;
        std::string_view args = sv.substr(args_start, i - args_start);
        if (i < sv.size()) ++i;

        float nums[6] = {};
        int n = 0;
        const char* p = args.data();
        const char* end = p + args.size();
        while (p < end && n < 6) {
            while (p < end && (std::isspace(static_cast<unsigned char>(*p)) || *p == ',')) ++p;
            if (p >= end) break;
            char* next = nullptr;
            float v = std::strtof(p, &next);
            if (next == p) break;
            nums[n++] = v;
            p = next;
        }

        Matrix m{};
        if (iequals(name, "translate") && n >= 1) {
            m.e = nums[0];
            m.f = (n >= 2) ? nums[1] : 0.0f;
        } else if (iequals(name, "scale") && n >= 1) {
            m.a = nums[0];
            m.d = (n >= 2) ? nums[1] : nums[0];
        } else if (iequals(name, "rotate") && n >= 1) {
            float rad = nums[0] * kPi / 180.0f;
            float cs = std::cos(rad), sn = std::sin(rad);
            if (n >= 3) {
                Matrix t1{1, 0, 0, 1, nums[1], nums[2]};
                Matrix r{cs, sn, -sn, cs, 0, 0};
                Matrix t2{1, 0, 0, 1, -nums[1], -nums[2]};
                m = Matrix::multiply(Matrix::multiply(t1, r), t2);
            } else {
                m = {cs, sn, -sn, cs, 0, 0};
            }
        } else if (iequals(name, "matrix") && n == 6) {
            m = {nums[0], nums[1], nums[2], nums[3], nums[4], nums[5]};
        }
        res = Matrix::multiply(res, m);
    }
    return res;
}

// ---------------- Path Flattening ----------------

void flatten_quad(Vec2 p0, Vec2 p1, Vec2 p2, std::vector<Vec2>& out, float tol_sq, int depth = 0) {
    Vec2 mid{(p0.x + p2.x) * 0.5f, (p0.y + p2.y) * 0.5f};
    float dx = p1.x - mid.x;
    float dy = p1.y - mid.y;
    if (depth >= 8 || dx * dx + dy * dy <= tol_sq) {
        out.push_back(p2);
        return;
    }
    Vec2 q0{(p0.x + p1.x) * 0.5f, (p0.y + p1.y) * 0.5f};
    Vec2 q1{(p1.x + p2.x) * 0.5f, (p1.y + p2.y) * 0.5f};
    Vec2 m{(q0.x + q1.x) * 0.5f, (q0.y + q1.y) * 0.5f};
    flatten_quad(p0, q0, m, out, tol_sq, depth + 1);
    flatten_quad(m, q1, p2, out, tol_sq, depth + 1);
}

void flatten_cubic(Vec2 p0, Vec2 p1, Vec2 p2, Vec2 p3, std::vector<Vec2>& out, float tol_sq, int depth = 0) {
    float dx = p3.x - p0.x;
    float dy = p3.y - p0.y;
    float d2 = std::fabs((p1.x - p3.x) * dy - (p1.y - p3.y) * dx);
    float d3 = std::fabs((p2.x - p3.x) * dy - (p2.y - p3.y) * dx);
    float len_sq = dx * dx + dy * dy;
    float err_sq = (d2 + d3) * (d2 + d3);
    if (depth >= 8 || (len_sq > 1e-6f ? (err_sq <= tol_sq * len_sq) : (err_sq <= tol_sq))) {
        out.push_back(p3);
        return;
    }
    Vec2 p01{(p0.x + p1.x) * 0.5f, (p0.y + p1.y) * 0.5f};
    Vec2 p12{(p1.x + p2.x) * 0.5f, (p1.y + p2.y) * 0.5f};
    Vec2 p23{(p2.x + p3.x) * 0.5f, (p2.y + p3.y) * 0.5f};
    Vec2 p012{(p01.x + p12.x) * 0.5f, (p01.y + p12.y) * 0.5f};
    Vec2 p123{(p12.x + p23.x) * 0.5f, (p12.y + p23.y) * 0.5f};
    Vec2 m{(p012.x + p123.x) * 0.5f, (p012.y + p123.y) * 0.5f};
    flatten_cubic(p0, p01, p012, m, out, tol_sq, depth + 1);
    flatten_cubic(m, p123, p23, p3, out, tol_sq, depth + 1);
}

// W3C SVG 1.1 F.6.5 endpoint-to-center elliptical arc conversion.
void flatten_arc(Vec2 p0,
                 float rx,
                 float ry,
                 float x_axis_rot_deg,
                 bool large_arc,
                 bool sweep,
                 Vec2 p1,
                 std::vector<Vec2>& out) {
    if (std::fabs(p0.x - p1.x) < 1e-5f && std::fabs(p0.y - p1.y) < 1e-5f) return;
    rx = std::fabs(rx);
    ry = std::fabs(ry);
    if (rx < 1e-5f || ry < 1e-5f) {
        out.push_back(p1);
        return;
    }
    float phi = x_axis_rot_deg * kPi / 180.0f;
    float cos_phi = std::cos(phi);
    float sin_phi = std::sin(phi);

    float dx2 = (p0.x - p1.x) * 0.5f;
    float dy2 = (p0.y - p1.y) * 0.5f;
    float x1p = cos_phi * dx2 + sin_phi * dy2;
    float y1p = -sin_phi * dx2 + cos_phi * dy2;

    float rx2 = rx * rx;
    float ry2 = ry * ry;
    float x1p2 = x1p * x1p;
    float y1p2 = y1p * y1p;

    float lambda = x1p2 / rx2 + y1p2 / ry2;
    if (lambda > 1.0f) {
        float s = std::sqrt(lambda);
        rx *= s;
        ry *= s;
        rx2 = rx * rx;
        ry2 = ry * ry;
    }

    float num = std::max(0.0f, rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2);
    float den = rx2 * y1p2 + ry2 * x1p2;
    float coef = (den > 1e-10f) ? std::sqrt(num / den) : 0.0f;
    if (large_arc == sweep) coef = -coef;

    float cxp = coef * (rx * y1p / ry);
    float cyp = coef * (-ry * x1p / rx);

    float cx = cos_phi * cxp - sin_phi * cyp + (p0.x + p1.x) * 0.5f;
    float cy = sin_phi * cxp + cos_phi * cyp + (p0.y + p1.y) * 0.5f;

    auto angle_between = [](float ux, float uy, float vx, float vy) -> float {
        float dot = ux * vx + uy * vy;
        float len = std::sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy));
        float c = (len > 1e-10f) ? std::clamp(dot / len, -1.0f, 1.0f) : 1.0f;
        float ang = std::acos(c);
        return (ux * vy - uy * vx < 0.0f) ? -ang : ang;
    };

    float ux = (x1p - cxp) / rx;
    float uy = (y1p - cyp) / ry;
    float vx = (-x1p - cxp) / rx;
    float vy = (-y1p - cyp) / ry;

    float theta1 = angle_between(1.0f, 0.0f, ux, uy);
    float dtheta = angle_between(ux, uy, vx, vy);
    if (!sweep && dtheta > 0.0f) dtheta -= 2.0f * kPi;
    if (sweep && dtheta < 0.0f) dtheta += 2.0f * kPi;

    int segs = std::max(4, static_cast<int>(std::ceil(std::fabs(dtheta) / (kPi / 12.0f))));
    for (int i = 1; i <= segs; ++i) {
        float t = theta1 + dtheta * (static_cast<float>(i) / static_cast<float>(segs));
        float ct = std::cos(t);
        float st = std::sin(t);
        float px = cx + cos_phi * rx * ct - sin_phi * ry * st;
        float py = cy + sin_phi * rx * ct + cos_phi * ry * st;
        out.push_back({px, py});
    }
}

struct PathScanner {
    const char* p;
    const char* end;

    void skip_ws() {
        while (p < end && (std::isspace(static_cast<unsigned char>(*p)) || *p == ',')) ++p;
    }

    bool has_number() {
        skip_ws();
        if (p >= end) return false;
        char c = *p;
        return (c >= '0' && c <= '9') || c == '-' || c == '+' || c == '.';
    }

    bool next_float(float& out) {
        skip_ws();
        if (p >= end) return false;
        char* next = nullptr;
        float v = std::strtof(p, &next);
        if (next == p) return false;
        p = next;
        out = v;
        return true;
    }

    bool next_flag(bool& out) {
        skip_ws();
        if (p >= end) return false;
        if (*p == '0' || *p == '1') {
            out = (*p == '1');
            ++p;
            return true;
        }
        return false;
    }
};

std::vector<Subpath> parse_path_d(std::string_view d, float tol_sq) {
    std::vector<Subpath> paths;
    PathScanner sc{d.data(), d.data() + d.size()};

    Vec2 cur{0, 0};
    Vec2 start{0, 0};
    Vec2 last_ctrl{0, 0};
    char last_cmd = 0;
    char cmd = 0;

    auto ensure_subpath = [&]() -> Subpath& {
        if (paths.empty() || paths.back().closed) {
            paths.push_back(Subpath{{cur}, false});
        }
        return paths.back();
    };

    while (sc.p < sc.end) {
        sc.skip_ws();
        if (sc.p >= sc.end) break;
        if (std::isalpha(static_cast<unsigned char>(*sc.p))) {
            cmd = *sc.p++;
        } else if (cmd == 0) {
            break;
        } else if (cmd == 'M') {
            cmd = 'L';
        } else if (cmd == 'm') {
            cmd = 'l';
        }

        const bool rel = std::islower(static_cast<unsigned char>(cmd)) != 0;
        const char ucmd = static_cast<char>(std::toupper(static_cast<unsigned char>(cmd)));

        if (ucmd == 'M') {
            float x = 0, y = 0;
            if (!sc.next_float(x) || !sc.next_float(y)) break;
            cur = rel ? Vec2{cur.x + x, cur.y + y} : Vec2{x, y};
            start = cur;
            paths.push_back(Subpath{{cur}, false});
            last_ctrl = cur;
            last_cmd = cmd;
        } else if (ucmd == 'L') {
            float x = 0, y = 0;
            if (!sc.next_float(x) || !sc.next_float(y)) break;
            cur = rel ? Vec2{cur.x + x, cur.y + y} : Vec2{x, y};
            ensure_subpath().pts.push_back(cur);
            last_ctrl = cur;
            last_cmd = cmd;
        } else if (ucmd == 'H') {
            float x = 0;
            if (!sc.next_float(x)) break;
            cur.x = rel ? (cur.x + x) : x;
            ensure_subpath().pts.push_back(cur);
            last_ctrl = cur;
            last_cmd = cmd;
        } else if (ucmd == 'V') {
            float y = 0;
            if (!sc.next_float(y)) break;
            cur.y = rel ? (cur.y + y) : y;
            ensure_subpath().pts.push_back(cur);
            last_ctrl = cur;
            last_cmd = cmd;
        } else if (ucmd == 'C') {
            float x1, y1, x2, y2, x, y;
            if (!sc.next_float(x1) || !sc.next_float(y1) || !sc.next_float(x2) || !sc.next_float(y2) ||
                !sc.next_float(x) || !sc.next_float(y)) {
                break;
            }
            Vec2 c1 = rel ? Vec2{cur.x + x1, cur.y + y1} : Vec2{x1, y1};
            Vec2 c2 = rel ? Vec2{cur.x + x2, cur.y + y2} : Vec2{x2, y2};
            Vec2 p = rel ? Vec2{cur.x + x, cur.y + y} : Vec2{x, y};
            flatten_cubic(cur, c1, c2, p, ensure_subpath().pts, tol_sq);
            last_ctrl = c2;
            cur = p;
            last_cmd = cmd;
        } else if (ucmd == 'S') {
            float x2, y2, x, y;
            if (!sc.next_float(x2) || !sc.next_float(y2) || !sc.next_float(x) || !sc.next_float(y)) break;
            char lu = static_cast<char>(std::toupper(static_cast<unsigned char>(last_cmd)));
            Vec2 c1 = (lu == 'C' || lu == 'S') ? Vec2{2 * cur.x - last_ctrl.x, 2 * cur.y - last_ctrl.y} : cur;
            Vec2 c2 = rel ? Vec2{cur.x + x2, cur.y + y2} : Vec2{x2, y2};
            Vec2 p = rel ? Vec2{cur.x + x, cur.y + y} : Vec2{x, y};
            flatten_cubic(cur, c1, c2, p, ensure_subpath().pts, tol_sq);
            last_ctrl = c2;
            cur = p;
            last_cmd = cmd;
        } else if (ucmd == 'Q') {
            float x1, y1, x, y;
            if (!sc.next_float(x1) || !sc.next_float(y1) || !sc.next_float(x) || !sc.next_float(y)) break;
            Vec2 c1 = rel ? Vec2{cur.x + x1, cur.y + y1} : Vec2{x1, y1};
            Vec2 p = rel ? Vec2{cur.x + x, cur.y + y} : Vec2{x, y};
            flatten_quad(cur, c1, p, ensure_subpath().pts, tol_sq);
            last_ctrl = c1;
            cur = p;
            last_cmd = cmd;
        } else if (ucmd == 'T') {
            float x, y;
            if (!sc.next_float(x) || !sc.next_float(y)) break;
            char lu = static_cast<char>(std::toupper(static_cast<unsigned char>(last_cmd)));
            Vec2 c1 = (lu == 'Q' || lu == 'T') ? Vec2{2 * cur.x - last_ctrl.x, 2 * cur.y - last_ctrl.y} : cur;
            Vec2 p = rel ? Vec2{cur.x + x, cur.y + y} : Vec2{x, y};
            flatten_quad(cur, c1, p, ensure_subpath().pts, tol_sq);
            last_ctrl = c1;
            cur = p;
            last_cmd = cmd;
        } else if (ucmd == 'A') {
            float rx, ry, rot, x, y;
            bool large_arc = false, sweep = false;
            if (!sc.next_float(rx) || !sc.next_float(ry) || !sc.next_float(rot) || !sc.next_flag(large_arc) ||
                !sc.next_flag(sweep) || !sc.next_float(x) || !sc.next_float(y)) {
                break;
            }
            Vec2 p = rel ? Vec2{cur.x + x, cur.y + y} : Vec2{x, y};
            flatten_arc(cur, rx, ry, rot, large_arc, sweep, p, ensure_subpath().pts);
            cur = p;
            last_ctrl = cur;
            last_cmd = cmd;
        } else if (ucmd == 'Z') {
            if (!paths.empty()) {
                paths.back().closed = true;
            }
            cur = start;
            last_ctrl = cur;
            last_cmd = cmd;
            cmd = 0;
        } else {
            break;
        }
    }
    return paths;
}

// ---------------- Stroke Polygon Expander ----------------

void add_arc_pts(std::vector<Vec2>& poly, Vec2 center, float radius, float a0, float a1, bool ccw) {
    float da = a1 - a0;
    if (ccw) {
        while (da < 0.0f) da += 2.0f * kPi;
        if (da > 2.0f * kPi - 1e-4f) da -= 2.0f * kPi;
    } else {
        while (da > 0.0f) da -= 2.0f * kPi;
        if (da < -2.0f * kPi + 1e-4f) da += 2.0f * kPi;
    }
    int steps = std::max(2, static_cast<int>(std::ceil(std::fabs(da) / (kPi / 6.0f))));
    for (int i = 1; i < steps; ++i) {
        float a = a0 + da * (static_cast<float>(i) / static_cast<float>(steps));
        poly.push_back({center.x + std::cos(a) * radius, center.y + std::sin(a) * radius});
    }
}

void emit_join(std::vector<Vec2>& side,
               Vec2 p,
               Vec2 n0,
               Vec2 n1,
               float hw,
               LineJoin join,
               float miter_limit,
               bool ccw_outer) {
    float cross = n0.x * n1.y - n0.y * n1.x;
    bool is_outer = ccw_outer ? (cross > 1e-4f) : (cross < -1e-4f);
    Vec2 p0{p.x + n0.x * hw, p.y + n0.y * hw};
    Vec2 p1{p.x + n1.x * hw, p.y + n1.y * hw};
    if (!is_outer) {
        side.push_back(p0);
        side.push_back(p1);
        return;
    }
    if (join == LineJoin::Round) {
        side.push_back(p0);
        add_arc_pts(side, p, hw, std::atan2(n0.y, n0.x), std::atan2(n1.y, n1.x), ccw_outer);
        side.push_back(p1);
    } else if (join == LineJoin::Miter) {
        float dot = std::clamp(n0.x * n1.x + n0.y * n1.y, -1.0f, 1.0f);
        float denom = 1.0f + dot;
        if (denom > 1e-4f) {
            float miter_len = hw * std::sqrt(2.0f / denom);
            if (miter_len <= miter_limit * hw) {
                float mx = (n0.x + n1.x) / denom;
                float my = (n0.y + n1.y) / denom;
                side.push_back({p.x + mx * hw, p.y + my * hw});
                return;
            }
        }
        side.push_back(p0);
        side.push_back(p1);
    } else {
        side.push_back(p0);
        side.push_back(p1);
    }
}

std::vector<Subpath> stroke_to_polygons(const std::vector<Subpath>& paths,
                                        float half_w,
                                        LineCap cap,
                                        LineJoin join,
                                        float miter_limit) {
    std::vector<Subpath> out;
    if (half_w <= 1e-4f) return out;

    for (const auto& sp : paths) {
        // Deduplicate consecutive identical points.
        std::vector<Vec2> pts;
        pts.reserve(sp.pts.size());
        for (const auto& pt : sp.pts) {
            if (pts.empty() || std::hypot(pt.x - pts.back().x, pt.y - pts.back().y) > 1e-3f) {
                pts.push_back(pt);
            }
        }
        bool closed = sp.closed;
        if (closed && pts.size() > 1 && std::hypot(pts.front().x - pts.back().x, pts.front().y - pts.back().y) < 1e-3f) {
            pts.pop_back();
        }
        if (pts.empty()) continue;
        if (pts.size() == 1) {
            if (cap == LineCap::Round) {
                Subpath dot;
                dot.closed = true;
                for (int i = 0; i < 16; ++i) {
                    float a = 2.0f * kPi * i / 16.0f;
                    dot.pts.push_back({pts[0].x + std::cos(a) * half_w, pts[0].y + std::sin(a) * half_w});
                }
                out.push_back(std::move(dot));
            }
            continue;
        }

        const size_t n = pts.size();
        const size_t seg_count = closed ? n : (n - 1);
        std::vector<Vec2> normals(seg_count);
        for (size_t i = 0; i < seg_count; ++i) {
            Vec2 a = pts[i];
            Vec2 b = pts[(i + 1) % n];
            float dx = b.x - a.x;
            float dy = b.y - a.y;
            float len = std::hypot(dx, dy);
            normals[i] = (len > 1e-6f) ? Vec2{-dy / len, dx / len} : Vec2{0, 1};
        }

        if (closed) {
            Subpath left_loop, right_loop;
            left_loop.closed = true;
            right_loop.closed = true;
            for (size_t i = 0; i < n; ++i) {
                Vec2 n_prev = normals[(i + seg_count - 1) % seg_count];
                Vec2 n_curr = normals[i];
                emit_join(left_loop.pts, pts[i], n_prev, n_curr, half_w, join, miter_limit, true);
                emit_join(right_loop.pts,
                          pts[i],
                          {-n_prev.x, -n_prev.y},
                          {-n_curr.x, -n_curr.y},
                          half_w,
                          join,
                          miter_limit,
                          false);
            }
            std::reverse(right_loop.pts.begin(), right_loop.pts.end());
            out.push_back(std::move(left_loop));
            out.push_back(std::move(right_loop));
        } else {
            std::vector<Vec2> left_side;
            std::vector<Vec2> right_side;
            left_side.push_back({pts[0].x + normals[0].x * half_w, pts[0].y + normals[0].y * half_w});
            right_side.push_back({pts[0].x - normals[0].x * half_w, pts[0].y - normals[0].y * half_w});

            for (size_t i = 1; i + 1 < n; ++i) {
                emit_join(left_side, pts[i], normals[i - 1], normals[i], half_w, join, miter_limit, true);
                emit_join(right_side,
                          pts[i],
                          {-normals[i - 1].x, -normals[i - 1].y},
                          {-normals[i].x, -normals[i].y},
                          half_w,
                          join,
                          miter_limit,
                          false);
            }

            left_side.push_back({pts.back().x + normals.back().x * half_w, pts.back().y + normals.back().y * half_w});
            right_side.push_back({pts.back().x - normals.back().x * half_w, pts.back().y - normals.back().y * half_w});

            Subpath poly;
            poly.closed = true;
            poly.pts = std::move(left_side);

            // End cap at pts.back()
            Vec2 end_n = normals.back();
            Vec2 end_t{end_n.y, -end_n.x};
            if (cap == LineCap::Round) {
                add_arc_pts(poly.pts,
                            pts.back(),
                            half_w,
                            std::atan2(end_n.y, end_n.x),
                            std::atan2(-end_n.y, -end_n.x),
                            false);
            } else if (cap == LineCap::Square) {
                poly.pts.push_back({pts.back().x + (end_n.x + end_t.x) * half_w,
                                    pts.back().y + (end_n.y + end_t.y) * half_w});
                poly.pts.push_back({pts.back().x + (-end_n.x + end_t.x) * half_w,
                                    pts.back().y + (-end_n.y + end_t.y) * half_w});
            }

            for (auto it = right_side.rbegin(); it != right_side.rend(); ++it) {
                poly.pts.push_back(*it);
            }

            // Start cap at pts.front()
            Vec2 start_n = normals.front();
            Vec2 start_t{-start_n.y, start_n.x};
            if (cap == LineCap::Round) {
                add_arc_pts(poly.pts,
                            pts.front(),
                            half_w,
                            std::atan2(-start_n.y, -start_n.x),
                            std::atan2(start_n.y, start_n.x),
                            false);
            } else if (cap == LineCap::Square) {
                poly.pts.push_back({pts.front().x + (-start_n.x + start_t.x) * half_w,
                                    pts.front().y + (-start_n.y + start_t.y) * half_w});
                poly.pts.push_back({pts.front().x + (start_n.x + start_t.x) * half_w,
                                    pts.front().y + (start_n.y + start_t.y) * half_w});
            }

            out.push_back(std::move(poly));
        }
    }
    return out;
}

// ---------------- 4x4 SSAA Scanline Rasterizer ----------------

struct Edge {
    float x0, y0, x1, y1;
    int dir; // +1 downward, -1 upward
};

Color eval_gradient(const Gradient& g, float px, float py, float min_x, float min_y, float max_x, float max_y) {
    if (g.stops.empty()) return {0, 0, 0, 0};
    if (g.stops.size() == 1) return g.stops[0].color;

    float t = 0.0f;
    float ux = px, uy = py;
    if (!g.user_space) {
        float bw = std::max(1e-4f, max_x - min_x);
        float bh = std::max(1e-4f, max_y - min_y);
        ux = (px - min_x) / bw;
        uy = (py - min_y) / bh;
    }

    if (g.is_radial) {
        float dx = ux - g.cx;
        float dy = uy - g.cy;
        t = (g.r > 1e-5f) ? (std::hypot(dx, dy) / g.r) : 0.0f;
    } else {
        float dx = g.x2 - g.x1;
        float dy = g.y2 - g.y1;
        float len2 = dx * dx + dy * dy;
        t = (len2 > 1e-6f) ? (((ux - g.x1) * dx + (uy - g.y1) * dy) / len2) : 0.0f;
    }
    t = std::clamp(t, 0.0f, 1.0f);

    if (t <= g.stops.front().offset) return g.stops.front().color;
    if (t >= g.stops.back().offset) return g.stops.back().color;
    for (size_t i = 0; i + 1 < g.stops.size(); ++i) {
        const auto& s0 = g.stops[i];
        const auto& s1 = g.stops[i + 1];
        if (t >= s0.offset && t <= s1.offset) {
            float span = std::max(1e-5f, s1.offset - s0.offset);
            float f = (t - s0.offset) / span;
            return {
                s0.color.r + (s1.color.r - s0.color.r) * f,
                s0.color.g + (s1.color.g - s0.color.g) * f,
                s0.color.b + (s1.color.b - s0.color.b) * f,
                s0.color.a + (s1.color.a - s0.color.a) * f,
            };
        }
    }
    return g.stops.back().color;
}

void rasterize_polygons(const std::vector<Subpath>& polys,
                        FillRule rule,
                        const Paint& paint,
                        float alpha_mul,
                        const std::unordered_map<std::string, Gradient>& grads,
                        int width,
                        int height,
                        std::vector<float>& fb) {
    if (paint.kind == PaintKind::None || alpha_mul <= 1e-4f) return;

    const Gradient* grad = nullptr;
    if (paint.kind == PaintKind::Gradient) {
        auto it = grads.find(paint.grad_id);
        if (it == grads.end()) return;
        grad = &it->second;
    }

    std::vector<Edge> edges;
    float min_x = static_cast<float>(width), min_y = static_cast<float>(height);
    float max_x = 0.0f, max_y = 0.0f;

    for (const auto& sp : polys) {
        if (sp.pts.size() < 2) continue;
        const size_t n = sp.pts.size();
        for (size_t i = 0; i < n; ++i) {
            Vec2 a = sp.pts[i];
            Vec2 b = sp.pts[(i + 1) % n];
            min_x = std::min(min_x, a.x);
            min_y = std::min(min_y, a.y);
            max_x = std::max(max_x, a.x);
            max_y = std::max(max_y, a.y);
            if (std::fabs(a.y - b.y) < 1e-5f) continue;
            if (a.y < b.y) {
                edges.push_back({a.x, a.y, b.x, b.y, 1});
            } else {
                edges.push_back({b.x, b.y, a.x, a.y, -1});
            }
        }
    }
    if (edges.empty()) return;

    int y_start = std::max(0, static_cast<int>(std::floor(min_y)));
    int y_end = std::min(height - 1, static_cast<int>(std::ceil(max_y)));
    int x_start = std::max(0, static_cast<int>(std::floor(min_x)));
    int x_end = std::min(width - 1, static_cast<int>(std::ceil(max_x)));
    if (y_start > y_end || x_start > x_end) return;

    constexpr int kSub = 4;
    const int row_len = x_end - x_start + 1;
    std::vector<uint8_t> cov(static_cast<size_t>(row_len), 0);
    std::vector<std::pair<float, int>> xings;
    xings.reserve(32);

    for (int y = y_start; y <= y_end; ++y) {
        std::fill(cov.begin(), cov.end(), 0);

        for (int sy = 0; sy < kSub; ++sy) {
            float sample_y = static_cast<float>(y) + (static_cast<float>(sy) + 0.5f) / static_cast<float>(kSub);
            xings.clear();
            for (const auto& e : edges) {
                if (sample_y >= e.y0 && sample_y < e.y1) {
                    float x = e.x0 + (sample_y - e.y0) * (e.x1 - e.x0) / (e.y1 - e.y0);
                    xings.emplace_back(x, e.dir);
                }
            }
            if (xings.size() < 2) continue;
            std::sort(xings.begin(), xings.end(), [](const auto& a, const auto& b) { return a.first < b.first; });

            int winding = 0;
            for (size_t i = 0; i + 1 < xings.size(); ++i) {
                winding += xings[i].second;
                bool inside = (rule == FillRule::EvenOdd) ? ((winding & 1) != 0) : (winding != 0);
                if (!inside) continue;

                float xa = xings[i].first;
                float xb = xings[i + 1].first;
                if (xb <= static_cast<float>(x_start) || xa >= static_cast<float>(x_end + 1)) continue;

                int ix0 = std::max(x_start, static_cast<int>(std::floor(xa)));
                int ix1 = std::min(x_end, static_cast<int>(std::floor(xb)));
                for (int x = ix0; x <= ix1; ++x) {
                    uint8_t c = 0;
                    for (int sx = 0; sx < kSub; ++sx) {
                        float sample_x = static_cast<float>(x) + (static_cast<float>(sx) + 0.5f) / static_cast<float>(kSub);
                        if (sample_x >= xa && sample_x < xb) ++c;
                    }
                    cov[static_cast<size_t>(x - x_start)] += c;
                }
            }
        }

        for (int x = x_start; x <= x_end; ++x) {
            uint8_t c = cov[static_cast<size_t>(x - x_start)];
            if (c == 0) continue;
            float coverage = static_cast<float>(c) / static_cast<float>(kSub * kSub);
            Color col = grad ? eval_gradient(*grad, static_cast<float>(x) + 0.5f, static_cast<float>(y) + 0.5f,
                                             min_x, min_y, max_x, max_y)
                             : paint.color;
            float sa = std::clamp(col.a * alpha_mul * coverage, 0.0f, 1.0f);
            if (sa <= 1e-5f) continue;

            float* dst = &fb[static_cast<size_t>(y * width + x) * 4u];
            float inv = 1.0f - sa;
            dst[0] = col.r * sa + dst[0] * inv;
            dst[1] = col.g * sa + dst[1] * inv;
            dst[2] = col.b * sa + dst[2] * inv;
            dst[3] = sa + dst[3] * inv;
        }
    }
}

// ---------------- Lightweight XML Tag Parser ----------------

struct XmlAttr {
    std::string_view name;
    std::string_view value;
};

struct XmlToken {
    enum Kind { Open, Close, SelfClose, End } kind = End;
    std::string_view tag;
    std::vector<XmlAttr> attrs;

    std::string_view attr(std::string_view key) const {
        for (const auto& a : attrs) {
            if (a.name == key) return a.value;
        }
        return {};
    }
};

struct XmlScanner {
    const char* p;
    const char* end;

    XmlToken next() {
        XmlToken tok;
        while (p < end) {
            while (p < end && *p != '<') ++p;
            if (p >= end) break;
            ++p; // skip '<'
            if (p >= end) break;

            // Skip comments, processing instructions, DOCTYPE
            if (*p == '?') {
                while (p + 1 < end && !(p[0] == '?' && p[1] == '>')) ++p;
                p = std::min(end, p + 2);
                continue;
            }
            if (*p == '!') {
                if (p + 2 < end && p[1] == '-' && p[2] == '-') {
                    p += 3;
                    while (p + 2 < end && !(p[0] == '-' && p[1] == '-' && p[2] == '>')) ++p;
                    p = std::min(end, p + 3);
                } else {
                    while (p < end && *p != '>') ++p;
                    if (p < end) ++p;
                }
                continue;
            }

            if (*p == '/') {
                ++p;
                const char* ts = p;
                while (p < end && *p != '>' && !std::isspace(static_cast<unsigned char>(*p))) ++p;
                tok.kind = XmlToken::Close;
                tok.tag = std::string_view(ts, static_cast<size_t>(p - ts));
                while (p < end && *p != '>') ++p;
                if (p < end) ++p;
                return tok;
            }

            const char* ts = p;
            while (p < end && *p != '>' && *p != '/' && !std::isspace(static_cast<unsigned char>(*p))) ++p;
            tok.tag = std::string_view(ts, static_cast<size_t>(p - ts));
            tok.kind = XmlToken::Open;

            while (p < end) {
                while (p < end && std::isspace(static_cast<unsigned char>(*p))) ++p;
                if (p >= end) break;
                if (*p == '>') {
                    ++p;
                    break;
                }
                if (*p == '/' && p + 1 < end && p[1] == '>') {
                    tok.kind = XmlToken::SelfClose;
                    p += 2;
                    break;
                }
                const char* ks = p;
                while (p < end && *p != '=' && *p != '>' && *p != '/' && !std::isspace(static_cast<unsigned char>(*p))) {
                    ++p;
                }
                std::string_view key(ks, static_cast<size_t>(p - ks));
                while (p < end && std::isspace(static_cast<unsigned char>(*p))) ++p;
                std::string_view val;
                if (p < end && *p == '=') {
                    ++p;
                    while (p < end && std::isspace(static_cast<unsigned char>(*p))) ++p;
                    if (p < end && (*p == '"' || *p == '\'')) {
                        char q = *p++;
                        const char* vs = p;
                        while (p < end && *p != q) ++p;
                        val = std::string_view(vs, static_cast<size_t>(p - vs));
                        if (p < end) ++p;
                    } else {
                        const char* vs = p;
                        while (p < end && *p != '>' && !std::isspace(static_cast<unsigned char>(*p))) ++p;
                        val = std::string_view(vs, static_cast<size_t>(p - vs));
                    }
                }
                if (!key.empty()) tok.attrs.push_back({key, val});
            }
            return tok;
        }
        tok.kind = XmlToken::End;
        return tok;
    }
};

void apply_style_prop(Style& st, std::string_view key, std::string_view val) {
    key = trim(key);
    val = trim(val);
    if (key == "color") {
        parse_color(val, st.current_color, st.current_color);
    } else if (key == "fill") {
        parse_paint(val, st.current_color, st.fill);
    } else if (key == "stroke") {
        parse_paint(val, st.current_color, st.stroke);
    } else if (key == "stroke-width") {
        float w = 0;
        if (parse_float(val, w)) st.stroke_width = std::max(0.0f, w);
    } else if (key == "stroke-linecap") {
        if (val == "round") st.line_cap = LineCap::Round;
        else if (val == "square") st.line_cap = LineCap::Square;
        else st.line_cap = LineCap::Butt;
    } else if (key == "stroke-linejoin") {
        if (val == "round") st.line_join = LineJoin::Round;
        else if (val == "bevel") st.line_join = LineJoin::Bevel;
        else st.line_join = LineJoin::Miter;
    } else if (key == "stroke-miterlimit") {
        float m = 4.0f;
        if (parse_float(val, m)) st.miter_limit = std::max(1.0f, m);
    } else if (key == "fill-rule") {
        st.fill_rule = (val == "evenodd") ? FillRule::EvenOdd : FillRule::NonZero;
    } else if (key == "opacity") {
        float o = 1.0f;
        if (parse_float(val, o)) st.opacity *= std::clamp(o, 0.0f, 1.0f);
    } else if (key == "fill-opacity") {
        float o = 1.0f;
        if (parse_float(val, o)) st.fill_opacity = std::clamp(o, 0.0f, 1.0f);
    } else if (key == "stroke-opacity") {
        float o = 1.0f;
        if (parse_float(val, o)) st.stroke_opacity = std::clamp(o, 0.0f, 1.0f);
    } else if (key == "transform") {
        st.transform = Matrix::multiply(st.transform, parse_transform(val));
    }
}

void apply_style_attrs(Style& st, const XmlToken& tok) {
    // Apply presentation attributes first, then inline style="..." (higher specificity).
    for (const auto& a : tok.attrs) {
        if (a.name != "style") apply_style_prop(st, a.name, a.value);
    }
    std::string_view inline_style = tok.attr("style");
    size_t pos = 0;
    while (pos < inline_style.size()) {
        size_t semi = inline_style.find(';', pos);
        if (semi == std::string_view::npos) semi = inline_style.size();
        std::string_view decl = inline_style.substr(pos, semi - pos);
        size_t colon = decl.find(':');
        if (colon != std::string_view::npos) {
            apply_style_prop(st, decl.substr(0, colon), decl.substr(colon + 1));
        }
        pos = semi + 1;
    }
}

std::vector<Subpath> make_ellipse_path(float cx, float cy, float rx, float ry) {
    if (rx <= 0.0f || ry <= 0.0f) return {};
    int segs = std::clamp(static_cast<int>(std::ceil(2.0f * kPi * std::max(rx, ry) * 1.5f)), 24, 96);
    Subpath sp;
    sp.closed = true;
    sp.pts.reserve(static_cast<size_t>(segs));
    for (int i = 0; i < segs; ++i) {
        float a = 2.0f * kPi * static_cast<float>(i) / static_cast<float>(segs);
        sp.pts.push_back({cx + std::cos(a) * rx, cy + std::sin(a) * ry});
    }
    return {std::move(sp)};
}

std::vector<Subpath> make_rect_path(float x, float y, float w, float h, float rx, float ry) {
    if (w <= 0.0f || h <= 0.0f) return {};
    if (rx <= 0.0f && ry <= 0.0f) {
        Subpath sp;
        sp.closed = true;
        sp.pts = {{x, y}, {x + w, y}, {x + w, y + h}, {x, y + h}};
        return {std::move(sp)};
    }
    if (rx <= 0.0f) rx = ry;
    if (ry <= 0.0f) ry = rx;
    rx = std::min(rx, w * 0.5f);
    ry = std::min(ry, h * 0.5f);

    Subpath sp;
    sp.closed = true;
    auto corner = [&](float cx, float cy, float a0, float a1) {
        constexpr int kSteps = 8;
        for (int i = 0; i <= kSteps; ++i) {
            float a = a0 + (a1 - a0) * (static_cast<float>(i) / static_cast<float>(kSteps));
            sp.pts.push_back({cx + std::cos(a) * rx, cy + std::sin(a) * ry});
        }
    };
    corner(x + w - rx, y + ry, -kPi * 0.5f, 0.0f);
    corner(x + w - rx, y + h - ry, 0.0f, kPi * 0.5f);
    corner(x + rx, y + h - ry, kPi * 0.5f, kPi);
    corner(x + rx, y + ry, kPi, kPi * 1.5f);
    return {std::move(sp)};
}

std::vector<Subpath> make_points_path(std::string_view pts_str, bool closed) {
    Subpath sp;
    sp.closed = closed;
    PathScanner sc{pts_str.data(), pts_str.data() + pts_str.size()};
    float x = 0, y = 0;
    while (sc.next_float(x) && sc.next_float(y)) {
        sp.pts.push_back({x, y});
    }
    if (sp.pts.size() < 2) return {};
    return {std::move(sp)};
}

struct SvgRootInfo {
    bool valid = false;
    float width = 0.0f;
    float height = 0.0f;
    bool has_viewbox = false;
    float vb_x = 0.0f, vb_y = 0.0f, vb_w = 0.0f, vb_h = 0.0f;
    bool stretch_aspect = false;
};

SvgRootInfo parse_svg_root(const XmlToken& tok) {
    SvgRootInfo info;
    if (tok.tag != "svg") return info;
    info.valid = true;

    bool pct = false;
    float w = 0.0f, h = 0.0f;
    if (parse_float(tok.attr("width"), w, &pct) && !pct && w > 0.0f) info.width = w;
    if (parse_float(tok.attr("height"), h, &pct) && !pct && h > 0.0f) info.height = h;

    std::string_view vb = tok.attr("viewBox");
    if (!vb.empty()) {
        PathScanner sc{vb.data(), vb.data() + vb.size()};
        if (sc.next_float(info.vb_x) && sc.next_float(info.vb_y) && sc.next_float(info.vb_w) &&
            sc.next_float(info.vb_h) && info.vb_w > 0.0f && info.vb_h > 0.0f) {
            info.has_viewbox = true;
        }
    }
    if (tok.attr("preserveAspectRatio") == "none") {
        info.stretch_aspect = true;
    }
    return info;
}

} // namespace

bool is_svg(std::string_view data) {
    size_t i = 0;
    while (i < data.size() && std::isspace(static_cast<unsigned char>(data[i]))) ++i;
    std::string_view rest = data.substr(i);
    return rest.rfind("<svg", 0) == 0 || rest.rfind("<?xml", 0) == 0;
}

std::pair<int, int> get_size(std::string_view data) {
    XmlScanner sc{data.data(), data.data() + data.size()};
    while (true) {
        XmlToken tok = sc.next();
        if (tok.kind == XmlToken::End) return {-1, -1};
        if (tok.kind == XmlToken::Open || tok.kind == XmlToken::SelfClose) {
            if (tok.tag != "svg") return {-1, -1};
            auto info = parse_svg_root(tok);
            return {static_cast<int>(std::ceil(info.width)), static_cast<int>(std::ceil(info.height))};
        }
    }
}

bool rasterize(std::string_view data,
               int preferred_width,
               int preferred_height,
               int& out_width,
               int& out_height,
               std::vector<uint8_t>& out_rgba) {
    XmlScanner sc{data.data(), data.data() + data.size()};
    XmlToken root_tok;
    while (true) {
        root_tok = sc.next();
        if (root_tok.kind == XmlToken::End) return false;
        if (root_tok.kind == XmlToken::Open || root_tok.kind == XmlToken::SelfClose) break;
    }
    auto info = parse_svg_root(root_tok);
    if (!info.valid) return false;

    float intrinsic_w = info.width;
    float intrinsic_h = info.height;
    if (preferred_width > 0 && preferred_height <= 0 && intrinsic_w > 0.0f && intrinsic_h > 0.0f) {
        preferred_height = static_cast<int>(std::ceil(preferred_width * intrinsic_h / intrinsic_w));
    } else if (preferred_height > 0 && preferred_width <= 0 && intrinsic_w > 0.0f && intrinsic_h > 0.0f) {
        preferred_width = static_cast<int>(std::ceil(preferred_height * intrinsic_w / intrinsic_h));
    } else if (preferred_width > 0 && preferred_height <= 0 && info.has_viewbox) {
        preferred_height = static_cast<int>(std::ceil(preferred_width * info.vb_h / info.vb_w));
    } else if (preferred_height > 0 && preferred_width <= 0 && info.has_viewbox) {
        preferred_width = static_cast<int>(std::ceil(preferred_height * info.vb_w / info.vb_h));
    }

    int w = preferred_width > 0 ? preferred_width : static_cast<int>(std::ceil(intrinsic_w));
    int h = preferred_height > 0 ? preferred_height : static_cast<int>(std::ceil(intrinsic_h));
    if (w <= 0 || h <= 0) return false;
    w = std::min(w, kMaxDim);
    h = std::min(h, kMaxDim);

    float src_x = info.has_viewbox ? info.vb_x : 0.0f;
    float src_y = info.has_viewbox ? info.vb_y : 0.0f;
    float src_w = info.has_viewbox ? info.vb_w : (intrinsic_w > 0.0f ? intrinsic_w : static_cast<float>(w));
    float src_h = info.has_viewbox ? info.vb_h : (intrinsic_h > 0.0f ? intrinsic_h : static_cast<float>(h));

    Matrix root_xf{};
    if (info.stretch_aspect) {
        float sx = static_cast<float>(w) / src_w;
        float sy = static_cast<float>(h) / src_h;
        root_xf = {sx, 0, 0, sy, -src_x * sx, -src_y * sy};
    } else {
        float s = std::min(static_cast<float>(w) / src_w, static_cast<float>(h) / src_h);
        float ox = (static_cast<float>(w) - src_w * s) * 0.5f - src_x * s;
        float oy = (static_cast<float>(h) - src_h * s) * 0.5f - src_y * s;
        root_xf = {s, 0, 0, s, ox, oy};
    }

    std::vector<float> fb(static_cast<size_t>(w) * static_cast<size_t>(h) * 4u, 0.0f);
    std::unordered_map<std::string, Gradient> grads;
    std::string active_grad_id;
    int defs_depth = 0;

    Style root_style{};
    root_style.transform = root_xf;
    apply_style_attrs(root_style, root_tok);

    std::vector<Style> style_stack;
    style_stack.push_back(root_style);

    const float flat_tol = 0.25f / std::max(1.0f, root_xf.scale_factor());
    const float flat_tol_sq = flat_tol * flat_tol;

    if (root_tok.kind == XmlToken::Open) {
        while (true) {
            XmlToken tok = sc.next();
            if (tok.kind == XmlToken::End) break;

            if (tok.kind == XmlToken::Close) {
                if (tok.tag == "defs" && defs_depth > 0) --defs_depth;
                if (tok.tag == "linearGradient" || tok.tag == "radialGradient") active_grad_id.clear();
                if ((tok.tag == "g" || tok.tag == "svg") && style_stack.size() > 1) {
                    style_stack.pop_back();
                }
                continue;
            }

            if (tok.tag == "defs") {
                if (tok.kind == XmlToken::Open) ++defs_depth;
                continue;
            }

            if (tok.tag == "linearGradient" || tok.tag == "radialGradient") {
                std::string id(tok.attr("id"));
                if (!id.empty()) {
                    Gradient g{};
                    g.is_radial = (tok.tag == "radialGradient");
                    g.user_space = (tok.attr("gradientUnits") == "userSpaceOnUse");
                    if (g.is_radial) {
                        parse_float(tok.attr("cx"), g.cx);
                        parse_float(tok.attr("cy"), g.cy);
                        parse_float(tok.attr("r"), g.r);
                    } else {
                        parse_float(tok.attr("x1"), g.x1);
                        parse_float(tok.attr("y1"), g.y1);
                        parse_float(tok.attr("x2"), g.x2);
                        parse_float(tok.attr("y2"), g.y2);
                    }
                    grads[id] = std::move(g);
                    if (tok.kind == XmlToken::Open) active_grad_id = std::move(id);
                }
                continue;
            }

            if (tok.tag == "stop" && !active_grad_id.empty()) {
                auto it = grads.find(active_grad_id);
                if (it != grads.end()) {
                    GradientStop stop{};
                    parse_float(tok.attr("offset"), stop.offset);
                    stop.offset = std::clamp(stop.offset, 0.0f, 1.0f);
                    Color sc_col{0, 0, 0, 1};
                    if (!tok.attr("stop-color").empty()) {
                        parse_color(tok.attr("stop-color"), style_stack.back().current_color, sc_col);
                    }
                    float so = 1.0f;
                    if (parse_float(tok.attr("stop-opacity"), so)) {
                        sc_col.a *= std::clamp(so, 0.0f, 1.0f);
                    }
                    // Also handle inline style="stop-color:...;stop-opacity:..."
                    std::string_view st_attr = tok.attr("style");
                    size_t pos = 0;
                    while (pos < st_attr.size()) {
                        size_t semi = st_attr.find(';', pos);
                        if (semi == std::string_view::npos) semi = st_attr.size();
                        std::string_view decl = st_attr.substr(pos, semi - pos);
                        size_t colon = decl.find(':');
                        if (colon != std::string_view::npos) {
                            auto k = trim(decl.substr(0, colon));
                            auto v = trim(decl.substr(colon + 1));
                            if (k == "stop-color") parse_color(v, style_stack.back().current_color, sc_col);
                            else if (k == "stop-opacity" && parse_float(v, so)) sc_col.a *= std::clamp(so, 0.0f, 1.0f);
                        }
                        pos = semi + 1;
                    }
                    stop.color = sc_col;
                    it->second.stops.push_back(stop);
                }
                continue;
            }

            if (tok.tag == "g" || tok.tag == "svg") {
                Style child = style_stack.back();
                apply_style_attrs(child, tok);
                if (tok.kind == XmlToken::Open) style_stack.push_back(std::move(child));
                continue;
            }

            if (defs_depth > 0) continue;

            // Shape elements
            std::vector<Subpath> local_paths;
            if (tok.tag == "path") {
                local_paths = parse_path_d(tok.attr("d"), flat_tol_sq);
            } else if (tok.tag == "circle") {
                float cx = 0, cy = 0, r = 0;
                parse_float(tok.attr("cx"), cx);
                parse_float(tok.attr("cy"), cy);
                parse_float(tok.attr("r"), r);
                local_paths = make_ellipse_path(cx, cy, r, r);
            } else if (tok.tag == "ellipse") {
                float cx = 0, cy = 0, rx = 0, ry = 0;
                parse_float(tok.attr("cx"), cx);
                parse_float(tok.attr("cy"), cy);
                parse_float(tok.attr("rx"), rx);
                parse_float(tok.attr("ry"), ry);
                local_paths = make_ellipse_path(cx, cy, rx, ry);
            } else if (tok.tag == "rect") {
                float x = 0, y = 0, rw = 0, rh = 0, rx = 0, ry = 0;
                parse_float(tok.attr("x"), x);
                parse_float(tok.attr("y"), y);
                parse_float(tok.attr("width"), rw);
                parse_float(tok.attr("height"), rh);
                parse_float(tok.attr("rx"), rx);
                parse_float(tok.attr("ry"), ry);
                local_paths = make_rect_path(x, y, rw, rh, rx, ry);
            } else if (tok.tag == "line") {
                float x1 = 0, y1 = 0, x2 = 0, y2 = 0;
                parse_float(tok.attr("x1"), x1);
                parse_float(tok.attr("y1"), y1);
                parse_float(tok.attr("x2"), x2);
                parse_float(tok.attr("y2"), y2);
                local_paths = {Subpath{{{x1, y1}, {x2, y2}}, false}};
            } else if (tok.tag == "polyline") {
                local_paths = make_points_path(tok.attr("points"), false);
            } else if (tok.tag == "polygon") {
                local_paths = make_points_path(tok.attr("points"), true);
            } else {
                continue;
            }

            if (local_paths.empty()) continue;

            Style st = style_stack.back();
            apply_style_attrs(st, tok);

            // Transform subpaths into output pixel space.
            for (auto& sp : local_paths) {
                for (auto& pt : sp.pts) {
                    pt = st.transform.map(pt);
                }
            }

            if (st.fill.kind != PaintKind::None) {
                rasterize_polygons(local_paths, st.fill_rule, st.fill, st.opacity * st.fill_opacity, grads, w, h, fb);
            }
            if (st.stroke.kind != PaintKind::None && st.stroke_width > 0.0f) {
                float px_half_w = 0.5f * st.stroke_width * st.transform.scale_factor();
                auto stroke_polys = stroke_to_polygons(local_paths, px_half_w, st.line_cap, st.line_join, st.miter_limit);
                rasterize_polygons(
                    stroke_polys, FillRule::NonZero, st.stroke, st.opacity * st.stroke_opacity, grads, w, h, fb);
            }
        }
    }

    // Convert premultiplied float RGBA -> straight (unpremultiplied) sRGB uint8 RGBA.
    out_width = w;
    out_height = h;
    out_rgba.resize(static_cast<size_t>(w) * static_cast<size_t>(h) * 4u);
    const size_t n_px = static_cast<size_t>(w) * static_cast<size_t>(h);
    for (size_t i = 0; i < n_px; ++i) {
        const float* s = &fb[i * 4u];
        uint8_t* d = &out_rgba[i * 4u];
        float a = std::clamp(s[3], 0.0f, 1.0f);
        if (a <= 1e-5f) {
            d[0] = d[1] = d[2] = d[3] = 0;
        } else {
            float inv_a = 1.0f / a;
            d[0] = static_cast<uint8_t>(std::lround(std::clamp(s[0] * inv_a, 0.0f, 1.0f) * 255.0f));
            d[1] = static_cast<uint8_t>(std::lround(std::clamp(s[1] * inv_a, 0.0f, 1.0f) * 255.0f));
            d[2] = static_cast<uint8_t>(std::lround(std::clamp(s[2] * inv_a, 0.0f, 1.0f) * 255.0f));
            d[3] = static_cast<uint8_t>(std::lround(a * 255.0f));
        }
    }
    return true;
}

} // namespace valdi_glass::svg
