//
//  LayerRoot.cpp
//  valdi-skia-apple
//
//  Created by Simon Corsin on 6/27/20.
//

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"

#include "LayerRoot.hpp"
#include "valdi_core/cpp/Utils/LoggerUtils.hpp"
#include "valdi_core/cpp/Utils/Trace.hpp"

#include "snap_drawing/cpp/Drawing/Composition/Compositor.hpp"
#include "snap_drawing/cpp/Drawing/Composition/CompositorPlaneList.hpp"
#include "snap_drawing/cpp/Drawing/Surface/DrawableSurfaceCanvas.hpp"
#include "snap_drawing/cpp/Layers/SkipGlassGeometry.hpp"

#include "snap_drawing/cpp/Touches/DragGestureRecognizer.hpp"
#include "snap_drawing/cpp/Touches/ScrollGestureRecognizer.hpp"
#include "snap_drawing/cpp/Touches/TapGestureRecognizer.hpp"

#include "utils/time/StopWatch.hpp"
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <optional>

namespace snap::drawing {

constexpr double kFrameWarningThresholdMs = 100;
constexpr double kTouchRefreshMs = 10;
// The longest that a touch is taken to have rested because no event came. While a slow frame is drawn, events wait:
// that the finger is still down is only known after a few frames, between which they are heard.
constexpr double kLongestUnheardTouchMs = 100;

namespace {

// Time constants of the squish velocity filter, and the speed, in points per second, beyond
// which the squish does not grow. A surface slower than kStillSpeed counts as standing still,
// and a velocity that has decayed below kRestSpeed is at rest.
constexpr float kVelocityFollowSeconds = 0.021f;
constexpr float kVelocityDecaySeconds = 0.051f;
constexpr float kMaxSquishVelocity = 450.0f;
constexpr float kStillSpeed = 1.5f;
constexpr float kRestSpeed = 1.0f;
// Two steps closer together than this are one frame.
constexpr float kMinMotionStepSeconds = 0.0005f;

valdi_glass::Rect intersection(const valdi_glass::Rect& a, const valdi_glass::Rect& b) {
    const float x = std::max(a.x, b.x);
    const float y = std::max(a.y, b.y);
    return {x, y, std::min(a.x + a.w, b.x + b.w) - x, std::min(a.y + a.h, b.y + b.h) - y};
}

// The most an effect moves on in one step. Longer than this between two steps, nothing asked for
// frames or the app was away: the effect goes on from where it was seen last.
constexpr float kMaxEffectStepSeconds = 0.1f;

// How fast an effect takes up a finger and lets go of it, and the lean of the device.
constexpr float kSenseFollowSeconds = 0.07f;

// One pass over the tree, and what it finds.
struct GlassMotionPass {
    float dtSec = 0.0f;
    uint64_t number = 0;
    std::optional<valdi_glass::Vec2> touch; // on the surface
    valdi_glass::Vec2 deviceTilt;
    bool sensesTouch = false;
    bool sensesTilt = false;
    bool touchedForTilt = false;
};

// Moves `value` towards `target`, and onto it once it is as good as there. Returns whether it moved.
bool follow(float& value, float target, float dtSec) {
    if (value == target) return false;
    value += (target - value) * (1.0f - std::exp(-dtSec / kSenseFollowSeconds));
    if (std::fabs(target - value) < 0.002f) value = target;
    return true;
}

// Has an effect that can be seen follow the finger and the lean of the device, as far as it goes by
// them. Returns whether that changed what it shows.
bool advanceSenses(Layer& layer, const valdi_glass::LayerSpace& space, const valdi_glass::Tilt* plane, valdi_glass::Rect visible, GlassMotionPass& pass) {
    auto& opt = layer.optical();
    const float w = layer.getFrame().width();
    const float h = layer.getFrame().height();
    if (opt.effect_senses == 0 || w <= 0.0f || h <= 0.0f) return false;

    std::optional<valdi_glass::Vec2> touched;
    if (pass.touch && pass.touch->x >= visible.x && pass.touch->x <= visible.x + visible.w && pass.touch->y >= visible.y &&
        pass.touch->y <= visible.y + visible.h) {
        const auto at = space.local(plane != nullptr ? plane->touched(*pass.touch) : *pass.touch);
        if (at.x >= 0.0f && at.x <= w && at.y >= 0.0f && at.y <= h) {
            touched = {space.scale_x < 0.0f ? 1.0f - at.x / w : at.x / w, space.scale_y < 0.0f ? 1.0f - at.y / h : at.y / h};
        }
    }

    bool moved = false;
    if ((opt.effect_senses & valdi_glass::kEffectSensesTouch) != 0) {
        pass.sensesTouch = true;
        if (touched) {
            // A finger that comes down is there at once; one that moves is followed.
            if (opt.effect_touch_on == 0.0f) opt.effect_touch = *touched;
            moved = follow(opt.effect_touch.x, touched->x, pass.dtSec) || moved;
            moved = follow(opt.effect_touch.y, touched->y, pass.dtSec) || moved;
        }
        moved = follow(opt.effect_touch_on, touched ? 1.0f : 0.0f, pass.dtSec) || moved;
    }
    if ((opt.effect_senses & valdi_glass::kEffectSensesTilt) != 0) {
        pass.sensesTilt = true;
        pass.touchedForTilt = pass.touchedForTilt || touched.has_value();
        moved = follow(opt.effect_tilt.x, pass.deviceTilt.x, pass.dtSec) || moved;
        moved = follow(opt.effect_tilt.y, pass.deviceTilt.y, pass.dtSec) || moved;
    }
    return moved;
}

// Moves the velocity of every liquid glass under `layer` towards how fast its box crossed the
// screen since the previous pass, or lets it decay when the box stood still, and moves on the time
// of every effect that can be seen in `visible`, a part of the surface; `plane` is the tilt the layer
// lies in, if it lies in one. `dtSec` is zero when there is no previous pass to
// measure from. Returns whether any surface has velocity left or any effect is playing.
bool advanceGlassMotionOfTree(
    Layer& layer, const valdi_glass::LayerSpace& parentSpace, const valdi_glass::Tilt* plane, valdi_glass::Rect visible, GlassMotionPass& motion) {
    if (!layer.isVisible()) {
        return false;
    }
    const float dtSec = motion.dtSec;
    const uint64_t pass = motion.number;
    const auto space = skipLayerSpace(layer, parentSpace);
    bool inMotion = false;

    auto& opt = layer.optical();
    if (opt.kind == SkipOpticalKind::LiquidGlass && !opt.rigid) {
        const auto box = space.place({0.0f, 0.0f, layer.getFrame().width(), layer.getFrame().height()}).box;
        const bool seenLastPass = opt.motion_pass + 1 == pass;
        if (seenLastPass && dtSec > 0.0f) {
            const float instVx = (box.x - opt.prev_abs_x) / dtSec;
            const float instVy = (box.y - opt.prev_abs_y) / dtSec;
            if (std::fabs(instVx) > kStillSpeed || std::fabs(instVy) > kStillSpeed) {
                const float follow = 1.0f - std::exp(-dtSec / kVelocityFollowSeconds);
                opt.vel_x = std::clamp(opt.vel_x + (instVx - opt.vel_x) * follow, -kMaxSquishVelocity, kMaxSquishVelocity);
                opt.vel_y = std::clamp(opt.vel_y + (instVy - opt.vel_y) * follow, -kMaxSquishVelocity, kMaxSquishVelocity);
            } else {
                const float keep = std::exp(-dtSec / kVelocityDecaySeconds);
                opt.vel_x *= keep;
                opt.vel_y *= keep;
                if (std::fabs(opt.vel_x) < kRestSpeed) opt.vel_x = 0.0f;
                if (std::fabs(opt.vel_y) < kRestSpeed) opt.vel_y = 0.0f;
            }
        } else if (!seenLastPass && opt.motion_pass != 0) {
            // Back after being hidden or out of the tree: where it was then says nothing about
            // how fast it moves now.
            opt.vel_x = 0.0f;
            opt.vel_y = 0.0f;
        }
        opt.prev_abs_x = box.x;
        opt.prev_abs_y = box.y;
        opt.motion_pass = pass;
        inMotion = opt.vel_x != 0.0f || opt.vel_y != 0.0f;
    }

    const valdi_glass::Rect bounds{0.0f, 0.0f, layer.getFrame().width(), layer.getFrame().height()};
    std::optional<valdi_glass::Tilt> own;
    if (plane == nullptr && (opt.tilt_x != 0.0f || opt.tilt_y != 0.0f)) {
        // As the scene builder places it: about the middle, and one plane is not tilted in another.
        const auto flat = space.bounds(bounds);
        own = valdi_glass::Tilt{{flat.x + flat.w * 0.5f, flat.y + flat.h * 0.5f},
                                valdi_glass::Tilt::sine(opt.tilt_x),
                                valdi_glass::Tilt::sine(opt.tilt_y)};
        plane = &*own;
    }

    const bool playing = opt.kind == SkipOpticalKind::Effect && opt.effect_speed != 0.0f;
    const bool sensing = opt.kind == SkipOpticalKind::Effect && opt.effect_senses != 0;
    if (playing || sensing || layer.clipsToBounds()) {
        const auto flat = space.bounds(bounds);
        const auto box = intersection(visible, plane != nullptr ? plane->bounds(flat) : flat);
        const bool seen = box.w > 0.0f && box.h > 0.0f && layer.getOpacity() > 0.0f;
        if (sensing && seen) inMotion = advanceSenses(layer, space, plane, box, motion) || inMotion;
        if (playing && seen) {
            // One that comes back into sight goes on from where it was.
            if (opt.motion_pass + 1 == pass) opt.effect_time += std::min(dtSec, kMaxEffectStepSeconds) * opt.effect_speed;
            opt.motion_pass = pass;
            inMotion = true;
        }
        if (layer.clipsToBounds()) visible = box;
    }

    const size_t childrenSize = layer.getChildrenSize();
    for (size_t i = 0; i < childrenSize; ++i) {
        if (auto child = layer.getChild(i); child != nullptr) {
            inMotion = advanceGlassMotionOfTree(*child, space, plane, visible, motion) || inMotion;
        }
    }
    return inMotion;
}

} // namespace

LayerRoot::LayerRoot(const Ref<Resources>& resources)
    : _resources(resources),
      _touchDispatcher(resources->getLogger(), resources->getGesturesConfiguration().debugGestures),
      _eventQueue(TimePoint(0.0)) {}

LayerRoot::~LayerRoot() = default;

void LayerRoot::onInitialize() {}

void LayerRoot::setListener(LayerRootListener* listener) {
    _listener = listener;
}

LayerRootListener* LayerRoot::getListener() const {
    return _listener;
}

void LayerRoot::setContentLayer(const Valdi::Ref<Layer>& contentLayer, ContentLayerSizingMode sizingMode) {
    if (_contentLayer != contentLayer || _sizingMode != sizingMode) {
        cancelTouches();

        if (_contentLayer != nullptr) {
            _contentLayer->onParentChanged(nullptr);
            if (_contentLayer != contentLayer) {
                _contentLayer->removeAllAnimationsInTree();
            }
        }

        _contentLayer = contentLayer;
        _sizingMode = sizingMode;

        if (_contentLayer != nullptr) {
            _contentLayer->onParentChanged(Valdi::strongSmallRef(this));
        }

        setChildNeedsDisplay();
        requestLayout(this);
    }
}

const Valdi::Ref<Layer>& LayerRoot::getContentLayer() const {
    return _contentLayer;
}

void LayerRoot::destroy() {
    _hoverDispatcher.dispatch(std::nullopt, _contentLayer);
    _listener = nullptr;
    _destroyed = true;
    setContentLayer(nullptr, _sizingMode);
    _textInputHost = nullptr;
    _eventQueue.clear();
    _glassInMotion = false;
}

void LayerRoot::setSize(Size size, Scalar scale) {
    if (_size != size) {
        _size = size;
        _needsLayout = true;
    }

    if (_scale != scale) {
        _scale = scale;
        setChildNeedsDisplay();
    }

    layoutIfNeeded();
}

void LayerRoot::setRenderViewport(const Rect& viewport) {
    if (_renderViewport != viewport) {
        _renderViewport = viewport;
        setChildNeedsDisplay();
    }
}

void LayerRoot::drawInCanvas(DrawableSurfaceCanvas& canvas) {
    if (_size.width == 0 || _size.height == 0) {
        return;
    }

    auto displayList = draw();

    // Scale against the viewport (the region the canvas covers), consistent with the DrawOperation
    // path. Equals _size when no render viewport is set.
    auto viewport = displayList->getViewport();
    if (viewport.isEmpty()) {
        // Nothing visible -> skip (also avoids dividing by a zero viewport extent below).
        return;
    }
    auto scaleWidth = static_cast<Scalar>(canvas.getWidth()) / viewport.width();
    auto scaleHeight = static_cast<Scalar>(canvas.getHeight()) / viewport.height();

    displayList->draw(canvas, kDisplayListAllPlaneIndexes, scaleWidth, scaleHeight, /* shouldClearCanvas */ true);
}

Ref<DisplayList> LayerRoot::draw() {
    VALDI_TRACE("SnapDrawing.draw");

    snap::utils::time::StopWatch sw;
    sw.start();

    DrawMetrics metrics;
    auto displayList = doDraw(metrics);

    auto elapsed = sw.elapsed();
    if (elapsed.milliseconds() >= kFrameWarningThresholdMs) {
        VALDI_WARN(_resources->getLogger(),
                   "Spent {} to render frame (draw cache hit {}, draw cache miss {})",
                   elapsed.toString(),
                   metrics.visitedLayers - metrics.drawCacheMiss,
                   metrics.drawCacheMiss);
    }

    return displayList;
}

Ref<DisplayList> LayerRoot::doDraw(DrawMetrics& metrics) {
    auto displayList =
        Valdi::makeShared<DisplayList>(_size, _lastAbsoluteFrameTime ? _lastAbsoluteFrameTime.value() : TimePoint(0.0));

    if (_contentLayer != nullptr) {
        _contentLayer->draw(*displayList, metrics);
    }

    if (_planeList == nullptr) {
        _planeList = std::make_unique<CompositorPlaneList>();
    } else {
        _planeList->clear();
    }

    Compositor compositor(_resources->getLogger());
    auto composedDisplayList = compositor.performComposition(*displayList, *_planeList);

    // Propagate the visible viewport so the drawable is rasterized for the on-screen region only.
    // Only when the host has set one -- otherwise the display list stays unset (full content), so
    // paths that never set a viewport (e.g. offscreen raster) are unchanged.
    if (_renderViewport.has_value()) {
        composedDisplayList->setViewport(*_renderViewport);
    }

    return composedDisplayList;
}

void LayerRoot::setChildNeedsDisplay() {
    if (!_needsDisplay) {
        _needsDisplay = true;
        enqueueFrame();
    }
}

bool LayerRoot::needsDisplay() const {
    return _needsDisplay;
}

void LayerRoot::requestLayout(ILayer* /*layer*/) {
    if (!_needsLayout) {
        _needsLayout = true;
        enqueueFrame();
    }
}

void LayerRoot::requestFocus(ILayer* /*layer*/) {
    // no-op by default
}

bool LayerRoot::dispatchTouchEvent(const TouchEvent& event) {
    if (_contentLayer == nullptr || _touchDispatcher.isDispatchingEvent()) {
        return false;
    }

    if (event.getType() == TouchEventTypeDown || event.getType() == TouchEventTypeMoved) {
        const auto at = event.getLocationInWindow();
        setTouchPoint(_touchPoint, valdi_glass::Vec2{static_cast<float>(at.x), static_cast<float>(at.y)});
    } else if (event.getType() == TouchEventTypeUp) {
        setTouchPoint(_touchPoint, std::nullopt);
    }

    auto processed = _touchDispatcher.dispatchEvent(event, _contentLayer);

    if (!_touchDispatcher.isEmpty()) {
        enqueueFrame();
    }

    return processed;
}

void LayerRoot::cancelTouches() {
    setTouchPoint(_touchPoint, std::nullopt);
    _touchDispatcher.cancelAllGestures();
}

void LayerRoot::setTouchPoint(std::optional<valdi_glass::Vec2>& held, std::optional<valdi_glass::Vec2> point) {
    if (held.has_value() == point.has_value() && (!held || (held->x == point->x && held->y == point->y))) {
        return;
    }
    held = point;
    if (_sensesTouch || _sensesTilt) {
        wakeEffects();
    }
}

void LayerRoot::setDeviceTilt(valdi_glass::Vec2 tilt) {
    if (_deviceTilt.x == tilt.x && _deviceTilt.y == tilt.y) {
        return;
    }
    _deviceTilt = tilt;
    if (_sensesTilt) {
        wakeEffects();
    }
}

// The next frame has the effects follow what changed.
void LayerRoot::wakeEffects() {
    _glassInMotion = true;
    enqueueFrame();
}

void LayerRoot::dispatchHoverEvent(std::optional<Point> location) {
    setTouchPoint(_hoverPoint,
                  location ? std::make_optional(valdi_glass::Vec2{static_cast<float>(location->x), static_cast<float>(location->y)}) :
                             std::nullopt);
    _hoverDispatcher.dispatch(location, _contentLayer);
    if (_hoverDispatcher.hasPendingUpdate()) {
        setNeedsHoverUpdate();
    }
}

void LayerRoot::setNeedsHoverUpdate() {
    if (_hoverDispatcher.hasPointer()) {
        _needsHoverUpdate = true;
        enqueueFrame();
    }
}

GestureTypes LayerRoot::getGesturesTypesForTouchEvent(const TouchEvent& event) const {
    if (_contentLayer == nullptr) {
        return GestureTypes();
    }

    auto gestureCandidates = _touchDispatcher.getGestureCandidatesForEvent(event, _contentLayer);

    GestureTypes types;

    for (const auto& gesture : gestureCandidates) {
        if (Valdi::castOrNull<TapGestureRecognizer>(gesture) != nullptr) {
            types.hasTap = true;
        } else if (Valdi::castOrNull<ScrollGestureRecognizer>(gesture) != nullptr) {
            types.hasScroll = true;
        } else if (Valdi::castOrNull<DragGestureRecognizer>(gesture) != nullptr) {
            types.hasDrag = true;
        }
    }

    return types;
}

bool LayerRoot::refreshTouches(const TimePoint& frameTime) {
    if (_touchDispatcher.isEmpty()) {
        return false;
    }
    if (!_touchDispatcher.getLastEvent()) {
        return false;
    }

    const auto& lastEvent = _touchDispatcher.getLastEvent().value();

    const auto currentTime =
        std::min(frameTime, lastEvent.getTime() + Duration::fromMilliseconds(kLongestUnheardTouchMs));
    auto offsetSinceLastEvent = currentTime - lastEvent.getTime();

    if (offsetSinceLastEvent.milliseconds() < kTouchRefreshMs) {
        // Only refresh gestures if there wasn't another event that came over 10ms ago
        return false;
    }

    const auto wasInteraction =
        (lastEvent.getType() == TouchEventTypeDown || lastEvent.getType() == TouchEventTypeMoved ||
         lastEvent.getType() == TouchEventTypeIdle || lastEvent.getType() == TouchEventTypePointerDown ||
         lastEvent.getType() == TouchEventTypePointerUp);
    const auto newType = wasInteraction ? TouchEventTypeIdle : TouchEventTypeNone;

    dispatchTouchEvent(TouchEvent(newType,
                                  lastEvent.getLocationInWindow(),
                                  lastEvent.getLocation(),
                                  lastEvent.getDirection(),
                                  lastEvent.getPointerCount(),
                                  lastEvent.getActionIndex(),
                                  lastEvent.getPointerLocations(),
                                  currentTime,
                                  lastEvent.getOffsetSinceSource() + offsetSinceLastEvent,
                                  lastEvent.getSource()));
    return true;
}

EventId LayerRoot::enqueueEvent(EventCallback&& eventCallback, Duration after) {
    auto eventId = _eventQueue.enqueue(after, std::move(eventCallback));
    enqueueFrame();
    return eventId;
}

bool LayerRoot::cancelEvent(EventId eventId) {
    return _eventQueue.cancel(eventId);
}

void LayerRoot::enqueueFrame() {
    if (canEnqueueFrame() && _listener != nullptr) {
        _didEnqueueFrame = true;
        _listener->onNeedsProcessFrame(*this);
    }
}

void LayerRoot::layoutIfNeeded() {
    if (needsLayout()) {
        VALDI_TRACE("SnapDrawing.layout");
        _needsLayout = false;

        Size resolvedSize;

        if (_sizingMode == ContentLayerSizingModeMinSize) {
            resolvedSize = _contentLayer->sizeThatFits(_size);
        } else {
            resolvedSize = _size;
        }

        _contentLayer->setFrame(Rect::makeXYWH(0, 0, resolvedSize.width, resolvedSize.height));
        _contentLayer->layoutIfNeeded();
    }
}

TimePoint LayerRoot::updateFrameTime(TimePoint absoluteFrameTime) {
    if (!_initialAbsoluteFrameTime) {
        _initialAbsoluteFrameTime = {absoluteFrameTime};
    }
    _lastAbsoluteFrameTime = {absoluteFrameTime};

    return TimePoint((absoluteFrameTime - _initialAbsoluteFrameTime.value()).seconds());
}

TimePoint LayerRoot::getFrameTimeForAbsoluteFrameTime(TimePoint absoluteFrameTime) const {
    if (!_initialAbsoluteFrameTime) {
        return TimePoint(0.0);
    }

    return TimePoint((absoluteFrameTime - _initialAbsoluteFrameTime.value()).seconds());
}

uint64_t LayerRoot::allocateLayerId() {
    return ++_layerIdSequence;
}

TimePoint LayerRoot::resolveTouchTime(TimePoint absoluteNow) {
    if (!_initialAbsoluteFrameTime) {
        _initialAbsoluteFrameTime = {absoluteNow};
        _lastAbsoluteFrameTime = {absoluteNow};
        return TimePoint(0.0);
    }
    return TimePoint((absoluteNow - _initialAbsoluteFrameTime.value()).seconds());
}

bool LayerRoot::stepFrameDirect(TimePoint absoluteFrameTime) {
    if (_destroyed) {
        return false;
    }
    _processingFrame = true;
    auto frameTime = updateFrameTime(absoluteFrameTime);
    layoutIfNeeded();
    refreshTouches(frameTime);
    _eventQueue.flush(frameTime);
    layoutIfNeeded();
    advanceGlassMotion(frameTime);

    _needsHoverUpdate = false;
    if (_hoverDispatcher.hasPointer()) {
        _needsHoverUpdate = _hoverDispatcher.refresh(_contentLayer) || _hoverDispatcher.hasPendingUpdate();
    }

    bool shouldDraw = _needsDisplay || _glassInMotion;
    if (_needsDisplay && _contentLayer != nullptr) {
        // Nothing draws the layers on this path, so this is where their display requests are answered.
        _contentLayer->acknowledgeDisplay();
    }
    _needsDisplay = false;
    _didEnqueueFrame = false;
    _processingFrame = false;
    return shouldDraw;
}

void LayerRoot::processFrame(TimePoint absoluteFrameTime) {
    if (_destroyed) {
        return;
    }

    _processingFrame = true;

    VALDI_TRACE("SnapDrawing.processFrame");

    auto frameTime = updateFrameTime(absoluteFrameTime);

    layoutIfNeeded();

    {
        VALDI_TRACE("SnapDrawing.flushEvents");
        refreshTouches(frameTime);
        _eventQueue.flush(frameTime);
    }

    _needsHoverUpdate = false;
    if (_hoverDispatcher.hasPointer()) {
        // What the notified listeners change would be drawn below without being hit tested, so test again next frame.
        _needsHoverUpdate = _hoverDispatcher.refresh(_contentLayer) || _hoverDispatcher.hasPendingUpdate();
    }

    Ref<DisplayList> displayList;

    if (_needsDisplay) {
        _needsDisplay = false;
        displayList = draw();
        _lastDrawnFrame = displayList;
    }

    _didEnqueueFrame = false;
    _processingFrame = false;

    if (displayList != nullptr && _listener != nullptr) {
        _listener->onDidDraw(*this, displayList, _planeList.get());
    }

    if (needsProcessFrame()) {
        enqueueFrame();
    }
}

void LayerRoot::advanceGlassMotion(TimePoint frameTime) {
    if (_contentLayer == nullptr) {
        _glassInMotion = false;
        return;
    }
    float dtSec = 0.0f;
    if (_glassMotionTime) {
        dtSec = static_cast<float>((frameTime - _glassMotionTime.value()).seconds());
        if (dtSec < kMinMotionStepSeconds) {
            return;
        }
    }
    _glassMotionTime = {frameTime};
    const valdi_glass::Rect surface{0.0f, 0.0f, static_cast<float>(_size.width), static_cast<float>(_size.height)};
    GlassMotionPass pass{dtSec, ++_glassMotionPass, _touchPoint ? _touchPoint : _hoverPoint, _deviceTilt};
    _glassInMotion = advanceGlassMotionOfTree(*_contentLayer, {}, nullptr, surface, pass);
    _sensesTouch = pass.sensesTouch;
    _sensesTilt = pass.sensesTilt;
    _touchedForTilt = pass.touchedForTilt;
}

bool LayerRoot::needsProcessFrame() const {
    return _didEnqueueFrame || _needsDisplay || needsLayout() || !_eventQueue.isEmpty() ||
           !_touchDispatcher.isEmpty() || _needsHoverUpdate || _glassInMotion;
}

bool LayerRoot::needsLayout() const {
    return _needsLayout && _contentLayer != nullptr;
}

bool LayerRoot::canEnqueueFrame() const {
    return !_didEnqueueFrame && !_processingFrame && !_destroyed;
}

const Ref<DisplayList>& LayerRoot::getLastDrawnFrame() const {
    return _lastDrawnFrame;
}

const std::optional<TimePoint>& LayerRoot::getLastAbsoluteFrameTime() const {
    return _lastAbsoluteFrameTime;
}

TouchDispatcher& LayerRoot::getTouchDispatcher() {
    return _touchDispatcher;
}

HoverDispatcher& LayerRoot::getHoverDispatcher() {
    return _hoverDispatcher;
}

Scalar LayerRoot::getScale() const {
    return _scale;
}

const Ref<Resources>& LayerRoot::getResources() const {
    return _resources;
}

bool LayerRoot::shouldRasterizeExternalSurface() const {
    return false;
}

void LayerRoot::setTextInputHost(const Ref<ITextInputHost>& textInputHost) {
    _textInputHost = textInputHost;
}

ITextInputHost* LayerRoot::getTextInputHost() const {
    return _textInputHost.get();
}

} // namespace snap::drawing
