#pragma once

#include "snap_drawing/cpp/Touches/GestureRecognizer.hpp"

namespace snap::drawing {

struct WheelScrollEvent {
    Point location;
    Vector direction;
};

class WheelGestureRecognizer;
using WheelGestureRecognizerListener = GestureRecognizerListener<WheelGestureRecognizer, WheelScrollEvent>;
using WheelGestureRecognizerShouldBeginListener =
    GestureRecognizerShouldBeginListener<WheelGestureRecognizer, WheelScrollEvent>;

class WheelGestureRecognizer : public GestureRecognizer {
public:
    explicit WheelGestureRecognizer(WheelGestureRecognizerListener&& listener);
    ~WheelGestureRecognizer() override;

    /**
     * One turn of the wheel goes to one layer. Of the recognizers under the pointer that begin on it, the
     * deepest takes it and the others are cancelled, as with any two gestures that cannot both be recognized.
     * It still goes along with every gesture of another kind.
     */
    bool canRecognizeSimultaneously(const GestureRecognizer& other) const override;

    /**
     * Asked on each turn of the wheel whether the layer takes it. A layer that says no leaves the turn to the
     * recognizers of the layers around it. Without a listener every turn is taken.
     */
    void setShouldBeginListener(WheelGestureRecognizerShouldBeginListener&& shouldBeginListener);

    /**
     * Whether the layer takes the turn of the wheel `event` carries, which is what the should-begin listener
     * says. The dispatcher asks it of a layer the pointer is not over, to find where a turn nothing under the
     * pointer takes should go.
     */
    bool takes(const TouchEvent& event) const;

protected:
    bool shouldBegin() override;
    void onUpdate(const TouchEvent& event) override;
    void onProcess() override;

    std::string_view getTypeName() const final;

private:
    WheelGestureRecognizerListener _listener;
    WheelGestureRecognizerShouldBeginListener _shouldBeginListener;

    static WheelScrollEvent makeScrollEvent(const TouchEvent& event);
};

} // namespace snap::drawing
