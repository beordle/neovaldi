//
// Created by Carson Holgate on 8/4/22.
//

#pragma once

#include "snap_drawing/cpp/Animations/Animation.hpp"
#include "snap_drawing/cpp/Animations/SpringForce.hpp"

#include <array>

namespace snap::drawing {

/** The numbers a value is made of: one for an opacity, four for a frame or a colour. Unused ones are 0. */
using SpringValues = std::array<double, 4>;
using SpringValuesApplier = Valdi::Function<void(Layer&, const SpringValues&)>;

/**
 * Moves a value to its target as a spring.
 *
 * A target may change at any moment: the animation that takes over goes on from the value and the
 * velocity that are there (continueFrom), so neither ever jumps. Each number of a value has its own
 * velocity, because the numbers of two targets seldom lie in the same proportion.
 */
class SpringAnimation : public IAnimation {
public:
    /** Moves a ratio from 0 to 1. It says nothing of the value behind it, so it always starts from rest. */
    SpringAnimation(double stiffness, double damping, double minVisibleChange, AnimationApplier&& applier);
    /** Moves `from` to `to`. `minVisibleChange` is in the unit of the value. */
    SpringAnimation(double stiffness,
                    double damping,
                    double minVisibleChange,
                    const SpringValues& from,
                    const SpringValues& to,
                    SpringValuesApplier&& applier);
    ~SpringAnimation() override;

    bool run(Layer& layer, Duration delta) override;

    void cancel(Layer& layer) override;

    void complete(Layer& layer) override;

    void addCompletion(AnimationCompletion&& completion) override;

    /** Takes over the velocity of `previous`, which moved the same value until now. */
    void continueFrom(const SpringAnimation& previous);

    /**
     * Sets the value the spring at `key` comes to rest at, at once, and leaves the spring running with
     * what the value still lacked of the old one. An element grabbed on its way back therefore follows
     * the finger one for one from where it is drawn, where ending the spring would put it at the
     * finger's place in one frame.
     *
     * False when no spring of a value is in flight there; the caller then sets the value itself. A
     * timed curve is not carried: a value set over one ends it, as a spinner that stops expects.
     */
    static bool carry(Layer& layer, const String& key, const SpringValues& to);

private:
    SpringForce _spring;
    /** How far each number still is from its target, and its velocity. */
    std::array<MassState, 4> _offsets;
    SpringValues _to;
    SpringValuesApplier _applier;
    std::vector<AnimationCompletion> _completions;
    bool _started = false;
    /** Whether the numbers are the value itself and not a ratio. */
    bool _hasValues;

    void finish(Layer& layer, bool didComplete);
};

} // namespace snap::drawing
