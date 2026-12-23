//
//  EditableTextLayer.cpp
//  valdi-skia
//

#include "snap_drawing/cpp/Layers/EditableTextLayer.hpp"

#include "snap_drawing/cpp/Layers/Interfaces/ILayerRoot.hpp"
#include "snap_drawing/cpp/Resources.hpp"
#include "snap_drawing/cpp/Touches/TapGestureRecognizer.hpp"

#ifdef SNAP_DRAWING_BACKEND_GLASS
#include "valdi_glass/emoji_clusters.hpp"
#endif

#include <algorithm>
#include <cmath>
#include <limits>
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

// The byte at which UTF-16 offset `offset` falls, moved back to the start of its code point.
size_t utf8OffsetOf(std::string_view utf8, int32_t offset) {
    size_t i = 0;
    int32_t units = 0;
    while (i < utf8.size()) {
        const auto lead = static_cast<unsigned char>(utf8[i]);
        if (units + utf16UnitsOf(lead) > offset) {
            break;
        }
        units += utf16UnitsOf(lead);
        i += utf8SequenceLength(lead);
    }
    return std::min(i, utf8.size());
}

TextInputRange clampRange(TextInputRange range, int32_t length) {
    const auto start = std::clamp(range.start, 0, length);
    return TextInputRange{start, std::clamp(range.end, start, length)};
}

} // namespace

TextInputSession::TextInputSession(const Valdi::Weak<EditableTextLayer>& layer,
                                   const Valdi::StringBox& text,
                                   TextInputRange selection,
                                   bool secure)
    : _layer(layer), _initialText(text), _initialSelection(selection), _secure(secure) {}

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

bool TextInputSession::isSecure() const {
    return _secure;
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

Rect TextInputSession::getFieldLayoutFrame() const {
    auto layer = activeLayer();
    return layer != nullptr ? layer->getLayoutFrameInRoot() : Rect::makeEmpty();
}

int32_t TextInputSession::getOffsetAtPoint(Point point) const {
    auto layer = activeLayer();
    return layer != nullptr ? layer->getOffsetAtX(point.x - layer->getFrameInRoot().left) : 0;
}

void TextInputSession::commit() {
    if (auto layer = activeLayer(); layer != nullptr) {
        layer->onSessionCommit();
    }
}

void TextInputSession::cancel() {
    if (auto layer = activeLayer(); layer != nullptr) {
        layer->endEditing(EditTextEndReason::DismissKeyPress);
    }
}

EditableTextLayer::EditableTextLayer(const Ref<Resources>& resources)
    : Layer(resources), _textLayer(makeLayer<TextLayer>(resources)) {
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
    addChild(_textLayer);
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
        _selection = TextInputRange{end, end};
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
    _selection = selection;
    setNeedsDisplay();
    if (_session != nullptr) {
        _sessionHost->setSelection(_session, selection);
    }
}

TextInputRange EditableTextLayer::getComposingRange() const {
    return _composing;
}

void EditableTextLayer::setSecure(bool secure) {
    if (_secure != secure) {
        _secure = secure;
        updateDisplayedText();
    }
}

bool EditableTextLayer::isSecure() const {
    return _secure;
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

Scalar EditableTextLayer::getOffsetX(int32_t offset) {
    if (_showingPlaceholder) {
        return _textLayer->getTextBoundaryX(0);
    }
    const auto text = _textLayer->getText().toStringView();
    const auto index = static_cast<size_t>(std::clamp(offset, 0, utf16Length(text)));
    if (_offsetXs.size() <= index) {
        _offsetXs.resize(index + 1, std::numeric_limits<Scalar>::quiet_NaN());
    }
    if (std::isnan(_offsetXs[index])) {
        auto boundary = static_cast<int32_t>(index);
#ifdef SNAP_DRAWING_BACKEND_GLASS
        // An emoji is one box: an offset inside one, which an input method may still report, is at its start.
        boundary = valdi_glass::cluster_boundary_at_or_before(text, boundary);
#endif
        _offsetXs[index] = _textLayer->getTextBoundaryX(utf8OffsetOf(text, boundary));
    }
    return _offsetXs[index];
}

int32_t EditableTextLayer::getOffsetAtX(Scalar x) {
    if (_showingPlaceholder) {
        return 0;
    }
    const auto text = _textLayer->getText().toStringView();
    int32_t nearest = 0;
    auto nearestDistance = std::abs(getOffsetX(0) - x);
#ifdef SNAP_DRAWING_BACKEND_GLASS
    // A caret goes before or after an emoji, a flag or a joined sequence, never inside one.
    for (const auto& cluster : valdi_glass::segment_clusters(text)) {
        const auto distance = std::abs(getOffsetX(cluster.utf16_end) - x);
        if (distance < nearestDistance) {
            nearest = cluster.utf16_end;
            nearestDistance = distance;
        }
    }
    return nearest;
#else
    int32_t offset = 0;
    for (size_t i = 0; i < text.size();) {
        const auto lead = static_cast<unsigned char>(text[i]);
        i += utf8SequenceLength(lead);
        offset += utf16UnitsOf(lead);
        const auto distance = std::abs(getOffsetX(offset) - x);
        if (distance < nearestDistance) {
            nearest = offset;
            nearestDistance = distance;
        }
    }
    return nearest;
#endif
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
    _offsetXs.clear();
    if (hasValue()) {
        _showingPlaceholder = false;
        _textLayer->setTextColor(_textColor);
        if (_attributedValue != nullptr) {
            _textLayer->setAttributedText(_attributedValue);
        } else if (_secure) {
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
}

void EditableTextLayer::onBoundsChanged() {
    Layer::onBoundsChanged();
    _offsetXs.clear();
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
        focusTap->setListener([weakSelf](const auto& /*gesture*/, auto state, const auto& /*location*/) {
            if (state != GestureRecognizerStateEnded) {
                return;
            }
            if (auto self = Valdi::strongRef(weakSelf); self != nullptr) {
                self->setFocused(true);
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
    _textLayer->setFrame(Rect::makeXYWH(0, 0, frame.width(), frame.height()));
}

void EditableTextLayer::beginEditing() {
    auto* root = getRoot();
    auto* host = root != nullptr ? root->getTextInputHost() : nullptr;
    if (!_enabled || host == nullptr) {
        return;
    }
    _focusPending = false;
    _selection = clampRange(_selection, utf16Length(_value.toStringView()));
    _session = Valdi::makeShared<TextInputSession>(Valdi::weakRef(this), _value, _selection, _secure);
    _sessionHost = Valdi::Ref<ITextInputHost>(host);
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
    setNeedsDisplay();
    host->endTextInput(session);
    if (_listener != nullptr) {
        _listener->onEditEnd(*this, reason);
    }
}

void EditableTextLayer::onSessionUpdate(const Valdi::StringBox& text,
                                        TextInputRange selection,
                                        TextInputRange composing) {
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
    _selection = selection;
    _composing = composing;
    if (textChanged) {
        updateDisplayedText();
    }
    setNeedsDisplay();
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
    auto origin = Point::make(0, 0);
    for (Valdi::Ref<Layer> layer(const_cast<EditableTextLayer*>(this)); layer != nullptr;
         layer = Valdi::castOrNull<Layer>(layer->getParent())) {
        origin = layer->convertPointToParent(origin);
    }
    const auto& frame = getFrame();
    return Rect::makeXYWH(origin.x, origin.y, frame.width(), frame.height());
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

void EditableTextLayer::onSessionCommit() {
    if (_listener != nullptr) {
        _listener->onReturn(*this);
    }
    if (_closesWhenReturnKeyPressed) {
        endEditing(EditTextEndReason::ReturnKeyPress);
    }
}

} // namespace snap::drawing
