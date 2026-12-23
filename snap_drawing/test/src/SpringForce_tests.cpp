#include <gtest/gtest.h>

#include "snap_drawing/cpp/Animations/SpringForce.hpp"

namespace snap::drawing {

namespace {

// Critically damped: damping is 2 * sqrt(stiffness).
SpringForce makeSpring(double finalPosition) {
    SpringForce spring(20.0, 100.0, 0.01);
    spring.setFinalPosition(finalPosition);
    return spring;
}

} // namespace

TEST(SpringForce, advancesByAFractionOfAMillisecond) {
    auto spring = makeSpring(100.0);

    auto state = spring.updateValues(0.0, 0.0, 0.5);

    EXPECT_GT(state.value, 0.0);
    EXPECT_GT(state.velocity, 0.0);
}

TEST(SpringForce, twoHalfFramesEqualOneFrame) {
    // A 120Hz frame, which is not a whole number of milliseconds, and neither is its half.
    constexpr double kFrameMs = 1000.0 / 120.0;

    auto whole = makeSpring(100.0).updateValues(0.0, 0.0, kFrameMs);

    auto spring = makeSpring(100.0);
    auto half = spring.updateValues(0.0, 0.0, kFrameMs / 2);
    half = spring.updateValues(half.value, half.velocity, kFrameMs / 2);

    EXPECT_NEAR(whole.value, half.value, 1e-9);
    EXPECT_NEAR(whole.velocity, half.velocity, 1e-9);

    // The elapsed time is not rounded down to 8ms.
    auto rounded = makeSpring(100.0).updateValues(0.0, 0.0, 8.0);
    EXPECT_GT(whole.value, rounded.value);
}

TEST(SpringForce, keepsDoublePrecision) {
    // 2^24 + 1 has no float representation.
    constexpr double kPosition = 16777217.0;
    auto spring = makeSpring(kPosition);

    auto state = spring.updateValues(kPosition, 0.0, 16.0);

    EXPECT_EQ(kPosition, state.value);
    EXPECT_EQ(0.0, state.velocity);
}

} // namespace snap::drawing
