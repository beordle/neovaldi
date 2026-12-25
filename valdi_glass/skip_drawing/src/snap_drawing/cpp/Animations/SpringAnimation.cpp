//
// Created by Carson Holgate on 8/4/22.
//

#include "SpringAnimation.hpp"

#include "snap_drawing/cpp/Animations/Animation.hpp"
#include "snap_drawing/cpp/Layers/Layer.hpp"

#include <algorithm>

namespace snap::drawing {

SpringAnimation::SpringAnimation(double stiffness, double damping, double minVisibleChange, AnimationApplier&& applier)
    : SpringAnimation(stiffness,
                      damping,
                      minVisibleChange,
                      {0.0},
                      {1.0},
                      [applier = std::move(applier)](Layer& layer, const SpringValues& values) {
                          applier(layer, values[0]);
                      }) {
    _hasValues = false;
}

SpringAnimation::SpringAnimation(double stiffness,
                                 double damping,
                                 double minVisibleChange,
                                 const SpringValues& from,
                                 const SpringValues& to,
                                 SpringValuesApplier&& applier)
    : _spring(damping, stiffness, minVisibleChange), _to(to), _applier(std::move(applier)), _hasValues(true) {
    _spring.setFinalPosition(0.0);
    for (size_t i = 0; i < _offsets.size(); ++i) {
        _offsets[i].value = from[i] - to[i];
    }
}

SpringAnimation::~SpringAnimation() = default;

void SpringAnimation::continueFrom(const SpringAnimation& previous) {
    if (!_hasValues || !previous._hasValues) {
        return;
    }
    for (size_t i = 0; i < _offsets.size(); ++i) {
        _offsets[i].velocity = previous._offsets[i].velocity;
    }
}

bool SpringAnimation::carry(Layer& layer, const String& key, const SpringValues& to) {
    auto animation = layer.getAnimation(key);
    auto* spring = dynamic_cast<SpringAnimation*>(animation.get());
    if (spring == nullptr || !spring->_hasValues || !spring->_applier) {
        return false;
    }
    if (spring->_to != to) {
        spring->_to = to;
        SpringValues values = to;
        for (size_t i = 0; i < values.size(); ++i) {
            values[i] += spring->_offsets[i].value;
        }
        spring->_applier(layer, values);
    }
    return true;
}

bool SpringAnimation::run(Layer& layer, Duration delta) {
    if (!_applier) {
        return true;
    }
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

    bool atRest = true;
    SpringValues values = _to;
    for (size_t i = 0; i < _offsets.size(); ++i) {
        auto& offset = _offsets[i];
        offset = _spring.updateValues(offset.value, offset.velocity, dtMs);
        atRest = atRest && _spring.isAtEquilibrium(offset.value, offset.velocity);
        values[i] += offset.value;
    }

    _applier(layer, atRest ? _to : values);
    return atRest;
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
    // CRITICAL: Only snap to the target on natural completion!
    // On interruption/cancel(), leave `layer` at its exact in-flight value so retargeted animations
    // (`beginFromCurrentState`) never teleport forward and backward!
    if (didComplete && applier) {
        applier(layer, _to);
    }

    auto completions = std::move(_completions);
    _completions.clear();
    for (const auto& completion : completions) {
        completion(didComplete);
    }
}

void SpringAnimation::addCompletion(AnimationCompletion&& completion) {
    _completions.emplace_back(std::move(completion));
}

} // namespace snap::drawing
