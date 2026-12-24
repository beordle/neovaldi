#include "snap_drawing/cpp/Touches/WheelGestureRecognizer.hpp"

namespace snap::drawing {

WheelGestureRecognizer::WheelGestureRecognizer(WheelGestureRecognizerListener&& listener)
    : _listener(std::move(listener)) {}

WheelGestureRecognizer::~WheelGestureRecognizer() = default;

bool WheelGestureRecognizer::canRecognizeSimultaneously(const GestureRecognizer& other) const {
    return dynamic_cast<const WheelGestureRecognizer*>(&other) == nullptr;
}

void WheelGestureRecognizer::setShouldBeginListener(WheelGestureRecognizerShouldBeginListener&& shouldBeginListener) {
    _shouldBeginListener = std::move(shouldBeginListener);
}

WheelScrollEvent WheelGestureRecognizer::makeScrollEvent(const TouchEvent& event) {
    WheelScrollEvent scrollEvent;
    scrollEvent.direction = event.getDirection();
    scrollEvent.location = event.getLocation();
    return scrollEvent;
}

bool WheelGestureRecognizer::takes(const TouchEvent& event) const {
    if (_shouldBeginListener) {
        return _shouldBeginListener(*this, makeScrollEvent(event));
    }
    return true;
}

bool WheelGestureRecognizer::shouldBegin() {
    return takes(*getLastEvent());
}

void WheelGestureRecognizer::onProcess() {
    if (_listener) {
        _listener(*this, getState(), makeScrollEvent(*getLastEvent()));
    }
    transitionToState(GestureRecognizerStateEnded);
}

void WheelGestureRecognizer::onUpdate(const TouchEvent& event) {
    switch (event.getType()) {
        case TouchEventTypeWheel:
            transitionToState(GestureRecognizerStateBegan);
            break;
        case TouchEventTypeDown:
        case TouchEventTypeIdle:
        case TouchEventTypeMoved:
        case TouchEventTypeUp:
        case TouchEventTypeNone:
        case TouchEventTypePointerUp:
        case TouchEventTypePointerDown: {
            transitionToState(GestureRecognizerStateFailed);
        } break;
    }
}

std::string_view WheelGestureRecognizer::getTypeName() const {
    return "drag";
}
} // namespace snap::drawing
