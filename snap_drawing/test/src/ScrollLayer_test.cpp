#include <gtest/gtest.h>

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Layers/Scroll/IOSScroller.hpp"
#include "snap_drawing/cpp/Layers/ScrollLayer.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"

using namespace Valdi;

namespace snap::drawing {

enum class Velocity { low = 1000, med = 10000, high = 100000, shigh = 1000000 };

class TestScrollPerfLogger : public ScrollPerfLogger {
public:
    int resumeCount = 0;
    int pauseCount = 0;

    void resume() override {
        resumeCount++;
    }

    void pause(bool cancelLogging) override {
        pauseCount++;
    }
};

class ScrollLayerRoot : public LayerRoot {
public:
    int requestFocusCount = 0;

    explicit ScrollLayerRoot(const Ref<Resources>& resources) : LayerRoot(resources) {}

    void requestFocus(ILayer* layer) override {
        requestFocusCount++;
    }
};

class TestScrollLayerListener : public ScrollLayerListener {
public:
    Valdi::Function<std::optional<Point>(Point, Vector)> onScrollCallback;
    Valdi::Function<void(Point)> onScrollEndCallback;
    Valdi::Function<void(Point, Vector)> onDragStartCallback;
    Valdi::Function<std::optional<Point>(Point, Vector)> onDragEndingCallback;

    std::optional<Point> onScroll(const ScrollLayer& scrollLayer, const Point& point, const Vector& velocity) override {
        if (onScrollCallback) {
            return onScrollCallback(point, velocity);
        }

        return std::nullopt;
    }

    void onScrollEnd(const ScrollLayer& scrollLayer, const Point& point) override {
        if (onScrollEndCallback) {
            onScrollEndCallback(point);
        }
    }

    void onDragStart(const ScrollLayer& scrollLayer, const Point& point, const Vector& velocity) override {
        if (onDragStartCallback) {
            onDragStartCallback(point, velocity);
        }
    }

    std::optional<Point> onDragEnding(const ScrollLayer& scrollLayer,
                                      const Point& point,
                                      const Vector& velocity) override {
        if (onDragEndingCallback) {
            return onDragEndingCallback(point, velocity);
        }

        return std::nullopt;
    }
};

class ScrollLayerFixture : public ::testing::TestWithParam<Velocity> {
protected:
    void SetUp() override {
        auto resources = makeShared<Resources>(nullptr, 1.0f, ConsoleLogger::getLogger());

        _listener = Valdi::makeShared<TestScrollLayerListener>();

        _scrollLayer = makeLayer<ScrollLayer>(resources);
        _scrollLayer->setScroller(Valdi::makeShared<IOSScroller>());
        _scrollLayer->setListener(_listener);
        _scrollLayer->setContentSize(Size(400, 2 * 800));
        _velocity = static_cast<float>(GetParam());

        _layerRoot = makeLayer<ScrollLayerRoot>(resources);
        _layerRoot->setContentLayer(_scrollLayer, ContentLayerSizingModeMatchSize);
        _layerRoot->setSize(Size(400.0f, 800.0f), 1.0f);
    }

    Scalar getMaxContentOffsetYWrapper() {
        return _scrollLayer->getMaxContentOffsetY();
    }

    Scalar getMinContentOffsetYWrapper() {
        return _scrollLayer->getMinContentOffsetY();
    }

    void setAtTop() {
        _scrollLayer->applyContentOffset(0, 0, Vector(0, 0));
    }

    void setAtBottom() {
        _scrollLayer->applyContentOffset(0, _scrollLayer->getMaxContentOffsetY(), Vector(0, 0));
    }

    void scrollAndFlushAnimations(GestureRecognizerState state,
                                  const Point location,
                                  const Size offset,
                                  const Vector velocity) {
        DragEvent event;
        event.location = location;
        event.offset = offset;
        event.velocity = velocity;
        _scrollLayer->onScrollDrag(state, event);

        flushAnimations();
    }

    size_t flushAnimations() {
        size_t frames = 0;
        while (_layerRoot->needsProcessFrame()) {
            _layerRoot->processFrame(TimePoint::fromSeconds(_currentTime));
            _currentTime += 1.0 / 60.0;
            frames++;
        }

        return frames;
    }

    void TearDown() override {}

    Valdi::Ref<ScrollLayer> _scrollLayer;
    Valdi::Ref<TestScrollLayerListener> _listener;
    Ref<ScrollLayerRoot> _layerRoot;
    float _velocity;
    TimeInterval _currentTime = 0.0;
};

// A list inside a page that scrolls the same way, driven by touches as a finger gives them.
struct NestedScrolls {
    Ref<LayerRoot> root;
    Ref<ScrollLayer> page;
    Ref<ScrollLayer> list;
    double time = 1.0;

    explicit NestedScrolls(bool listIsHorizontal = false) {
        auto resources = makeShared<Resources>(nullptr, 1.0f, ConsoleLogger::getLogger());
        page = makeLayer<ScrollLayer>(resources);
        page->setContentSize(Size(400, 2000));
        list = makeLayer<ScrollLayer>(resources);
        list->setHorizontal(listIsHorizontal);
        list->setFrame(Rect::makeXYWH(0, 0, 400, 400));
        list->setContentSize(listIsHorizontal ? Size(1000, 400) : Size(400, 1000));
        page->getContentLayer()->addChild(list);
        root = makeLayer<LayerRoot>(resources);
        root->setContentLayer(page, ContentLayerSizingModeMatchSize);
        root->setSize(Size(400, 800), 1.0f);
        root->processFrame(TimePoint::fromSeconds(0.0));
    }

    void touch(TouchEventType type, Scalar x, Scalar y, Vector direction = Vector::makeEmpty()) {
        time += 0.1;
        const auto at = Point::make(x, y);
        TouchEvent::PointerLocations pointers;
        pointers.push_back(at);
        root->dispatchTouchEvent(TouchEvent(
            type, at, at, direction, 1, 0, pointers, TimePoint::fromSeconds(time), Duration(), nullptr));
    }

    void drag(Scalar fromX, Scalar fromY, Scalar dx, Scalar dy) {
        touch(TouchEventTypeDown, fromX, fromY);
        for (int step = 1; step <= 4; step++) {
            touch(TouchEventTypeMoved, fromX + dx * step / 4, fromY + dy * step / 4);
        }
    }
};

TEST(NestedScroll, dragMovesTheListWhileItHasFurtherToGo) {
    NestedScrolls scrolls;
    scrolls.drag(200, 300, 0, -200);
    ASSERT_GT(scrolls.list->getContentOffset().y, 0);
    ASSERT_EQ(0, scrolls.page->getContentOffset().y);
}

TEST(NestedScroll, dragThatBeginsAtTheEndOfTheListMovesThePage) {
    NestedScrolls scrolls;
    scrolls.list->setContentOffset(Point(0, 600), Vector::makeEmpty(), false);
    scrolls.drag(200, 300, 0, -200);
    ASSERT_EQ(600, scrolls.list->getContentOffset().y);
    ASSERT_GT(scrolls.page->getContentOffset().y, 0);
}

TEST(NestedScroll, dragBackFromTheEndOfTheListMovesTheList) {
    NestedScrolls scrolls;
    scrolls.page->setContentOffset(Point(0, 100), Vector::makeEmpty(), false);
    scrolls.list->setContentOffset(Point(0, 600), Vector::makeEmpty(), false);
    scrolls.drag(200, 100, 0, 200);
    ASSERT_LT(scrolls.list->getContentOffset().y, 600);
    ASSERT_EQ(100, scrolls.page->getContentOffset().y);
}

TEST(NestedScroll, listKeepsTheDragWhereThePageCannotFollowItEither) {
    NestedScrolls scrolls;
    // Both at their tops: the list, which is under the finger, bounces.
    scrolls.drag(200, 100, 0, 200);
    ASSERT_LT(scrolls.list->getContentOffset().y, 0);
    ASSERT_EQ(0, scrolls.page->getContentOffset().y);
}

TEST(NestedScroll, turnThatIsMostlyVerticalGoesPastAHorizontalList) {
    NestedScrolls scrolls(/*listIsHorizontal=*/true);
    scrolls.touch(TouchEventTypeWheel, 200, 200, Vector::make(3, 60));
    ASSERT_EQ(0, scrolls.list->getContentOffset().x);
    ASSERT_GT(scrolls.page->getContentOffset().y, 0);
    const auto pageOffset = scrolls.page->getContentOffset().y;
    scrolls.touch(TouchEventTypeWheel, 200, 200, Vector::make(60, 3));
    ASSERT_GT(scrolls.list->getContentOffset().x, 0);
    ASSERT_EQ(pageOffset, scrolls.page->getContentOffset().y);
}

TEST(NestedScroll, wheelLeavesNoCandidateBehind) {
    NestedScrolls scrolls;
    scrolls.touch(TouchEventTypeWheel, 200, 200, Vector::make(0, 60));
    ASSERT_TRUE(scrolls.root->getTouchDispatcher().isEmpty());
}

TEST(ScrollLayer, reportsContentLayerAsChildInsertionLayer) {
    auto resources = makeShared<Resources>(nullptr, 1.0f, ConsoleLogger::getLogger());
    auto scrollLayer = makeLayer<ScrollLayer>(resources);

    auto* childInsertionLayerProvider = dynamic_cast<IChildInsertionLayerProvider*>(scrollLayer.get());
    ASSERT_NE(nullptr, childInsertionLayerProvider);
    ASSERT_EQ(scrollLayer->getContentLayer().get(), &childInsertionLayerProvider->getChildInsertionLayer());
}

TEST_P(ScrollLayerFixture, testScrollDownStopsAtMaxOffset) {
    setAtTop();
    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 600), Size(0, 0), Vector(0, 0));
    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, -200), Vector(0, _velocity));
    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 200), Size(0, -400), Vector(0, _velocity));

    auto test = _scrollLayer->getContentOffset().y;
    auto limit = getMaxContentOffsetYWrapper();
    ASSERT_EQ(test, limit);
}

TEST_P(ScrollLayerFixture, testScrollUpStopsAtMinOffset) {
    setAtBottom();
    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 200), Size(0, 0), Vector(0, 0));
    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, 200), Vector(0, -_velocity));
    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 600), Size(0, 400), Vector(0, -_velocity));

    auto test = _scrollLayer->getContentOffset().y;
    auto limit = getMinContentOffsetYWrapper();
    ASSERT_EQ(test, limit);
}

// However it is let go of, and also where nothing is left to move.
TEST_P(ScrollLayerFixture, tellsTheEndOfADragOnce) {
    for (bool paging : {false, true}) {
        for (Scalar speed : {0.0f, 10.0f, _velocity}) {
            setAtTop();
            _scrollLayer->setPagingEnabled(paging);
            int ends = 0;
            _listener->onScrollEndCallback = [&](Point /*point*/) { ends++; };

            // With pages, a drag back to where a page rests.
            const Scalar distance = paging ? 0 : -200;
            scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 600), Size(0, 0), Vector(0, 0));
            scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, -200), Vector(0, -speed));
            ASSERT_EQ(0, ends);
            scrollAndFlushAnimations(
                GestureRecognizerStateEnded, Point(200, 600 + distance), Size(0, distance), Vector(0, -speed));
            ASSERT_EQ(1, ends) << "paging " << paging << ", speed " << speed;
        }
    }
    _listener->onScrollEndCallback = nullptr;
}

TEST_P(ScrollLayerFixture, notifiesRequestFocusWhenDismissKeyboardOnDragIsEnabled) {
    setAtTop();

    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 200), Size(0, 0), Vector(0, 0));
    ASSERT_EQ(0, _layerRoot->requestFocusCount);

    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, 200), Vector(0, -_velocity));
    ASSERT_EQ(0, _layerRoot->requestFocusCount);

    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 600), Size(0, 400), Vector(0, -_velocity));
    ASSERT_EQ(0, _layerRoot->requestFocusCount);

    setAtTop();

    _scrollLayer->setDismissKeyboardOnDrag(true);

    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 200), Size(0, 0), Vector(0, 0));
    ASSERT_EQ(1, _layerRoot->requestFocusCount);

    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, 200), Vector(0, -_velocity));
    ASSERT_EQ(1, _layerRoot->requestFocusCount);

    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 600), Size(0, 400), Vector(0, -_velocity));
    ASSERT_EQ(1, _layerRoot->requestFocusCount);

    setAtTop();
    ASSERT_EQ(1, _layerRoot->requestFocusCount);

    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 200), Size(0, 0), Vector(0, 0));
    ASSERT_EQ(2, _layerRoot->requestFocusCount);

    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, 200), Vector(0, -_velocity));
    ASSERT_EQ(2, _layerRoot->requestFocusCount);

    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 600), Size(0, 400), Vector(0, -_velocity));
    ASSERT_EQ(2, _layerRoot->requestFocusCount);
}

TEST_P(ScrollLayerFixture, callsIntoScrollPerfLogger) {
    auto scrollPerfLogger = Valdi::makeShared<TestScrollPerfLogger>();

    _scrollLayer->setScrollPerfLogger(scrollPerfLogger);

    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 600), Size(0, 0), Vector(0, 0));

    ASSERT_EQ(1, scrollPerfLogger->resumeCount);
    ASSERT_EQ(0, scrollPerfLogger->pauseCount);

    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, -200), Vector(0, _velocity));

    ASSERT_EQ(1, scrollPerfLogger->resumeCount);
    ASSERT_EQ(0, scrollPerfLogger->pauseCount);

    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 200), Size(0, -400), Vector(0, _velocity));

    ASSERT_EQ(1, scrollPerfLogger->resumeCount);
    ASSERT_EQ(1, scrollPerfLogger->pauseCount);

    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 600), Size(0, 0), Vector(0, 0));

    ASSERT_EQ(2, scrollPerfLogger->resumeCount);
    ASSERT_EQ(1, scrollPerfLogger->pauseCount);

    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 200), Size(0, -400), Vector(0, _velocity));

    ASSERT_EQ(2, scrollPerfLogger->resumeCount);
    ASSERT_EQ(2, scrollPerfLogger->pauseCount);
}

TEST_P(ScrollLayerFixture, canCancelScrollWhileAnimatingScroll) {
    setAtBottom();
    _scrollLayer->setContentOffset(Point::make(0, 0), Vector::makeEmpty(), true);

    _listener->onScrollCallback = [&](auto point, auto velocity) -> std::optional<Point> {
        if (point != Point::make(0, 0)) {
            _scrollLayer->setContentOffset(Point::make(0, 0), Vector::makeEmpty(), false);
        }
        return std::nullopt;
    };

    auto processedFrames = flushAnimations();

#ifdef SNAP_DRAWING_BACKEND_GLASS
    // Its scroll animations move on their first frame, which upstream's let pass
    ASSERT_EQ(1, processedFrames);
#else
    ASSERT_EQ(2, processedFrames);
#endif
}

TEST_P(ScrollLayerFixture, onlyPagesToNeighboringHorizontalScreens) {
    _scrollLayer->setContentSize(Size(400 * 5, 800));
    _scrollLayer->setPagingEnabled(true);
    _scrollLayer->setHorizontal(true);
    setAtTop();

    // Standard velocity swipe, one page right
    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(0, 200), Size(0, 0), Vector(0, 0));
    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 200), Size(-200, 0), Vector(400, 0));
    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(300, 200), Size(-400, 0), Vector(400, 0));

    auto xLoc1 = _scrollLayer->getContentOffset().x;
    ASSERT_EQ(xLoc1, 400);

    // High velocity swipe, one page right
    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(0, 200), Size(0, 0), Vector(0, 0));
    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 200), Size(-200, 0), Vector(400, 0));
    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(300, 200), Size(-400, 0), Vector(8000, 0));

    auto xLoc2 = _scrollLayer->getContentOffset().x;
    ASSERT_EQ(xLoc2, 800);

    // Uncertain swipe, same page
    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(300, 200), Size(0, 0), Vector(0, 0));
    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 200), Size(-200, 0), Vector(-400, 0));
    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(300, 200), Size(100, 0), Vector(50, 0));

    auto xLoc3 = _scrollLayer->getContentOffset().x;
    ASSERT_EQ(static_cast<int>(xLoc3), 800);
}

TEST_P(ScrollLayerFixture, onlyPagesToNeighboringVerticalScreens) {
    _scrollLayer->setContentSize(Size(400, 5 * 800));
    _scrollLayer->setPagingEnabled(true);
    setAtTop();

    // Standard velocity swipe, one page down
    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 200), Size(0, 0), Vector(0, 0));
    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, -200), Vector(0, 800));
    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 600), Size(0, -400), Vector(0, 800));

    auto yLoc1 = _scrollLayer->getContentOffset().y;
    ASSERT_EQ(static_cast<int>(yLoc1), 800);

    // High velocity swipe, one page down
    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 200), Size(0, 0), Vector(0, 0));
    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, -200), Vector(0, 800));
    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 600), Size(0, -400), Vector(0, 8000));

    auto yLoc2 = _scrollLayer->getContentOffset().y;
    ASSERT_EQ(static_cast<int>(yLoc2), 1600);

    // Uncertain swipe, same page
    scrollAndFlushAnimations(GestureRecognizerStateBegan, Point(200, 200), Size(0, 0), Vector(0, 0));
    scrollAndFlushAnimations(GestureRecognizerStateChanged, Point(200, 400), Size(0, -200), Vector(0, 800));
    scrollAndFlushAnimations(GestureRecognizerStateEnded, Point(200, 200), Size(0, 200), Vector(0, -50));

    auto yLoc3 = _scrollLayer->getContentOffset().y;
    ASSERT_EQ(static_cast<int>(yLoc3), 1600);
}

INSTANTIATE_TEST_SUITE_P(ScrollLayerTests,
                         ScrollLayerFixture,
                         ::testing::Values(Velocity::low, Velocity::med, Velocity::high, Velocity::shigh));

} // namespace snap::drawing
