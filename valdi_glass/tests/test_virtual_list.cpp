#include "valdi_glass/virtual_list.hpp"

#include <cassert>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <vector>

using namespace valdi_glass;

int main() {
    constexpr uint32_t kRows = 1'000'000;
    VirtualList list;
    auto t0 = std::chrono::high_resolution_clock::now();
    list.reset(kRows, 68.0);
    auto t1 = std::chrono::high_resolution_clock::now();
    double init_ms = std::chrono::duration<double, std::milli>(t1 - t0).count();

    assert(list.count() == kRows);
    assert(std::fabs(list.total_height() - 68'000'000.0) < 1e-3);

    // 1. Scroll deep to 50,000,000.25 px (far beyond float32 24-bit subpixel precision!)
    list.physics().viewport_height = 600.0;
    list.physics().scroll_y = 50'000'000.25;
    list.update_anchor();

    // Benchmark 10,000 O(log N) seeks on 1,000,000 rows
    auto s0 = std::chrono::high_resolution_clock::now();
    uint32_t found = 0;
    for (int i = 0; i < 10'000; ++i) {
        found = list.find_index_at(50'000'000.25 + (i % 100));
    }
    auto s1 = std::chrono::high_resolution_clock::now();
    double seek_us = std::chrono::duration<double, std::micro>(s1 - s0).count() / 10'000.0;
    (void)found;

    // 2. Verify Camera-Relative precision & Anchor Zero-Jump when 100 rows ABOVE viewport grow/shrink!
    std::vector<VisibleItem> before;
    list.query_visible(600.0, 0.5, before);
    assert(!before.empty());
    VisibleItem anchor_before{};
    for (const auto& it : before) {
        if (!it.is_overscan) { anchor_before = it; break; }
    }

    // Mutate 100 rows well above anchor_before.index with wildly varying heights (44..220px)
    for (uint32_t i = 0; i < 100; ++i) {
        uint32_t idx = anchor_before.index - 500 + i;
        list.set_item_height(idx, 44.0 + (i % 5) * 44.0);
    }

    std::vector<VisibleItem> after;
    list.query_visible(600.0, 0.5, after);
    VisibleItem anchor_after{};
    for (const auto& it : after) {
        if (it.index == anchor_before.index) { anchor_after = it; break; }
    }
    double jump_px = std::fabs(static_cast<double>(anchor_after.local_y) - static_cast<double>(anchor_before.local_y));
    assert(jump_px < 1e-4);

    // 3. Verify Apple Rubber-Band & 120Hz exponential inertia decay + bounce-back settle
    list.physics().scroll_y = 0.0;
    list.physics().apply_wheel_delta(-200.0, 1.0 / 120.0);
    assert(list.physics().scroll_y < 0.0 && list.physics().scroll_y > -200.0); // Damped!
    int bounce_frames = 0;
    while (list.physics().step(1.0 / 120.0) && bounce_frames < 600) {
        bounce_frames++;
    }
    assert(std::fabs(list.physics().scroll_y) < 0.1);
    assert(bounce_frames > 10 && bounce_frames < 240);

    // 4. Verify closed-form resting projection matches continuous exponential integration!
    list.physics().scroll_y = 10'000.0;
    list.physics().velocity = 2400.0; // 2400 pts/sec -> delta_end = 2.4 / -ln(0.998) ~= 1198.8 pts
    double projected = list.physics().project_resting_offset(0.998);
    int decay_frames = 0;
    while (list.physics().step(1.0 / 120.0) && decay_frames < 2000) {
        decay_frames++;
    }
    double sim_err = std::fabs(list.physics().scroll_y - projected);
    assert(sim_err < 12.0); // Within <1% of closed-form analytic limit (discretized at 120Hz)

    std::printf("[PASS] VirtualList 1,000,000 rows: init=%.2fms, O(log N) seek=%.3fus, anchor_jump=%.6fpx, overscan_items=%zu, rubberband_settle=%d frames@120Hz, snap_proj_err=%.2fpx\n",
                init_ms, seek_us, jump_px, after.size(), bounce_frames, sim_err);
    return 0;
}
