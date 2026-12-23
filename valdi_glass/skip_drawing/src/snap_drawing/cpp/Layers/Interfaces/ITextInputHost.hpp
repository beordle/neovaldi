//
//  ITextInputHost.hpp
//  snap_drawing
//

#pragma once

#include "snap_drawing/cpp/Utils/Geometry.hpp"
#include "valdi_core/cpp/Utils/Shared.hpp"
#include "valdi_core/cpp/Utils/StringBox.hpp"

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
                     bool secure);
    ~TextInputSession() override;

    /** The field's text when it took focus. */
    const Valdi::StringBox& getInitialText() const;

    /** The field's selection when it took focus. */
    TextInputRange getInitialSelection() const;
    /** Whether the field hides what is typed, as a password field does. */
    bool isSecure() const;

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
    /**
     * Where the field is laid out in its root's coordinates, scrolled as it is but leaving out any transform on
     * the field or the layers around it. A host reports this with the keyboard, so that a field which moves itself
     * clear of the keyboard measures from where it belongs and not from where it has moved to. Empty once the
     * session ended.
     */
    Rect getFieldLayoutFrame() const;
    /** The text offset nearest to `point`, which is in the root's coordinates. */
    int32_t getOffsetAtPoint(Point point) const;
    /** The return key: ends the session when the field closes on return, which a textfield does by default. */
    void commit();
    /** The input method went away without a return: ends the session. */
    void cancel();

private:
    friend EditableTextLayer;

    Valdi::Weak<EditableTextLayer> _layer;
    Valdi::StringBox _initialText;
    TextInputRange _initialSelection;
    bool _secure;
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
};

} // namespace snap::drawing
