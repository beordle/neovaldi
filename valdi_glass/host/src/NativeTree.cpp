#include "valdi_glass_host/NativeTree.hpp"

#include "valdi/runtime/Attributes/AttributeIds.hpp"
#include "valdi/runtime/Rendering/RenderRequest.hpp"
#include "valdi_core/cpp/Utils/ByteBuffer.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueArray.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"
#include "valdi_core/cpp/Utils/ValueTypedArray.hpp"
#include "valdi_core/cpp/Utils/ValueUtils.hpp"

#include <cstring>
#include <iterator>
#include <type_traits>

namespace valdi_glass::host {

namespace {

struct ElementClass {
    std::string_view name;
    std::string_view ios;
    std::string_view android;
};

// The elements TSX knows by the same names (JSXBootstrap's view class mapping).
constexpr ElementClass kNativeElementClasses[] = {
    {"view", "SCValdiView", "com.snap.valdi.views.ValdiView"},
    {"label", "SCValdiLabel", "com.snap.valdi.views.ValdiTextView"},
    {"image", "SCValdiImageView", "com.snap.valdi.views.ValdiImageView"},
    {"scroll", "SCValdiScrollView", "com.snap.valdi.views.ValdiScrollView"},
    {"textfield", "SCValdiTextField", "com.snap.valdi.views.ValdiEditText"},
    {"textview", "SCValdiTextView", "com.snap.valdi.views.ValdiEditTextMultiline"},
    {"shape", "SCValdiShapeView", "com.snap.valdi.views.ShapeView"},
    {"spinner", "SCValdiSpinnerView", "com.snap.valdi.views.ValdiSpinnerView"},
};

Valdi::StringBox classNamed(std::string_view name, bool android) {
    auto& strings = Valdi::StringCache::getGlobal();
    for (const auto& entry : kNativeElementClasses) {
        if (entry.name == name) {
            return strings.makeString(android ? entry.android : entry.ios);
        }
    }
    return strings.makeString(name);
}

// Values nest no deeper than this: a batch comes from outside, and is read by recursion.
constexpr int kMaxDepth = 32;

class Reader {
public:
    Reader(const uint8_t* data, size_t size, const NativeEventSink& sink) : _at(data), _end(data + size), _sink(sink) {}

    bool atEnd() const {
        return _at == _end;
    }
    bool failed() const {
        return _failed;
    }

    template<typename T>
    T number() {
        static_assert(std::is_arithmetic_v<T>);
        T value{};
        if (!has(sizeof(T))) {
            return value;
        }
        std::memcpy(&value, _at, sizeof(T));
        _at += sizeof(T);
        return value;
    }

    std::string_view string() {
        const auto length = number<uint32_t>();
        if (!has(length)) {
            return {};
        }
        const std::string_view text(reinterpret_cast<const char*>(_at), length);
        _at += length;
        return text;
    }

    Valdi::Value value(uint32_t element, const Valdi::StringBox& attribute, int depth = 0) {
        const auto tag = number<uint8_t>();
        if (_failed || depth > kMaxDepth) {
            return fail();
        }
        switch (static_cast<NativeValue>(tag)) {
            case NativeValue::Undefined:
                return Valdi::Value::undefined();
            case NativeValue::Null:
                return Valdi::Value();
            case NativeValue::False:
                return Valdi::Value(false);
            case NativeValue::True:
                return Valdi::Value(true);
            case NativeValue::Number:
                return Valdi::Value(number<double>());
            case NativeValue::String:
                return Valdi::Value(Valdi::StringCache::getGlobal().makeString(string()));
            case NativeValue::Event:
                return Valdi::Value(callback(element, attribute));
            case NativeValue::Array: {
                const auto count = number<uint32_t>();
                // Every value takes a byte at the least, so a count past what is left is not one.
                if (!has(count)) {
                    return fail();
                }
                auto array = Valdi::ValueArray::make(count);
                for (uint32_t i = 0; i < count && !_failed; i++) {
                    array->emplace(i, value(element, attribute, depth + 1));
                }
                return Valdi::Value(array);
            }
            case NativeValue::Map: {
                const auto count = number<uint32_t>();
                if (!has(count)) {
                    return fail();
                }
                auto map = Valdi::makeShared<Valdi::ValueMap>();
                for (uint32_t i = 0; i < count && !_failed; i++) {
                    auto key = Valdi::StringCache::getGlobal().makeString(string());
                    (*map)[key] = value(element, attribute, depth + 1);
                }
                return Valdi::Value(map);
            }
            case NativeValue::Bytes: {
                const auto length = number<uint32_t>();
                if (!has(length)) {
                    return fail();
                }
                auto bytes = Valdi::makeShared<Valdi::ByteBuffer>(_at, _at + length);
                _at += length;
                return Valdi::Value(
                    Valdi::makeShared<Valdi::ValueTypedArray>(Valdi::Uint8Array, bytes->toBytesView()));
            }
        }
        return fail();
    }

    Valdi::Ref<Valdi::ValueFunction> callback(uint32_t element, const Valdi::StringBox& attribute) const {
        return Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
            [sink = _sink, element, attribute](const Valdi::ValueFunctionCallContext& call) -> Valdi::Value {
                auto arguments = Valdi::ValueArray::make(call.getParametersSize());
                for (size_t i = 0; i < call.getParametersSize(); i++) {
                    arguments->emplace(i, call.getParameter(i));
                }
                const auto json = Valdi::valueToJsonString(Valdi::Value(arguments));
                sink(element, attribute.toStringView(), json);
                return Valdi::Value::undefined();
            });
    }

    Valdi::Value fail() {
        _failed = true;
        return Valdi::Value::undefined();
    }

private:
    bool has(size_t count) {
        if (_failed || static_cast<size_t>(_end - _at) < count) {
            _failed = true;
            return false;
        }
        return true;
    }

    const uint8_t* _at;
    const uint8_t* _end;
    const NativeEventSink& _sink;
    bool _failed = false;
};

} // namespace

Valdi::Result<Valdi::Ref<Valdi::RenderRequest>> decodeNativeEdits(const uint8_t* data,
                                                                  size_t size,
                                                                  Valdi::AttributeIds& attributeIds,
                                                                  bool androidClassNames,
                                                                  const NativeEventSink& sink) {
    auto request = Valdi::makeShared<Valdi::RenderRequest>();
    Reader reader(data, size, sink);
    int openAnimations = 0;
    while (!reader.atEnd() && !reader.failed()) {
        const auto edit = static_cast<NativeEdit>(reader.number<uint8_t>());
        switch (edit) {
            case NativeEdit::Create: {
                const auto element = reader.number<uint32_t>();
                auto* entry = request->appendCreateElement();
                entry->setElementId(static_cast<Valdi::RawViewNodeId>(element));
                entry->setViewClassName(classNamed(reader.string(), androidClassNames));
                break;
            }
            case NativeEdit::Destroy:
                request->appendDestroyElement()->setElementId(
                    static_cast<Valdi::RawViewNodeId>(reader.number<uint32_t>()));
                break;
            case NativeEdit::SetRoot:
                request->appendSetRootElement()->setElementId(
                    static_cast<Valdi::RawViewNodeId>(reader.number<uint32_t>()));
                break;
            case NativeEdit::Move: {
                auto* entry = request->appendMoveElementToParent();
                entry->setElementId(static_cast<Valdi::RawViewNodeId>(reader.number<uint32_t>()));
                entry->setParentElementId(static_cast<Valdi::RawViewNodeId>(reader.number<uint32_t>()));
                entry->setParentIndex(static_cast<int>(reader.number<uint32_t>()));
                break;
            }
            case NativeEdit::Attribute: {
                const auto element = reader.number<uint32_t>();
                auto name = Valdi::StringCache::getGlobal().makeString(reader.string());
                auto* entry = request->appendSetElementAttribute();
                entry->setElementId(static_cast<Valdi::RawViewNodeId>(element));
                entry->setAttributeId(attributeIds.getIdForName(name));
                entry->setInjectedFromParent(false);
                entry->setAttributeValue(reader.value(element, name));
                break;
            }
            case NativeEdit::BeginAnimation: {
                auto& options = request->appendStartAnimations()->getAnimationOptions();
                options.duration = reader.number<double>();
                const auto curve = reader.number<uint8_t>();
                if (curve > static_cast<uint8_t>(snap::valdi_core::AnimationType::EaseInOut)) {
                    reader.fail();
                    break;
                }
                options.type = static_cast<snap::valdi_core::AnimationType>(curve);
                options.stiffness = reader.number<double>();
                options.damping = reader.number<double>();
                options.beginFromCurrentState = reader.number<uint8_t>() != 0;
                options.crossfade = false;
                const auto token = reader.number<uint32_t>();
                options.cancelToken = static_cast<int>(token);
                options.completionCallback = Valdi::Value(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
                    [sink, token](const Valdi::ValueFunctionCallContext& call) -> Valdi::Value {
                        const bool cancelled = call.getParametersSize() > 0 && call.getParameter(0).toBool();
                        sink(0, "animation", "[" + std::to_string(token) + (cancelled ? ",true]" : ",false]"));
                        return Valdi::Value::undefined();
                    }));
                openAnimations++;
                break;
            }
            case NativeEdit::EndAnimation:
                if (--openAnimations < 0) {
                    reader.fail();
                    break;
                }
                request->appendEndAnimations();
                break;
            case NativeEdit::CancelAnimation:
                request->appendCancelAnimation()->setToken(static_cast<int>(reader.number<uint32_t>()));
                break;
            default:
                reader.fail();
                break;
        }
    }
    if (reader.failed() || openAnimations != 0) {
        return Valdi::Error("Malformed batch of native edits");
    }
    return request;
}

} // namespace valdi_glass::host
