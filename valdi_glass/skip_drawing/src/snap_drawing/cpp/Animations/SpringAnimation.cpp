//
// Created by Carson Holgate on 8/4/22.
//

#include "SpringAnimation.hpp"

#include "snap_drawing/cpp/Animations/Animation.hpp"
#include "snap_drawing/cpp/Layers/Layer.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"

#include <algorithm>
#include <cmath>
#include <float.h>
#include <limits>

static constexpr double kMax = std::numeric_limits<double>::max();
static constexpr double kMin = std::numeric_limits<double>::lowest();

namespace snap::drawing {

SpringAnimation::SpringAnimation(double stiffness, double damping, double minVisibleChange, AnimationApplier&& applier)
    : _applier(applier), _spring(damping, stiffness, minVisibleChange) {}

SpringAnimation::~SpringAnimation() = default;

bool SpringAnimation::run(Layer& layer, Duration delta) {
    // Advance immediately on the very first VSync tick (zero 1-frame dead stall!):
    double dtMs = delta.milliseconds();
    if (!_started) {
        _started = true;
        if (dtMs <= 0.05 || dtMs > 50.0) {
            dtMs = 8.333333;
        }
    } else {
        dtMs = std::clamp(dtMs, 0.2, 50.0);
    }

    if (_endRequested) {
        if (_pendingPosition != kMax) {
            _spring.setFinalPosition(_pendingPosition);
            _pendingPosition = kMax;
        }
        _value = _spring.getFinalPosition();
        _velocity = 0.0;
        _endRequested = false;
        return true;
    }
    if (_pendingPosition != kMax) {
        _spring.setFinalPosition(_pendingPosition);
        _pendingPosition = kMax;
    }

    MassState massState = _spring.updateValues(_value, _velocity, dtMs);
    _value = std::clamp(massState.value, kMin, kMax);
    _velocity = massState.velocity;

    if (_spring.isAtEquilibrium(_value, _velocity)) {
        _value = _spring.getFinalPosition();
        _velocity = 0.0;
        _applier(layer, _value);
        return true;
    }

    _applier(layer, _value);
    return false;
}

void SpringAnimation::cancel(Layer& layer) {
    finish(layer, false);
}

void SpringAnimation::complete(Layer& layer) {
    finish(layer, true);
}

void SpringAnimation::finish(Layer& layer, bool didComplete) {
    auto applier = std::move(_applier);
    _applier = nullptr;
    // CRITICAL: Only snap to final target (1.0) on natural completion!
    // On interruption/cancel(), leave `layer` at its exact in-flight value so retargeted animations
    // (`beginFromCurrentState`) never teleport forward and backward!
    if (didComplete && applier) {
        applier(layer, 1.0);
    }

    for (const auto& completion : _completions) {
        completion(didComplete);
    }
    _completions.clear();
}

void SpringAnimation::addCompletion(AnimationCompletion&& completion) {
    _completions.emplace_back(std::move(completion));
}

} // namespace snap::drawing
