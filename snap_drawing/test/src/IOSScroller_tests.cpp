#include <gtest/gtest.h>

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Layers/Scroll/IOSScroller.hpp"
#include "snap_drawing/cpp/Layers/ScrollLayer.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"

using namespace Valdi;

namespace snap::drawing {

struct IOSScrollerTestAccess {
    static std::optional<Duration> timeAtTargetOffset(Scalar sourceOffset,
                                                      Scalar velocity,
                                                      Scalar targetOffset,
                                                      bool fast) {
        return IOSScroller::computeDecelerationTimeAtTargetOffset(sourceOffset, velocity, targetOffset, fast);
    }
};

TEST(IOSScroller, hasNoTimeForAnOffsetThatDecelerationNeverReaches) {
    // At the normal rate, 1000 points per second comes to rest after about 500 points.
    auto reached = IOSScrollerTestAccess::timeAtTargetOffset(0, 1000, 100, false);
    ASSERT_TRUE(reached.has_value());
    EXPECT_GT(reached.value().seconds(), 0.0);
    EXPECT_LT(reached.value().seconds(), 1.0);

    auto neverReached = IOSScrollerTestAccess::timeAtTargetOffset(0, 1000, 100000, false);
    EXPECT_FALSE(neverReached.has_value());

    auto neverReachedBackwards = IOSScrollerTestAccess::timeAtTargetOffset(0, -1000, -100000, false);
    EXPECT_FALSE(neverReachedBackwards.has_value());
}

TEST(IOSScroller, animatedScrollEndsWhenItReachesItsTarget) {
    auto resources = makeShared<Resources>(nullptr, 1.0f, ConsoleLogger::getLogger());

    auto scrollLayer = makeLayer<ScrollLayer>(resources);
    scrollLayer->setScroller(makeShared<IOSScroller>());
    scrollLayer->setContentSize(Size(400, 2 * 800));

    auto layerRoot = makeLayer<LayerRoot>(resources);
    layerRoot->setContentLayer(scrollLayer, ContentLayerSizingModeMatchSize);
    layerRoot->setSize(Size(400.0f, 800.0f), 1.0f);

    scrollLayer->setContentOffset(Point::make(0, 800), Vector::makeEmpty(), false);
    ASSERT_EQ(Point::make(0, 800), scrollLayer->getContentOffset());
    // An animated scroll decelerates at the fast rate, which covers 800 points in about 0.73 seconds.
    scrollLayer->setContentOffset(Point::make(0, 0), Vector::makeEmpty(), true);

    size_t frames = 0;
    TimeInterval currentTime = 0.0;
    while (layerRoot->needsProcessFrame() && frames < 1000) {
        layerRoot->processFrame(TimePoint::fromSeconds(currentTime));
        currentTime += 1.0 / 60.0;
        frames++;
    }

    EXPECT_EQ(Point::make(0, 0), scrollLayer->getContentOffset());
    EXPECT_GT(frames, 30u);
    // The duration computed for the normal rate would keep it alive for about 4.5 seconds.
    EXPECT_LT(frames, 60u);
}

} // namespace snap::drawing
