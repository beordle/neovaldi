#pragma once

#include <cstdint>
#include <vector>

namespace valdi_glass {

// Visible item slice emitted in Camera-Relative float coordinates (GPU never sees huge Y!).
struct VisibleItem {
    uint32_t index = 0;
    float local_y = 0.0f;   // Camera-relative Y in logical points: float(item_world_y - scroll_y)
    float height = 0.0f;
    bool is_overscan = false;
};

// Apple-style 120Hz scroll inertia & rubber-band physics (CPU-side double precision).
struct ScrollPhysics {
    double scroll_y = 0.0;        // 64-bit precision: zero jitter even at 50,000,000 px!
    double velocity = 0.0;        // logical points / second
    double content_height = 0.0;
    double viewport_height = 0.0;
    bool dragging = false;

    // Classic Apple Rubber-Band damping: d' = (d * c * L) / (d * c + L), c = 0.55.
    static double rubber_band(double overscroll, double dimension, double c = 0.55);

    // Closed-form resting projection: x_end = scroll_y + (v0_per_ms) / (-ln(d)).
    // Predicts exact resting offset at release instant for iOS/macOS Snap/Paging!
    double project_resting_offset(double deceleration_rate = 0.998) const;

    // Apply scroll wheel / trackpad delta (batched per VSync frame).
    void apply_wheel_delta(double delta_y, double dt_sec);
    void begin_drag();
    void drag_by(double delta_y);
    void end_drag(double release_velocity);

    // Advance continuous-time exponential decay (v *= pow(0.998, dt_ms)) + spring bounce-back.
    // Returns true if still animating (enables 0% GPU idle on-demand rendering!).
    bool step(double dt_sec);
};

// O(log N) Variable-Height Virtual List powered by a Fenwick Tree (Binary Indexed Tree)
// + Logical Anchor Stabilization (zero visual jump when above-viewport estimated heights update!).
class VirtualList {
public:
    VirtualList() = default;

    // Initialize N items (supports 1,000,000+ rows) with an initial estimated height.
    void reset(uint32_t item_count, double estimated_height);

    uint32_t count() const { return count_; }
    double total_height() const { return total_height_; }
    double scroll_y() const { return physics_.scroll_y; }
    ScrollPhysics& physics() { return physics_; }
    const ScrollPhysics& physics() const { return physics_; }

    // O(log N) prefix sum: exact double world Y offset of item `index`.
    double item_offset(uint32_t index) const;
    double item_height(uint32_t index) const;

    // O(log N) Fenwick binary lifting: find first item whose bottom > target_y.
    uint32_t find_index_at(double target_y) const;

    // Capture current top-visible item (index, offset_in_item) as the logical Anchor.
    void update_anchor();

    // Update measured height of an item in O(log N).
    // If `index < anchor_index_`, automatically compensates `scroll_y` by `delta_h`
    // so the visible viewport NEVER jumps!
    void set_item_height(uint32_t index, double measured_height);

    // Query visible items + overscan band (default 0.5 viewport height above & below)
    // emitted in Camera-Relative float coordinates ready for GPU instancing.
    void query_visible(double viewport_height,
                       double overscan_screens,
                       std::vector<VisibleItem>& out_items) const;

private:
    void bit_add(uint32_t idx_1based, double delta);

    uint32_t count_ = 0;
    double total_height_ = 0.0;
    std::vector<double> heights_;
    std::vector<double> bit_; // 1-indexed Fenwick Tree

    // Logical Anchor for zero-jump variable-height updates
    uint32_t anchor_index_ = 0;
    double anchor_offset_in_item_ = 0.0;

    ScrollPhysics physics_;
};

} // namespace valdi_glass
