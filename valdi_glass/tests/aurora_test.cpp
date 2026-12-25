#include "valdi_glass/aurora.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>

using namespace valdi_glass;

TEST(Aurora, ChapmansLayerPeaksAndFallsOffFasterBelow) {
    EXPECT_FLOAT_EQ(chapman(0.0f), 1.0f);
    EXPECT_NEAR(chapman(-2.0f), std::exp(3.0f - std::exp(2.0f)), 1e-5f);
    EXPECT_GT(chapman(2.0f), 0.3f);
}

TEST(Aurora, IsGreenWithARedTopAndAVioletHem) {
    const Vec4 green = aurora_color(118.0f, 0.7f), red = aurora_color(290.0f, 0.7f), hem = aurora_color(92.0f, 1.0f);
    EXPECT_TRUE(green.g > green.r && green.g > green.b);
    EXPECT_TRUE(red.r > red.g && red.r > red.b);
    EXPECT_TRUE(hem.b > hem.g && hem.b > hem.r);
}

TEST(Aurora, StrongerElectronsGetDeeper) {
    const auto brightest = [](float energy) {
        float best = 0.0f, at = 0.0f;
        for (float h = 85.0f; h < 200.0f; h += 1.0f) {
            const float g = aurora_color(h, energy).g;
            if (g > best) { best = g; at = h; }
        }
        return at;
    };
    EXPECT_LT(brightest(1.0f), brightest(0.2f) - 8.0f);
}

TEST(Aurora, StandsStillWithTimeAndIsDrawnToAFinger) {
    Aurora aurora;
    aurora.sky = {0, 0, 390, 500};
    const auto feet = [&](float x, float reach) {
        const auto light = aurora_curtain(aurora);
        return std::count_if(light.begin(), light.end(), [&](const LightSegment& s) { return std::fabs(s.from.x - x) < reach; });
    };
    const auto before = aurora_curtain(aurora), again = aurora_curtain(aurora);
    ASSERT_EQ(before.size(), again.size());
    EXPECT_EQ(before[7].from.x, again[7].from.x);
    const auto at_ease = feet(200, 40);
    aurora.touch = {200, 400};
    aurora.pull = 1.0f;
    EXPECT_GT(feet(200, 40), at_ease);
    aurora.energy = 0.0f;
    EXPECT_TRUE(aurora_curtain(aurora).empty());
}
