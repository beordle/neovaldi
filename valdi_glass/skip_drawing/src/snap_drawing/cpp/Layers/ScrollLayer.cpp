//
//  ScrollLayer.cpp
//  valdi-skia
//
//  Created by Simon Corsin on 6/28/20.
//

#include "snap_drawing/cpp/Layers/ScrollLayer.hpp"

#include "valdi_core/cpp/Utils/Marshaller.hpp"
#include "valdi_core/cpp/Utils/ValueFunction.hpp"

#include "snap_drawing/cpp/Animations/Animation.hpp"
#include "snap_drawing/cpp/Animations/ValueInterpolators.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"
#include "valdi_core/cpp/Utils/LoggerUtils.hpp"

#include "snap_drawing/cpp/Layers/Scroll/IScroller.hpp"
#include <algorithm>

namespace snap::drawing {

VALDI_CLASS_IMPL(ScrollPerfLogger);

constexpr Scalar kRubberBandCoefficient = 0.55;

String& ScrollLayer::getScrollAnimationKey() {
    static auto kScrollAnimationKey = STRING_LITERAL("scrollAnimation");
    return kScrollAnimationKey;
}

ScrollLayer::ScrollLayer(const Ref<Resources>& resources) : Layer(resources) {}

ScrollLayer::~ScrollLayer() = default;

void ScrollLayer::onInitialize() {
    Layer::onInitialize();
    _contentLayer = makeLayer<Layer>(getResources());

    addChild(_contentLayer);

    _scrollGestureRecognizer = Valdi::makeShared<ScrollGestureRecognizer>(getResources()->getGesturesConfiguration());
    _scrollGestureRecognizer->setListener(
        [=](const auto& /*gesture*/, auto state, const auto& event) { this->onScrollDrag(state, event); });
    _scrollGestureRecognizer->setYieldsDragListener(
        [=](const Vector& distance) { return this->yieldsDrag(distance); });
    addGestureRecognizer(_scrollGestureRecognizer);

    _wheelGestureRecognizer = Valdi::makeShared<WheelGestureRecognizer>(
        [=](const auto& /*gesture*/, auto state, const auto& wheelEvent) { this->onScrollWheel(state, wheelEvent); });
    // A turn that would not move this layer, at its end or across its axis, is left to the layers around it.
    _wheelGestureRecognizer->setShouldBeginListener([=](const auto& /*gesture*/, const auto& wheelEvent) {
        return this->contentOffsetAfterWheel(wheelEvent) != _contentOffset;
    });
    addGestureRecognizer(_wheelGestureRecognizer);

    setClipsToBounds(getClipsToBoundsDefaultValue());
    _scrollGestureRecognizer->setHorizontal(_horizontal);
    setCancelsOtherGesturesOnScroll(true);
}

void ScrollLayer::setContentOffset(Point contentOffset, const Vector& velocity, bool animated) {
    if (!std::isfinite(contentOffset.x)) {
        contentOffset.x = 0.0f;
    }
    if (!std::isfinite(contentOffset.y)) {
        contentOffset.y = 0.0f;
    }
    if (animated) {
        contentOffset.x = clampContentOffsetX(contentOffset.x);
        contentOffset.y = clampContentOffsetY(contentOffset.y);
    }
    if (_contentOffset == contentOffset) {
        return;
    }

    cancelScrollAnimation();

    if (animated && _scroller != nullptr) {
        auto fast = true;
        auto initialOffset = _contentOffset;
        auto finalOffset = contentOffset;

        auto scrollAnimation = _scroller->animate(initialOffset, finalOffset, fast);
        addAnimation(getScrollAnimationKey(), scrollAnimation);
        _scrollGestureRecognizer->setAnimatingScroll(true);
    } else {
        applyContentOffset(contentOffset.x, contentOffset.y, velocity);
    }
}

void ScrollLayer::setContentSize(Size size) {
    _contentSize = size;

    updateContentLayerFrame();

    auto currentOffsetX = _contentOffset.x;
    auto currentOffsetY = _contentOffset.y;
    // Only what the size leaves past the far end is brought in. An offset before the start is a pull, which
    // no size accounts for: a finger holds it, or the spring that takes it back is under way and is to go on.
    auto clampedOffsetX = std::min(currentOffsetX, getMaxContentOffsetX());
    auto clampedOffsetY = std::min(currentOffsetY, getMaxContentOffsetY());
    if (currentOffsetX != clampedOffsetX || currentOffsetY != clampedOffsetY) {
        setContentOffset(Point::make(clampedOffsetX, clampedOffsetY), Vector(0, 0), false);
    }
}

Vector ScrollLayer::applyContentOffset(Scalar offsetX, Scalar offsetY, Vector velocity) {
    Vector adjustment = Vector::makeEmpty();
    auto newOffsetX = offsetX;
    auto newOffsetY = offsetY;

    if (_listener != nullptr) {
        auto updatedOffset = _listener->onScroll(*this, Point::make(offsetX, offsetY), velocity);
        if (updatedOffset) {
            newOffsetX = updatedOffset.value().x;
            newOffsetY = updatedOffset.value().y;

            adjustment.dx = newOffsetX - offsetX;
            adjustment.dy = newOffsetY - offsetY;
            _scrollGestureOffset.x += adjustment.dx;
            _scrollGestureOffset.y += adjustment.dy;
        }
    }

    applyContentOffsetInternal(newOffsetX, newOffsetY);

    return adjustment;
}

void ScrollLayer::applyContentOffsetInternal(Scalar offsetX, Scalar offsetY) {
    _contentOffset.x = offsetX;
    _contentOffset.y = offsetY;

    updateContentLayerFrame();
    updateEdgeGradient();
}

void ScrollLayer::onBoundsChanged() {
    updateContentLayerFrame();
    updateEdgeGradient();
}

void ScrollLayer::onLayout() {
    updateContentLayerFrame();
}

void ScrollLayer::updateContentLayerFrame() {
    Size eff = resolveEffectiveContentSize();
    Scalar cw = std::max(eff.width, getFrame().width());
    Scalar ch = std::max(eff.height, getFrame().height());
    // By whole pixels of the screen, so that everything in it moves as one and text in it stays on its pixels.
    const auto& resources = *getResources();
    const Scalar scale = std::max(resources.getDisplayScale() / resources.getPixelsPerScreenPixel(), 0.25f);
    _contentLayer->setFrame(
        Rect::makeXYWH(std::round(-_contentOffset.x * scale) / scale, std::round(-_contentOffset.y * scale) / scale, cw, ch));
}

Scalar ScrollLayer::clampContentOffsetX(Scalar contentOffsetX) const {
    return std::clamp(contentOffsetX, getMinContentOffsetX(), getMaxContentOffsetX());
}

Scalar ScrollLayer::clampContentOffsetY(Scalar contentOffsetY) const {
    return std::clamp(contentOffsetY, getMinContentOffsetY(), getMaxContentOffsetY());
}

void ScrollLayer::cancelScrollAnimation() {
    auto animation = getAnimation(getScrollAnimationKey());
    if (animation != nullptr) {
        removeAnimation(getScrollAnimationKey());
    }
}

void ScrollLayer::onRootChanged(ILayerRoot* root) {
    Layer::onRootChanged(root);

    if (root == nullptr) {
        cancelScrollAnimation();
        if (_scroller != nullptr) {
            _scroller->reset();
        }
    }
}

void ScrollLayer::onScrollDrag(GestureRecognizerState state, const DragEvent& event) {
    cancelScrollAnimation();

    if (state == GestureRecognizerStateBegan) {
        _scrollGestureOffset = _contentOffset;
    }

    if (_scroller != nullptr) {
        // Clear carried momentum whenever dragging at or beyond top/bottom overscroll bounds!
        if (_contentOffset.y <= getMinContentOffsetY() + 0.5f ||
            _contentOffset.y >= getMaxContentOffsetY() - 0.5f) {
            _scroller->reset();
        }
        _scroller->onDrag(state, event);
    }

    auto dragVelocity = Vector::make(_horizontal ? event.velocity.dx : 0.0f, !_horizontal ? event.velocity.dy : 0.0f);
    auto targetOffset = targetOffsetForInteractiveOffset(
        Point(_scrollGestureOffset.x - event.offset.width, _scrollGestureOffset.y - event.offset.height));

    if (state == GestureRecognizerStateBegan) {
        _isDragging = true;
        resumeScrollPerfLogger();
        if (_dismissKeyboardOnDrag) {
            requestFocus(this);
        }
        if (_listener != nullptr) {
            _listener->onDragStart(*this, _contentOffset, dragVelocity);
        }
    } else if (state == GestureRecognizerStateEnded) {
        _isDragging = false;
        onScrollEnded(targetOffset, dragVelocity);
    } else {
        _isDragging = true;
        setContentOffset(targetOffset, dragVelocity, false);
    }
}

void ScrollLayer::onScrollWheel(GestureRecognizerState /*state*/, const WheelScrollEvent& scrollEvent) {
    cancelScrollAnimation();
    if (_scroller != nullptr) {
        _scroller->reset();
    }
    _scrollGestureRecognizer->setAnimatingScroll(false);
    _isDragging = false;

    const auto next = contentOffsetAfterWheel(scrollEvent);
    if (next == _contentOffset) {
        return;
    }

    applyContentOffset(next.x, next.y, Vector::makeEmpty());
    if (_listener != nullptr) {
        _listener->onScrollEnd(*this, _contentOffset);
    }
}

bool ScrollLayer::canScrollAgainst(const Vector& distance) const {
    // The content goes where the finger does, so the offset goes the other way.
    if (_horizontal) {
        return distance.dx > 0 ? _contentOffset.x > getMinContentOffsetX() + 0.5f :
                                 _contentOffset.x < getMaxContentOffsetX() - 0.5f;
    }
    return distance.dy > 0 ? _contentOffset.y > getMinContentOffsetY() + 0.5f :
                             _contentOffset.y < getMaxContentOffsetY() - 0.5f;
}

bool ScrollLayer::yieldsDrag(const Vector& distance) const {
    if (canScrollAgainst(distance)) {
        return false;
    }
    for (auto parent = getParent(); parent != nullptr; parent = parent->getParent()) {
        auto scroll = Valdi::castOrNull<ScrollLayer>(parent);
        if (scroll != nullptr && scroll->_horizontal == _horizontal && scroll->isTouchEnabled() &&
            scroll->canScrollAgainst(distance)) {
            return true;
        }
    }
    return false;
}

Point ScrollLayer::contentOffsetAfterWheel(const WheelScrollEvent& scrollEvent) const {
    // A turn that is mostly up or down is the page's, though a trackpad gives it a little sideways too.
    if (_horizontal && std::abs(scrollEvent.direction.dx) <= std::abs(scrollEvent.direction.dy)) {
        return _contentOffset;
    }
    return Point::make(clampContentOffsetX(_contentOffset.x + scrollEvent.direction.dx),
                       clampContentOffsetY(_contentOffset.y + scrollEvent.direction.dy));
}

Point ScrollLayer::targetOffsetForInteractiveOffset(const Point& interactiveOffset) {
    Scalar targetOffsetX = interactiveOffset.x;
    Scalar targetOffsetY = interactiveOffset.y;

    Scalar clampedOffsetX = clampContentOffsetX(targetOffsetX);
    Scalar clampedOffsetY = clampContentOffsetY(targetOffsetY);

    if (!_horizontal) {
        targetOffsetX = clampedOffsetX;
    } else {
        targetOffsetY = clampedOffsetY;
    }
    if (!_bounces) {
        if (!_bouncesHorizontalWithSmallContent) {
            targetOffsetX = clampedOffsetX;
        }
        if (!_bouncesVerticalWithSmallContent) {
            targetOffsetY = clampedOffsetY;
        }
    }
    if (targetOffsetX != clampedOffsetX) {
        Scalar frameWidth = getFrame().width();
        targetOffsetX = computeRubberBand(targetOffsetX, clampedOffsetX, frameWidth);
    }
    if (targetOffsetY != clampedOffsetY) {
        Scalar frameHeight = getFrame().height();
        targetOffsetY = computeRubberBand(targetOffsetY, clampedOffsetY, frameHeight);
    }

    return Point::make(targetOffsetX, targetOffsetY);
}

std::optional<Point> ScrollLayer::computePaginatedTargetContentOffset(const Point& contentOffset,
                                                                      const std::optional<Point>& contentOffsetOverride,
                                                                      const Vector& velocity) const {
    if (_scroller == nullptr) {
        return contentOffsetOverride;
    }

    Scalar frameWidth = getFrame().width();
    Scalar frameHeight = getFrame().height();
    auto minOffsetX = std::max<Scalar>(0, floor(_contentOffset.x / frameWidth) * frameWidth);
    auto maxOffsetX =
        std::min<Scalar>(_contentSize.width - frameWidth, ceil(_contentOffset.x / frameWidth) * frameWidth);
    auto minOffsetY = std::max<Scalar>(0, floor(_contentOffset.y / frameHeight) * frameHeight);
    auto maxOffsetY =
        std::min<Scalar>(_contentSize.height - frameHeight, ceil(_contentOffset.y / frameHeight) * frameHeight);

    Point finalOffset;
    if (contentOffsetOverride) {
        finalOffset = contentOffsetOverride.value();
    } else {
        finalOffset =
            _scroller->computeDecelerationFinalOffset(contentOffset, velocity, Size(frameWidth, frameHeight), true);
    }

    auto paginatedFinalOffsetX = std::clamp(round(finalOffset.x / frameWidth) * frameWidth, minOffsetX, maxOffsetX);
    auto paginatedFinalOffsetY = std::clamp(round(finalOffset.y / frameHeight) * frameHeight, minOffsetY, maxOffsetY);
    return Point::make(paginatedFinalOffsetX, paginatedFinalOffsetY);
}

void ScrollLayer::onScrollEnded(const Point& contentOffset, const Vector& velocity) {
    std::optional<Point> targetContentOffsetOverride;
    if (_listener != nullptr) {
        targetContentOffsetOverride = _listener->onDragEnding(*this, contentOffset, velocity);
    }

    if (_pagingEnabled) {
        targetContentOffsetOverride =
            computePaginatedTargetContentOffset(contentOffset, targetContentOffsetOverride, velocity);
    }

    if (targetContentOffsetOverride) {
        const Point target(clampContentOffsetX(targetContentOffsetOverride->x),
                           clampContentOffsetY(targetContentOffsetOverride->y));
        if (target == _contentOffset) {
            onScrollAnimationEnded();
        } else {
            setContentOffset(target, velocity, true);
        }
    } else {
        setContentOffset(contentOffset, velocity, false);

        const Scalar clampedX = clampContentOffsetX(contentOffset.x);
        const Scalar clampedY = clampContentOffsetY(contentOffset.y);
        const bool isOverscrolled =
            (std::abs(contentOffset.x - clampedX) > 0.25f) || (std::abs(contentOffset.y - clampedY) > 0.25f);
        const bool hasFlingVelocity = (std::abs(velocity.dx) >= 45.0f) || (std::abs(velocity.dy) >= 45.0f);

        // If already overscrolled and finger velocity was pushing BACK towards or motionless, zero velocity so
        // critically-damped bounce glides smoothly to the boundary without shooting past 0 into the list!
        Vector cleanVelocity = velocity;
        if (contentOffset.y < clampedY && cleanVelocity.dy > 0.0f) {
            cleanVelocity.dy = 0.0f;
        } else if (contentOffset.y > clampedY && cleanVelocity.dy < 0.0f) {
            cleanVelocity.dy = 0.0f;
        }

        if (_scroller != nullptr && (isOverscrolled || hasFlingVelocity)) {
            if (isOverscrolled) {
                _scroller->reset();
            }
            _scrollGestureRecognizer->setAnimatingScroll(true);

            auto animation = _scroller->fling(contentOffset, cleanVelocity, false);
            addAnimation(getScrollAnimationKey(), animation);
        } else {
            if (_scroller != nullptr) {
                _scroller->reset();
            }
            setContentOffset(Point::make(clampedX, clampedY), Vector::makeEmpty(), false);
            // Let go at rest: nothing goes on that would tell the end later.
            onScrollAnimationEnded();
        }
    }
}

Scalar ScrollLayer::computeRubberBand(Scalar value, Scalar clamped, Scalar dim) {
    auto coef = kRubberBandCoefficient;
    auto diff = std::abs(value - clamped);
    auto sign = clamped > value ? -1 : 1;
    auto rubber = (1.0 - (1.0 / (diff * coef / dim + 1.0))) * dim;
    return clamped + sign * rubber;
}

// NOLINTNEXTLINE(readability-convert-member-functions-to-static)
Scalar ScrollLayer::getMinContentOffsetX() const {
    return 0;
}

Size ScrollLayer::resolveEffectiveContentSize() const {
    if (_contentSize.width > 0.0f || _contentSize.height > 0.0f) {
        return _contentSize;
    }
    Scalar maxR = getFrame().width();
    Scalar maxB = getFrame().height();
    if (_contentLayer != nullptr) {
        size_t n = _contentLayer->getChildrenSize();
        for (size_t i = 0; i < n; ++i) {
            auto c = _contentLayer->getChild(i);
            if (c == nullptr) continue;
            maxR = std::max(maxR, c->getFrame().right);
            maxB = std::max(maxB, c->getFrame().bottom);
            if (n == 1) {
                for (size_t j = 0; j < c->getChildrenSize(); ++j) {
                    auto gc = c->getChild(j);
                    if (gc != nullptr) {
                        maxR = std::max(maxR, c->getFrame().x() + gc->getFrame().right);
                        maxB = std::max(maxB, c->getFrame().y() + gc->getFrame().bottom);
                    }
                }
            }
        }
    }
    return Size::make(maxR, maxB);
}

Scalar ScrollLayer::getMaxContentOffsetX() const {
    return _horizontal ? std::max(resolveEffectiveContentSize().width - getFrame().width(), 0.0f) : 0;
}

// NOLINTNEXTLINE(readability-convert-member-functions-to-static)
Scalar ScrollLayer::getMinContentOffsetY() const {
    return 0;
}

Scalar ScrollLayer::getMaxContentOffsetY() const {
    return _horizontal ? 0 : std::max(resolveEffectiveContentSize().height - getFrame().height(), 0.0f);
}

const Point& ScrollLayer::getContentOffset() const {
    return _contentOffset;
}

const Ref<Layer>& ScrollLayer::getContentLayer() const {
    return _contentLayer;
}

Layer& ScrollLayer::getChildInsertionLayer() {
    return *_contentLayer;
}

bool ScrollLayer::getClipsToBoundsDefaultValue() const {
    return true;
}

void ScrollLayer::setHorizontal(bool horizontal) {
    _horizontal = horizontal;
    _scrollGestureRecognizer->setHorizontal(horizontal);
    updateEdgeGradient();
}

void ScrollLayer::setBounces(bool bounces) {
    _bounces = bounces;
}

void ScrollLayer::setBouncesVerticalWithSmallContent(bool bouncesVerticalWithSmallContent) {
    _bouncesVerticalWithSmallContent = bouncesVerticalWithSmallContent;
}

void ScrollLayer::setBouncesHorizontalWithSmallContent(bool bouncesHorizontalWithSmallContent) {
    _bouncesHorizontalWithSmallContent = bouncesHorizontalWithSmallContent;
}

void ScrollLayer::setPagingEnabled(bool pagingEnabled) {
    _pagingEnabled = pagingEnabled;
}

void ScrollLayer::setDismissKeyboardOnDrag(bool dismissKeyboardOnDrag) {
    _dismissKeyboardOnDrag = dismissKeyboardOnDrag;
}

void ScrollLayer::setFadingEdgeLength(Scalar length) {
    if (length == _fadingEdgeLength) {
        return;
    }
    _fadingEdgeLength = length;
    if (length <= 0) {
        _fadingEdgesMaskLayer = nullptr;
        setMaskLayer(nullptr);
        return;
    }
    if (_fadingEdgesMaskLayer == nullptr) {
        _fadingEdgesMaskLayer = Valdi::makeShared<ScrollLayerFadingEdgesMaskLayer>();
        updateEdgeGradient();
        setMaskLayer(_fadingEdgesMaskLayer);
    } else {
        updateEdgeGradient();
        setNeedsDisplay();
    }
}

void ScrollLayer::setFadingEdgeStart(bool enabled) {
    if (_fadingEdgeStartEnabled == enabled) {
        return;
    }
    _fadingEdgeStartEnabled = enabled;
    updateEdgeGradient();
}

void ScrollLayer::setFadingEdgeEnd(bool enabled) {
    if (_fadingEdgeEndEnabled == enabled) {
        return;
    }
    _fadingEdgeEndEnabled = enabled;
    updateEdgeGradient();
}

void ScrollLayer::setFadingEdgeStartInset(Scalar inset) {
    if (_fadingEdgeStartInset == inset) {
        return;
    }
    _fadingEdgeStartInset = inset;
    updateEdgeGradient();
    setNeedsDisplay();
}

ScrollLayer::FadingEdges ScrollLayer::getFadingEdges() const {
    FadingEdges edges;
    if (_fadingEdgeLength <= 0) {
        return edges;
    }
    const auto offset = getContentOffset();
    const auto frame = getFrame();
    const Scalar before = _horizontal ? offset.x : offset.y;
    const Scalar after = (_horizontal ? _contentSize.width - frame.width() : _contentSize.height - frame.height()) - before;
    if (_fadingEdgeStartEnabled) {
        const Scalar inset = std::max<Scalar>(_fadingEdgeStartInset, 0);
        const Scalar shown = std::clamp<Scalar>(before / (inset + _fadingEdgeLength), 0, 1);
        edges.hidden = inset * shown;
        edges.leading = _fadingEdgeLength * shown;
    }
    if (_fadingEdgeEndEnabled) {
        edges.trailing = std::clamp<Scalar>(after, 0, _fadingEdgeLength);
    }
    return edges;
}

void ScrollLayer::updateEdgeGradient() {
    if (_fadingEdgeLength <= 0) {
        return;
    }
    const auto edges = getFadingEdges();
    const auto frame = getFrame();
    _fadingEdgesMaskLayer->configure(
        _horizontal, Rect::makeXYWH(0, 0, frame.width(), frame.height()), edges.hidden + edges.leading, edges.trailing);
}

bool ScrollLayer::prepareForReuse() {
    auto shouldReuse = Layer::prepareForReuse();
    _isDragging = false;
    cancelScrollAnimation();
    if (_scroller != nullptr) {
        _scroller->reset();
    }
    applyContentOffsetInternal(0, 0);
    pauseScrollPerfLogger();
    return shouldReuse;
}

void ScrollLayer::onScrollAnimationEnded() {
    _scrollGestureRecognizer->setAnimatingScroll(false);
    if (_listener != nullptr) {
        _listener->onScrollEnd(*this, _contentOffset);
    }
    pauseScrollPerfLogger();
}

void ScrollLayer::resumeScrollPerfLogger() {
    if (!_scrollPerfLoggerStarted) {
        _scrollPerfLoggerStarted = true;
        if (_scrollPerfLogger != nullptr) {
            _scrollPerfLogger->resume();
        }
    }
}

void ScrollLayer::pauseScrollPerfLogger() {
    if (_scrollPerfLoggerStarted) {
        _scrollPerfLoggerStarted = false;
        if (_scrollPerfLogger != nullptr) {
            _scrollPerfLogger->pause(false);
        }
    }
}

void ScrollLayer::setCancelsOtherGesturesOnScroll(bool cancelsTouchesOnScroll) {
    _scrollGestureRecognizer->setShouldCancelOtherGesturesOnStart(cancelsTouchesOnScroll);
}

void ScrollLayer::setListener(const Ref<ScrollLayerListener>& listener) {
    _listener = listener;
}

const Ref<ScrollLayerListener>& ScrollLayer::getListener() const {
    return _listener;
}

void ScrollLayer::setScrollPerfLogger(const Ref<ScrollPerfLogger>& scrollPerfLogger) {
    if (_scrollPerfLogger != scrollPerfLogger) {
        pauseScrollPerfLogger();
        _scrollPerfLogger = scrollPerfLogger;
    }
}

const Ref<ScrollPerfLogger>& ScrollLayer::getScrollPerfLogger() const {
    return _scrollPerfLogger;
}

void ScrollLayer::setScroller(const Ref<IScroller>& scroller) {
    _scroller = scroller;
}

const Ref<IScroller>& ScrollLayer::getScroller() const {
    return _scroller;
}

} // namespace snap::drawing
