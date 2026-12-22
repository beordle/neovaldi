//
//  VelocityTracker.cpp
//  valdi-skia
//
//  Created by Vincent Brunet on 02/16/21.
//

#include "snap_drawing/cpp/Utils/VelocityTracker.hpp"

#include <cmath>

namespace snap::drawing {

const Scalar kApproxSqrt2 = 1.41421356237f;
const size_t kMomentHistory = 10;

VelocityTracker::VelocityTracker() = default;

VelocityTracker::Moment::Moment(const TimePoint& time, Scalar sample) : time(time), sample(sample) {}

void VelocityTracker::addSample(const TimePoint& time, Scalar sample) {
    // First element in the list is the most recent event
    _moments.emplace_front(time, sample);
    while (_moments.size() > kMomentHistory) {
        _moments.pop_back();
    }
}

Scalar VelocityTracker::computeVelocity() const {
    return computeImpulseVelocity();
}

void VelocityTracker::clear() {
    _moments.clear();
}

Scalar VelocityTracker::computeImpulseVelocity() const {
    static constexpr double kHorizonSec = 0.090;      // Only look at the last 90ms of finger motion
    static constexpr double kPauseResetSec = 0.055;   // Stationary pause >55ms resets prior momentum
    static constexpr double kMinWindowSec = 0.008;    // Guard against sub-ms burst noise division
    static constexpr Scalar kMaxFlingVelocity = 4200.0f;

    auto count = _moments.size();
    if (count < 2) {
        return 0.0f;
    }

    const auto& newest = _moments[0];
    size_t validCount = 1;
    for (size_t i = 1; i < count; ++i) {
        double age = (newest.time - _moments[i].time).seconds();
        double stepGap = (_moments[i - 1].time - _moments[i].time).seconds();
        if (age < 0.0 || age > kHorizonSec || stepGap > kPauseResetSec) {
            break;
        }
        validCount = i + 1;
    }

    if (validCount < 2) {
        return 0.0f;
    }

    const auto& oldest = _moments[validCount - 1];
    double totalDt = (newest.time - oldest.time).seconds();
    if (totalDt <= 1e-5) {
        return 0.0f;
    }

    // Recency-weighted displacement / time integration over the 90ms window:
    // immune to 1-2px thumb-lift recoil spikes that previously flipped impulse kinetic-energy signs!
    double weightedDy = 0.0;
    double weightedDt = 0.0;
    for (size_t i = 0; i + 1 < validCount; ++i) {
        const auto& newer = _moments[i];
        const auto& older = _moments[i + 1];
        double dt = (newer.time - older.time).seconds();
        if (dt <= 0.0) continue;
        double midAge = (newest.time - newer.time).seconds() + 0.5 * dt;
        double weight = std::max(0.15, 1.0 - (midAge / kHorizonSec) * 0.70);
        weightedDy += weight * static_cast<double>(newer.sample - older.sample);
        weightedDt += weight * dt;
    }

    double denom = std::max(weightedDt, kMinWindowSec);
    Scalar vel = static_cast<Scalar>(weightedDy / denom);
    if (!std::isfinite(vel)) {
        return 0.0f;
    }
    return std::clamp(vel, -kMaxFlingVelocity, kMaxFlingVelocity);
}

Scalar VelocityTracker::kineticEnergyToVelocity(Scalar work) {
    return (work < 0 ? -1.0f : 1.0f) * sqrtf(fabsf(work)) * kApproxSqrt2;
}

} // namespace snap::drawing
