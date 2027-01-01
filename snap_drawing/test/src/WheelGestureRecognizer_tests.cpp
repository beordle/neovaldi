#include <gtest/gtest.h>

#include "TestGestureUtils.hpp"

using namespace Valdi;

namespace snap::drawing {

TEST(DragGestureRecognizer, doesHandleWheel) {
    auto container = makeContainer(0, 0, 100, 100);

    auto childView = createView(25, 25, 25, 25);
    container->view->addChild(childView);

    auto wheelSnapshot = addWheelGesture(childView);

    container->dispatchEvent(TouchEventTypeWheel, 30, 35, 0, 10);
    ASSERT_EQ(GestureRecognizerStateBegan, wheelSnapshot->state);
    ASSERT_EQ(5, wheelSnapshot->location.x);
    ASSERT_EQ(10, wheelSnapshot->location.y);
    ASSERT_EQ(0, wheelSnapshot->direction.dx);
    ASSERT_EQ(10, wheelSnapshot->direction.dy);

    container->dispatchEvent(TouchEventTypeWheel, 35, 40, 5, 5);
    ASSERT_EQ(GestureRecognizerStateBegan, wheelSnapshot->state);
    ASSERT_EQ(10, wheelSnapshot->location.x);
    ASSERT_EQ(15, wheelSnapshot->location.y);
    ASSERT_EQ(5, wheelSnapshot->direction.dx);
    ASSERT_EQ(5, wheelSnapshot->direction.dy);

    ASSERT_TRUE(container->root->getTouchDispatcher().isEmpty());
}

// Makes the wheel gesture behind `snapshot` refuse every turn of the wheel.
static void refuseWheel(const Ref<GestureRecognizerSnapshot>& snapshot) {
    castOrNull<WheelGestureRecognizer>(snapshot->parent)
        ->setShouldBeginListener([](const auto& /*gesture*/, const auto& /*event*/) { return false; });
}

TEST(WheelGestureRecognizer, deepestLayerTakesTheTurn) {
    auto container = makeContainer(0, 0, 100, 100);

    auto outerView = createView(0, 0, 100, 100);
    container->view->addChild(outerView);
    auto innerView = createView(25, 25, 25, 25);
    outerView->addChild(innerView);

    auto outerSnapshot = addWheelGesture(outerView);
    auto innerSnapshot = addWheelGesture(innerView);

    container->dispatchEvent(TouchEventTypeWheel, 30, 35, 0, 10);
    ASSERT_EQ(1, innerSnapshot->counter);
    ASSERT_EQ(0, outerSnapshot->counter);

    // Outside the inner layer the turn is the outer layer's.
    container->dispatchEvent(TouchEventTypeWheel, 80, 80, 0, 10);
    ASSERT_EQ(1, innerSnapshot->counter);
    ASSERT_EQ(1, outerSnapshot->counter);

    ASSERT_TRUE(container->root->getTouchDispatcher().isEmpty());
}

TEST(WheelGestureRecognizer, layerThatRefusesLeavesTheTurnToTheLayerAroundIt) {
    auto container = makeContainer(0, 0, 100, 100);

    auto outerView = createView(0, 0, 100, 100);
    container->view->addChild(outerView);
    auto innerView = createView(25, 25, 25, 25);
    outerView->addChild(innerView);

    auto outerSnapshot = addWheelGesture(outerView);
    auto innerSnapshot = addWheelGesture(innerView);
    refuseWheel(innerSnapshot);

    container->dispatchEvent(TouchEventTypeWheel, 30, 35, 0, 10);
    ASSERT_EQ(0, innerSnapshot->counter);
    ASSERT_EQ(1, outerSnapshot->counter);

    ASSERT_TRUE(container->root->getTouchDispatcher().isEmpty());
}

TEST(WheelGestureRecognizer, turnOverNothingThatTakesItGoesToTheNearestLayerThatDoes) {
    auto container = makeContainer(0, 0, 100, 100);

    // A bar beside a list, and a second list further away in the tree.
    auto pane = createView(0, 0, 100, 50);
    container->view->addChild(pane);
    auto bar = createView(0, 0, 50, 50);
    bar->setBackgroundColor(Color::white());
    pane->addChild(bar);
    auto nearList = createView(50, 0, 50, 50);
    pane->addChild(nearList);
    auto farList = createView(0, 50, 100, 50);
    container->view->addChild(farList);

    auto nearSnapshot = addWheelGesture(nearList);
    auto farSnapshot = addWheelGesture(farList);

    container->dispatchEvent(TouchEventTypeWheel, 10, 10, 0, 10);
#ifdef SNAP_DRAWING_BACKEND_GLASS
    // There, a turn over one pane never scrolls the pane beside it (TouchDispatcher::captureNearestWheelCandidate).
    ASSERT_EQ(0, nearSnapshot->counter);
    ASSERT_EQ(0, farSnapshot->counter);
#else
    ASSERT_EQ(1, nearSnapshot->counter);
    ASSERT_EQ(0, farSnapshot->counter);

    // With the near list at its end, the turn goes on to the next nearest.
    refuseWheel(nearSnapshot);
    container->dispatchEvent(TouchEventTypeWheel, 10, 10, 0, 10);
    ASSERT_EQ(1, nearSnapshot->counter);
    ASSERT_EQ(1, farSnapshot->counter);
#endif

    ASSERT_TRUE(container->root->getTouchDispatcher().isEmpty());
}

TEST(WheelGestureRecognizer, turnOverABarThatFloatsOverAListGoesToTheList) {
    auto container = makeContainer(0, 0, 100, 100);

    auto list = createView(0, 0, 100, 100);
    container->view->addChild(list);
    auto innerList = createView(0, 70, 100, 30);
    list->addChild(innerList);
    auto bar = createView(10, 75, 80, 20);
    bar->setBackgroundColor(Color::white());
    container->view->addChild(bar);

    auto listSnapshot = addWheelGesture(list);
    auto innerSnapshot = addWheelGesture(innerList);
    refuseWheel(innerSnapshot);

    container->dispatchEvent(TouchEventTypeWheel, 50, 85, 0, 10);
    ASSERT_EQ(1, listSnapshot->counter);
    ASSERT_EQ(0, innerSnapshot->counter);

    ASSERT_TRUE(container->root->getTouchDispatcher().isEmpty());
}

#ifdef SNAP_DRAWING_BACKEND_GLASS
TEST(WheelGestureRecognizer, listAtItsEndKeepsTheTurnFromTheListItFloatsOver) {
    auto container = makeContainer(0, 0, 100, 100);

    auto list = createView(0, 0, 100, 100);
    container->view->addChild(list);
    auto menu = createView(0, 0, 40, 40);
    menu->setBackgroundColor(Color::white());
    container->view->addChild(menu);

    auto listSnapshot = addWheelGesture(list);
    auto menuSnapshot = addWheelGesture(menu);
    refuseWheel(menuSnapshot);

    container->dispatchEvent(TouchEventTypeWheel, 10, 10, 0, 10);
    ASSERT_EQ(0, listSnapshot->counter);
    ASSERT_EQ(0, menuSnapshot->counter);
}
#endif

TEST(WheelGestureRecognizer, coveredLayerIsNotOfferedTheTurn) {
    auto container = makeContainer(0, 0, 100, 100);

    auto list = createView(0, 0, 100, 100);
    container->view->addChild(list);
    auto listSnapshot = addWheelGesture(list);

    // A scrim over the whole of it.
    auto scrim = createView(0, 0, 100, 100);
    scrim->setBackgroundColor(Color::white());
    container->view->addChild(scrim);

    container->dispatchEvent(TouchEventTypeWheel, 10, 10, 0, 10);
    ASSERT_EQ(0, listSnapshot->counter);
}

} // namespace snap::drawing
