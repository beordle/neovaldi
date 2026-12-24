#include "snap_drawing/cpp/Animations/SpringAnimation.hpp"
#include "snap_drawing/cpp/Layers/Layer.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Utils/Duration.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"

#include <gtest/gtest.h>

#include <cmath>

namespace snap::drawing {

namespace {

constexpr double kFrameMs = 1000.0 / 120.0;

struct Moving {
    Ref<Layer> layer = makeLayer<Layer>(Valdi::makeShared<Resources>(
        Valdi::makeShared<FontManager>(Valdi::ConsoleLogger::getLogger()), 1.0f, Valdi::ConsoleLogger::getLogger()));
    SpringValues now{};

    void sendTo(const SpringValues& target) {
        layer->addAnimation(STRING_LITERAL("value"),
                            Valdi::makeShared<SpringAnimation>(
                                380.0, 26.0, 0.05, now, target, [this](Layer&, const SpringValues& v) { now = v; }));
    }

    bool frame() {
        auto animation = layer->getAnimation(STRING_LITERAL("value"));
        return animation->run(*layer, Duration(kFrameMs / 1000.0));
    }
};

} // namespace

TEST(SpringAnimation, keepsTheVelocityOfEveryNumberWhenItsTargetChanges) {
    Moving moving;
    moving.sendTo({100.0, -300.0, 40.0, 0.0});
    SpringValues before{};
    for (int i = 0; i < 7; ++i) {
        before = moving.now;
        moving.frame();
    }
    SpringValues atChange = moving.now;

    // In other proportions than the first, and the other way for the first number.
    moving.sendTo({-50.0, -320.0, 200.0, 10.0});
    EXPECT_EQ(atChange, moving.now);
    moving.frame();

    for (size_t i = 0; i < atChange.size(); ++i) {
        double speedBefore = atChange[i] - before[i];
        double speedAfter = moving.now[i] - atChange[i];
        // What the spring itself can change in one frame: its stiffness and damping over the way left.
        double seconds = kFrameMs / 1000.0;
        double most = (380.0 * 400.0 + 26.0 * 3500.0) * seconds * seconds;
        EXPECT_LT(std::abs(speedAfter - speedBefore), most * 0.35) << "number " << i;
    }
    EXPECT_GT(moving.now[0], atChange[0]) << "still on its way out before it turns";
}

TEST(SpringAnimation, endsOnItsTarget) {
    Moving moving;
    SpringValues target{100.0, -300.0, 40.0, 0.0};
    moving.sendTo(target);
    int frames = 0;
    while (!moving.frame() && frames < 240) {
        ++frames;
    }
    EXPECT_LT(frames, 240);
    EXPECT_EQ(target, moving.now);
}

} // namespace snap::drawing
