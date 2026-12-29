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
    Home = 8,
    End = 9,
    // A key that types a character while no field is edited: KeyEvent::character says which.
    // What is typed into a field is the input method's and does not come as a key.
    Text = 10,
};

struct KeyEvent {
    Key key = Key::Tab;
    bool shift = false;
    // Control, Alt or the platform's command key is held. Such a press is a shortcut: it never
    // moves focus or activates, and goes to the app as it is.
    bool modified = false;
    // The Unicode code point a Text key types; 0 with every other key.
    char32_t character = 0;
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
    // Containers. Their elements name them in AccessibilityNode::container.
    RadioGroup = 12,
    TabList = 13,
    Dialog = 14,
    Alert = 15,
    NavigationBar = 16,
    List = 17,
    Scroll = 18,
    // Not one of the runtime's: an `input` that edits no text. Valdi has no category for a
    // control that holds a value, a slider, and `input` is the one it gives a value to; the
    // session tells the two apart by whether the element is a text field.
    Slider = 100,
};

// Whether an element of this role is one keyboard focus stops at.
constexpr bool isInteractiveRole(AccessibilityRole role) {
    switch (role) {
        case AccessibilityRole::Slider:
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

// Whether a press in the middle of an element of this role is how it is used. A slider is not:
// a touch there would set it to its middle. Its keys go to the control that draws it.
constexpr bool isPressedRole(AccessibilityRole role) {
    return isInteractiveRole(role) && role != AccessibilityRole::Slider;
}

// One element of the accessibility tree, as the runtime's own walk of it yields them
// (Valdi::ViewNode::getAccessibilityChildrenRecursive): in reading order, flattened.
struct AccessibilityNode {
    // The runtime's id of the element. Stable for as long as the element lives.
    int32_t id = 0;
    AccessibilityRole role = AccessibilityRole::View;
    // The runtime's id of the element's parent, 0 when it has none: radios with the same
    // parent are one group.
    int32_t group = 0;
    // The element of the tree that this one is in, 0 when it is in none.
    int32_t container = 0;
    std::string label;
    std::string value;
    std::string hint;
    // What the app calls the element, `accessibilityId`: the same in every language, never said to
    // the user. Tests find the element by it.
    std::string identifier;
    bool disabled = false;
    bool selected = false;
    bool liveRegion = false;
    // Whether keyboard focus stops here: an interactive role, in use, and within reach of a
    // touch, now or once its own scroll has brought it into view. What lies under a modal
    // surface, or on a page that is away, is not.
    bool focusable = false;
    // Whether a touch in the middle of what shows of it lands on it now.
    bool hittable = false;
    // In points, in the surface's coordinates, scrolled as it is.
    float x = 0.0f;
    float y = 0.0f;
    float width = 0.0f;
    float height = 0.0f;

    bool operator==(const AccessibilityNode&) const = default;
};

// Whether keyboard focus on the element `id` can be used now: `nodes`, what the accessibility tree
// offers, has it as one that takes focus. The tree leaves out what is under a modal surface or on
// a page that is away, so a control there keeps the focus and gets no key.
inline bool offersFocusTo(std::span<const AccessibilityNode> nodes, int32_t id) {
    for (const auto& node : nodes) {
        if (node.id == id) {
            return node.focusable;
        }
    }
    return false;
}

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

// Where focus goes from the radio `currentId` on an arrow key, Home or End: to another radio of
// its group, the nodes around it with the same parent, and never around the ends. Left and
// right go by where the radios are on screen, so they hold in a right-to-left layout as they
// are; up and down are the one before and the one after in reading order; Home and End the
// first and the last. Returns the index into `nodes`, or -1 when there is nowhere to go: the
// key is not one of these, `currentId` is not a radio, or it is already at that end.
inline int radioNeighbourIndex(std::span<const AccessibilityNode> nodes, int32_t currentId, Key key) {
    const int count = static_cast<int>(nodes.size());
    int current = -1;
    for (int i = 0; i < count; ++i) {
        if (nodes[static_cast<size_t>(i)].id == currentId) {
            current = i;
            break;
        }
    }
    if (current < 0 || nodes[static_cast<size_t>(current)].role != AccessibilityRole::Radio) {
        return -1;
    }
    const auto& from = nodes[static_cast<size_t>(current)];
    const float fromX = from.x + from.width * 0.5f;
    int best = -1;
    for (int i = 0; i < count; ++i) {
        const auto& node = nodes[static_cast<size_t>(i)];
        if (i == current || node.role != AccessibilityRole::Radio || node.group != from.group || !node.focusable) {
            continue;
        }
        const float x = node.x + node.width * 0.5f;
        const auto& chosen = nodes[static_cast<size_t>(best < 0 ? i : best)];
        const float chosenX = chosen.x + chosen.width * 0.5f;
        switch (key) {
            case Key::ArrowLeft:
                // The nearest one to the left.
                if (x < fromX && (best < 0 || x > chosenX)) {
                    best = i;
                }
                break;
            case Key::ArrowRight:
                if (x > fromX && (best < 0 || x < chosenX)) {
                    best = i;
                }
                break;
            case Key::ArrowUp:
                // The last one before it.
                if (i < current) {
                    best = i;
                }
                break;
            case Key::ArrowDown:
                if (i > current && best < 0) {
                    best = i;
                }
                break;
            case Key::Home:
                if (i < current && best < 0) {
                    best = i;
                }
                break;
            case Key::End:
                if (i > current) {
                    best = i;
                }
                break;
            default:
                return -1;
        }
    }
    return best;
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
