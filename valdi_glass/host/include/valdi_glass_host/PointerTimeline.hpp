#pragma once

// The two pieces of state a stream of pointer events carries from one event to the next: how
// the platform's event clock maps onto the engine's, and where the pointer was last. Plain
// arithmetic, so every host and every path within a host shares one copy.
namespace valdi_glass::host {

class PointerTimeline {
public:
    struct Delta {
        float dx = 0.0f;
        float dy = 0.0f;
    };

    // When an event stamped `eventTimeMs` on the platform's clock happened, in seconds of the
    // engine's clock, which reads `engineNowSeconds` now. The offset between the clocks is
    // measured on the first stamped event and again whenever a gesture starts, so the events of
    // one gesture keep the spacing the platform recorded however late they are delivered. An
    // event without a stamp (zero or negative) happened now.
    double engineSeconds(double engineNowSeconds, double eventTimeMs, bool startsGesture) {
        if (!(eventTimeMs > 0.0)) {
            return engineNowSeconds;
        }
        const double eventSeconds = eventTimeMs * 0.001;
        if (!_hasClockOffset || startsGesture) {
            _clockOffsetSeconds = engineNowSeconds - eventSeconds;
            _hasClockOffset = true;
        }
        return eventSeconds + _clockOffsetSeconds;
    }

    // How far the pointer moved since the event before. A gesture's first event moves nothing.
    Delta advance(float x, float y, bool startsGesture) {
        if (startsGesture) {
            _previousX = x;
            _previousY = y;
        }
        const Delta delta{x - _previousX, y - _previousY};
        _previousX = x;
        _previousY = y;
        return delta;
    }

private:
    double _clockOffsetSeconds = 0.0;
    bool _hasClockOffset = false;
    float _previousX = 0.0f;
    float _previousY = 0.0f;
};

} // namespace valdi_glass::host
