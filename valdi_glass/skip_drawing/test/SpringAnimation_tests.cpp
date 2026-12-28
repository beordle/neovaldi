#include "snap_drawing/cpp/Animations/SpringAnimation.hpp"
#include "snap_drawing/cpp/Layers/Layer.hpp"
#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Utils/Duration.hpp"
#include "valdi/runtime/Attributes/Animator.hpp"
#include "valdi/snap_drawing/Animations/ValdiAnimator.hpp"
#include "valdi/snap_drawing/Utils/AttributesBinderUtils.hpp"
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

    bool carryTo(const SpringValues& target) {
        return SpringAnimation::carry(*layer, STRING_LITERAL("value"), target);
    }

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

// A value set without an animation over a spring in flight, as a finger does that takes hold of it.
TEST(SpringAnimation, aCarriedValueGoesOnFromWhereItIsDrawn) {
    Moving moving;
    moving.now = {-120.0};
    moving.sendTo({0.0});
    for (int i = 0; i < 6; ++i) {
        ASSERT_FALSE(moving.frame());
    }
    const double grabbed = moving.now[0];
    ASSERT_LT(grabbed, -30.0);

    // Ten points of finger are ten points of value, not the jump to the finger's own place.
    ASSERT_TRUE(moving.carryTo({10.0}));
    EXPECT_NEAR(grabbed + 10.0, moving.now[0], 1e-6);
    // Set to the same again, nothing changes.
    ASSERT_TRUE(moving.carryTo({10.0}));
    EXPECT_NEAR(grabbed + 10.0, moving.now[0], 1e-6);

    for (int i = 0; i < 240 && !moving.frame(); ++i) {
    }
    EXPECT_EQ(10.0, moving.now[0]);
}

TEST(SpringAnimation, thereIsNothingToCarryWithoutASpringOfAValue) {
    Moving moving;
    EXPECT_FALSE(moving.carryTo({5.0}));
    moving.layer->addAnimation(STRING_LITERAL("value"),
                               Valdi::makeShared<Animation>(Duration(1.0), [](double t) { return t; }, [](Layer&, double) {}));
    EXPECT_FALSE(moving.carryTo({5.0}));
    // One that moves a ratio does not know the value.
    moving.layer->addAnimation(STRING_LITERAL("value"),
                               Valdi::makeShared<SpringAnimation>(380.0, 26.0, 0.002, [](Layer&, double) {}));
    EXPECT_FALSE(moving.carryTo({5.0}));
}

// A root with two layers, the first of which holds one that moves.
struct Tree {
    Ref<Resources> resources = Valdi::makeShared<Resources>(
        Valdi::makeShared<FontManager>(Valdi::ConsoleLogger::getLogger()), 1.0f, Valdi::ConsoleLogger::getLogger());
    Ref<LayerRoot> root = makeLayer<LayerRoot>(resources);
    Ref<Layer> content = makeLayer<Layer>(resources);
    Ref<Layer> holder = makeLayer<Layer>(resources);
    Ref<Layer> other = makeLayer<Layer>(resources);
    Moving moving;
    double seconds = 1.0;

    Tree() {
        content->addChild(holder);
        content->addChild(other);
        holder->addChild(moving.layer);
        root->setContentLayer(content, ContentLayerSizingModeMatchSize);
        frame();
        moving.sendTo({100.0, 0.0, 0.0, 0.0});
        for (int i = 0; i < 4; ++i) frame();
    }
    ~Tree() { root->destroy(); }

    void frame() {
        seconds += kFrameMs / 1000.0;
        root->processFrame(TimePoint(seconds));
    }
    bool isMoving() const { return moving.layer->hasAnimation(STRING_LITERAL("value")); }
};

TEST(LayerAnimations, goOnWhenTheLayerTakesAnotherPlace) {
    Tree tree;
    const double before = tree.moving.now[0];
    ASSERT_GT(before, 0.0);
    // As a new zIndex does it: taken out, and put back over the other.
    tree.holder->removeFromParent();
    tree.content->insertChild(tree.holder, 1);
    EXPECT_TRUE(tree.isMoving());
    EXPECT_EQ(before, tree.moving.now[0]);
    tree.frame();
    tree.frame();
    EXPECT_TRUE(tree.isMoving());
    EXPECT_GT(tree.moving.now[0], before);
    EXPECT_LT(tree.moving.now[0], 100.0);
}

TEST(LayerAnimations, endWhenTheLayerHasLeft) {
    Tree tree;
    tree.holder->removeFromParent();
    tree.frame();
    EXPECT_FALSE(tree.isMoving());
}

// What a quick tap does to a button: pressed and let go of before a frame was drawn.
TEST(LayerAnimations, whatIsSentBackBeforeItsFirstFrameIsBack) {
    for (const bool springs : {false, true}) {
        Tree tree;
        const auto name = STRING_LITERAL("opacity");
        const auto fadeTo = [&](float opacity) {
            auto animator = Valdi::makeShared<ValdiAnimator>(
                Duration(springs ? 0.0 : 0.2), InterpolationFunctions::easeOut(), true, springs ? 380.0 : 0.0, springs ? 26.0 : 0.0);
            const AttributeContext context(Valdi::makeShared<Valdi::Animator>(animator.toShared()), name);
            context.setAnimatableAttribute(*tree.other, &Layer::getOpacity, &Layer::setOpacity, 0.002, opacity);
            animator->flushAnimations(Valdi::Value::undefined());
        };
        fadeTo(0.5f);
        EXPECT_TRUE(tree.other->hasAnimation(name));
        fadeTo(1.0f);
        for (int i = 0; i < 240; ++i) tree.frame();
        EXPECT_EQ(1.0f, tree.other->getOpacity()) << (springs ? "a spring" : "a curve");
    }
}

TEST(LayerAnimations, endWithTheRoot) {
    Tree tree;
    tree.root->destroy();
    EXPECT_FALSE(tree.isMoving());
}

} // namespace snap::drawing
