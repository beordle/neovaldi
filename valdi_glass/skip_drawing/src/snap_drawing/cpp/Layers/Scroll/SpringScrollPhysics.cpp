//
//  SpringScrollPhysics.cpp
//  snap_drawing
//
//  Created by Simon Corsin on 11/23/22.
//

#include "snap_drawing/cpp/Layers/Scroll/SpringScrollPhysics.hpp"
#include <cmath>

namespace snap::drawing {

constexpr Scalar kThreshold = 0.25f;
constexpr Scalar kMaxOverscrollVelocity = 2800.0f;

static Scalar computeClampedVelocity(Scalar velocity, Scalar /*displacement*/) {
    if (!std::isfinite(velocity)) {
        return 0.0f;
    }
    return std::clamp(velocity, -kMaxOverscrollVelocity, kMaxOverscrollVelocity);
}

SpringScrollPhysicsConfiguration SpringScrollPhysicsConfiguration::make(Scalar springMass,
                                                                        Scalar springStiffness,
                                                                        Scalar /*springDampingRatio*/) {
    // Critically damped (zeta = 1.0) UIScrollView rubber-band return: zero oscillation / zero overshoot shudder!
    auto omega0 = std::sqrt(springStiffness / std::max(springMass, 0.01f));
    auto damping = 2.0f * std::sqrt(springMass * springStiffness);
    return SpringScrollPhysicsConfiguration(0.0f, damping, omega0);
}

SpringScrollPhysics::SpringScrollPhysics(const SpringScrollPhysicsConfiguration* configuration,
                                         const Vector& velocity,
                                         const Vector& displacement)
    : _configuration(configuration),
      _velocity(computeClampedVelocity(velocity.dx, displacement.dx),
                computeClampedVelocity(velocity.dy, displacement.dy)),
      _displacement(displacement) {
    // Critically damped closed-form: x(t) = (x0 + (v0 + beta * x0) * t) * exp(-beta * t)
    const Scalar beta = std::max(configuration->getBeta(), 1.0f);
    _springReference = Vector::make(_velocity.dx + beta * displacement.dx,
                                    _velocity.dy + beta * displacement.dy);

    auto displacementLength = Point::length(displacement.dx, displacement.dy);
    auto velocityLength = Point::length(_velocity.dx, _velocity.dy);
    if (displacementLength > kThreshold || velocityLength > 5.0f) {
        _duration = Duration::fromSeconds(0.85);
    } else {
        _duration = Duration::fromSeconds(0.0);
    }
}

SpringScrollPhysicsResult SpringScrollPhysics::compute(Duration elapsed) const {
    SpringScrollPhysicsResult result;

    if (std::isfinite(elapsed.seconds()) && elapsed < _duration) {
        const Scalar beta = std::max(_configuration->getBeta(), 1.0f);
        const Scalar t = static_cast<Scalar>(std::max(0.0, elapsed.seconds()));
        const Scalar decay = std::exp(-beta * t);
        const Scalar dx = (_displacement.dx + _springReference.dx * t) * decay;
        const Scalar dy = (_displacement.dy + _springReference.dy * t) * decay;
        const Scalar vx = (_springReference.dx * decay) - beta * dx;
        const Scalar vy = (_springReference.dy * decay) - beta * dy;

        if (Point::length(dx, dy) < kThreshold && Point::length(vx, vy) < 8.0f) {
            result.finished = true;
            result.distance = Vector::makeEmpty();
            result.velocity = Vector::makeEmpty();
        } else {
            result.finished = false;
            result.distance = Vector::make(dx, dy);
            result.velocity = Vector::make(vx, vy);
        }
    } else {
        result.finished = true;
        result.distance = Vector::makeEmpty();
        result.velocity = Vector::makeEmpty();
    }

    return result;
}

Vector SpringScrollPhysics::computeDistance(Duration elapsed) const {
    const Scalar beta = std::max(_configuration->getBeta(), 1.0f);
    const Scalar t = static_cast<Scalar>(std::max(0.0, elapsed.seconds()));
    const Scalar decay = std::exp(-beta * t);
    return Vector::make((_displacement.dx + _springReference.dx * t) * decay,
                        (_displacement.dy + _springReference.dy * t) * decay);
}

} // namespace snap::drawing
