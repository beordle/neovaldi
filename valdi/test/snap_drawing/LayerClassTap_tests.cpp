#include <gtest/gtest.h>

#include "TestGestureUtils.hpp"
#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "valdi/snap_drawing/Layers/Classes/LayerClass.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"

#include <vector>

namespace snap::drawing {

TEST(LayerClassTap, reportsATapOnALayerWithoutAViewNode) {
    Ref<Resources> resources = Valdi::makeShared<Resources>(nullptr, 1.0f, Valdi::ConsoleLogger::getLogger());
    auto root = makeLayer<LayerRoot>(resources);
    auto content = makeLayer<Layer>(resources);
    auto layer = makeLayer<Layer>(resources);
    root->setContentLayer(content, ContentLayerSizingModeMatchSize);
    root->setSize(Size::make(100, 100), 1);
    layer->setFrame(Rect::makeXYWH(20, 20, 30, 30));
    content->addChild(layer);

    std::vector<Valdi::Value> events;
    auto handler = Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
        [&events](const Valdi::ValueFunctionCallContext& callContext) {
            events.emplace_back(callContext.getParameter(0));
            return Valdi::Value::undefined();
        });
    LayerClass layerClass{resources};
    ASSERT_TRUE(layerClass.apply_onTap(*layer, handler, nullptr, Valdi::Value::undefinedRef()));

    // The layer was never given a view node, as when it is driven without a view tree.
    root->dispatchTouchEvent(createTouchEvent(TouchEventTypeDown, 25, 30));
    root->dispatchTouchEvent(createTouchEvent(TouchEventTypeUp, 25, 30));

    // The location is then the gesture's own, in the layer's coordinates.
    ASSERT_EQ(1u, events.size());
    EXPECT_EQ(5, events.front().getMapValue(STRING_LITERAL("x")).toDouble());
    EXPECT_EQ(10, events.front().getMapValue(STRING_LITERAL("y")).toDouble());
}

TEST(LayerClassTap, reportsWhenTheTouchHappened) {
    Ref<Resources> resources = Valdi::makeShared<Resources>(nullptr, 1.0f, Valdi::ConsoleLogger::getLogger());
    auto root = makeLayer<LayerRoot>(resources);
    auto layer = makeLayer<Layer>(resources);
    root->setContentLayer(layer, ContentLayerSizingModeMatchSize);
    root->setSize(Size::make(100, 100), 1);

    std::vector<Valdi::Value> events;
    auto handler = Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
        [&events](const Valdi::ValueFunctionCallContext& callContext) {
            events.emplace_back(callContext.getParameter(0));
            return Valdi::Value::undefined();
        });
    LayerClass layerClass{resources};
    ASSERT_TRUE(layerClass.apply_onTap(*layer, handler, nullptr, Valdi::Value::undefinedRef()));

    auto down = createTouchEvent(TouchEventTypeDown, 25, 30);
    auto up = createTouchEvent(TouchEventTypeUp, 25, 30, 0, 0, 1, Valdi::Duration::fromSeconds(0.05));
    root->dispatchTouchEvent(down);
    root->dispatchTouchEvent(up);

    // In seconds, on the clock of the touch events: the time of the touch that ended the tap.
    ASSERT_EQ(1u, events.size());
    auto eventTime = events.front().getMapValue(STRING_LITERAL("eventTime"));
    ASSERT_TRUE(eventTime.isNumber());
    EXPECT_DOUBLE_EQ(up.getTime().getTime(), eventTime.toDouble());
    EXPECT_NEAR(0.05, eventTime.toDouble() - down.getTime().getTime(), 1e-6);
}

} // namespace snap::drawing
