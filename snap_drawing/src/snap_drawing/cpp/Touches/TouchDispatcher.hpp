//
//  SkiaTouchDispatcher.hpp
//  valdi-skia-apple
//
//  Created by Simon Corsin on 6/27/20.
//

#pragma once

#include "snap_drawing/cpp/Layers/Layer.hpp"
#include "snap_drawing/cpp/Touches/GestureRecognizer.hpp"
#include "snap_drawing/cpp/Touches/TouchEvent.hpp"

#include "valdi_core/cpp/Interfaces/ILogger.hpp"

#include <optional>
#include <vector>

namespace snap::drawing {

class TouchDispatcher {
public:
    TouchDispatcher(Valdi::ILogger& logger, bool enableLogging);

    void cancelAllGestures();

    bool dispatchEvent(const TouchEvent& event, const Valdi::Ref<Layer>& rootLayer);

    bool isDispatchingEvent() const;

    std::vector<Valdi::Ref<GestureRecognizer>> getGestureCandidatesForEvent(const TouchEvent& event,
                                                                            const Valdi::Ref<Layer>& rootLayer) const;

    bool isEmpty() const;

    const std::optional<TouchEvent>& getLastEvent() const;

private:
    std::vector<Valdi::Ref<GestureRecognizer>> _candidateGestureRecognizers;
    std::vector<Valdi::Ref<GestureRecognizer>> _gestureRecognizersToStart;
    std::optional<TouchEvent> _lastEvent;
    [[maybe_unused]] Valdi::ILogger& _logger;
    bool _dispatchingEvent = false;
    bool _enableLogging = false;

    /**
     * Collects the gesture recognizers of the layers `event` lands on. With `hitLayers`, the layers it lands on
     * are appended to it too, the root first and the deepest last.
     */
    bool captureCandidates(const TouchEvent& event,
                           const Valdi::Ref<Layer>& layer,
                           std::vector<Valdi::Ref<GestureRecognizer>>& candidateGestureRecognizers,
                           std::vector<Valdi::Ref<Layer>>* hitLayers = nullptr) const;

    /**
     * A turn of the wheel goes to the layers under the pointer, like a touch. When none of them takes it,
     * because the pointer is over something that does not scroll or over a scroll already at its end, it goes
     * to the nearest layer around the pointer that does: one inside the deepest layer the pointer is over,
     * else inside that layer's parent, and so on out to the root. A layer the pointer could not reach, because
     * another covers it, is not offered the turn.
     *
     * The glass backend's own TouchDispatcher.cpp never goes to a layer beside the pointer. It goes to one the
     * pointer is over and something that does not scroll floats in front of, such as a dock over a page.
     */
    void captureNearestWheelCandidate(const TouchEvent& event,
                                      const Valdi::Ref<Layer>& rootLayer,
                                      std::vector<Valdi::Ref<GestureRecognizer>>& candidateGestureRecognizers) const;
    Valdi::Ref<GestureRecognizer> findWheelCandidate(const TouchEvent& event,
                                                     const Valdi::Ref<Layer>& rootLayer,
                                                     const Valdi::Ref<Layer>& layer,
                                                     const Valdi::Ref<Layer>& searchedChild) const;

    static bool containsGestureRecognizer(const Valdi::Ref<GestureRecognizer>& gestureRecognizer,
                                          const std::vector<Valdi::Ref<GestureRecognizer>>& gestureRecognizers);

    bool processGestureRecognizers(const Valdi::Ref<Layer>& rootLayer);

    bool isGestureRecognizerDeferred(const Valdi::Ref<GestureRecognizer>& gestureRecognizer) const;

    void cancelGestureRecognizer(const Valdi::Ref<GestureRecognizer>& gestureRecognizer);
    void cancelGestureRecognizersBeforeIndex(size_t index);

    void updateGestureRecognizers(const Valdi::Ref<Layer>& rootLayer);
    void startPendingGestureRecognizers();
    void processActiveGestureRecognizers();

    static bool canRecognizeSimultaneously(const Valdi::Ref<GestureRecognizer>& leftGestureRecognizer,
                                           const Valdi::Ref<GestureRecognizer>& rightGestureRecognizer);

    static std::optional<TouchEvent> adjustEventCoordinatesToLayer(const Valdi::Ref<Layer>& rootLayer,
                                                                   const Valdi::Ref<ILayer>& childLayer,
                                                                   const TouchEvent& event);
};

} // namespace snap::drawing
