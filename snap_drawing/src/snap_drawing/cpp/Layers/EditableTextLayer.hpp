//
//  EditableTextLayer.hpp
//  valdi-skia
//

#pragma once

#include "snap_drawing/cpp/Layers/Interfaces/IChildInsertionLayerProvider.hpp"
#include "snap_drawing/cpp/Layers/Interfaces/ITextInputHost.hpp"
#include "snap_drawing/cpp/Layers/TextLayer.hpp"

#include <optional>
#include <vector>

namespace snap::drawing {

class TapGestureRecognizer;

/** Why a field stopped editing, with the values of valdi_tsx's EditTextUnfocusReason. */
enum class EditTextEndReason {
    Unknown = 0,
    ReturnKeyPress = 1,
    DismissKeyPress = 2,
};

class EditableTextLayer;

/** Hears a field's focus and edits, which happen only under a root with an ITextInputHost. */
class EditableTextLayerListener : public Valdi::SimpleRefCountable {
public:
    virtual void onEditBegin(EditableTextLayer& layer) = 0;
    virtual void onChange(EditableTextLayer& layer) = 0;
    virtual void onSelectionChange(EditableTextLayer& layer) = 0;
    virtual void onReturn(EditableTextLayer& layer) = 0;
    virtual void onEditEnd(EditableTextLayer& layer, EditTextEndReason reason) = 0;
};

/**
 * A textfield or textview. It is editable only under a root with an ITextInputHost: a tap on it, or setFocused(true),
 * opens a TextInputSession with that host, whose edits change the text and reach the listener. Under any other root
 * it only displays its text.
 */
class EditableTextLayer : public Layer, public IChildInsertionLayerProvider {
public:
    explicit EditableTextLayer(const Ref<Resources>& resources);
    ~EditableTextLayer() override;

    void onInitialize() override;
    Size sizeThatFits(Size maxSize) override;

    void setText(const Valdi::StringBox& text);
    void setAttributedText(const Valdi::Ref<AttributedText>& attributedText);

    TextLayer& getTextLayer();
    Layer& getChildInsertionLayer() override;

    void setTextColor(Color textColor);

    void setPlaceholder(const Valdi::StringBox& placeholder);

    void setPlaceholderColor(Color placeholderColor);

    /** The plain text, which edits replace an attributed value with. */
    const Valdi::StringBox& getText() const;

    bool isFocused() const;
    /**
     * Returns whether the field is focused afterwards. Asked before the field is in a tree with a text input host, it
     * focuses once it is; it can't while disabled.
     */
    bool setFocused(bool focused);
    /** The caret, or the selected range, which follows the text's end until an input method or setSelection moves it. */
    TextInputRange getSelection() const;
    /** Moves the selection, which a focused field's input method follows. */
    void setSelection(TextInputRange selection);
    /** The range the input method is still composing, empty when it composes nothing. */
    TextInputRange getComposingRange() const;

    /** What the input method is told of the field. One with a secure content shows a bullet for each character. */
    void setTraits(TextInputTraits traits);
    const TextInputTraits& getTraits() const;

    /** The colour of the caret and, dimmed, of the selection. Without one, whoever draws them picks. */
    void setCaretColor(std::optional<Color> caretColor);
    const std::optional<Color>& getCaretColor() const;

    /**
     * What to draw over the text of a focused field, in points from the layer's top left corner and within its bounds:
     * the caret, unless a range is selected or the caret is scrolled out of sight; the selected range, one rectangle a
     * line; and the underline of what the input method is composing, one a line too.
     */
    std::optional<Rect> getCaretRect();
    std::vector<Rect> getSelectionRects();
    std::vector<Rect> getComposingUnderlineRects();

    /**
     * How many lines the text is laid out on, 0 for as many as it needs. With any number but 1 the text wraps. While a
     * wrapping field is edited, the lines past that number scroll.
     */
    void setNumberOfLines(int numberOfLines);
    /** Whether a field that wraps takes newlines, from the return key or pasted. It does by default. */
    void setAcceptsNewlines(bool acceptsNewlines);

    /** A disabled field blurs, and ignores taps and setFocused(true). */
    void setEnabled(bool enabled);
    /** Whether the return key ends editing, as it does for a textfield by default. */
    void setClosesWhenReturnKeyPressed(bool closesWhenReturnKeyPressed);

    void setListener(const Ref<EditableTextLayerListener>& listener);
    const Ref<EditableTextLayerListener>& getListener() const;

protected:
    void onBoundsChanged() override;
    void onLayout() override;
    void onRightToLeftChanged() override;
    void onRootChanged(ILayerRoot* root) override;

private:
    friend TextInputSession;

    // Clips the text layer, which is larger than the field and moved while the text scrolls.
    Ref<Layer> _viewport;
    Ref<TextLayer> _textLayer;
    Valdi::StringBox _value;
    Valdi::Ref<AttributedText> _attributedValue;
    Valdi::StringBox _placeholder;
    Color _textColor = Color::black();
    Color _placeholderColor = Color::makeARGB(0xFF, 0xB3, 0xB3, 0xB3);
    bool _showingPlaceholder = false;

    bool _enabled = true;
    bool _closesWhenReturnKeyPressed = true;
    bool _focusPending = false;
    TextInputTraits _traits;
    TextInputRange _selection;
    TextInputRange _composing;
    std::optional<Color> _caretColor;
    int _numberOfLines = 1;
    bool _acceptsNewlines = true;
    // How far the text is scrolled while it is edited and has more than the field shows. At rest it isn't.
    Point _scrollOffset = Point::makeEmpty();
    bool _overflows = false;
    // Whether the caret is kept in sight, until the user scrolls away from it.
    bool _followsCaret = true;
    // Whether the selection was last moved by its start, which is then the end that is kept in sight.
    bool _followsSelectionStart = false;
    // The column a move to another line keeps to, for as long as the next one starts where it ended.
    struct LineMotion {
        int32_t offset = 0;
        Scalar x = 0;
    };
    std::optional<LineMotion> _lastLineMotion;
    Ref<TextInputSession> _session;
    // The host the session was opened with, which it ends with even after the field left the tree.
    Ref<ITextInputHost> _sessionHost;
    Ref<TapGestureRecognizer> _focusTap;
    Ref<EditableTextLayerListener> _listener;

    bool hasValue() const;
    bool wraps() const;
    bool takesNewlines() const;
    void updateDisplayedText();
    void updateSelection(TextInputRange selection);
    void layoutTextLayer();
    void setScrollOffset(Point offset);
    void scrollToCaret();
    bool scrollBy(Scalar deltaX, Scalar deltaY);
    Rect getCaretRectAt(int32_t offset);
    int32_t getOffsetAtPoint(Point point);
    int32_t getOffsetAfterMotion(int32_t offset, TextCaretMotion motion);

    void beginEditing();
    void endEditing(EditTextEndReason reason);

    void onSessionUpdate(const Valdi::StringBox& text, TextInputRange selection, TextInputRange composing);
    Rect getFrameInRoot() const;
    Rect getLayoutFrameInRoot() const;
    Rect getCaretLayoutFrameInRoot();
    void onFocusTap(Point location);
    bool onSessionCommit();
};

} // namespace snap::drawing
