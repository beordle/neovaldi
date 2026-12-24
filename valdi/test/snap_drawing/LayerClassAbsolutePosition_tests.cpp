#include <gtest/gtest.h>

#include "TestGestureUtils.hpp"
#include "ViewNodeTestsUtils.hpp"
#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Layers/ScrollLayer.hpp"
#include "valdi/runtime/Context/ViewNode.hpp"
#include "valdi/snap_drawing/Layers/Classes/LayerClass.hpp"
#include "valdi/snap_drawing/Utils/AttributesBinderUtils.hpp"
#include "valdi/snap_drawing/Utils/ValdiUtils.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"

#include <vector>

namespace snap::drawing {

namespace {

// A target inside a page that is translated and shown at half size, inside a list scrolled by 100, in a root
// 400 wide: where an event on the target says it is, against where it is on screen. Laid out in either
// direction, the right-to-left tree being the mirror image of the left-to-right one.
class AbsolutePositionTree {
public:
    explicit AbsolutePositionTree(bool rightToLeft) : _rightToLeft(rightToLeft) {
        _rootNode = _nodes.createRootView();
        _targetNode = _nodes.createLayout();
        _nodes.setViewNodeFrame(_targetNode, 100, 20, 50, 50);
        _rootNode->appendChild(_nodes.getViewTransactionScope(), _targetNode);
        _rootNode->performLayout(_nodes.getViewTransactionScope(),
                                 Valdi::Size(400, 400),
                                 rightToLeft ? Valdi::LayoutDirectionRTL : Valdi::LayoutDirectionLTR);

        root->setContentLayer(content, ContentLayerSizingModeMatchSize);
        root->setSize(Size::make(400, 400), 1);
        root->processFrame(TimePoint::fromSeconds(0));

        scroll->setFrame(Rect::makeXYWH(fromLeft(20, 300, 400), 30, 300, 300));
        scroll->setContentSize(Size::make(300, 1000));
        scroll->setContentOffset(Point::make(0, 100), Vector::makeEmpty(), false);
        page->setFrame(Rect::makeXYWH(0, 0, 300, 1000));
        page->setTranslationX(rightToLeft ? -10 : 10);
        page->setTranslationY(5);
        page->setScaleX(0.5f);
        page->setScaleY(0.5f);
        target->setFrame(Rect::makeXYWH(fromLeft(100, 50, 300), 20, 50, 50));

        content->addChild(scroll);
        scroll->getContentLayer()->addChild(page);
        page->addChild(target);

        setValdiViewNodeToLayer(*content, _rootNode.get());
        setValdiViewNodeToLayer(*target, _targetNode.get());
    }

    // The point 10 from the target's leading edge and 15 down. From the leading edge of the root that is:
    //   in the page          (100 + 10, 20 + 15)                      = (110, 35)
    //   at half size about the page's centre (150, 500)               = (130, 267.5)
    //   translated by (10, 5), in the list's content                  = (140, 272.5)
    //   in the list scrolled by 100                                   = (140, 172.5)
    //   in the root          (20 + 140, 30 + 172.5)                   = (160, 202.5)
    Point pointOnScreen() const {
        return Point::make(_rightToLeft ? 400 - 160 : 160, 202.5f);
    }

    Ref<Resources> resources = Valdi::makeShared<Resources>(nullptr, 1.0f, Valdi::ConsoleLogger::getLogger());
    Ref<LayerRoot> root = makeLayer<LayerRoot>(resources);
    Ref<Layer> content = makeLayer<Layer>(resources);
    Ref<ScrollLayer> scroll = makeLayer<ScrollLayer>(resources);
    Ref<Layer> page = makeLayer<Layer>(resources);
    Ref<Layer> target = makeLayer<Layer>(resources);
    LayerClass layerClass{resources};

private:
    // Where a box `width` wide that starts `leading` from the leading edge of a parent `parentWidth` wide starts
    // from the parent's left.
    Scalar fromLeft(Scalar leading, Scalar width, Scalar parentWidth) const {
        return _rightToLeft ? parentWidth - leading - width : leading;
    }

    bool _rightToLeft;
    ValdiTest::ViewNodeTestsDependencies _nodes;
    Valdi::Ref<Valdi::ViewNode> _rootNode;
    Valdi::Ref<Valdi::ViewNode> _targetNode;
};

Valdi::Ref<Valdi::ValueFunction> collectInto(std::vector<Valdi::Value>& events) {
    return Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
        [&events](const Valdi::ValueFunctionCallContext& callContext) {
            events.emplace_back(callContext.getParameter(0));
            return Valdi::Value::undefined();
        });
}

void expectReportedWhereItIs(const Valdi::Value& event) {
    // Inside the element and inside the root, both from the leading edge.
    EXPECT_NEAR(10, event.getMapValue(STRING_LITERAL("x")).toDouble(), 0.001);
    EXPECT_NEAR(15, event.getMapValue(STRING_LITERAL("y")).toDouble(), 0.001);
    EXPECT_NEAR(160, event.getMapValue(STRING_LITERAL("absoluteX")).toDouble(), 0.001);
    EXPECT_NEAR(202.5, event.getMapValue(STRING_LITERAL("absoluteY")).toDouble(), 0.001);
}

} // namespace

class LayerClassAbsolutePosition : public ::testing::TestWithParam<bool> {};

TEST_P(LayerClassAbsolutePosition, ofATapIsWhereItIsInTheRoot) {
    AbsolutePositionTree tree(GetParam());
    std::vector<Valdi::Value> events;
    ASSERT_TRUE(tree.layerClass.apply_onTap(*tree.target, collectInto(events), nullptr, Valdi::Value::undefinedRef()));

    auto point = tree.pointOnScreen();
    tree.root->dispatchTouchEvent(createTouchEvent(TouchEventTypeDown, point.x, point.y));
    tree.root->dispatchTouchEvent(createTouchEvent(TouchEventTypeUp, point.x, point.y));

    ASSERT_EQ(1u, events.size());
    expectReportedWhereItIs(events.front());
}

TEST_P(LayerClassAbsolutePosition, ofAHoverIsWhereItIsInTheRoot) {
    AbsolutePositionTree tree(GetParam());
    std::vector<Valdi::Value> events;
    Valdi::StringBox attributeName = STRING_LITERAL("onHoverChange");
    AttributeContext context{Valdi::Ref<Valdi::Animator>(), attributeName};
    ASSERT_TRUE(tree.layerClass.apply_onHoverChange(*tree.target, collectInto(events), context));

    tree.root->dispatchHoverEvent(tree.pointOnScreen());

    ASSERT_EQ(1u, events.size());
    EXPECT_TRUE(events.front().getMapValue(STRING_LITERAL("hovered")).toBool());
    expectReportedWhereItIs(events.front());
}

INSTANTIATE_TEST_SUITE_P(LeftToRightAndRightToLeft, LayerClassAbsolutePosition, ::testing::Bool());

} // namespace snap::drawing
