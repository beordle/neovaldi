#include "valdi_glass/virtual_list.hpp"

#include <algorithm>
#include <cmath>

namespace valdi_glass {

double ScrollPhysics::rubber_band(double overscroll, double dimension, double c) {
    double L = std::max(dimension, 1.0);
    double d = std::fabs(overscroll);
    double damped = (d * c * L) / (d * c + L);
    return (overscroll < 0.0) ? -damped : damped;
}

double ScrollPhysics::project_resting_offset(double deceleration_rate) const {
    double d = std::clamp(deceleration_rate, 0.90, 0.9999);
    // velocity is in pts/sec; convert to pts/ms to match per-ms deceleration_rate d.
    double v_ms = velocity / 1000.0;
    double delta_end = v_ms / (-std::log(d));
    double max_y = std::max(0.0, content_height - viewport_height);
    return std::clamp(scroll_y + delta_end, 0.0, max_y);
}

void ScrollPhysics::apply_wheel_delta(double delta_y, double dt_sec) {
    double max_y = std::max(0.0, content_height - viewport_height);
    double next = scroll_y + delta_y;
    if (next < 0.0) {
        scroll_y = rubber_band(next, viewport_height);
    } else if (next > max_y) {
        scroll_y = max_y + rubber_band(next - max_y, viewport_height);
    } else {
        scroll_y = next;
    }
    if (dt_sec > 1e-4) {
        velocity = delta_y / dt_sec;
    }
}

void ScrollPhysics::begin_drag() {
    dragging = true;
    velocity = 0.0;
}

void ScrollPhysics::drag_by(double delta_y) {
    apply_wheel_delta(delta_y, 0.0);
}

void ScrollPhysics::end_drag(double release_velocity) {
    dragging = false;
    velocity = release_velocity;
}

bool ScrollPhysics::step(double dt_sec) {
    if (dragging) return true;
    double dt = std::clamp(dt_sec, 0.0, 0.05);
    double max_y = std::max(0.0, content_height - viewport_height);

    // Out-of-bounds: critically damped spring bounce-back to [0, max_y].
    if (scroll_y < 0.0 || scroll_y > max_y) {
        double target = (scroll_y < 0.0) ? 0.0 : max_y;
        constexpr double kStiff = 260.0;
        constexpr double kDamp = 32.0; // ~critical damping (2 * sqrt(260) = 32.2)
        constexpr int kSub = 4;
        double h = dt / kSub;
        for (int i = 0; i < kSub; ++i) {
            double f = -kStiff * (scroll_y - target) - kDamp * velocity;
            velocity += f * h;
            scroll_y += velocity * h;
        }
        if (std::fabs(scroll_y - target) < 0.05 && std::fabs(velocity) < 0.5) {
            scroll_y = target;
            velocity = 0.0;
            return false;
        }
        return true;
    }

    // In-bounds: Apple continuous-time exponential inertia decay v *= pow(0.998, dt_ms).
    if (std::fabs(velocity) < 1.0) {
        velocity = 0.0;
        return false;
    }
    double dt_ms = dt * 1000.0;
    double decay = std::pow(0.998, dt_ms);
    scroll_y += velocity * dt;
    velocity *= decay;

    // If inertia carries us past edge, smoothly enter rubber-band zone.
    if (scroll_y < 0.0) {
        scroll_y = rubber_band(scroll_y, viewport_height);
        velocity *= 0.45;
    } else if (scroll_y > max_y) {
        scroll_y = max_y + rubber_band(scroll_y - max_y, viewport_height);
        velocity *= 0.45;
    }
    return true;
}

void VirtualList::reset(uint32_t item_count, double estimated_height) {
    count_ = item_count;
    double h = std::max(1.0, estimated_height);
    heights_.assign(count_, h);
    bit_.assign(static_cast<size_t>(count_) + 1, 0.0);
    // O(N) Fenwick Tree linear construction!
    for (uint32_t i = 1; i <= count_; ++i) {
        bit_[i] += h;
        uint32_t parent = i + (i & (~i + 1u));
        if (parent <= count_) {
            bit_[parent] += bit_[i];
        }
    }
    total_height_ = static_cast<double>(count_) * h;
    physics_.content_height = total_height_;
    physics_.scroll_y = 0.0;
    physics_.velocity = 0.0;
    anchor_index_ = 0;
    anchor_offset_in_item_ = 0.0;
}

void VirtualList::bit_add(uint32_t idx_1based, double delta) {
    for (uint32_t i = idx_1based; i <= count_; i += (i & (~i + 1u))) {
        bit_[i] += delta;
    }
}

double VirtualList::item_offset(uint32_t index) const {
    uint32_t n = std::min(index, count_);
    double sum = 0.0;
    for (uint32_t i = n; i > 0; i -= (i & (~i + 1u))) {
        sum += bit_[i];
    }
    return sum;
}

double VirtualList::item_height(uint32_t index) const {
    return (index < count_) ? heights_[index] : 0.0;
}

uint32_t VirtualList::find_index_at(double target_y) const {
    if (count_ == 0 || target_y <= 0.0) return 0;
    if (target_y >= total_height_) return count_ - 1;

    // O(log N) Fenwick binary lifting: largest prefix with sum <= target_y.
    uint32_t idx = 0;
    double acc = 0.0;
    uint32_t bit_mask = 1u;
    while ((bit_mask << 1) <= count_) bit_mask <<= 1;

    for (uint32_t step = bit_mask; step > 0; step >>= 1) {
        uint32_t next = idx + step;
        if (next <= count_ && acc + bit_[next] <= target_y) {
            idx = next;
            acc += bit_[next];
        }
    }
    return std::min(idx, count_ - 1);
}

void VirtualList::update_anchor() {
    if (count_ == 0) {
        anchor_index_ = 0;
        anchor_offset_in_item_ = 0.0;
        return;
    }
    double sy = std::max(0.0, physics_.scroll_y);
    anchor_index_ = find_index_at(sy);
    anchor_offset_in_item_ = sy - item_offset(anchor_index_);
}

void VirtualList::set_item_height(uint32_t index, double measured_height) {
    if (index >= count_) return;
    double new_h = std::max(1.0, measured_height);
    double delta = new_h - heights_[index];
    if (std::fabs(delta) < 1e-6) return;

    heights_[index] = new_h;
    bit_add(index + 1, delta);
    total_height_ += delta;
    physics_.content_height = total_height_;

    // Logical Anchor Compensation: if an item ABOVE the current anchor changed height,
    // shift scroll_y by the exact same delta so visible content stays rock-solid (0.0px jump!).
    if (index < anchor_index_) {
        physics_.scroll_y += delta;
    }
}

void VirtualList::query_visible(double viewport_height,
                                double overscan_screens,
                                std::vector<VisibleItem>& out_items) const {
    out_items.clear();
    if (count_ == 0 || viewport_height <= 0.0) return;

    double sy = physics_.scroll_y;
    double overscan_px = viewport_height * std::max(0.0, overscan_screens);
    double min_y = std::max(0.0, sy - overscan_px);
    double max_y = sy + viewport_height + overscan_px;

    uint32_t first = find_index_at(min_y);
    double cur_y = item_offset(first);

    for (uint32_t i = first; i < count_ && cur_y < max_y; ++i) {
        double h = heights_[i];
        bool is_os = (cur_y + h < sy) || (cur_y > sy + viewport_height);
        // Camera-Relative float coordinate: small values near [0, viewport_height]!
        out_items.push_back({
            i,
            static_cast<float>(cur_y - sy),
            static_cast<float>(h),
            is_os,
        });
        cur_y += h;
    }
}

} // namespace valdi_glass
