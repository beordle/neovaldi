//
//  ITextInputHost.hpp
//  snap_drawing
//

#pragma once

#include "snap_drawing/cpp/Text/TextCaretMap.hpp"
#include "snap_drawing/cpp/Utils/Geometry.hpp"
#include "valdi_core/cpp/Utils/Shared.hpp"
#include "valdi_core/cpp/Utils/StringBox.hpp"

#include <cstdint>

namespace snap::drawing {

class EditableTextLayer;

/**
 * A range of a field's text, in UTF-16 code units as JS and the edit events count them. With start == end it is a
 * caret, or no range at all where one is optional.
 */
struct TextInputRange {
    int32_t start = 0;
    int32_t end = 0;

    constexpr bool isEmpty() const {
        return start == end;
    }

    constexpr bool operator==(const TextInputRange& other) const {
        return start == other.start && end == other.end;
    }

    constexpr bool operator!=(const TextInputRange& other) const {
        return !(*this == other);
    }
};

/** What a field's text is, with the names of valdi_tsx's TextFieldContentType, for an input method to pick a keyboard by. */
enum class TextInputContent : uint8_t {
    Default = 0,
    PhoneNumber = 1,
    Email = 2,
    Password = 3,
    Url = 4,
    Number = 5,
    NumberDecimal = 6,
    NumberDecimalSigned = 7,
    PasswordNumber = 8,
    PasswordVisible = 9,
    NoSuggestions = 10,
};

/** What the return key says it does, with the names of valdi_tsx's TextFieldReturnKeyText. */
enum class TextInputReturnKey : uint8_t {
    Default = 0,
    Done = 1,
    Go = 2,
    Join = 3,
    Next = 4,
    Search = 5,
    Send = 6,
    Continue = 7,
};

/** How a field asks to be typed into. */
struct TextInputTraits {
    TextInputContent content = TextInputContent::Default;
    TextInputReturnKey returnKey = TextInputReturnKey::Default;

    /** Whether the field hides what is typed. */
    constexpr bool isSecure() const {
        return content == TextInputContent::Password || content == TextInputContent::PasswordNumber;
    }

    constexpr bool operator==(const TextInputTraits& other) const {
        return content == other.content && returnKey == other.returnKey;
    }
};

/**
 * One focus of an editable text layer, which the root's ITextInputHost feeds with what its input method types. Every
 * call must come from the thread the layer tree runs on, and does nothing once the session ended: when the field
 * blurred, left the tree, or the host committed or cancelled it. That makes calls from a request the host already
 * replaced harmless.
 */
class TextInputSession : public Valdi::SimpleRefCountable {
public:
    TextInputSession(const Valdi::Weak<EditableTextLayer>& layer,
                     const Valdi::StringBox& text,
                     TextInputRange selection,
                     TextInputTraits traits,
                     bool multiline);
    ~TextInputSession() override;

    /** The field's text when it took focus. */
    const Valdi::StringBox& getInitialText() const;

    /** The field's selection when it took focus. */
    TextInputRange getInitialSelection() const;
    /** How the field asks to be typed into now: the host is told when it changes. */
    const TextInputTraits& getTraits() const;
    /** Whether the field's text wraps, so that an offset is found by both x and y and the text may hold newlines. */
    bool isMultiline() const;

    /**
     * What the input method holds now: the whole text, the selection, and the range it is still composing, which is
     * empty when it composes nothing.
     */
    void update(const Valdi::StringBox& text, TextInputRange selection, TextInputRange composing);
    /** Replaces the whole text, leaving the caret at its end. */
    void replaceText(const Valdi::StringBox& text);

    /**
     * The field's frame in its root's coordinates, for a host that puts a native control over it. Empty once the
     * session ended.
     */
    Rect getFieldFrame() const;
    /** The field itself, for a host that asks what a touch landed beside. Null once the session ended. */
    Valdi::Ref<EditableTextLayer> getFieldLayer() const;
    /**
     * Where the field is laid out in its root's coordinates, scrolled as it is but leaving out any transform on
     * the field or the layers around it. A host reports this with the keyboard, so that a field which moves itself
     * clear of the keyboard measures from where it belongs and not from where it has moved to. Empty once the
     * session ended.
     */
    Rect getFieldLayoutFrame() const;
    /** Where getFieldLayoutFrame has the line the caret is on, as much of it as is in sight. */
    Rect getCaretLayoutFrame() const;
    /**
     * The text offset nearest to `point`, which is in the root's coordinates. A point outside the field finds an offset
     * just out of sight, so that selecting on past an edge brings the text along.
     */
    int32_t getOffsetAtPoint(Point point) const;
    /**
     * Where the caret goes from `offset` by the lines the field shows, which only the field knows: the input method
     * wraps the text in its own font, if at all. Asked again from the offset it answered last, it keeps to the column
     * the first move started in, also past shorter lines.
     */
    int32_t getOffsetAfterMotion(int32_t offset, TextCaretMotion motion) const;
    /**
     * Moves text that has more than the field shows, as a wheel does. Returns whether it moved. The text goes back to
     * the caret with the next edit or change of the selection.
     */
    bool scrollBy(Scalar deltaX, Scalar deltaY);
    /**
     * The return key: ends the session when the field closes on return, which a textfield does by default. Returns
     * whether the key also types a newline, which is then for the input method to add with the next update().
     */
    bool commit();
    /** The input method went away without a return: ends the session. */
    void cancel();

private:
    friend EditableTextLayer;

    Valdi::Weak<EditableTextLayer> _layer;
    Valdi::StringBox _initialText;
    TextInputRange _initialSelection;
    TextInputTraits _traits;
    bool _multiline;
    bool _active = true;

    Valdi::Ref<EditableTextLayer> activeLayer() const;
};

/**
 * Shows an input method for the focused editable text layer. A LayerRoot without one leaves its editable layers
 * display-only, as they were before: focusing them does nothing.
 */
class ITextInputHost : public Valdi::SharedPtrRefCountable {
public:
    /**
     * `session`'s field took focus. Another field's session may still be open: a host with one input method cancels it,
     * so that only one field is focused.
     */
    virtual void beginTextInput(const Valdi::Ref<TextInputSession>& session) = 0;
    /** `session`'s field blurred or left the tree, or the host itself committed or cancelled it. */
    virtual void endTextInput(const Valdi::Ref<TextInputSession>& session) = 0;
    /** `session`'s field moved its selection itself, which the input method has to follow. */
    virtual void setSelection(const Valdi::Ref<TextInputSession>& session, TextInputRange selection) = 0;
    /**
     * `session`'s field was given new text by its owner while being edited, for example cleared
     * after a send. The input method has to edit that text from now on, not the text it had.
     */
    virtual void setText(const Valdi::Ref<TextInputSession>& session,
                         const Valdi::StringBox& text,
                         TextInputRange selection) = 0;
    /** `session`'s field changed its traits while being edited, as a password field that shows its text does. */
    virtual void setTraits(const Valdi::Ref<TextInputSession>& /*session*/) {}
};

} // namespace snap::drawing
