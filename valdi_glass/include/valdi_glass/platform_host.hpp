#pragma once

#include "valdi_glass/scene.hpp"

#include <cstdint>
#include <string>

namespace valdi_glass {

// =============================================================================
// Valdi-Glass Unified 4-Layer Architecture Contracts
//   L1: Valdi TSX Controls (100% platform-agnostic)
//   L2: Valdi-Glass UI Engine Core (Reconciler + Flexbox + 120Hz Springs +
//       Unified Input/Scroll/Focus/IME/Caret State Machine)
//   L3: IPlatformHost (thin OS bridge: macOS / iOS / Android / Web)
//   L4: ISceneSink + GlassRenderer + IRhiDevice (Metal / Vulkan 1.1 / WebGPU)
// =============================================================================

struct ViewportMetrics {
    float width_pts = 0.0f;
    float height_pts = 0.0f;
    float scale_factor = 2.0f; // backingScaleFactor / DisplayMetrics.density / devicePixelRatio
};

enum class PointerPhase : uint8_t {
    Down = 0,
    Move = 1,
    Up = 2,
    Cancel = 3,
};

struct PointerEvent {
    PointerPhase phase = PointerPhase::Move;
    float x = 0.0f;
    float y = 0.0f;
    uint32_t pointer_id = 0;
};

enum class ScrollPhase : uint8_t {
    Discrete = 0, // Mouse wheel / Web wheel
    Began = 1,
    Changed = 2,
    Ended = 3,
    MomentumBegan = 4,
    MomentumChanged = 5,
    MomentumEnded = 6,
};

struct WheelEvent {
    float x = 0.0f;
    float y = 0.0f;
    float delta_x = 0.0f;
    float delta_y = 0.0f;
    ScrollPhase phase = ScrollPhase::Discrete;
};

enum class TextEditCommand : uint8_t {
    Backspace = 0,
    Enter = 1,
    Escape = 2,
    Paste = 3,
    SelectAll = 4,
};

struct ImeFocusConfig {
    Rect caret_rect{};
    std::string content_type = "text"; // "text" | "password" | "url"
    std::string current_value;
};

// Returned by L2 Engine's stepFrame() so every host shares identical 120Hz / 0% idle power policy.
struct FrameScheduleHint {
    bool needs_render = false;
    // 0 = active 120Hz animation/scroll, ~530 = caret blink wakeup, -1 = completely idle (0% GPU)
    int32_t next_wake_ms = -1;
};

// Contract A: Thin OS Host Interface (macOS AppKit / Android View / Web DOM).
class IPlatformHost {
public:
    virtual ~IPlatformHost() = default;

    // 1. Display & Frame Pacing
    virtual ViewportMetrics viewport() const = 0;
    virtual void request_frame() = 0;

    // 2. Font Measurement
    virtual float measure_text_width(const std::string& utf8, float font_size_pts, int font_weight) = 0;

    // 3. OS IME & Clipboard Bridge
    virtual void focus_ime(const ImeFocusConfig& config) = 0;
    virtual void blur_ime() = 0;
    virtual std::string read_clipboard() = 0;

    // 4. Haptics
    virtual void trigger_haptic(const std::string& style) = 0;
};

// Contract B: 8-Primitive Unified Scene Sink (implemented by Metal/Vulkan C++ & WebGPU JS).
class ISceneSink {
public:
    virtual ~ISceneSink() = default;

    virtual void push_clip(Rect r) = 0;
    virtual void pop_clip() = 0;

    virtual void push_rect(Rect r, float radius, Vec4 fill, Vec4 border, float border_width, float squircle_n) = 0;
    virtual void push_shadow(Rect r, float radius, float blur, float offset_y, Vec4 color, float squircle_n) = 0;
    virtual void push_text(Rect r, const std::string& utf8, float font_size, int font_weight, int align, Vec4 color) = 0;
    virtual void push_svg_icon(Rect r, const std::string& svg_data_uri, Vec4 tint) = 0;

    virtual int32_t push_glass_bg(const GlassInstance& g) = 0;
    virtual int32_t push_glass_group_bg(const GlassInstance* items, uint32_t count) = 0;
    virtual void push_glass_fg(int32_t offset, uint32_t count) = 0;
};

} // namespace valdi_glass
