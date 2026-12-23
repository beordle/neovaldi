#pragma once

#include <cstddef>
#include <cstdint>
#include <span>
#include <string>
#include <vector>

// The vocabulary of the session's input model beyond touch: the pointer's shape, the keys a host
// reports, and the accessibility tree keyboard focus moves over. Plain data and arithmetic: no
// runtime, no drawing, so every host shares one copy and the rules are tested on their own.
namespace valdi_glass::host {

// What the pointer looks like over the surface. A host with a pointer maps it onto its own.
enum class CursorShape : uint8_t {
    Default = 0,
    // Over something a click activates.
    Pointer = 1,
    // Over text that can be edited.
    Text = 2,
};

// The keys the session's input model knows. A host translates its own key codes into these and
// reports nothing for the rest: text goes through the platform's input method, not through here.
enum class Key : uint8_t {
    Tab = 0,
    Enter = 1,
    Space = 2,
    Escape = 3,
    ArrowLeft = 4,
    ArrowRight = 5,
    ArrowUp = 6,
    ArrowDown = 7,
};

struct KeyEvent {
    Key key = Key::Tab;
    bool shift = false;
    // Control, Alt or the platform's command key is held. Such a press is a shortcut: it never
    // moves focus or activates, and goes to the app as it is.
    bool modified = false;
};

// What an element is, in the words of Valdi's `accessibilityCategory`. The values are the
// runtime's own (Valdi::AccessibilityCategory), with `auto` already resolved.
enum class AccessibilityRole : uint8_t {
    View = 1,
    Text = 2,
    Button = 3,
    Image = 4,
    ImageButton = 5,
    Input = 6,
    Header = 7,
    Link = 8,
    CheckBox = 9,
    Radio = 10,
    KeyboardKey = 11,
};

// Whether a press on an element of this role does something: the roles keyboard focus stops at.
constexpr bool isInteractiveRole(AccessibilityRole role) {
    switch (role) {
        case AccessibilityRole::Button:
        case AccessibilityRole::ImageButton:
        case AccessibilityRole::Input:
        case AccessibilityRole::Link:
        case AccessibilityRole::CheckBox:
        case AccessibilityRole::Radio:
        case AccessibilityRole::KeyboardKey:
            return true;
        default:
            return false;
    }
}

// One element of the accessibility tree, as the runtime's own walk of it yields them
// (Valdi::ViewNode::getAccessibilityChildrenRecursive): in reading order, flattened.
struct AccessibilityNode {
    // The runtime's id of the element. Stable for as long as the element lives.
    int32_t id = 0;
    AccessibilityRole role = AccessibilityRole::View;
    std::string label;
    std::string value;
    std::string hint;
    bool disabled = false;
    bool selected = false;
    bool liveRegion = false;
    // Whether keyboard focus stops here: an interactive role, in use, and within reach of a
    // touch, now or once its own scroll has brought it into view. What lies under a modal
    // surface, or on a page that is away, is not.
    bool focusable = false;
    // In points, in the surface's coordinates, scrolled as it is.
    float x = 0.0f;
    float y = 0.0f;
    float width = 0.0f;
    float height = 0.0f;

    bool operator==(const AccessibilityNode&) const = default;
};

// Where focus goes from `currentId` on Tab (`forward`) or Shift+Tab: the next focusable node in
// reading order, around the ends. From no focus, or from an element that is gone, it is the
// first focusable node going forward and the last going back; from one that is still there but
// can no longer be focused, it goes on from where that one is.
// Returns the index into `nodes`, or -1 when nothing can be focused.
inline int nextFocusIndex(std::span<const AccessibilityNode> nodes, int32_t currentId, bool hasCurrent, bool forward) {
    const int count = static_cast<int>(nodes.size());
    int start = -1;
    if (hasCurrent) {
        for (int i = 0; i < count; ++i) {
            if (nodes[static_cast<size_t>(i)].id == currentId) {
                start = i;
                break;
            }
        }
    }
    const int step = forward ? 1 : -1;
    // From nowhere, the walk begins just outside the end it enters by.
    int index = start >= 0 ? start : (forward ? -1 : count);
    for (int visited = 0; visited < count; ++visited) {
        index += step;
        if (index >= count) {
            index = 0;
        } else if (index < 0) {
            index = count - 1;
        }
        if (nodes[static_cast<size_t>(index)].focusable) {
            return index;
        }
    }
    return -1;
}

// The ring drawn around the element that has keyboard focus.
struct FocusIndicator {
    bool visible = false;
    float x = 0.0f;
    float y = 0.0f;
    float width = 0.0f;
    float height = 0.0f;
    // The element's own corner radius, so the ring follows its shape.
    float cornerRadius = 0.0f;

    bool operator==(const FocusIndicator&) const = default;
};

} // namespace valdi_glass::host
