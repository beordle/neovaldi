#include "snap_drawing/cpp/Layers/ScrollLayer.hpp"
#include "snap_drawing/cpp/Layers/Scroll/IOSScroller.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"

#include <gtest/gtest.h>

namespace snap::drawing {

namespace {

/** A scroll 200 points high over content 500 points high. */
Ref<ScrollLayer> makeScroll() {
    auto resources = Valdi::makeShared<Resources>(
        Valdi::makeShared<FontManager>(Valdi::ConsoleLogger::getLogger()), 1.0f, Valdi::ConsoleLogger::getLogger());
    auto scroll = makeLayer<ScrollLayer>(resources);
    scroll->setScroller(Valdi::makeShared<IOSScroller>());
    scroll->setFrame(Rect::makeXYWH(0, 0, 100, 200));
    scroll->setContentSize(Size::make(100, 500));
    return scroll;
}

} // namespace

TEST(ScrollLayer, goesOnSpringingBackWhenTheContentGrowsUnderThePull) {
    auto scroll = makeScroll();
    scroll->setContentOffset(Point::make(0, -78), Vector::makeEmpty(), false);
    scroll->setContentOffset(Point::make(0, 0), Vector::makeEmpty(), true);
    auto spring = scroll->getAnimation(STRING_LITERAL("scrollAnimation"));
    ASSERT_NE(nullptr, spring);

    scroll->setContentSize(Size::make(100, 548));

    EXPECT_FLOAT_EQ(-78, scroll->getContentOffset().y);
    EXPECT_EQ(spring, scroll->getAnimation(STRING_LITERAL("scrollAnimation")));
}

TEST(ScrollLayer, comesBackToTheEndWhenTheContentShrinks) {
    auto scroll = makeScroll();
    scroll->setContentOffset(Point::make(0, 300), Vector::makeEmpty(), false);

    scroll->setContentSize(Size::make(100, 400));

    EXPECT_FLOAT_EQ(200, scroll->getContentOffset().y);
}

} // namespace snap::drawing
