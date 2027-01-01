#include <gtest/gtest.h>

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "valdi/runtime/Attributes/AttributeIds.hpp"
#include "valdi/runtime/Context/ViewNode.hpp"
#include "valdi/snap_drawing/Layers/Classes/LayerClass.hpp"
#include "valdi/snap_drawing/Utils/AttributesBinderUtils.hpp"
#include "valdi_core/cpp/Attributes/ColorPalette.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"

#include <vector>

// The `hoverMoves` attribute: whether `onHoverChange` tells the moves of the pointer over an element too.

namespace snap::drawing {

namespace {

class HoverMovesTest : public ::testing::Test {
protected:
    void SetUp() override {
        root->setContentLayer(content, ContentLayerSizingModeMatchSize);
        root->setSize(Size::make(100, 100), 1);
        root->processFrame(TimePoint::fromSeconds(0));
        layer->setFrame(Rect::makeXYWH(10, 20, 30, 30));
        content->addChild(layer);
    }

    void bindHover() {
        auto handler = Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
            [this](const Valdi::ValueFunctionCallContext& callContext) {
                events.emplace_back(callContext.getParameter(0));
                return Valdi::Value::undefined();
            });
        ASSERT_TRUE(layerClass.apply_onHoverChange(*layer, handler, context));
    }

    void hover(Scalar x, Scalar y) {
        root->dispatchHoverEvent(Point::make(x, y));
    }

    static double number(const Valdi::Value& event, const char* name) {
        return event.getMapValue(Valdi::StringCache::getGlobal().makeString(std::string_view(name))).toDouble();
    }

    static bool hovered(const Valdi::Value& event) {
        return event.getMapValue(STRING_LITERAL("hovered")).toBool();
    }

    Valdi::AttributeIds attributeIds;
    Ref<Resources> resources = Valdi::makeShared<Resources>(nullptr, 1.0f, Valdi::ConsoleLogger::getLogger());
    Ref<LayerRoot> root = makeLayer<LayerRoot>(resources);
    Ref<Layer> content = makeLayer<Layer>(resources);
    Ref<Layer> layer = makeLayer<Layer>(resources);
    Valdi::Ref<Valdi::ViewNode> node =
        Valdi::makeShared<Valdi::ViewNode>(nullptr, attributeIds, nullptr, Valdi::ConsoleLogger::getLogger());
    LayerClass layerClass{resources};
    Valdi::StringBox attributeName = STRING_LITERAL("onHoverChange");
    AttributeContext context{Valdi::Ref<Valdi::Animator>(), attributeName};
    std::vector<Valdi::Value> events;
};

} // namespace

TEST_F(HoverMovesTest, AnElementThatDoesNotAskIsToldOnlyOfComingAndGoing) {
    setValdiViewNodeToLayer(*layer, node.get());
    bindHover();
    hover(15, 25);
    hover(18, 30);
    EXPECT_EQ(1u, events.size());
    hover(90, 90);
    ASSERT_EQ(2u, events.size());
    EXPECT_FALSE(hovered(events.back()));
}

TEST_F(HoverMovesTest, AnElementThatAsksIsToldWhereThePointerIs) {
    // Before the view node and the handler: the order attributes are applied in is not the element's to choose.
    ASSERT_TRUE(layerClass.apply_hoverMoves(*layer, true, context));
    setValdiViewNodeToLayer(*layer, node.get());
    bindHover();
    hover(15, 25);
    hover(18, 30);
    hover(18, 30);
    ASSERT_EQ(2u, events.size());
    EXPECT_TRUE(hovered(events.back()));
    EXPECT_EQ(8, number(events.back(), "x"));
    EXPECT_EQ(10, number(events.back(), "y"));
    hover(90, 90);
    ASSERT_EQ(3u, events.size());
    EXPECT_FALSE(hovered(events.back()));
}

TEST_F(HoverMovesTest, ResettingItStopsTheMoves) {
    setValdiViewNodeToLayer(*layer, node.get());
    bindHover();
    ASSERT_TRUE(layerClass.apply_hoverMoves(*layer, true, context));
    hover(15, 25);
    layerClass.reset_hoverMoves(*layer, context);
    hover(18, 30);
    EXPECT_EQ(1u, events.size());
}

} // namespace snap::drawing
