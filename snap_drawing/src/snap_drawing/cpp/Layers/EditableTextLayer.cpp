//
//  EditableTextLayer.cpp
//  valdi-skia
//

#include "snap_drawing/cpp/Layers/EditableTextLayer.hpp"

#include "snap_drawing/cpp/Layers/Interfaces/ILayerRoot.hpp"
#include "snap_drawing/cpp/Resources.hpp"
#include "snap_drawing/cpp/Touches/TapGestureRecognizer.hpp"

#include <algorithm>
#include <cmath>
#include <string>
#include <string_view>

namespace snap::drawing {

namespace {

// A type of its own, so a JS onTap on the field, which reuses the layer's SingleTapGestureRecognizer, doesn't replace
// it.
class FocusTapGestureRecognizer final : public TapGestureRecognizer {
public:
    explicit FocusTapGestureRecognizer(const GesturesConfiguration& gesturesConfiguration)
        : TapGestureRecognizer(1, gesturesConfiguration) {}

protected:
    std::string_view getTypeName() const final {
        return "focus tap";
    }
};

// What a secure field shows in place of each UTF-16 code unit of its text, so that offsets stay the same.
constexpr std::string_view kSecureBullet = "\xE2\x80\xA2";

// The caret stands this far after its boundary, and is this wide.
constexpr Scalar kCaretInset = 0.5f;
constexpr Scalar kCaretWidth = 2.0f;
// Room for the caret after the end of a text that scrolls sideways.
constexpr Scalar kCaretRoom = 3.0f;
constexpr Scalar kComposingUnderlineHeight = 1.5f;
// How far outside the field a point still finds text that is scrolled out of sight.
constexpr Scalar kScrollReach = 16.0f;

size_t utf8SequenceLength(unsigned char lead) {
    if (lead < 0x80) {
        return 1;
    }
    if (lead >= 0xF0) {
        return 4;
    }
    return lead >= 0xE0 ? 3 : 2;
}

// A code point outside the basic plane takes four UTF-8 bytes and two UTF-16 code units.
int32_t utf16UnitsOf(unsigned char lead) {
    return lead >= 0xF0 ? 2 : 1;
}

int32_t utf16Length(std::string_view utf8) {
    int32_t length = 0;
    for (size_t i = 0; i < utf8.size(); i += utf8SequenceLength(static_cast<unsigned char>(utf8[i]))) {
        length += utf16UnitsOf(static_cast<unsigned char>(utf8[i]));
    }
    return length;
}

// The text on one line, with offsets kept.
std::string withoutNewlines(std::string_view utf8) {
    std::string out(utf8);
    std::replace_if(
        out.begin(),
        out.end(),
        [](char c) {
            return c == '\n' || c == '\r';
        },
        ' ');
    return out;
}

TextInputRange clampRange(TextInputRange range, int32_t length) {
    const auto start = std::clamp(range.start, 0, length);
    return TextInputRange{start, std::clamp(range.end, start, length)};
}

} // namespace

TextInputSession::TextInputSession(const Valdi::Weak<EditableTextLayer>& layer,
                                   const Valdi::StringBox& text,
                                   TextInputRange selection,
                                   TextInputTraits traits,
                                   bool multiline)
    : _layer(layer),
      _initialText(text),
      _initialSelection(selection),
      _traits(traits),
      _multiline(multiline) {
}

TextInputSession::~TextInputSession() = default;

const Valdi::StringBox& TextInputSession::getInitialText() const {
    return _initialText;
}

Valdi::Ref<EditableTextLayer> TextInputSession::activeLayer() const {
    return _active ? Valdi::strongRef(_layer) : nullptr;
}

TextInputRange TextInputSession::getInitialSelection() const {
    return _initialSelection;
}

const TextInputTraits& TextInputSession::getTraits() const {
    return _traits;
}

bool TextInputSession::isMultiline() const {
    return _multiline;
}

void TextInputSession::update(const Valdi::StringBox& text, TextInputRange selection, TextInputRange composing) {
    if (auto layer = activeLayer(); layer != nullptr) {
        layer->onSessionUpdate(text, selection, composing);
    }
}

void TextInputSession::replaceText(const Valdi::StringBox& text) {
    const auto end = utf16Length(text.toStringView());
    update(text, TextInputRange{end, end}, TextInputRange{});
}

Rect TextInputSession::getFieldFrame() const {
    auto layer = activeLayer();
    return layer != nullptr ? layer->getFrameInRoot() : Rect::makeEmpty();
}

Valdi::Ref<EditableTextLayer> TextInputSession::getFieldLayer() const {
    return activeLayer();
}

Rect TextInputSession::getFieldLayoutFrame() const {
    auto layer = activeLayer();
    return layer != nullptr ? layer->getLayoutFrameInRoot() : Rect::makeEmpty();
}

Rect TextInputSession::getCaretLayoutFrame() const {
    auto layer = activeLayer();
    return layer != nullptr ? layer->getCaretLayoutFrameInRoot() : Rect::makeEmpty();
}

bool TextInputSession::scrollBy(Scalar deltaX, Scalar deltaY) {
    auto layer = activeLayer();
    return layer != nullptr && layer->scrollBy(deltaX, deltaY);
}

int32_t TextInputSession::getOffsetAtPoint(Point point) const {
    auto layer = activeLayer();
    // Into the field's own coordinates through the layer tree: subtracting where the field starts would leave
    // out a scale on the field or on anything around it.
    return layer != nullptr ? layer->getOffsetAtPoint(layer->convertPointFromWindow(point)) : 0;
}

int32_t TextInputSession::getOffsetAfterMotion(int32_t offset, TextCaretMotion motion) const {
    auto layer = activeLayer();
    return layer != nullptr ? layer->getOffsetAfterMotion(offset, motion) : offset;
}

bool TextInputSession::commit() {
    auto layer = activeLayer();
    return layer != nullptr && layer->onSessionCommit();
}

void TextInputSession::cancel() {
    if (auto layer = activeLayer(); layer != nullptr) {
        layer->endEditing(EditTextEndReason::DismissKeyPress);
    }
}

EditableTextLayer::EditableTextLayer(const Ref<Resources>& resources)
    : Layer(resources),
      _viewport(makeLayer<Layer>(resources)),
      _textLayer(makeLayer<TextLayer>(resources)) {
    _textLayer->setLineBreakStrategy(LineBreakStrategy::ByWordOrCharacter);
    _textLayer->setIncludesCaretMap(true);
    updateDisplayedText();
}

EditableTextLayer::~EditableTextLayer() {
    if (_session != nullptr) {
        _session->_active = false;
        _sessionHost->endTextInput(_session);
    }
}

void EditableTextLayer::onInitialize() {
    Layer::onInitialize();
    addChild(_viewport);
    _viewport->addChild(_textLayer);
    layoutTextLayer();
}

Size EditableTextLayer::sizeThatFits(Size maxSize) {
    return _textLayer->sizeThatFits(maxSize);
}

void EditableTextLayer::setText(const Valdi::StringBox& text) {
    if (_value != text || _attributedValue != nullptr) {
        _value = text;
        _attributedValue = nullptr;
        const auto end = utf16Length(text.toStringView());
        updateSelection(TextInputRange{end, end});
        _composing = TextInputRange{};
        updateDisplayedText();
        if (_session != nullptr) {
            _sessionHost->setText(_session, _value, _selection);
        }
    }
}

void EditableTextLayer::setAttributedText(const Valdi::Ref<AttributedText>& attributedText) {
    if (_attributedValue != attributedText) {
        _attributedValue = attributedText;
        _value = Valdi::StringBox();
        updateDisplayedText();
    }
}

TextLayer& EditableTextLayer::getTextLayer() {
    return *_textLayer;
}

Layer& EditableTextLayer::getChildInsertionLayer() {
    return *_textLayer;
}

void EditableTextLayer::setTextColor(Color textColor) {
    if (_textColor != textColor) {
        _textColor = textColor;
        updateDisplayedText();
    }
}

void EditableTextLayer::setPlaceholder(const Valdi::StringBox& placeholder) {
    if (_placeholder != placeholder) {
        _placeholder = placeholder;
        updateDisplayedText();
    }
}

void EditableTextLayer::setPlaceholderColor(Color placeholderColor) {
    if (_placeholderColor != placeholderColor) {
        _placeholderColor = placeholderColor;
        updateDisplayedText();
    }
}

const Valdi::StringBox& EditableTextLayer::getText() const {
    return _value;
}

bool EditableTextLayer::isFocused() const {
    return _session != nullptr;
}

TextInputRange EditableTextLayer::getSelection() const {
    return _selection;
}

void EditableTextLayer::setSelection(TextInputRange selection) {
    selection = clampRange(selection, utf16Length(_value.toStringView()));
    if (_selection == selection) {
        return;
    }
    updateSelection(selection);
    scrollToCaret();
    setNeedsDisplay();
    if (_session != nullptr) {
        _sessionHost->setSelection(_session, selection);
    }
}

TextInputRange EditableTextLayer::getComposingRange() const {
    return _composing;
}

void EditableTextLayer::setTraits(TextInputTraits traits) {
    if (_traits == traits) {
        return;
    }
    const auto securityChanged = _traits.isSecure() != traits.isSecure();
    _traits = traits;
    if (securityChanged) {
        updateDisplayedText();
    }
    if (_session != nullptr) {
        _session->_traits = traits;
        _sessionHost->setTraits(_session);
    }
}

const TextInputTraits& EditableTextLayer::getTraits() const {
    return _traits;
}

void EditableTextLayer::setCaretColor(std::optional<Color> caretColor) {
    if (_caretColor != caretColor) {
        _caretColor = caretColor;
        setNeedsDisplay();
    }
}

const std::optional<Color>& EditableTextLayer::getCaretColor() const {
    return _caretColor;
}

void EditableTextLayer::setNumberOfLines(int numberOfLines) {
    if (_numberOfLines != numberOfLines) {
        _numberOfLines = numberOfLines;
        layoutTextLayer();
    }
}

void EditableTextLayer::setAcceptsNewlines(bool acceptsNewlines) {
    _acceptsNewlines = acceptsNewlines;
}

bool EditableTextLayer::wraps() const {
    return _numberOfLines != 1;
}

bool EditableTextLayer::takesNewlines() const {
    return wraps() && _acceptsNewlines;
}

void EditableTextLayer::updateSelection(TextInputRange selection) {
    _followsSelectionStart = selection.start != _selection.start && selection.end == _selection.end;
    _followsCaret = true;
    _selection = selection;
    if (_lastLineMotion.has_value() && selection.start != _lastLineMotion->offset &&
        selection.end != _lastLineMotion->offset) {
        _lastLineMotion = std::nullopt;
    }
}

Rect EditableTextLayer::getCaretRectAt(int32_t offset) {
    // The caret of an empty field stands before its placeholder.
    const auto& origin = _textLayer->getFrame();
    return _textLayer->getCaretRect(_showingPlaceholder ? 0 : offset).makeOffset(origin.left, origin.top);
}

std::optional<Rect> EditableTextLayer::getCaretRect() {
    if (!isFocused() || !_selection.isEmpty()) {
        return std::nullopt;
    }
    const auto& frame = getFrame();
    const auto line = getCaretRectAt(_selection.end);
    const auto top = std::max<Scalar>(line.top, 0);
    const auto bottom = std::min(line.bottom, frame.height());
    if (bottom <= top || line.left < -kCaretRoom || line.left > frame.width() + kCaretRoom) {
        return std::nullopt;
    }
    // Inside the field also at the end of a text as wide as it
    const auto left = std::max<Scalar>(std::min(line.left + kCaretInset, frame.width() - kCaretWidth - kCaretInset), 0);
    return Rect::makeLTRB(left, top, left + kCaretWidth, bottom);
}

std::vector<Rect> EditableTextLayer::getSelectionRects() {
    if (!isFocused() || _showingPlaceholder || _selection.isEmpty()) {
        return {};
    }
    const auto& frame = getFrame();
    const auto& origin = _textLayer->getFrame();
    const auto bounds = Rect::makeXYWH(0, 0, frame.width(), frame.height());
    std::vector<Rect> rects;
    for (const auto& rect : _textLayer->getTextRangeRects(_selection.start, _selection.end)) {
        const auto visible = rect.makeOffset(origin.left, origin.top).intersection(bounds);
        if (!visible.isEmpty()) {
            rects.emplace_back(visible);
        }
    }
    return rects;
}

std::vector<Rect> EditableTextLayer::getComposingUnderlineRects() {
    if (!isFocused() || _showingPlaceholder || _composing.isEmpty()) {
        return {};
    }
    const auto& frame = getFrame();
    const auto& origin = _textLayer->getFrame();
    const auto bounds = Rect::makeXYWH(0, 0, frame.width(), frame.height());
    std::vector<Rect> rects;
    for (auto rect : _textLayer->getTextRangeRects(_composing.start, _composing.end)) {
        rect.top = rect.bottom - kComposingUnderlineHeight;
        const auto visible = rect.makeOffset(origin.left, origin.top).intersection(bounds);
        if (!visible.isEmpty()) {
            rects.emplace_back(visible);
        }
    }
    return rects;
}

int32_t EditableTextLayer::getOffsetAtPoint(Point point) {
    if (_showingPlaceholder) {
        return 0;
    }
    const auto& frame = getFrame();
    const auto& origin = _textLayer->getFrame();
    const auto x = std::clamp(point.x, -kScrollReach, frame.width() + kScrollReach);
    const auto y = std::clamp(point.y, -kScrollReach, frame.height() + kScrollReach);
    return _textLayer->getTextOffsetAtPoint(Point::make(x - origin.left, y - origin.top));
}

int32_t EditableTextLayer::getOffsetAfterMotion(int32_t offset, TextCaretMotion motion) {
    if (_showingPlaceholder) {
        return 0;
    }
    if (motion == TextCaretMotion::LineStart || motion == TextCaretMotion::LineEnd) {
        return _textLayer->getTextOffsetAfterMotion(offset, motion, 0);
    }
    const auto continues = _lastLineMotion.has_value() && _lastLineMotion->offset == offset;
    const auto x = continues ? _lastLineMotion->x : _textLayer->getCaretRect(offset).left;
    const auto moved = _textLayer->getTextOffsetAfterMotion(offset, motion, x);
    _lastLineMotion = LineMotion{moved, x};
    return moved;
}

bool EditableTextLayer::setFocused(bool focused) {
    _focusPending = focused && _enabled && _session == nullptr;
    if (_focusPending) {
        beginEditing();
    } else if (!focused && _session != nullptr) {
        endEditing(EditTextEndReason::Unknown);
    }
    return isFocused();
}

void EditableTextLayer::setEnabled(bool enabled) {
    _enabled = enabled;
    if (!enabled) {
        _focusPending = false;
        if (_session != nullptr) {
            endEditing(EditTextEndReason::Unknown);
        }
    }
}

void EditableTextLayer::setClosesWhenReturnKeyPressed(bool closesWhenReturnKeyPressed) {
    _closesWhenReturnKeyPressed = closesWhenReturnKeyPressed;
}

void EditableTextLayer::setListener(const Ref<EditableTextLayerListener>& listener) {
    _listener = listener;
}

const Ref<EditableTextLayerListener>& EditableTextLayer::getListener() const {
    return _listener;
}

bool EditableTextLayer::hasValue() const {
    if (_attributedValue != nullptr) {
        return !_attributedValue->isContentEmpty();
    }

    return !_value.isEmpty();
}

void EditableTextLayer::updateDisplayedText() {
    _lastLineMotion = std::nullopt;
    if (hasValue()) {
        _showingPlaceholder = false;
        _textLayer->setTextColor(_textColor);
        if (_attributedValue != nullptr) {
            _textLayer->setAttributedText(_attributedValue);
        } else if (_traits.isSecure()) {
            std::string bullets;
            const auto length = utf16Length(_value.toStringView());
            bullets.reserve(static_cast<size_t>(length) * kSecureBullet.size());
            for (int32_t i = 0; i < length; i++) {
                bullets.append(kSecureBullet);
            }
            _textLayer->setText(Valdi::StringCache::getGlobal().makeString(bullets));
        } else {
            _textLayer->setText(_value);
        }
    } else {
        _showingPlaceholder = true;
        _textLayer->setTextColor(_placeholderColor);
        _textLayer->setText(_placeholder);
    }
    layoutTextLayer();
}

void EditableTextLayer::onBoundsChanged() {
    Layer::onBoundsChanged();
    _followsCaret = true;
    layoutTextLayer();
}

void EditableTextLayer::onLayout() {
    Layer::onLayout();
    layoutTextLayer();
}

void EditableTextLayer::onRightToLeftChanged() {
    Layer::onRightToLeftChanged();
    _textLayer->setRightToLeft(isRightToLeft());
}

void EditableTextLayer::onRootChanged(ILayerRoot* root) {
    if (_session != nullptr && root != getRoot()) {
        endEditing(EditTextEndReason::Unknown);
    }
    Layer::onRootChanged(root);

    // Only roots that can edit get the tap, so the field takes no touches anywhere else.
    if (_focusTap == nullptr && root != nullptr && root->getTextInputHost() != nullptr) {
        auto focusTap = Valdi::makeShared<FocusTapGestureRecognizer>(getResources()->getGesturesConfiguration());
        auto weakSelf = Valdi::weakRef(this);
        focusTap->setShouldBeginListener([weakSelf](const auto& /*gesture*/, const auto& /*location*/) {
            auto self = Valdi::strongRef(weakSelf);
            // A tap on an already focused field is taken too, or it falls through to a parent that may dismiss the
            // keyboard.
            return self != nullptr && self->_enabled;
        });
        focusTap->setListener([weakSelf](const auto& /*gesture*/, auto state, const auto& location) {
            if (state != GestureRecognizerStateEnded) {
                return;
            }
            if (auto self = Valdi::strongRef(weakSelf); self != nullptr) {
                self->onFocusTap(location);
            }
        });
        _focusTap = focusTap;
        addGestureRecognizer(focusTap);
    } else if (_focusTap != nullptr && (root == nullptr || root->getTextInputHost() == nullptr)) {
        removeGestureRecognizer(_focusTap);
        _focusTap = nullptr;
    }
    if (_focusPending) {
        beginEditing();
    }
}

void EditableTextLayer::layoutTextLayer() {
    const auto& frame = getFrame();
    const auto size = Size::make(frame.width(), frame.height());
    const auto editing = isFocused() && !_showingPlaceholder;
    _viewport->setFrame(Rect::makeXYWH(0, 0, size.width, size.height));
    _textLayer->setNumberOfLines(editing && wraps() ? 0 : _numberOfLines);

    // Text that has room is laid out as it is at rest. One that hasn't gets all the room it needs and scrolls, where at
    // rest it ends with an ellipsis.
    _overflows = editing && !_textLayer->textFitsIn(size);
    auto textSize = size;
    if (_overflows) {
        if (wraps()) {
            textSize.height = std::max(size.height, _textLayer->measureWholeText(size.width).height);
        } else {
            textSize.width = std::max(size.width, _textLayer->measureWholeText(std::nullopt).width + kCaretRoom);
        }
    }
    _viewport->setClipsToBounds(_overflows);
    _textLayer->setFrame(Rect::makeXYWH(-_scrollOffset.x, -_scrollOffset.y, textSize.width, textSize.height));
    if (_overflows && _followsCaret) {
        scrollToCaret();
    } else {
        setScrollOffset(_scrollOffset);
    }
}

void EditableTextLayer::setScrollOffset(Point offset) {
    const auto& frame = getFrame();
    const auto& textFrame = _textLayer->getFrame();
    const auto displayScale = getResources()->getDisplayScale();
    // On whole pixels, where the text is as sharp as at rest
    const auto clampToPixels = [&](Scalar value, Scalar max) {
        return std::clamp<Scalar>(std::round(value * displayScale) / displayScale, 0, std::max<Scalar>(max, 0));
    };
    _scrollOffset = Point::makeEmpty();
    if (_overflows) {
        _scrollOffset = Point::make(clampToPixels(offset.x, textFrame.width() - frame.width()),
                                    clampToPixels(offset.y, textFrame.height() - frame.height()));
    }
    _textLayer->setFrame(Rect::makeXYWH(-_scrollOffset.x, -_scrollOffset.y, textFrame.width(), textFrame.height()));
}

void EditableTextLayer::scrollToCaret() {
    if (!_overflows) {
        return;
    }
    const auto& frame = getFrame();
    const auto caret = _textLayer->getCaretRect(_followsSelectionStart ? _selection.start : _selection.end);
    // As little as brings the caret into sight
    const auto reveal = [](Scalar offset, Scalar start, Scalar end, Scalar extent) {
        return std::min(std::max(offset, end - extent), start);
    };
    setScrollOffset(Point::make(reveal(_scrollOffset.x, caret.left, caret.left + kCaretRoom, frame.width()),
                                reveal(_scrollOffset.y, caret.top, caret.bottom, frame.height())));
}

bool EditableTextLayer::scrollBy(Scalar deltaX, Scalar deltaY) {
    const auto before = _scrollOffset;
    setScrollOffset(Point::make(_scrollOffset.x + deltaX, _scrollOffset.y + deltaY));
    if (_scrollOffset == before) {
        return false;
    }
    _followsCaret = false;
    setNeedsDisplay();
    return true;
}

void EditableTextLayer::onFocusTap(Point location) {
    if (_attributedValue != nullptr) {
        setFocused(true);
        return;
    }
    // Where the tap is in the text as it is shown now, before focusing lays it out for editing
    const auto offset = getOffsetAtPoint(location);
    const auto selection = TextInputRange{offset, offset};
    const auto moved = _selection != selection;
    if (isFocused()) {
        setSelection(selection);
    } else {
        updateSelection(selection);
        setFocused(true);
    }
    if (moved && isFocused() && _listener != nullptr) {
        _listener->onSelectionChange(*this);
    }
}

void EditableTextLayer::beginEditing() {
    auto* root = getRoot();
    auto* host = root != nullptr ? root->getTextInputHost() : nullptr;
    if (!_enabled || host == nullptr) {
        return;
    }
    _focusPending = false;
    _selection = clampRange(_selection, utf16Length(_value.toStringView()));
    _session = Valdi::makeShared<TextInputSession>(Valdi::weakRef(this), _value, _selection, _traits, wraps());
    _sessionHost = Valdi::Ref<ITextInputHost>(host);
    _followsCaret = true;
    layoutTextLayer();
    _sessionHost->beginTextInput(_session);
    if (_listener != nullptr) {
        _listener->onEditBegin(*this);
    }
}

void EditableTextLayer::endEditing(EditTextEndReason reason) {
    auto session = std::move(_session);
    auto host = std::move(_sessionHost);
    if (session == nullptr) {
        return;
    }
    session->_active = false;
    _composing = TextInputRange{};
    // Back to the start of the text
    layoutTextLayer();
    setNeedsDisplay();
    host->endTextInput(session);
    if (_listener != nullptr) {
        _listener->onEditEnd(*this, reason);
    }
}

void EditableTextLayer::onSessionUpdate(const Valdi::StringBox& newText,
                                        TextInputRange selection,
                                        TextInputRange composing) {
    auto text = newText;
    const auto hasNewlines = newText.toStringView().find_first_of("\r\n") != std::string_view::npos;
    if (hasNewlines && !takesNewlines()) {
        text = Valdi::StringCache::getGlobal().makeString(withoutNewlines(newText.toStringView()));
    }
    const auto length = utf16Length(text.toStringView());
    selection = clampRange(selection, length);
    composing = clampRange(composing, length);
    const auto textChanged = _value != text || _attributedValue != nullptr;
    const auto selectionChanged = _selection != selection;
    if (!textChanged && !selectionChanged && _composing == composing) {
        return;
    }
    _value = text;
    _attributedValue = nullptr;
    if (selectionChanged || textChanged) {
        updateSelection(selection);
    }
    _composing = composing;
    if (textChanged) {
        updateDisplayedText();
    } else {
        scrollToCaret();
    }
    setNeedsDisplay();
    if (text != newText) {
        _sessionHost->setText(_session, text, selection);
    }
    if (_listener == nullptr) {
        return;
    }
    if (textChanged) {
        _listener->onChange(*this);
    }
    if (selectionChanged) {
        _listener->onSelectionChange(*this);
    }
}

Rect EditableTextLayer::getFrameInRoot() const {
    // As large as it shows: a scale on the field or around it scales the frame too.
    return const_cast<EditableTextLayer*>(this)->getAbsoluteVisualFrame();
}

Rect EditableTextLayer::getLayoutFrameInRoot() const {
    // Frames only: a scroll moves its content by the content layer's frame, so the result follows scrolling,
    // while translation and scale are left out.
    auto origin = Point::make(0, 0);
    for (Valdi::Ref<Layer> layer(const_cast<EditableTextLayer*>(this)); layer != nullptr;
         layer = Valdi::castOrNull<Layer>(layer->getParent())) {
        const auto& layerFrame = layer->getFrame();
        origin = origin.makeOffset(layerFrame.left, layerFrame.top);
    }
    const auto& frame = getFrame();
    return Rect::makeXYWH(origin.x, origin.y, frame.width(), frame.height());
}

Rect EditableTextLayer::getCaretLayoutFrameInRoot() {
    const auto field = getLayoutFrameInRoot();
    const auto caret = getCaretRectAt(_followsSelectionStart ? _selection.start : _selection.end);
    if (caret.bottom <= caret.top) {
        return field;
    }
    const auto x = std::clamp<Scalar>(caret.left, 0, field.width());
    return Rect::makeLTRB(field.left + x,
                          field.top + std::clamp<Scalar>(caret.top, 0, field.height()),
                          field.left + x,
                          field.top + std::clamp<Scalar>(caret.bottom, 0, field.height()));
}

bool EditableTextLayer::onSessionCommit() {
    // The listener may end the session, or start another
    const auto session = _session;
    if (_listener != nullptr) {
        _listener->onReturn(*this);
    }
    if (_session != session) {
        return false;
    }
    if (_closesWhenReturnKeyPressed) {
        endEditing(EditTextEndReason::ReturnKeyPress);
        return false;
    }
    return takesNewlines();
}

} // namespace snap::drawing
