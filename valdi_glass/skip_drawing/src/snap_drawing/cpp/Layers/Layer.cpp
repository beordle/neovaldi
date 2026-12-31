//
//  Layer.cpp
//  valdi-skia-apple
//
//  Created by Simon Corsin on 6/27/20.
//

#include "snap_drawing/cpp/Layers/Layer.hpp"
#include "snap_drawing/cpp/Layers/Interfaces/ILayer.hpp"
#include "snap_drawing/cpp/Layers/Interfaces/ILayerRoot.hpp"
#include "snap_drawing/cpp/Layers/Mask/IMaskLayer.hpp"

#include "utils/debugging/Assert.hpp"

#include "valdi_core/cpp/Utils/StringCache.hpp"

#include "snap_drawing/cpp/Animations/Animation.hpp"
#include "snap_drawing/cpp/Animations/SpringAnimation.hpp"

#include "snap_drawing/cpp/Drawing/BoxShadow.hpp"
#include "snap_drawing/cpp/Drawing/DisplayList/DisplayList.hpp"
#include "snap_drawing/cpp/Drawing/LinearGradient.hpp"
#include "snap_drawing/cpp/Drawing/Mask/PaintMask.hpp"
#include "snap_drawing/cpp/Utils/GradientWrapper.hpp"

#include "include/core/SkBlendMode.h"

#include <algorithm>
#include <cmath>
#include <iostream>

namespace snap::drawing {

Layer::Layer(const Ref<Resources>& resources)
    : _resources(resources),
      _frame(Rect::makeEmpty()),
      _backgroundColor(Color::transparent()),
      _translation(Size::makeEmpty()) {}

Layer::~Layer() {
    for (const auto& gestureRecognizer : _gestureRecognizers.readAccess()) {
        gestureRecognizer->setLayer(nullptr);
    }
}

void Layer::onInitialize() {}

void Layer::draw(DisplayList& displayList, DrawMetrics& metrics) {
    if (!isVisible()) {
        return;
    }

    metrics.visitedLayers++;

    auto width = _frame.width();
    auto height = _frame.height();

    if (_matrixDirty) {
        _matrixDirty = false;
        updateMatrix(width, height);

        metrics.matrixCacheMiss++;
    }

    _isDrawing = true;

    Scalar resolvedContextOpacity;
    Scalar resolvedPictureOpacity;

    if (_opacity == 1.0f || !hasOverlappingRendering()) {
        resolvedContextOpacity = 1.0f;
        resolvedPictureOpacity = _opacity;
    } else {
        resolvedContextOpacity = _opacity;
        resolvedPictureOpacity = 1.0f;
    }

    if (_layerId == kLayerIdNone && _root != nullptr) {
        _layerId = _root->allocateLayerId();
    }

    displayList.pushContext(_matrix, resolvedContextOpacity, _layerId, _needsDisplay);

    if (_needsDisplay) {
        drawBackground(width, height);
        drawContent(width, height);
        drawForeground(width, height);
    }

    MaskLayerPositioning maskPositioning = MaskLayerPositioning::BelowBackground;
    Ref<IMask> mask;
    if (_maskLayer != nullptr) {
        maskPositioning = _maskLayer->getPositioning();
        mask = _maskLayer->createMask(Rect::makeLTRB(0, 0, width, height));
    }

    Ref<IMask> maskImage;
    if (_maskImageGradient.hasGradient()) {
        auto viewRect = Rect::makeLTRB(0, 0, width, height);
        _maskImageGradient.update(viewRect);

        Paint maskPaint;
        _maskImageGradient.applyToPaint(maskPaint);
        maskPaint.setBlendMode(SkBlendMode::kDstIn);

        maskImage = Valdi::makeShared<PaintMask>(maskPaint, Path(), viewRect);
    }

    if (maskImage != nullptr) {
        displayList.appendPrepareMask(maskImage.get());
    }

    if (mask != nullptr && maskPositioning == MaskLayerPositioning::BelowBackground) {
        displayList.appendPrepareMask(mask.get());
    }

    if (!_cachedBackground.isEmpty()) {
        displayList.appendLayerContent(_cachedBackground, resolvedPictureOpacity);
    }

    if (mask != nullptr && maskPositioning == MaskLayerPositioning::AboveBackground) {
        displayList.appendPrepareMask(mask.get());
    }

    if (!_cachedContent.isEmpty()) {
        displayList.appendLayerContent(_cachedContent, resolvedPictureOpacity);
    }

    if (_clipsToBounds) {
        displayList.appendClipRound(_borderRadius, width, height);
    }

    {
        auto children = _children.readAccess();
        for (const auto& child : *children) {
            child->draw(displayList, metrics);
        }
    }

    if (mask != nullptr) {
        displayList.appendApplyMask(mask.get());
    }

    if (!_cachedForeground.isEmpty()) {
        displayList.appendLayerContent(_cachedForeground, resolvedPictureOpacity);
    }

    if (maskImage != nullptr) {
        displayList.appendApplyMask(maskImage.get());
    }

    if (_needsDisplay) {
        _needsDisplay = false;
        metrics.drawCacheMiss++;
    }

    _childNeedsDisplay = false;
    _isDrawing = false;

    displayList.popContext();
}

void Layer::onDraw(DrawingContext& drawingContext) {}

void Layer::onDrawForeground(DrawingContext& drawingContext) {}

const LayerContent& Layer::ensureAndGetCachedContent() {
    if (_needsDisplay) {
        auto w = _frame.width();
        auto h = _frame.height();
        drawBackground(w, h);
        drawContent(w, h);
        drawForeground(w, h);
        _needsDisplay = false;
    }
    return _cachedContent;
}

const LayerContent& Layer::ensureAndGetCachedForeground() {
    if (_needsDisplay) {
        ensureAndGetCachedContent();
    }
    return _cachedForeground;
}

void Layer::drawContent(Scalar width, Scalar height) {
    DrawingContext drawingContext(width, height);

    onDraw(drawingContext);

    _cachedContent = drawingContext.finish();
}

void Layer::drawBackground(Scalar width, Scalar height) {
    DrawingContext drawingContext(width, height);

    if (_boxShadow != nullptr) {
        _boxShadow->draw(drawingContext, _borderRadius);
    }

    if (_gradientWrapper.hasGradient()) {
        _gradientWrapper.draw(drawingContext, _borderRadius);
    } else if (_backgroundColor != Color::transparent()) {
        Paint paint;
        paint.setColor(_backgroundColor);
        paint.setAntiAlias(true);

        drawingContext.drawPaint(paint, _borderRadius, _lazyPath);
    }

    _cachedBackground = drawingContext.finish();
}

void Layer::drawForeground(Scalar width, Scalar height) {
    DrawingContext drawingContext(width, height);

    onDrawForeground(drawingContext);

    if (_borderWidth != 0) {
        Paint paint;
        paint.setStroke(true);
        paint.setColor(_borderColor);
        paint.setStrokeWidth(_borderWidth);
        paint.setAntiAlias(true);

        drawingContext.drawPaint(paint, _borderRadius, _lazyPath);
    }

    _cachedForeground = drawingContext.finish();
}

bool Layer::hasOverlappingRendering() const {
    return getChildrenSize() > 0;
}

Size Layer::sizeThatFits(Size /*maxSize*/) {
    return Size::make(0, 0);
}

void Layer::addChild(const Valdi::Ref<Layer>& childLayer) {
    insertChild(childLayer, getChildrenSize());
}

void Layer::insertChild(const Valdi::Ref<Layer>& childLayer, size_t index) {
    SC_ASSERT(this != childLayer.get());

    if (childLayer->_hasParent) {
        bool shouldNotify = childLayer->getParent().get() != this;
        childLayer->removeFromParent(shouldNotify);
    }

    {
        auto children = _children.writeAccess();
        SC_ASSERT(index <= children->size());
        if (index == children->size()) {
            children->emplace_back(childLayer);
        } else {
            children->emplace(children->begin() + index, childLayer);
        }
    }

    childLayer->onParentChanged(Valdi::strongSmallRef(this));

    setChildNeedsDisplay();

    onChildInserted(childLayer.get(), index);

    if (childLayer->_needsLayout) {
        setNeedsLayout();
    }
    childLayer->setNeedsDisplay();
}

void Layer::onChildInserted(Layer* /*childLayer*/, size_t /*index*/) {}

void Layer::onChildRemoved(Layer* /*childLayer*/) {}

void Layer::removeChild(Layer* childLayer, bool shouldNotify) {
    auto erased = false;
    {
        auto children = _children.writeAccess();
        auto it = children->begin();
        while (it != children->end()) {
            if (it->get() == childLayer) {
                it = children->erase(it);
                erased = true;
            } else {
                it++;
            }
        }
    }

    if (erased) {
        if (shouldNotify) {
            onChildRemoved(childLayer);
        }
        setChildNeedsDisplay();
    }
}

void Layer::removeFromParent() {
    auto* root = _root;
    removeFromParent(true);

    // It may only be on its way to another place in the tree, and what moves in it goes on then.
    // What has not come back by the next frame has left.
    if (root != nullptr && _root == nullptr) {
        root->enqueueEvent(
            [self = Valdi::strongSmallRef(this)](auto /*timePoint*/, auto /*delta*/) {
                if (self->_root == nullptr) {
                    self->removeAllAnimationsInTree();
                }
            },
            Duration(0));
    }
}

void Layer::removeFromParent(bool shouldNotify) {
    if (!_hasParent) {
        return;
    }

    auto parentLayer = Valdi::castOrNull<Layer>(getParent());
    if (parentLayer != nullptr) {
        parentLayer->removeChild(this, shouldNotify);
    }

    onParentChanged(nullptr);
}

Ref<Layer> Layer::getChild(size_t index) const {
    return (*_children.readAccess())[index];
}

size_t Layer::getChildrenSize() const {
    return _children.size();
}

bool Layer::hitTest(const Point& point) const {
    if (!isTouchEnabled() || !isVisible()) {
        return false;
    }

    if (point.x < -_touchAreaExtensionLeft) {
        return false;
    }

    if (point.y < -_touchAreaExtensionTop) {
        return false;
    }

    auto width = _frame.width();
    auto height = _frame.height();
    if (!_clipsToBounds) {
        // What is inside the layer is placed for the size layout gave it, which the frame may still be on
        // its way to.
        width = std::max(width, _layoutSize.width);
        height = std::max(height, _layoutSize.height);
    }

    if (point.x > (width + _touchAreaExtensionRight)) {
        return false;
    }

    if (point.y > (height + _touchAreaExtensionBottom)) {
        return false;
    }

    return true;
}

Ref<Layer> Layer::getLayerAtPoint(const Point& point) {
    if (!hitTest(point)) {
        return nullptr;
    }

    // Dispatch touches to children, starting from the last child.
    auto children = _children.readAccess();
    auto i = children->size();
    while (i > 0) {
        i--;

        const auto& child = (*children)[i];
        auto childPoint = child->convertPointFromParent(point);

        auto hitChild = child->getLayerAtPoint(childPoint);
        if (hitChild != nullptr) {
            return hitChild;
        }
    }

    if (getGestureRecognizersSize() == 0 && !hasHoverListener()) {
        const auto kind = _optical.kind;
        if (kind == SkipOpticalKind::VariableBlur || kind == SkipOpticalKind::MeshGradient) {
            return nullptr;
        }
        if (kind == SkipOpticalKind::Standard &&
            _backgroundColor.getAlpha() == 0 &&
            !_gradientWrapper.hasGradient()) {
            return nullptr;
        }
    }

    return Valdi::strongSmallRef(this);
}

void Layer::updateMatrix(Scalar width, Scalar height) {
    _matrix.setIdentity();

    auto scaledWidth = width;
    auto scaledHeight = height;
    auto translationX = _translation.width;
    auto translationY = _translation.height;

    // Compensate for the change of size so that it appears as if we are scaling from the center
    if (_scaleX != 1.0f) {
        scaledWidth *= _scaleX;

        translationX += (width - scaledWidth) / 2.0f;
        _matrix.setScaleX(_scaleX);
    }

    if (_scaleY != 1.0f) {
        scaledHeight *= _scaleY;

        translationY += (height - scaledHeight) / 2.0f;
        _matrix.setScaleY(_scaleY);
    }

    _matrix.setTranslateX(_frame.left + translationX);
    _matrix.setTranslateY(_frame.top + translationY);

    if (_rotation != 0.0f) {
        Scalar centerX = _matrix.getTranslateX() + scaledWidth / 2.0f;
        Scalar centerY = _matrix.getTranslateY() + scaledHeight / 2.0f;
        _matrix.postRotate(_rotation, centerX, centerY);
    }
}

void Layer::setTouchAreaExtension(Scalar left, Scalar right, Scalar top, Scalar bottom) {
    if (_touchAreaExtensionLeft != left || _touchAreaExtensionRight != right || _touchAreaExtensionTop != top ||
        _touchAreaExtensionBottom != bottom) {
        _touchAreaExtensionLeft = left;
        _touchAreaExtensionRight = right;
        _touchAreaExtensionTop = top;
        _touchAreaExtensionBottom = bottom;
        onHitTestChanged();
    }
}

void Layer::setBackgroundColor(Color backgroundColor) {
    if (_backgroundColor != backgroundColor) {
        _backgroundColor = backgroundColor;
        setNeedsDisplay();
    }
}

void Layer::setBackgroundLinearGradient(std::vector<Scalar>&& locations,
                                        std::vector<Color>&& colors,
                                        LinearGradientOrientation orientation,
                                        GradientInterpolation interpolation) {
    if (_gradientWrapper.clearIfNeeded(GradientWrapper::GradientType::RADIAL)) {
        setNeedsDisplay();
    }

    if (colors.empty()) {
        if (_gradientWrapper.clearIfNeeded(GradientWrapper::GradientType::LINEAR)) {
            setNeedsDisplay();
        }
        return;
    }

    _gradientWrapper.setAsLinear(std::move(locations), std::move(colors), orientation, interpolation);

    if (_gradientWrapper.isDirty()) {
        setNeedsDisplay();
    }
}

void Layer::setBackgroundRadialGradient(std::vector<Scalar>&& locations,
                                        std::vector<Color>&& colors,
                                        std::optional<GradientSweep> sweep,
                                        GradientInterpolation interpolation) {
    if (_gradientWrapper.clearIfNeeded(GradientWrapper::GradientType::LINEAR)) {
        setNeedsDisplay();
    }

    if (colors.empty()) {
        if (_gradientWrapper.clearIfNeeded(GradientWrapper::GradientType::RADIAL)) {
            setNeedsDisplay();
        }
        return;
    }

    _gradientWrapper.setAsRadial(std::move(locations), std::move(colors), sweep, interpolation);

    if (_gradientWrapper.isDirty()) {
        setNeedsDisplay();
    }
}

void Layer::setMaskImageLinearGradient(std::vector<Scalar>&& locations,
                                       std::vector<Color>&& colors,
                                       LinearGradientOrientation orientation,
                                       GradientInterpolation interpolation) {
    if (_maskImageGradient.clearIfNeeded(GradientWrapper::GradientType::RADIAL)) {
        setNeedsDisplay();
    }

    if (colors.empty()) {
        if (_maskImageGradient.clearIfNeeded(GradientWrapper::GradientType::LINEAR)) {
            setNeedsDisplay();
        }
        return;
    }

    _maskImageGradient.setAsLinear(std::move(locations), std::move(colors), orientation, interpolation);

    if (_maskImageGradient.isDirty()) {
        setNeedsDisplay();
    }
}

void Layer::setMaskImageRadialGradient(std::vector<Scalar>&& locations,
                                       std::vector<Color>&& colors,
                                       std::optional<GradientSweep> sweep,
                                       GradientInterpolation interpolation) {
    if (_maskImageGradient.clearIfNeeded(GradientWrapper::GradientType::LINEAR)) {
        setNeedsDisplay();
    }

    if (colors.empty()) {
        if (_maskImageGradient.clearIfNeeded(GradientWrapper::GradientType::RADIAL)) {
            setNeedsDisplay();
        }
        return;
    }

    _maskImageGradient.setAsRadial(std::move(locations), std::move(colors), sweep, interpolation);

    if (_maskImageGradient.isDirty()) {
        setNeedsDisplay();
    }
}

Color Layer::getBackgroundColor() const {
    return _backgroundColor;
}

void Layer::setTouchEnabled(bool touchEnabled) {
    if (_touchEnabled != touchEnabled) {
        _touchEnabled = touchEnabled;
        onHitTestChanged();
    }
}

bool Layer::isTouchEnabled() const {
    return _touchEnabled;
}

void Layer::setBorderRadius(BorderRadius borderRadius) {
    _borderRadius = borderRadius;
    // Path needs to be recomputed when the border radius changes
    _lazyPath.setNeedsUpdate();
    setNeedsDisplay();
}

BorderRadius Layer::getBorderRadius() const {
    return _borderRadius;
}

void Layer::setOpacity(Scalar opacity) {
    if (_opacity != opacity) {
        auto wasVisible = isVisible();
        _opacity = opacity;

        if (isVisible() != wasVisible) {
            // If we are switching from visible to non-visible or vice versa,
            // we need to redraw completely as the visibility state is used
            // to determine whether we should even emit the draw operations
            // for the layer or not
            setNeedsDisplay();
            // We also should force notify our parent since our needsDisplay/childNeedsDisplay
            // flags might be out of sync, since we are not visited when not visible.
            notifyParentSetChildNeedsDisplay();
        } else {
            setChildNeedsDisplay();
        }
    }
}

Scalar Layer::getOpacity() const {
    return _opacity;
}

bool Layer::isVisible() const {
    return _opacity > 0;
}

void Layer::setBorderWidth(Scalar borderWidth) {
    if (_borderWidth != borderWidth) {
        _borderWidth = borderWidth;
        setNeedsDisplay();
    }
}

Scalar Layer::getBorderWidth() const {
    return _borderWidth;
}

void Layer::setBorderColor(Color borderColor) {
    if (_borderColor != borderColor) {
        _borderColor = borderColor;
        setNeedsDisplay();
    }
}

Color Layer::getBorderColor() const {
    return _borderColor;
}

void Layer::setMaskLayer(const Ref<IMaskLayer>& maskLayer) {
    if (_maskLayer != maskLayer) {
        _maskLayer = maskLayer;
        setNeedsDisplay();
    }
}

const Ref<IMaskLayer>& Layer::getMaskLayer() const {
    return _maskLayer;
}

void Layer::setClipsToBounds(bool clipToBounds) {
    if (_clipsToBounds != clipToBounds) {
        _clipsToBounds = clipToBounds;
        setNeedsDisplay();
    }
}

bool Layer::clipsToBounds() const {
    return _clipsToBounds;
}

void Layer::onBoundsChanged() {}

void Layer::onLayout() {}

void Layer::onRightToLeftChanged() {}

void Layer::setFrame(const Rect& frame) {
    if (_frame != frame) {
        auto boundsChanged = (_frame.width() != frame.width()) || (_frame.height() != frame.height());
        _frame = frame;

        setVisualFrameDirty();

        if (boundsChanged) {
            setNeedsDisplay();
            onBoundsChanged();
        } else {
            setChildNeedsDisplay();
        }
    }
}

const Rect& Layer::getFrame() const {
    return _frame;
}

const Size& Layer::getLayoutSize() const {
    return _layoutSize;
}

void Layer::setLayoutSize(const Size& layoutSize) {
    if (_layoutSize != layoutSize) {
        _layoutSize = layoutSize;
        onHitTestChanged();
    }
}

void Layer::setNeedsDisplay() {
    if (_isDrawing) {
        return;
    }

    if (!_needsDisplay) {
        _needsDisplay = true;

        _cachedForeground.clear();
        _cachedContent.clear();
    }
    // Outside the guard: a root that presents the tree directly never draws this layer, so its own flag stays
    // set, and the request must still reach the root.
    setChildNeedsDisplay();
}

void Layer::acknowledgeDisplay() {
    if (!_childNeedsDisplay) {
        return;
    }
    _childNeedsDisplay = false;
    auto children = _children.readAccess();
    for (const auto& child : *children) {
        child->acknowledgeDisplay();
    }
}

bool Layer::needsDisplay() const {
    return _needsDisplay;
}

bool Layer::childNeedsDisplay() const {
    return _childNeedsDisplay;
}

void Layer::setChildNeedsDisplay() {
    if (!_childNeedsDisplay) {
        _childNeedsDisplay = true;

        notifyParentSetChildNeedsDisplay();
    }
}

void Layer::requestFocus(ILayer* layer) {
    auto parent = getParent();
    if (parent != nullptr) {
        parent->requestFocus(layer);
    }
}

void Layer::notifyParentSetChildNeedsDisplay() {
    auto parent = _parent.lock();
    if (parent != nullptr) {
        parent->setChildNeedsDisplay();
    }
}

void Layer::setNeedsLayout() {
    requestLayout(this);
}

void Layer::requestLayout(ILayer* /*layer*/) {
    if (_needsLayout) {
        return;
    }
    _needsLayout = true;

    auto parent = _parent.lock();
    if (parent != nullptr) {
        parent->requestLayout(this);
    }
}

void Layer::layoutIfNeeded() {
    if (_needsLayout) {
        onLayout();

        for (const auto& child : _children.readAccess()) {
            child->layoutIfNeeded();
        }

        _needsLayout = false;
    }
}

void Layer::addAnimation(const String& key, const Ref<IAnimation>& animation) {
    // A value that gets a new target on its way goes on at the velocity it has.
    if (auto* newSpring = dynamic_cast<SpringAnimation*>(animation.get())) {
        auto existing = getAnimation(key);
        if (auto* oldSpring = dynamic_cast<SpringAnimation*>(existing.get())) {
            newSpring->continueFrom(*oldSpring);
        }
    }
    removeAnimation(key);
    {
        (*_animations.writeAccess())[key] = animation;
    }
    scheduleProcessAnimationsIfNeeded();
}

void Layer::removeAnimation(const String& key) {
    Ref<IAnimation> animation;
    {
        auto animations = _animations.writeAccess();
        const auto& it = animations->find(key);
        if (it != animations->end()) {
            animation = std::move(it->second);
            animations->erase(it);
        }
    }

    if (animation != nullptr) {
        animation->cancel(*this);
    }
}

void Layer::removeAllAnimations() {
    while (!_animations.empty()) {
        String key;
        {
            key = _animations.readAccess()->begin()->first;
        }
        removeAnimation(key);
    }
}

void Layer::removeAllAnimationsInTree() {
    removeAllAnimations();
    // A copy: what is told that its animation ended may change the tree.
    std::vector<Ref<Layer>> children;
    {
        auto access = _children.readAccess();
        children.assign(access->begin(), access->end());
    }
    for (const auto& child : children) {
        child->removeAllAnimationsInTree();
    }
}

bool Layer::hasAnimation(const String& key) const {
    auto animations = _animations.readAccess();
    return animations->find(key) != animations->end();
}

Ref<IAnimation> Layer::getAnimation(const String& key) const {
    auto animations = _animations.readAccess();
    auto it = animations->find(key);
    if (it == animations->end()) {
        return nullptr;
    }

    return it->second;
}

std::vector<String> Layer::getAnimationKeys() const {
    std::vector<String> out;

    auto animations = _animations.readAccess();
    out.reserve(animations->size());

    for (const auto& it : animations) {
        out.emplace_back(it.first);
    }

    return out;
}

bool Layer::needsProcessAnimations() const {
    return _enqueuedFrame.has_value();
}

void Layer::scheduleProcessAnimationsIfNeeded() {
    if (_enqueuedFrame || _animations.empty() || _root == nullptr) {
        return;
    }

    auto weakSelf = Valdi::weakRef(this);
    auto eventId = onNextFrame([weakSelf](auto /*timePoint*/, auto delta) {
        auto strongSelf = weakSelf.lock();
        if (strongSelf != nullptr) {
            strongSelf->processAnimations(delta);
        }
    });

    _enqueuedFrame = {eventId};
}

bool Layer::cancelProcessAnimations() {
    if (!_enqueuedFrame || _root == nullptr) {
        return false;
    }
    auto eventId = _enqueuedFrame.value();
    _enqueuedFrame = std::nullopt;
    return _root->cancelEvent(eventId);
}

EventId Layer::onNextFrame(EventCallback&& eventCallback) {
    if (_root == nullptr) {
        return EventId();
    }

    return _root->enqueueEvent(std::move(eventCallback), Duration(0));
}

struct AnimationToProcess {
    String key;
    Ref<IAnimation> animation;

    inline AnimationToProcess(const String& key, const Ref<IAnimation>& animation) : key(key), animation(animation) {}
};

void Layer::processAnimations(Duration delta) {
    _enqueuedFrame = std::nullopt;

    if (_animations.empty()) {
        return;
    }

    Valdi::SmallVector<AnimationToProcess, 4> collectedAnimations;

    // Collect all the animations to process
    {
        auto animations = _animations.readAccess();
        for (const auto& it : animations) {
            collectedAnimations.emplace_back(it.first, it.second);
        }
    }

    // Process all our animations with the delta.
    // We remove the ones that have completed
    for (const auto& animationToProcess : collectedAnimations) {
        auto completed = animationToProcess.animation->run(*this, delta);
        if (completed) {
            {
                auto animations = _animations.writeAccess();
                const auto& it = animations->find(animationToProcess.key);
                if (it != animations->end() && it->second == animationToProcess.animation) {
                    animations->erase(it);
                }
            }
            animationToProcess.animation->complete(*this);
        }
    }

    scheduleProcessAnimationsIfNeeded();
}

std::optional<Point> Layer::convertPointToLayer(Point point, const Valdi::Ref<Layer>& childLayer) const {
    thread_local std::vector<Ref<Layer>> kDescendants;

    auto& descendants = kDescendants;
    auto current = childLayer;

    for (;;) {
        if (current.get() == this) {
            break;
        }

        if (current == nullptr) {
            descendants.clear();
            return std::nullopt;
        }

        descendants.emplace_back(current);
        current = Valdi::castOrNull<Layer>(current->getParent());
    }

    for (size_t i = descendants.size(); i > 0;) {
        i--;
        point = descendants[i]->convertPointFromParent(point);
    }

    descendants.clear();

    return point;
}

// Turns `point` about `center` by `radians`, the way updateMatrix turns what the layer draws.
static Point rotateAbout(const Point& point, const Point& center, Scalar radians) {
    auto sine = std::sin(radians);
    auto cosine = std::cos(radians);
    auto dx = point.x - center.x;
    auto dy = point.y - center.y;
    return Point::make(center.x + dx * cosine - dy * sine, center.y + dx * sine + dy * cosine);
}

Point Layer::getCenterInParent() const {
    return Point::make(_frame.left + _frame.width() / 2.0f + _translation.width,
                       _frame.top + _frame.height() / 2.0f + _translation.height);
}

bool Layer::isTilted() const {
    return _optical.tilt_x != 0.0f || _optical.tilt_y != 0.0f;
}

valdi_glass::Tilt Layer::getTilt() const {
    auto center = getCenterInParent();
    return {{static_cast<float>(center.x), static_cast<float>(center.y)},
            valdi_glass::Tilt::sine(_optical.tilt_x),
            valdi_glass::Tilt::sine(_optical.tilt_y)};
}

Point Layer::convertPointFromParent(const Point& point) {
    // The inverse of what updateMatrix applies: the rotation comes off first, then translation and scale.
    // The tilt, which is applied after all of them, comes off before.
    auto untilted = point;
    if (isTilted()) {
        auto touched = getTilt().touched({static_cast<float>(point.x), static_cast<float>(point.y)});
        untilted = Point::make(touched.x, touched.y);
    }
    auto unrotated = _rotation != 0.0f ? rotateAbout(untilted, getCenterInParent(), -_rotation) : untilted;

    if (_hasScale) {
        auto offset = getOffsetInParent();

        auto convertedPoint = unrotated.makeOffset(-offset.x, -offset.y);

        if (_scaleX != 0.0f) {
            convertedPoint.x /= _scaleX;
        } else {
            convertedPoint.x = 0.0f;
        }

        if (_scaleY != 0.0f) {
            convertedPoint.y /= _scaleY;
        } else {
            convertedPoint.y = 0.0f;
        }

        return convertedPoint;
    } else {
        return unrotated.makeOffset(-(_frame.left + _translation.width), -(_frame.top + _translation.height));
    }
}

Point Layer::convertPointToWindow(const Point& point) {
    auto converted = point;
    for (auto current = Valdi::strongSmallRef(this); current != nullptr;
         current = Valdi::castOrNull<Layer>(current->getParent())) {
        converted = current->convertPointToParent(converted);
    }
    return converted;
}

Point Layer::convertPointFromWindow(const Point& point) {
    auto parent = Valdi::castOrNull<Layer>(getParent());
    return convertPointFromParent(parent != nullptr ? parent->convertPointFromWindow(point) : point);
}

const Rect& Layer::getVisualFrame() {
    if (_visualFrameDirty) {
        _visualFrameDirty = false;
        _visualFrame = convertRectToParent(Rect::makeLTRB(0, 0, _frame.width(), _frame.height()));
    }

    return _visualFrame;
}

Point Layer::getOffsetInParent() const {
    auto frameWidth = _frame.width();
    auto frameHeight = _frame.height();

    auto scaledWidth = frameWidth * _scaleX;
    auto scaledHeight = frameHeight * _scaleY;

    auto x = (_frame.left + frameWidth / 2.0f) + _translation.width - scaledWidth / 2.0f;
    auto y = (_frame.top + frameHeight / 2.0f) + _translation.height - scaledHeight / 2.0f;

    return Point::make(x, y);
}

Rect Layer::convertRectToParent(const Rect& rect) {
    if (_rotation != 0.0f || isTilted()) {
        // A turned rect is no rect: what is returned is the box around its four corners.
        auto topLeft = convertPointToParent(Point::make(rect.left, rect.top));
        auto topRight = convertPointToParent(Point::make(rect.right, rect.top));
        auto bottomLeft = convertPointToParent(Point::make(rect.left, rect.bottom));
        auto bottomRight = convertPointToParent(Point::make(rect.right, rect.bottom));
        return Rect::makeLTRB(std::min({topLeft.x, topRight.x, bottomLeft.x, bottomRight.x}),
                              std::min({topLeft.y, topRight.y, bottomLeft.y, bottomRight.y}),
                              std::max({topLeft.x, topRight.x, bottomLeft.x, bottomRight.x}),
                              std::max({topLeft.y, topRight.y, bottomLeft.y, bottomRight.y}));
    }

    if (_hasScale) {
        auto convertedRect =
            Rect::makeXYWH(rect.left * _scaleX, rect.top * _scaleY, rect.width() * _scaleX, rect.height() * _scaleY);

        auto offset = getOffsetInParent();
        return convertedRect.makeOffset(offset.x, offset.y);
    } else {
        return rect.makeOffset(_frame.left + _translation.width, _frame.top + _translation.height);
    }
}

Point Layer::convertPointToParent(const Point& point) {
    // What updateMatrix applies to what the layer draws: scale about the centre, translation, then rotation
    // about the centre.
    auto origin = _hasScale ? getOffsetInParent() :
                              Point::make(_frame.left + _translation.width, _frame.top + _translation.height);
    auto convertedPoint = _hasScale ? Point::make(point.x * _scaleX, point.y * _scaleY).makeOffset(origin.x, origin.y) :
                                      point.makeOffset(origin.x, origin.y);

    auto turned = _rotation != 0.0f ? rotateAbout(convertedPoint, getCenterInParent(), _rotation) : convertedPoint;
    if (!isTilted()) {
        return turned;
    }
    auto seen = getTilt().seen({static_cast<float>(turned.x), static_cast<float>(turned.y)});
    return Point::make(seen.x, seen.y);
}

void Layer::setVisualFrameDirty() {
    _visualFrameDirty = true;
    _matrixDirty = true;
}

Rect Layer::getAbsoluteVisualFrame() {
    auto frame = Rect::makeXYWH(0, 0, _frame.width(), _frame.height());
    auto current = Valdi::strongSmallRef(this);

    for (;;) {
        if (current == nullptr) {
            return frame;
        }

        frame = current->convertRectToParent(frame);

        current = Valdi::castOrNull<Layer>(current->getParent());
    }
}

void Layer::setBoxShadow(Scalar widthOffset, Scalar heightOffset, Scalar blurAmount, Color color) {
    if (color == Color::transparent()) {
        if (_boxShadow != nullptr) {
            _boxShadow = nullptr;
            setNeedsDisplay();
        }
    } else {
        if (_boxShadow == nullptr) {
            _boxShadow = Valdi::makeShared<BoxShadow>();
        }
        _boxShadow->setOffset(Size::make(widthOffset, heightOffset));
        _boxShadow->setBlurAmount(blurAmount);
        _boxShadow->setColor(color);
    }
}

Scalar Layer::getTranslationX() const {
    return _translation.width;
}

void Layer::setTranslationX(Scalar translationX) {
    if (_translation.width != translationX) {
        _translation.width = translationX;
        setChildNeedsDisplay();
        setVisualFrameDirty();
    }
}

Scalar Layer::getTranslationY() const {
    return _translation.height;
}

void Layer::setTranslationY(Scalar translationY) {
    if (_translation.height != translationY) {
        _translation.height = translationY;
        setChildNeedsDisplay();
        setVisualFrameDirty();
    }
}

Scalar Layer::getScaleX() const {
    return _scaleX;
}

void Layer::setScaleX(Scalar scaleX) {
    if (_scaleX != scaleX) {
        _scaleX = scaleX;
        _hasScale = (_scaleX != 1) || (_scaleY != 1);
        setChildNeedsDisplay();
        setVisualFrameDirty();
    }
}

Scalar Layer::getScaleY() const {
    return _scaleY;
}

void Layer::setScaleY(Scalar scaleY) {
    if (_scaleY != scaleY) {
        _scaleY = scaleY;
        _hasScale = (_scaleX != 1) || (_scaleY != 1);
        setChildNeedsDisplay();
        setVisualFrameDirty();
    }
}

Scalar Layer::getRotation() const {
    return _rotation;
}

void Layer::setRotation(Scalar rotation) {
    if (_rotation != rotation) {
        _rotation = rotation;
        setChildNeedsDisplay();
        setVisualFrameDirty();
    }
}

void Layer::onParentChanged(const Valdi::Ref<ILayer>& parent) {
    _parent = parent;
    _hasParent = parent != nullptr;

    if (_hasParent) {
        auto parentAsLayer = Valdi::castOrNull<Layer>(parent);
        if (parentAsLayer != nullptr) {
            if (parentAsLayer->_root != _root) {
                onRootChanged(parentAsLayer->_root);
            }
        } else {
            auto parentAsRoot = Valdi::castOrNull<ILayerRoot>(parent);
            if (parentAsRoot.get() != _root) {
                onRootChanged(parentAsRoot.get());
            }
        }
    } else {
        if (_root != nullptr) {
            onRootChanged(nullptr);
        }
    }
}

Valdi::Ref<ILayer> Layer::getParent() const {
    return _parent.lock();
}

bool Layer::hasParent() const {
    return _hasParent;
}

void Layer::onRootChanged(ILayerRoot* root) {
    if (root == nullptr) {
        cancelProcessAnimations();
    }

    _root = root;
    _layerId = kLayerIdNone;
    {
        for (const auto& child : _children.readAccess()) {
            child->onRootChanged(root);
        }
    }

    if (_root != nullptr) {
        scheduleProcessAnimationsIfNeeded();
    } else {
        setNeedsDisplay();
    }
}

void Layer::addGestureRecognizer(const Valdi::Ref<GestureRecognizer>& gestureRecognizer) {
    auto layer = Valdi::castOrNull<Layer>(gestureRecognizer->getLayer());
    if (layer != nullptr) {
        layer->removeGestureRecognizer(gestureRecognizer);
    }

    _gestureRecognizers.writeAccess()->emplace_back(gestureRecognizer);
    gestureRecognizer->setLayer(this);
}

void Layer::removeGestureRecognizer(const Valdi::Ref<GestureRecognizer>& gestureRecognizer) {
    auto gestureRecognizers = _gestureRecognizers.writeAccess();
    auto it = gestureRecognizers->begin();
    while (it != gestureRecognizers->end()) {
        if (*it == gestureRecognizer) {
            gestureRecognizers->erase(it);
            gestureRecognizer->setLayer(nullptr);
            return;
        }
        it++;
    }
}

void Layer::setHoverListener(HoverListener hoverListener) {
    auto hadListener = hasHoverListener();
    auto previousListener = std::exchange(_hoverListener, std::move(hoverListener));
    if (hadListener != hasHoverListener()) {
        if (hadListener) {
            dispatchHoverExit(previousListener, true);
        }
        onHitTestChanged();
    }
}

// Changes that don't redraw still change which layer a still pointer hovers.
void Layer::onHitTestChanged() {
    if (_root != nullptr) {
        _root->setNeedsHoverUpdate();
    }
}

bool Layer::hasHoverListener() const {
    return static_cast<bool>(_hoverListener);
}

bool Layer::updateHover(Point location) {
    if (!hasHoverListener() || _hoverLocation == location) {
        return false;
    }
    auto type = _hoverLocation ? HoverEventTypeMoved : HoverEventTypeEntered;
    _hoverLocation = location;
    auto listener = _hoverListener;
    listener(*this, HoverEvent{type, location});
    return true;
}

bool Layer::exitHover() {
    return dispatchHoverExit(_hoverListener, false);
}

bool Layer::dispatchHoverExit(const HoverListener& listener, bool detached) {
    auto location = std::exchange(_hoverLocation, std::nullopt);
    if (!location) {
        return false;
    }

    // The callback can replace or reset itself.
    auto callback = listener;
    callback(*this, HoverEvent{HoverEventTypeExited, *location, detached});
    return true;
}

std::optional<size_t> Layer::indexOfGestureRecognizerOfType(const std::type_info& type) const {
    size_t i = 0;

    for (const auto& gestureRecognizer : _gestureRecognizers.readAccess()) {
        const auto* ptr = gestureRecognizer.get();
        if (typeid(*ptr) == type) {
            return {i};
        }

        i++;
    }

    return std::nullopt;
}

void Layer::removeGestureRecognizerOfType(const std::type_info& type) {
    auto index = indexOfGestureRecognizerOfType(type);
    if (index) {
        auto gestureRecognizers = _gestureRecognizers.writeAccess();
        (*gestureRecognizers)[index.value()]->setLayer(nullptr);
        gestureRecognizers->erase(gestureRecognizers->begin() + index.value());
    }
}

size_t Layer::getGestureRecognizersSize() const {
    return _gestureRecognizers.size();
}

Ref<GestureRecognizer> Layer::getGestureRecognizer(size_t index) const {
    return (*_gestureRecognizers.readAccess())[index];
}

const Ref<Valdi::RefCountable>& Layer::getAttachedData() const {
    return _attachedData;
}

void Layer::setAttachedData(const Ref<Valdi::RefCountable>& attachedData) {
    _attachedData = attachedData;
}

bool Layer::getClipsToBoundsDefaultValue() const {
    return false;
}

Valdi::StringBox Layer::getDebugDescription(bool recursive) const {
    std::string out;

    outputDebugDescription(out, 0, recursive);

    return Valdi::StringCache::getGlobal().makeString(std::move(out));
}

void Layer::printDebugDescription(bool recursive) const {
    auto debugDescription = getDebugDescription(recursive);
    std::cout << debugDescription.toStringView() << std::endl;
}

std::string_view Layer::getClassName() const {
    return "Layer";
}

void Layer::outputDebugDescription(std::string& out, int indent, bool recursive) const {
    for (int i = 0; i < indent; i++) {
        out += "  ";
    }

    out += getClassName();
    out += " (ID: " + getAccessibilityId().slowToString() + ")";
    out += " ";
    out += "x:" + std::to_string(_frame.x());
    out += ", y:" + std::to_string(_frame.y());
    out += ", w:" + std::to_string(_frame.width());
    out += ", h:" + std::to_string(_frame.height());

    if (recursive) {
        for (const auto& child : _children.readAccess()) {
            out += "\n";
            child->outputDebugDescription(out, indent + 1, recursive);
        }
    }
}

bool Layer::prepareForReuse() {
    _layoutSize = Size::makeEmpty();
    _translation = Size::makeEmpty();
    _scaleX = 1.0f;
    _scaleY = 1.0f;
    _opacity = 1.0f;
    _rotation = 0.0f;
    _hasScale = false;
    _matrixDirty = true;
    _optical = SkipOpticalState{};
    _optical.kind = defaultOpticalKind();
    return true;
}

ILayerRoot* Layer::getRoot() const {
    return _root;
}

Valdi::ILogger& Layer::getLogger() const {
    return _resources->getLogger();
}

const Ref<Resources>& Layer::getResources() const {
    return _resources;
}

void Layer::setRightToLeft(bool isRightToLeft) {
    if (_isRightToLeft != isRightToLeft) {
        _isRightToLeft = isRightToLeft;
        onRightToLeftChanged();
    }
}

bool Layer::isRightToLeft() const {
    return _isRightToLeft;
}

void Layer::setAccessibilityId(const Valdi::StringBox& accessibilityId) {
    if (_accessibilityId != accessibilityId) {
        _accessibilityId = accessibilityId;
    }
}

const Valdi::StringBox& Layer::getAccessibilityId() const {
    return _accessibilityId;
}

} // namespace snap::drawing
