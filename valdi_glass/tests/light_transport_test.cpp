#include "valdi_glass/light_transport.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>
#include <numbers>

using namespace valdi_glass;

namespace {

constexpr float kDegree = std::numbers::pi_v<float> / 180.0f;

GlassInstance glassAt(float x, float y, float w, float h, float radius, uint32_t group = 1) {
    GlassInstance g{};
    g.x = x; g.y = y; g.w = w; g.h = h;
    g.radius = radius;
    g.squircle_n = 2.0f;
    g.merge_group = group;
    return g;
}

const Rect kStage{0, 0, 400, 400};

float total(const LightSource& source, const GlassOutline& glasses, auto&& counts) {
    float sum = 0.0f;
    for (const LightSegment& s : trace_light(source, glasses, kStage)) {
        if (counts(s)) sum += s.end.g;
    }
    return sum;
}

} // namespace

TEST(Optics, SnellBendsTheRay) {
    // 30° in air is 19.47° in glass of 1.5.
    const float i = 30.0f * kDegree;
    const Refraction r = refract({std::sin(i), std::cos(i)}, {0, -1}, 1.0f, 1.5f);
    ASSERT_FALSE(r.total);
    EXPECT_NEAR(std::asin(r.through.x) / kDegree, 19.471f, 0.01f);
}

TEST(Optics, NothingLeavesGlassBeyondTheCriticalAngle) {
    // asin(1/1.5) = 41.81°.
    for (const auto& [degrees, total] : {std::pair{41.5f, false}, {42.1f, true}}) {
        const float i = degrees * kDegree;
        EXPECT_EQ(refract({std::sin(i), std::cos(i)}, {0, -1}, 1.5f, 1.0f).total, total) << degrees;
    }
}

TEST(Optics, FresnelReflectsFourPercentHeadOn) {
    EXPECT_NEAR(refract({0, 1}, {0, -1}, 1.0f, 1.5f).reflected, 0.04f, 1e-4f);
    // At Brewster's angle (56.31°) half of the light, that of one polarisation, is not reflected at all.
    const float b = std::atan(1.5f);
    const float rs = std::sin(b - std::asin(std::sin(b) / 1.5f)) / std::sin(b + std::asin(std::sin(b) / 1.5f));
    EXPECT_NEAR(refract({std::sin(b), std::cos(b)}, {0, -1}, 1.0f, 1.5f).reflected, rs * rs * 0.5f, 1e-4f);
}

TEST(Optics, TunnellingDiesOffWithTheGap) {
    const float grazing = std::cos(60.0f * kDegree);
    EXPECT_FLOAT_EQ(tunnelled(0.0f, grazing, 1.5f, 9.0f), 1.0f);
    // Exponential: twice the gap is the square of the share.
    const float once = tunnelled(1.0f, grazing, 1.5f, 9.0f);
    EXPECT_LT(once, 0.5f);
    EXPECT_NEAR(tunnelled(2.0f, grazing, 1.5f, 9.0f), once * once, 1e-5f);
}

TEST(Optics, BlueIsBentMoreThanRed) {
    EXPECT_NEAR(cauchy_index(1.7f, 0.0134f, kSodiumLine), 1.7f, 1e-6f);
    EXPECT_GT(cauchy_index(1.7f, 0.0134f, 0.45f), cauchy_index(1.7f, 0.0134f, 0.65f));
}

TEST(Optics, ABeamIsWiderByRootTwoAtItsRayleighLength) {
    EXPECT_FLOAT_EQ(beam_widening(0.0f, 100.0f), 1.0f);
    EXPECT_NEAR(beam_widening(100.0f, 100.0f), std::numbers::sqrt2_v<float>, 1e-5f);
    EXPECT_FLOAT_EQ(beam_widening(100.0f, 0.0f), 1.0f);
}

TEST(Optics, WavelengthsHaveTheirColours) {
    const Vec4 red = wavelength_color(0.64f), green = wavelength_color(0.53f), blue = wavelength_color(0.45f);
    EXPECT_TRUE(red.r > red.g && red.r > red.b);
    EXPECT_TRUE(green.g > green.r && green.g > green.b);
    EXPECT_TRUE(blue.b > blue.r && blue.b > blue.g);
}

TEST(Optics, HeatIsRedBeforeItIsWhiteAndCoolsByTheFourthPower) {
    const Vec4 dull = blackbody_color(1200.0f), hot = blackbody_color(6500.0f);
    EXPECT_FLOAT_EQ(dull.r, 1.0f);
    EXPECT_LT(dull.b, 0.02f);
    EXPECT_GT(std::min({hot.r, hot.g, hot.b}), 0.8f);
    EXPECT_NEAR(blackbody_brightness(kHottest), 1.0f, 1e-4f);
    EXPECT_LT(blackbody_brightness(1200.0f), 0.2f);
    // The rate of cooling at twice the temperature is sixteen times as high.
    const auto rate = [](float kelvin) { return (kelvin - cooled(kelvin, 1e-3f)) / 1e-3f; };
    EXPECT_NEAR(cooled(3000.0f, 0.0f), 3000.0f, 0.5f);
    EXPECT_NEAR(rate(3000.0f) / rate(1500.0f), 16.0f, 0.8f);
}

TEST(LightTransport, AFlatPlateShiftsARayAndGivesItItsDirectionBack) {
    const GlassInstance plate[] = {glassAt(150, 0, 60, 400, 0)};
    LightSource source;
    source.at = {20, 200};
    source.angle = 25.0f * kDegree;
    const auto segments = trace_light(source, GlassOutline(plate), kStage);
    // Straight through: in air, in glass, in air.
    const auto angle = [](const LightSegment& s) { return std::atan2(s.to.y - s.from.y, s.to.x - s.from.x) / kDegree; };
    ASSERT_GE(segments.size(), 3u);
    EXPECT_NEAR(angle(segments[0]), 25.0f, 0.01f);
    float inside = 0.0f, beyond = 0.0f;
    for (const LightSegment& s : segments) {
        if (s.from.x > 149 && s.to.x < 211 && s.to.x > s.from.x && s.start.g > 0.5f) inside = angle(s);
        if (s.from.x > 209) beyond = angle(s);
    }
    EXPECT_NEAR(inside, std::asin(std::sin(25.0f * kDegree) / 1.5f) / kDegree, 0.3f);
    EXPECT_NEAR(beyond, 25.0f, 0.5f);
}

TEST(LightTransport, NoLightIsMade) {
    // What leaves a drop to all sides is not more than what went in, and nearly all of it.
    const GlassInstance drop[] = {glassAt(150, 150, 100, 100, 50)};
    LightSource source;
    source.at = {20, 180};
    const float out = total(source, GlassOutline(drop), [](const LightSegment& s) {
        return s.to.x < 1 || s.to.y < 1 || s.to.x > 399 || s.to.y > 399;
    });
    EXPECT_LE(out, 1.001f);
    EXPECT_GT(out, 0.9f);
}

TEST(LightTransport, ALongGlassCarriesLightAroundItsEnd) {
    // Along the side of a pill, a third of its radius from it or less: total reflection at the round end.
    const GlassInstance pill[] = {glassAt(40, 180, 320, 52, 26)};
    LightSource source;
    source.at = {100, 184};
    const float leaked = total(source, GlassOutline(pill), [](const LightSegment& s) { return s.to.x > 399 || s.to.y < 1 || s.to.y > 399; });
    EXPECT_LT(leaked, 0.1f);
}

TEST(LightTransport, ANeckIsAWayAndAGapIsNot) {
    // A beam slanted against the long side of a thin rod, which only gets on where the glass does.
    LightSource source;
    source.at = {60, 200};
    source.angle = 20.0f * kDegree;
    const GlassInstance fused[] = {glassAt(40, 190, 180, 20, 10), glassAt(190, 190, 170, 20, 10)};
    const GlassInstance apart[] = {glassAt(40, 190, 120, 20, 10), glassAt(240, 190, 120, 20, 10)};
    const auto arrives = [](const LightSegment& s) { return s.to.x > 300 && s.to.x < 366 && s.to.y > 186 && s.to.y < 214; };
    EXPECT_GT(total(source, GlassOutline(fused), arrives), total(source, GlassOutline(apart), arrives) * 1.5f + 0.1f);
}

TEST(LightTransport, TheNeckIsAsRoundAsTheGroupAsks) {
    // Two circles of radius 27, 12 points apart. A fillet joins what is nearer than 2 - √2 of its radius.
    const auto pair = [](float radius) {
        GlassInstance a = glassAt(100, 100, 54, 54, 27), b = glassAt(166, 100, 54, 54, 27);
        a.merge_radius = b.merge_radius = radius;
        return std::vector<GlassInstance>{a, b};
    };
    const std::vector<GlassInstance> near = pair(16), joined = pair(24);
    EXPECT_GT(GlassOutline(near).distance({160, 127}), 0.0f);
    const GlassOutline neck(joined);
    EXPECT_LT(neck.distance({160, 127}), -0.9f);
    // Where the neck is narrowest, both circles are (1 - √½) of the radius away.
    const float half = std::sqrt((27 + 24 * 0.29289f) * (27 + 24 * 0.29289f) - 33 * 33);
    EXPECT_NEAR(neck.distance({160, 127 - half}), 0.0f, 0.02f);
    // What is further from one than the radius is as it was.
    EXPECT_NEAR(neck.distance({127, 100}), 0.0f, 0.02f);
    EXPECT_NEAR(neck.distance({90, 127}), 10.0f, 0.02f);
}

TEST(LightTransport, WhiteLightIsFannedOutAndALaserIsNot) {
    const GlassInstance drop[] = {glassAt(150, 150, 100, 100, 50)};
    LightSource source;
    source.at = {20, 158};
    source.dispersion = 0.05f;
    const auto ends = [&] {
        float low = 1e6f, high = -1e6f;
        for (const LightSegment& s : trace_light(source, GlassOutline(drop), kStage)) {
            // The light that has gone straight through, without the faint reflected rays.
            if (s.to.x > 399 && std::max({s.end.r, s.end.g, s.end.b}) > 0.05f) {
                low = std::min(low, s.to.y);
                high = std::max(high, s.to.y);
            }
        }
        return high - low;
    };
    EXPECT_LT(ends(), 1.0f);
    source.bands = 9;
    EXPECT_GT(ends(), 8.0f);
}

TEST(LightTransport, APulseIsSlowerInGlass) {
    LightSource source;
    source.at = {20, 200};
    source.reach = 150.0f;
    const auto front = [&](const GlassOutline& glasses) {
        float x = 0.0f;
        for (const LightSegment& s : trace_light(source, glasses, kStage)) x = std::max(x, s.to.x);
        return x;
    };
    const GlassInstance block[] = {glassAt(50, 0, 340, 400, 0)};
    EXPECT_NEAR(front(GlassOutline({})), 170.0f, 0.1f);
    EXPECT_NEAR(front(GlassOutline(block)), 50.0f + 120.0f / 1.5f, 0.5f);
}

TEST(LightTransport, GlassKeepsSomeByBeerAndLambert) {
    LightSource source;
    source.at = {60, 200};
    source.absorption = 0.01f;
    const GlassInstance block[] = {glassAt(0, 0, 160, 400, 0)};
    const auto segments = trace_light(source, GlassOutline(block), kStage);
    ASSERT_FALSE(segments.empty());
    EXPECT_NEAR(segments[0].end.g, std::exp(-1.0f), 0.01f);
}

TEST(LightTransport, DrawsBeams) {
    GlassScene scene;
    scene.reset(kStage.w, kStage.h, 1.0f);
    const LightSegment line[] = {{{10, 10}, {10, 60}, {1, 0, 0, 0}, {0.5f, 0, 0, 0}, 2.0f}};
    push_light(scene, line, 1.5f, 0);
    ASSERT_EQ(scene.quads.size(), 1u);
    const QuadInstance& q = scene.quads[0];
    EXPECT_EQ(quad_mode(q), QuadMode::Beam);
    EXPECT_NEAR(q.w, 50.0f, 1e-3f);
    EXPECT_NEAR(q.rotation, 90.0f * kDegree, 1e-4f);
    EXPECT_NEAR(q.x + q.w * 0.5f, 10.0f, 1e-3f);
    EXPECT_NEAR(q.edge_width, 18.0f, 1e-4f);
}
