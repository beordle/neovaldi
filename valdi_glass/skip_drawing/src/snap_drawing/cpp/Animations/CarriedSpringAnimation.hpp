#pragma once

#include "snap_drawing/cpp/Animations/SpringAnimation.hpp"
#include "snap_drawing/cpp/Animations/ValueInterpolators.hpp"
#include "snap_drawing/cpp/Layers/Layer.hpp"

#include <algorithm>
#include <cmath>

namespace snap::drawing {

/**
 A spring that moves one value of a layer, and keeps running when that value is set without an
 animation while it is in flight.

 The value set then becomes where the spring comes to rest, at once, and what the layer still
 lacked of the old resting place is what the spring goes on to take away. An element grabbed on
 its way back therefore follows the finger one for one from where it is drawn, where ending the
 spring would put it at the finger's place in one frame.

 A timed curve is not carried: a value set over one ends it, as a spinner that stops expects.
 */
template<typename V>
class CarriedSpringAnimation final : public SpringAnimation {
public:
    using Setter = Valdi::Function<void(Layer&, const V&)>;

    static Ref<CarriedSpringAnimation<V>> make(
        double stiffness, double damping, double minVisibleChange, const V& from, const V& to, Setter&& setter) {
        auto course = Valdi::makeShared<Course>();
        course->from = from;
        course->to = to;
        course->setter = std::move(setter);
        return Valdi::makeShared<CarriedSpringAnimation<V>>(stiffness, damping, minVisibleChange, course);
    }

    /**
     Sets the value the spring at `key` comes to rest at and leaves the spring running. False when
     no spring of this kind is in flight there; the caller then sets the value itself.
     */
    static bool carry(Layer& layer, const String& key, const V& to) {
        auto animation = layer.getAnimation(key);
        auto* spring = dynamic_cast<CarriedSpringAnimation<V>*>(animation.get());
        if (spring == nullptr) {
            return false;
        }
        auto& course = *spring->_course;
        if (!(course.to == to)) {
            course.from = shifted(course.from, course.to, to);
            course.to = to;
            spring->apply(layer);
        }
        return true;
    }

    // The course is what the spring and its applier share; use make().
    struct Course : public Valdi::SimpleRefCountable {
        V from;
        V to;
        Setter setter;
    };

    CarriedSpringAnimation(double stiffness, double damping, double minVisibleChange, const Ref<Course>& course)
        : SpringAnimation(stiffness,
                          damping,
                          minVisibleChange,
                          [course](Layer& layer, double ratio) {
                              course->setter(layer, held(interpolateValue(course->from, course->to, ratio)));
                          }),
          _course(course) {
        setSpan(spanOf(course->from, course->to));
    }

private:
    Ref<Course> _course;

    // How far the spring goes, which a spring that takes over from it reads its velocity by.
    static double spanOf(Scalar from, Scalar to) {
        return static_cast<double>(to) - static_cast<double>(from);
    }

    static double spanOf(const Rect& from, const Rect& to) {
        double span = 0;
        for (const double side : {spanOf(from.left, to.left),
                                  spanOf(from.top, to.top),
                                  spanOf(from.width(), to.width()),
                                  spanOf(from.height(), to.height())}) {
            if (std::abs(side) > std::abs(span)) {
                span = side;
            }
        }
        return span;
    }

    static Scalar shifted(Scalar from, Scalar oldTo, Scalar newTo) {
        return from + (newTo - oldTo);
    }

    static Rect shifted(const Rect& from, const Rect& oldTo, const Rect& newTo) {
        return Rect::makeLTRB(from.left + (newTo.left - oldTo.left),
                              from.top + (newTo.top - oldTo.top),
                              from.right + (newTo.right - oldTo.right),
                              from.bottom + (newTo.bottom - oldTo.bottom));
    }

    static Scalar held(Scalar value) {
        return value;
    }

    // What is still to be taken away can be more than a size just made small.
    static Rect held(const Rect& value) {
        return Rect::makeLTRB(
            value.left, value.top, std::max(value.left, value.right), std::max(value.top, value.bottom));
    }
};

} // namespace snap::drawing
