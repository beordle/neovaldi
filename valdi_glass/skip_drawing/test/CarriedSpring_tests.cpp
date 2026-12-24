#include "snap_drawing/cpp/Animations/CarriedSpringAnimation.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"

#include <gtest/gtest.h>

// A value set over a spring in flight: the layer goes on from where it is drawn.
namespace snap::drawing {
namespace {

using ScalarSpring = CarriedSpringAnimation<Scalar>;
using RectSpring = CarriedSpringAnimation<Rect>;

constexpr double kStiffness = 380;
constexpr double kDamping = 26;
constexpr double kMinChange = 0.00016;

class CarriedSpringTests : public ::testing::Test {
protected:
    void SetUp() override {
        auto fonts = Valdi::makeShared<FontManager>(Valdi::ConsoleLogger::getLogger());
        _layer = makeLayer<Layer>(Valdi::makeShared<Resources>(fonts, 2.0f, Valdi::ConsoleLogger::getLogger()));
    }

    Ref<ScalarSpring> slide(Scalar from, Scalar to) {
        _layer->setTranslationX(from);
        auto spring = ScalarSpring::make(
            kStiffness, kDamping, kMinChange, from, to, [](Layer& layer, const Scalar& x) { layer.setTranslationX(x); });
        _layer->addAnimation(_key, spring);
        return spring;
    }

    bool step(const Ref<IAnimation>& animation, int frames) {
        for (int i = 0; i < frames; ++i) {
            if (animation->run(*_layer, Duration(1.0 / 120.0))) {
                return true;
            }
        }
        return false;
    }

    Ref<Layer> _layer;
    String _key = STRING_LITERAL("translationX");
};

TEST_F(CarriedSpringTests, TheLayerFollowsTheFingerFromWhereItIsDrawn) {
    auto spring = slide(-120, 0);
    ASSERT_FALSE(step(spring, 6));
    const auto grabbed = _layer->getTranslationX();
    ASSERT_LT(grabbed, -30);

    // Ten points of finger are ten points of layer, not the jump to the finger's own place.
    ASSERT_TRUE(ScalarSpring::carry(*_layer, _key, 10));
    EXPECT_NEAR(grabbed + 10, _layer->getTranslationX(), 0.01);
    EXPECT_TRUE(_layer->hasAnimation(_key));

    ASSERT_TRUE(step(spring, 600));
    EXPECT_NEAR(10, _layer->getTranslationX(), 0.001);
}

TEST_F(CarriedSpringTests, SettingTheSameRestingPlaceChangesNothing) {
    auto spring = slide(-120, 0);
    step(spring, 6);
    const auto before = _layer->getTranslationX();
    ASSERT_TRUE(ScalarSpring::carry(*_layer, _key, 0));
    EXPECT_EQ(before, _layer->getTranslationX());
}

TEST_F(CarriedSpringTests, WithoutASpringThereIsNothingToCarry) {
    EXPECT_FALSE(ScalarSpring::carry(*_layer, _key, 5));
    _layer->addAnimation(_key,
                         Valdi::makeShared<Animation>(
                             Duration(1.0), [](double t) { return t; }, [](Layer&, double) {}));
    EXPECT_FALSE(ScalarSpring::carry(*_layer, _key, 5));
}

TEST_F(CarriedSpringTests, ASizeMadeSmallWhileItGrowsIsNeverNegative) {
    const auto key = STRING_LITERAL("frame");
    const auto small = Rect::makeXYWH(0, 0, 4, 40);
    _layer->setFrame(small);
    auto spring = RectSpring::make(kStiffness,
                                   kDamping,
                                   kMinChange,
                                   small,
                                   Rect::makeXYWH(0, 0, 300, 40),
                                   [](Layer& layer, const Rect& frame) { layer.setFrame(frame); });
    _layer->addAnimation(key, spring);
    step(spring, 3);
    ASSERT_TRUE(RectSpring::carry(*_layer, key, Rect::makeXYWH(0, 0, 60, 40)));
    EXPECT_EQ(0, _layer->getFrame().width());
    ASSERT_TRUE(step(spring, 600));
    EXPECT_NEAR(60, _layer->getFrame().width(), 0.001);
}

TEST_F(CarriedSpringTests, ASpringTurnedBackStillMovesTheWayItWasGoing) {
    auto out = slide(0, 100);
    step(out, 6);
    const auto turned = _layer->getTranslationX();
    auto back = slide(turned, 0);
    step(back, 1);
    // Its speed is carried over in points, so the layer coasts on before it comes back.
    EXPECT_GT(_layer->getTranslationX(), turned);
    ASSERT_TRUE(step(back, 600));
    EXPECT_NEAR(0, _layer->getTranslationX(), 0.001);
}

} // namespace
} // namespace snap::drawing
