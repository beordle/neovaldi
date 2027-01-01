//
//  SkiaTouchDispatcher.cpp
//  valdi-skia-apple
//
//  Created by Simon Corsin on 6/27/20.
//

#include "snap_drawing/cpp/Touches/TouchDispatcher.hpp"
#include "snap_drawing/cpp/Touches/WheelGestureRecognizer.hpp"

#include "valdi_core/cpp/Utils/LoggerUtils.hpp"

#include <algorithm>

namespace snap::drawing {

#define TOUCHDISPATCHER_DEBUG(____format, ...)                                                                         \
    if (_enableLogging) {                                                                                              \
        VALDI_INFO(_logger, "TouchDispatcher - {}", fmt::format(____format VALDI_LOG_ARGS(__VA_ARGS__)));              \
    }

TouchDispatcher::TouchDispatcher(Valdi::ILogger& logger, bool enableLogging)
    : _logger(logger), _enableLogging(enableLogging) {}

static bool removeGestureRecognizer(std::vector<Valdi::Ref<GestureRecognizer>>& gestures,
                                    const Valdi::Ref<GestureRecognizer>& gestureRecognizer) {
    auto candidateIt = std::find(gestures.begin(), gestures.end(), gestureRecognizer);
    if (candidateIt == gestures.end()) {
        return false;
    }
    gestures.erase(candidateIt);
    return true;
}

// Whether `gestureRecognizer` sits on a layer inside the layer `other` sits on.
static bool isOnDescendantLayer(const GestureRecognizer& gestureRecognizer, const GestureRecognizer& other) {
    auto ancestor = other.getLayer();
    if (ancestor == nullptr) {
        return false;
    }
    auto layer = gestureRecognizer.getLayer();
    if (layer == nullptr) {
        return false;
    }
    for (auto parent = layer->getParent(); parent != nullptr; parent = parent->getParent()) {
        if (parent == ancestor) {
            return true;
        }
    }
    return false;
}

static size_t indexOfGestureRecognizer(const std::vector<Valdi::Ref<GestureRecognizer>>& gestures,
                                       const Valdi::Ref<GestureRecognizer>& gestureRecognizer) {
    return std::find(gestures.begin(), gestures.end(), gestureRecognizer) - gestures.begin();
}

void TouchDispatcher::cancelAllGestures() {
    while (!_candidateGestureRecognizers.empty()) {
        auto gestureRecognizer = _candidateGestureRecognizers[_candidateGestureRecognizers.size() - 1];
        cancelGestureRecognizer(gestureRecognizer);
    }
}

bool TouchDispatcher::dispatchEvent(const TouchEvent& event, const Valdi::Ref<Layer>& rootLayer) {
    _dispatchingEvent = true;
    _lastEvent = event;
    TOUCHDISPATCHER_DEBUG("Dispatching event '{}'", event);

    if (event.getType() == TouchEventTypeDown || event.getType() == TouchEventTypeWheel) {
        // Step 1, we capture all the layers and their gesture recognizers which are within the event's target.
        // We only do this on touch down.
        [[maybe_unused]] auto sizeBefore = _candidateGestureRecognizers.size();
        if (event.getType() == TouchEventTypeWheel) {
            captureNearestWheelCandidate(event, rootLayer, _candidateGestureRecognizers);
        } else {
            captureCandidates(event, rootLayer, _candidateGestureRecognizers);
        }

        if (_enableLogging) {
            TOUCHDISPATCHER_DEBUG("Captured {} new gestures candidates (total {})",
                                  _candidateGestureRecognizers.size() - sizeBefore,
                                  _candidateGestureRecognizers.size());
            for (size_t i = 0; i < _candidateGestureRecognizers.size(); i++) {
                TOUCHDISPATCHER_DEBUG("Candidate gesture #{}: {}", i, _candidateGestureRecognizers[i]->toDebugString());
            }
        }
    }

    auto processed = processGestureRecognizers(rootLayer);
    _dispatchingEvent = false;
    return processed;
}

std::vector<Valdi::Ref<GestureRecognizer>> TouchDispatcher::getGestureCandidatesForEvent(
    const TouchEvent& event, const Valdi::Ref<Layer>& rootLayer) const {
    std::vector<Valdi::Ref<GestureRecognizer>> candidateGestures;

    captureCandidates(event, rootLayer, candidateGestures);

    return candidateGestures;
}

bool TouchDispatcher::containsGestureRecognizer(const Valdi::Ref<GestureRecognizer>& gestureRecognizer,
                                                const std::vector<Valdi::Ref<GestureRecognizer>>& gestureRecognizers) {
    return std::find(gestureRecognizers.begin(), gestureRecognizers.end(), gestureRecognizer) !=
           gestureRecognizers.end();
}

bool TouchDispatcher::captureCandidates(const TouchEvent& event,
                                        const Valdi::Ref<Layer>& layer,
                                        std::vector<Valdi::Ref<GestureRecognizer>>& candidateGestureRecognizers,
                                        std::vector<Valdi::Ref<Layer>>* hitLayers) const {
    if (!layer->hitTest(event.getLocation())) {
        return false;
    }

    if (hitLayers != nullptr) {
        hitLayers->emplace_back(layer);
    }

    size_t gestureRecognizerSize = layer->getGestureRecognizersSize();
    for (size_t i = 0; i < gestureRecognizerSize; i++) {
        auto gestureRecognizer = layer->getGestureRecognizer(i);
        if (!containsGestureRecognizer(gestureRecognizer, candidateGestureRecognizers)) {
            if (gestureRecognizer->shouldProcessBeforeOtherGestures()) {
                size_t insertionIndex = 0;
                while (insertionIndex < candidateGestureRecognizers.size() &&
                       candidateGestureRecognizers[insertionIndex]->shouldProcessBeforeOtherGestures()) {
                    insertionIndex++;
                }
                candidateGestureRecognizers.emplace(candidateGestureRecognizers.begin() + insertionIndex,
                                                    std::move(gestureRecognizer));
            } else {
                candidateGestureRecognizers.emplace_back(std::move(gestureRecognizer));
            }
        }
    }

    // Dispatch touches to children, starting from the last child.
    bool childHit = false;
    auto i = layer->getChildrenSize();
    while (i > 0) {
        i--;

        auto child = layer->getChild(i);

        auto childPoint = child->convertPointFromParent(event.getLocation());
        const auto hitLayersBefore = hitLayers != nullptr ? hitLayers->size() : 0;

        if (captureCandidates(event.withLocation(childPoint), child, candidateGestureRecognizers, hitLayers)) {
            // Among siblings, we only capture the first sibling which is hit.
            childHit = true;
            break;
        }
        if (hitLayers != nullptr) {
            // A child that lets the event through is not one it landed on.
            hitLayers->resize(hitLayersBefore);
        }
    }

    if (childHit || gestureRecognizerSize > 0 || layer->hasHoverListener()) {
        return true;
    }

    // Box-none passthrough for transparent grouping containers & pure optical filters
    // (e.g. full-screen compositorLayer="overlay" container, VariableBlur edge mask, MeshGradient wallpaper)
    // that have no gesture recognizers and no hit descendants, so siblings underneath receive input.
    const auto kind = layer->optical().kind;
    if (kind == SkipOpticalKind::VariableBlur || kind == SkipOpticalKind::MeshGradient ||
        kind == SkipOpticalKind::Light || kind == SkipOpticalKind::Aurora || kind == SkipOpticalKind::Effect) {
        return false;
    }
    if (kind == SkipOpticalKind::Standard &&
        layer->getBackgroundColor().getAlpha() == 0 &&
        !layer->getGradientWrapper().hasGradient()) {
        return false;
    }

    return true;
}

void TouchDispatcher::captureNearestWheelCandidate(
    const TouchEvent& event,
    const Valdi::Ref<Layer>& rootLayer,
    std::vector<Valdi::Ref<GestureRecognizer>>& candidateGestureRecognizers) const {
    std::vector<Valdi::Ref<GestureRecognizer>> underPointer;
    captureCandidates(event, rootLayer, underPointer);
    // The others under the pointer have nothing to do with a wheel, and would stay candidates.
    underPointer.erase(std::remove_if(underPointer.begin(),
                                      underPointer.end(),
                                      [](const auto& gestureRecognizer) {
                                          return Valdi::castOrNull<WheelGestureRecognizer>(gestureRecognizer) ==
                                                 nullptr;
                                      }),
                       underPointer.end());

    // A turn is for what the pointer is over: a list at its end, or a pane with nothing to scroll, never
    // passes it to the pane beside it. What floats over a list and does not scroll itself, such as a dock,
    // leaves the turn to the list it floats over, where the pointer is too.
    if (underPointer.empty()) {
        auto behind = findWheelCandidate(event, rootLayer, rootLayer, nullptr);
        if (behind != nullptr) {
            underPointer.emplace_back(std::move(behind));
        }
    }

    for (auto& gestureRecognizer : underPointer) {
        if (!containsGestureRecognizer(gestureRecognizer, candidateGestureRecognizers)) {
            candidateGestureRecognizers.emplace_back(std::move(gestureRecognizer));
        }
    }
}

// Looks only where the pointer is, the deepest layer first. `event` is in the coordinates of `layer`. No child was
// searched before: the search starts at the root.
Valdi::Ref<GestureRecognizer> TouchDispatcher::findWheelCandidate(const TouchEvent& event,
                                                                  const Valdi::Ref<Layer>& rootLayer,
                                                                  const Valdi::Ref<Layer>& layer,
                                                                  const Valdi::Ref<Layer>& /*searchedChild*/) const {
    if (!layer->isTouchEnabled() || !layer->isVisible()) {
        return nullptr;
    }
    const auto& frame = layer->getFrame();
    const auto underPointer = Rect::makeXYWH(0, 0, frame.width(), frame.height()).contains(event.getLocation());
    if (!underPointer && layer->clipsToBounds()) {
        return nullptr;
    }

    // The children in front first, as a touch is offered to them.
    for (auto i = layer->getChildrenSize(); i > 0; i--) {
        auto child = layer->getChild(i - 1);
        auto childEvent = event.withLocation(child->convertPointFromParent(event.getLocation()));
        auto found = findWheelCandidate(childEvent, rootLayer, child, nullptr);
        if (found != nullptr) {
            return found;
        }
    }

    if (!underPointer) {
        return nullptr;
    }
    size_t gestureRecognizerSize = layer->getGestureRecognizersSize();
    for (size_t i = 0; i < gestureRecognizerSize; i++) {
        auto gestureRecognizer = layer->getGestureRecognizer(i);
        auto wheelGestureRecognizer = Valdi::castOrNull<WheelGestureRecognizer>(gestureRecognizer);
        if (wheelGestureRecognizer == nullptr || !wheelGestureRecognizer->takes(event)) {
            continue;
        }
        // What floats over the layer leaves its middle to be touched. A scrim does not: the layer is out of use.
        auto middle = Point::make(frame.width() / 2.0f, frame.height() / 2.0f);
        for (auto ancestor = layer; ancestor != nullptr && ancestor != rootLayer;
             ancestor = Valdi::castOrNull<Layer>(ancestor->getParent())) {
            middle = ancestor->convertPointToParent(middle);
        }
        std::vector<Valdi::Ref<GestureRecognizer>> reached;
        captureCandidates(event.withLocation(middle), rootLayer, reached);
        if (containsGestureRecognizer(gestureRecognizer, reached)) {
            return gestureRecognizer;
        }
    }
    return nullptr;
}

bool TouchDispatcher::processGestureRecognizers(const Valdi::Ref<Layer>& rootLayer) {
    if (!_lastEvent) {
        return false;
    }

    // Step 2, we update all the active gesture recognizers. They will update their states.
    updateGestureRecognizers(rootLayer);

    // Step 3, we go over all the gesture recognizers which want to start. We resolve the conflicts.
    // For each gesture which wants to start, we will ask any other active gestures or gestures which want to
    // start if they agree that this gesture should be allowed to start. If any one the gesture says no, the
    // gesture will not start. As such we go from the back, as the gestures which are at the front are deepest
    // in the hierarchy, they should be prioritized and canceled only as a last resort.
    startPendingGestureRecognizers();

    // Step 4, we process all active gesture recognizers,
    processActiveGestureRecognizers();

    return !_candidateGestureRecognizers.empty();
}

void TouchDispatcher::updateGestureRecognizers(const Valdi::Ref<Layer>& rootLayer) {
    TOUCHDISPATCHER_DEBUG("Updating {} gesture candidates", _candidateGestureRecognizers.size());

    auto candidateIt = _candidateGestureRecognizers.begin();
    while (candidateIt != _candidateGestureRecognizers.end()) {
        auto gestureRecognizer = *candidateIt;
        auto shouldCancel = false;

        if (!isGestureRecognizerDeferred(gestureRecognizer)) {
            auto childEvent =
                adjustEventCoordinatesToLayer(rootLayer, gestureRecognizer->getLayer(), _lastEvent.value());
            if (childEvent) {
                TOUCHDISPATCHER_DEBUG("Calling update() on {}", gestureRecognizer->toDebugString());

                auto previousState = gestureRecognizer->getState();
                gestureRecognizer->update(childEvent.value());

                if (gestureRecognizer->getState() == GestureRecognizerStateFailed) {
                    shouldCancel = true;
                    TOUCHDISPATCHER_DEBUG("failed after update on {}", gestureRecognizer->toDebugString());
                } else if (gestureRecognizer->getState() == GestureRecognizerStateBegan ||
                           (previousState == GestureRecognizerStatePossible &&
                            gestureRecognizer->getState() == GestureRecognizerStateEnded)) {
                    _gestureRecognizersToStart.emplace_back(gestureRecognizer);
                    TOUCHDISPATCHER_DEBUG("{} is requesting to start", gestureRecognizer->toDebugString());
                }
            } else {
                // Cancelling gesture since the layer is not in the layer hierarchy anymore
                shouldCancel = true;
                TOUCHDISPATCHER_DEBUG("{} is no longer in hierarchy", gestureRecognizer->toDebugString());
            }
        } else {
            TOUCHDISPATCHER_DEBUG("{} is deferred", gestureRecognizer->toDebugString());
        }

        if (shouldCancel) {
            TOUCHDISPATCHER_DEBUG("Canceling {}", gestureRecognizer->toDebugString());
            gestureRecognizer->cancel();
            candidateIt = _candidateGestureRecognizers.erase(candidateIt);
        } else {
            candidateIt++;
        }
    }
}

void TouchDispatcher::cancelGestureRecognizer(const Valdi::Ref<GestureRecognizer>& gestureRecognizer) {
    TOUCHDISPATCHER_DEBUG("Canceling {}", gestureRecognizer->toDebugString());
    removeGestureRecognizer(_candidateGestureRecognizers, gestureRecognizer);
    removeGestureRecognizer(_gestureRecognizersToStart, gestureRecognizer);

    gestureRecognizer->cancel();
}

void TouchDispatcher::cancelGestureRecognizersBeforeIndex(size_t index) {
    while (index + 1 < _candidateGestureRecognizers.size()) {
        auto gestureRecognizer = _candidateGestureRecognizers.back();
        cancelGestureRecognizer(gestureRecognizer);
    }
}

void TouchDispatcher::startPendingGestureRecognizers() {
    auto index = _gestureRecognizersToStart.size();
    while (index > 0) {
        index--;

        auto gestureRecognizer = _gestureRecognizersToStart[index];

        TOUCHDISPATCHER_DEBUG("Processing gesture requesting start on {}", gestureRecognizer->toDebugString());

        auto shouldStart = true;
        auto shouldDefer = false;

        auto downIndex = index;
        while (downIndex > 0) {
            downIndex--;
            auto conflictingGestureRecognizer = _gestureRecognizersToStart[downIndex];
            if (!canRecognizeSimultaneously(gestureRecognizer, conflictingGestureRecognizer)) {
                if (conflictingGestureRecognizer->requiresFailureOf(*gestureRecognizer) ||
                    isOnDescendantLayer(*gestureRecognizer, *conflictingGestureRecognizer)) {
                    // The conflicting gesture required failure of this gesture but this gesture succeeded, or
                    // both asked to start on the same event and this one is deeper in the hierarchy: a drag
                    // or scroll inside a scroll in the same direction takes the touch. Either way we cancel
                    // the conflicting gesture.
                    TOUCHDISPATCHER_DEBUG("Cancelling conflicting gesture {} with {}",
                                          conflictingGestureRecognizer->toDebugString(),
                                          gestureRecognizer->toDebugString());

                    conflictingGestureRecognizer->cancel();
                    _gestureRecognizersToStart.erase(_gestureRecognizersToStart.begin() + downIndex);
                    removeGestureRecognizer(_candidateGestureRecognizers, conflictingGestureRecognizer);

                    index--;
                } else {
                    shouldStart = false;
                    TOUCHDISPATCHER_DEBUG("{} conflicts with {}, waiting for resolution",
                                          conflictingGestureRecognizer->toDebugString(),
                                          gestureRecognizer->toDebugString());
                    break;
                }
            }
        }

        if (shouldStart) {
            // Also look up in the active gesture recognizers
            for (const auto& activeGestureRecognizer : _candidateGestureRecognizers) {
                if (activeGestureRecognizer == gestureRecognizer) {
                    continue;
                }

                if (activeGestureRecognizer->getState() == GestureRecognizerStateChanged ||
                    activeGestureRecognizer->getState() == GestureRecognizerStateEnded) {
                    if (!canRecognizeSimultaneously(gestureRecognizer, activeGestureRecognizer)) {
                        shouldStart = false;
                        TOUCHDISPATCHER_DEBUG("Cannot start {} due to conflict with active gesture {}",
                                              gestureRecognizer->toDebugString(),
                                              activeGestureRecognizer->toDebugString());
                        break;
                    }
                } else if (activeGestureRecognizer->getState() == GestureRecognizerStatePossible) {
                    if (gestureRecognizer->requiresFailureOf(*activeGestureRecognizer)) {
                        shouldDefer = true;
                        TOUCHDISPATCHER_DEBUG("Deferring start of {} due to conflict with candidate {}",
                                              gestureRecognizer->toDebugString(),
                                              activeGestureRecognizer->toDebugString());
                        break;
                    }
                }
            }
        }

        if (!shouldDefer) {
            removeGestureRecognizer(_gestureRecognizersToStart, gestureRecognizer);

            if (shouldStart) {
                if (gestureRecognizer->shouldCancelOtherGesturesOnStart()) {
                    cancelGestureRecognizersBeforeIndex(
                        indexOfGestureRecognizer(_candidateGestureRecognizers, gestureRecognizer));
                    index = 0;
                }
                TOUCHDISPATCHER_DEBUG("Starting {}", gestureRecognizer->toDebugString());

                gestureRecognizer->onStarted();
            } else {
                cancelGestureRecognizer(gestureRecognizer);
            }
        }
    }
}

void TouchDispatcher::processActiveGestureRecognizers() {
    auto it = _candidateGestureRecognizers.begin();
    while (it != _candidateGestureRecognizers.end()) {
        const auto& gestureRecognizer = *it;

        if (!isGestureRecognizerDeferred(gestureRecognizer) && gestureRecognizer->isActive()) {
            TOUCHDISPATCHER_DEBUG("Processing active {}", gestureRecognizer->toDebugString());

            gestureRecognizer->process();

            if (gestureRecognizer->getState() == GestureRecognizerStateEnded) {
                TOUCHDISPATCHER_DEBUG("Gesture completed {}", gestureRecognizer->toDebugString());

                gestureRecognizer->cancel();
                it = _candidateGestureRecognizers.erase(it);
                continue;
            }
        } else {
            TOUCHDISPATCHER_DEBUG("Candidate gesture is not active {}", gestureRecognizer->toDebugString());
        }

        it++;
    }
}

bool TouchDispatcher::isGestureRecognizerDeferred(const Valdi::Ref<GestureRecognizer>& gestureRecognizer) const {
    return std::find(_gestureRecognizersToStart.begin(), _gestureRecognizersToStart.end(), gestureRecognizer) !=
           _gestureRecognizersToStart.end();
}

bool TouchDispatcher::canRecognizeSimultaneously(const Valdi::Ref<GestureRecognizer>& leftGestureRecognizer,
                                                 const Valdi::Ref<GestureRecognizer>& rightGestureRecognizer) {
    if (leftGestureRecognizer->canRecognizeSimultaneously(*rightGestureRecognizer)) {
        return true;
    }
    if (rightGestureRecognizer->canRecognizeSimultaneously(*leftGestureRecognizer)) {
        return true;
    }
    return false;
}

std::optional<TouchEvent> TouchDispatcher::adjustEventCoordinatesToLayer(const Valdi::Ref<Layer>& rootLayer,
                                                                         const Valdi::Ref<ILayer>& childLayer,
                                                                         const TouchEvent& event) {
    auto typedChildLayer = Valdi::castOrNull<Layer>(childLayer);
    if (typedChildLayer == nullptr) {
        return std::nullopt;
    }

    auto convertedPoint = rootLayer->convertPointToLayer(event.getLocation(), typedChildLayer);
    if (!convertedPoint) {
        return std::nullopt;
    }

    return event.withLocation(convertedPoint.value());
}

bool TouchDispatcher::isDispatchingEvent() const {
    return _dispatchingEvent;
}

bool TouchDispatcher::isEmpty() const {
    return _candidateGestureRecognizers.empty() && _gestureRecognizersToStart.empty();
}

const std::optional<TouchEvent>& TouchDispatcher::getLastEvent() const {
    return _lastEvent;
}

} // namespace snap::drawing
