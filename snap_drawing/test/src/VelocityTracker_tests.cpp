#include <gtest/gtest.h>

#include "snap_drawing/cpp/Utils/VelocityTracker.hpp"

namespace snap::drawing {

namespace {

// 1000 points in a second.
VelocityTracker movedFor(int samples) {
    VelocityTracker tracker;
    for (int i = 0; i < samples; i++) {
        tracker.addSample(TimePoint(i * 0.016), static_cast<Scalar>(i) * 16);
    }
    return tracker;
}

} // namespace

TEST(VelocityTracker, goesAsFastAsTheFinger) {
    EXPECT_NEAR(1000, movedFor(9).computeVelocity(), 1);
}

TEST(VelocityTracker, aLiftWhereTheLastMoveWasChangesNothing) {
    auto tracker = movedFor(9);
    tracker.addSample(TimePoint(8 * 0.016 + 0.002), 8 * 16);

    EXPECT_GT(tracker.computeVelocity(), 700);
}

TEST(VelocityTracker, aRestEndsTheSpeedBeforeIt) {
    auto tracker = movedFor(9);
    tracker.addSample(TimePoint(8 * 0.016 + 1), 8 * 16);

    EXPECT_EQ(0, tracker.computeVelocity());

    tracker.addSample(TimePoint(8 * 0.016 + 1.016), 8 * 16 + 16);

    EXPECT_NEAR(1000, tracker.computeVelocity(), 1);
}

} // namespace snap::drawing
