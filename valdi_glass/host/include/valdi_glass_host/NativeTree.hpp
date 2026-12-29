#pragma once

#include "valdi_core/cpp/Utils/Function.hpp"
#include "valdi_core/cpp/Utils/Result.hpp"
#include "valdi_core/cpp/Utils/Shared.hpp"

#include <cstddef>
#include <cstdint>
#include <string_view>

namespace Valdi {
class RenderRequest;
class AttributeIds;
} // namespace Valdi

// The second way to drive the engine. A TSX app reaches the element tree through the JavaScript
// renderer, which sends render requests; an app written in another language sends the same requests
// itself, as the edits below, and is told of events by element and attribute name. The element
// tree, gestures, scrolling, text input, accessibility and drawing are the same for both.
//
// An app of this kind lays itself out: it gives every element `position: absolute` with its frame,
// and asks EngineSession::measureText for the size of text.
namespace valdi_glass::host {

// A batch of edits is a sequence of records, little endian and unaligned. `str` is a u32 length and
// that many bytes of UTF-8.
enum class NativeEdit : uint8_t {
    Create = 1,     // u32 element, str class: a name of kNativeElementClasses, or a layer's own class name
    Destroy = 2,    // u32 element
    SetRoot = 3,    // u32 element
    Move = 4,       // u32 element, u32 parent, u32 index
    Attribute = 5,  // u32 element, str name, value
    BeginAnimation = 6, // f64 duration, u8 curve (snap::valdi_core::AnimationType), f64 stiffness,
                        // f64 damping, u8 beginFromCurrentState, u32 token
    EndAnimation = 7,
    CancelAnimation = 8, // u32 token
};

// A value is a tag and what follows it.
enum class NativeValue : uint8_t {
    Undefined = 0, // takes the attribute off the element
    Null = 1,
    False = 2,
    True = 3,
    Number = 4, // f64
    String = 5, // str
    Event = 6,  // the attribute is a callback: calls go to the event sink
    Array = 7,  // u32 count, values
    Map = 8,    // u32 count, (str, value) each
    Bytes = 9,  // u32 length, bytes
};

// An element's callback was called: the element, the attribute's name, and the arguments as a JSON
// array. The element is 0 for the end of an animation, whose arguments are its token and whether it
// was cancelled.
using NativeEventSink = Valdi::Function<void(uint32_t element, std::string_view name, std::string_view argumentsJson)>;

// The render request a batch stands for. An error when the batch is malformed: nothing of it is
// applied then. `androidClassNames` says by which of its two names a layer class is known.
Valdi::Result<Valdi::Ref<Valdi::RenderRequest>> decodeNativeEdits(const uint8_t* data,
                                                                  size_t size,
                                                                  Valdi::AttributeIds& attributeIds,
                                                                  bool androidClassNames,
                                                                  const NativeEventSink& sink);

} // namespace valdi_glass::host
