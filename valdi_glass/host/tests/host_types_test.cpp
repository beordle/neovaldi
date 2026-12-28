#include "valdi_glass_host/InputTypes.hpp"
#include "valdi_glass_host/PointerTimeline.hpp"
#include "valdi_glass_host/SurfaceMetrics.hpp"

#include "valdi_glass_host/TiltLight.hpp"

#include <gtest/gtest.h>

#include <cmath>

#include <vector>

using valdi_glass::host::AccessibilityNode;
using valdi_glass::host::AccessibilityRole;
using valdi_glass::host::Key;
using valdi_glass::host::nextFocusIndex;
using valdi_glass::host::radioNeighbourIndex;
using valdi_glass::host::PointerTimeline;
using valdi_glass::host::SurfaceMetrics;

// --- PointerTimeline: event clock -----------------------------------------------------------

TEST(PointerTimeline, UnstampedEventHappensNow) {
    PointerTimeline timeline;
    EXPECT_EQ(timeline.engineSeconds(12.5, 0.0, true), 12.5);
    EXPECT_EQ(timeline.engineSeconds(13.0, -1.0, false), 13.0);
    // An unstamped event measures no offset: the next stamped one still does.
    EXPECT_DOUBLE_EQ(timeline.engineSeconds(20.0, 5000.0, false), 20.0);
}

TEST(PointerTimeline, FirstStampedEventIsPlacedAtNow) {
    PointerTimeline timeline;
    EXPECT_DOUBLE_EQ(timeline.engineSeconds(100.0, 4000.0, false), 100.0);
}

TEST(PointerTimeline, EventsOfAGestureKeepThePlatformsSpacing) {
    PointerTimeline timeline;
    EXPECT_DOUBLE_EQ(timeline.engineSeconds(100.0, 4000.0, true), 100.0);
    // Delivered 50 ms late, stamped 16 ms after the down: it happened 16 ms after the down.
    EXPECT_DOUBLE_EQ(timeline.engineSeconds(100.050, 4016.0, false), 100.016);
    EXPECT_DOUBLE_EQ(timeline.engineSeconds(100.300, 4032.0, false), 100.032);
}

TEST(PointerTimeline, AGestureStartMeasuresTheOffsetAgain) {
    PointerTimeline timeline;
    timeline.engineSeconds(100.0, 4000.0, true);
    // The clocks drifted apart by 0.5 s between gestures.
    EXPECT_DOUBLE_EQ(timeline.engineSeconds(110.5, 14000.0, true), 110.5);
    EXPECT_DOUBLE_EQ(timeline.engineSeconds(110.6, 14010.0, false), 110.51);
}

TEST(PointerTimeline, AWheelDoesNotMeasureTheOffsetAgain) {
    PointerTimeline timeline;
    timeline.engineSeconds(100.0, 4000.0, true);
    // A wheel event never starts a gesture: it stays on the offset of the last one.
    EXPECT_DOUBLE_EQ(timeline.engineSeconds(107.0, 9000.0, false), 105.0);
}

// --- PointerTimeline: movement ---------------------------------------------------------------

TEST(PointerTimeline, AGestureStartMovesNothing) {
    PointerTimeline timeline;
    timeline.advance(10.0f, 10.0f, true);
    timeline.advance(40.0f, 50.0f, false);
    const auto delta = timeline.advance(200.0f, 300.0f, true);
    EXPECT_EQ(delta.dx, 0.0f);
    EXPECT_EQ(delta.dy, 0.0f);
}

TEST(PointerTimeline, MovesAreMeasuredFromTheEventBefore) {
    PointerTimeline timeline;
    timeline.advance(10.0f, 20.0f, true);
    auto delta = timeline.advance(13.0f, 18.0f, false);
    EXPECT_EQ(delta.dx, 3.0f);
    EXPECT_EQ(delta.dy, -2.0f);
    delta = timeline.advance(13.0f, 28.0f, false);
    EXPECT_EQ(delta.dx, 0.0f);
    EXPECT_EQ(delta.dy, 10.0f);
    // The up is an event like any other: where the finger lifts counts from the last move.
    delta = timeline.advance(14.0f, 28.0f, false);
    EXPECT_EQ(delta.dx, 1.0f);
    EXPECT_EQ(delta.dy, 0.0f);
}

// --- SurfaceMetrics --------------------------------------------------------------------------

TEST(SurfaceMetrics, SanitizedClampsWhatTheEngineCannotLayOut) {
    SurfaceMetrics metrics;
    metrics.widthPts = 0.0f;
    metrics.heightPts = -5.0f;
    metrics.density = 0.5f;
    metrics.safeArea = {-1.0f, 2.0f, -3.0f, 4.0f};
    metrics.keyboardInset = -10.0f;
    metrics.editingFieldBottom = 123.0f;
    const auto out = metrics.sanitized();
    EXPECT_EQ(out.widthPts, 1.0f);
    EXPECT_EQ(out.heightPts, 1.0f);
    EXPECT_EQ(out.density, 1.0f);
    EXPECT_EQ(out.safeArea, (valdi_glass::host::SafeArea{0.0f, 2.0f, 0.0f, 4.0f}));
    EXPECT_EQ(out.keyboardInset, 0.0f);
    EXPECT_EQ(out.editingFieldBottom, 123.0f);
}

TEST(SurfaceMetrics, SanitizedLeavesValidMetricsAlone) {
    SurfaceMetrics metrics;
    metrics.widthPts = 393.0f;
    metrics.heightPts = 852.0f;
    metrics.density = 3.0f;
    metrics.safeArea = {47.0f, 0.0f, 34.0f, 0.0f};
    metrics.keyboardInset = 340.0f;
    metrics.editingFieldBottom = 627.5f;
    EXPECT_EQ(metrics.sanitized(), metrics);
}

TEST(SurfaceMetrics, KeyboardKeepsClearOfTheFieldOrOfTheCaretInATallOne) {
    SurfaceMetrics metrics;
    metrics.heightPts = 800.0f;
    metrics.safeArea.top = 50.0f;
    metrics.keyboardInset = 350.0f;
    EXPECT_EQ(valdi_glass::host::bottomToKeepClear(metrics, 44.0f, 700.0f, 690.0f), 700.0f);
    EXPECT_EQ(valdi_glass::host::bottomToKeepClear(metrics, 400.0f, 700.0f, 420.0f), 700.0f);
    EXPECT_EQ(valdi_glass::host::bottomToKeepClear(metrics, 401.0f, 700.0f, 420.0f), 420.0f);
}

TEST(SurfaceMetrics, SameSurfaceIgnoresInsets) {
    SurfaceMetrics a;
    a.widthPts = 393.0f;
    a.heightPts = 852.0f;
    a.density = 3.0f;
    SurfaceMetrics b = a;
    b.safeArea.top = 47.0f;
    b.keyboardInset = 340.0f;
    EXPECT_TRUE(a.sameSurface(b));
    EXPECT_NE(a, b);
    b.density = 2.0f;
    EXPECT_FALSE(a.sameSurface(b));
    b = a;
    b.widthPts = 600.0f;
    EXPECT_FALSE(a.sameSurface(b));
}

// --- nextFocusIndex: keyboard focus order ---------------------------------------------------

namespace {

AccessibilityNode node(int32_t id, bool focusable) {
    AccessibilityNode result;
    result.id = id;
    result.role = focusable ? AccessibilityRole::Button : AccessibilityRole::Text;
    result.focusable = focusable;
    return result;
}

// A heading, two buttons, a label, a button out of use, a button.
std::vector<AccessibilityNode> page() {
    return {node(10, false), node(11, true), node(12, true), node(13, false), node(14, false), node(15, true)};
}

} // namespace

TEST(FocusOrder, FromNoFocusTabEntersAtTheFirstAndShiftTabAtTheLast) {
    const auto nodes = page();
    EXPECT_EQ(nextFocusIndex(nodes, 0, false, true), 1);
    EXPECT_EQ(nextFocusIndex(nodes, 0, false, false), 5);
}

TEST(FocusOrder, TabFollowsReadingOrderAndSkipsWhatCannotBeFocused) {
    const auto nodes = page();
    EXPECT_EQ(nextFocusIndex(nodes, 11, true, true), 2);
    EXPECT_EQ(nextFocusIndex(nodes, 12, true, true), 5);
    EXPECT_EQ(nextFocusIndex(nodes, 15, true, false), 2);
}

TEST(FocusOrder, WrapsAroundBothEnds) {
    const auto nodes = page();
    EXPECT_EQ(nextFocusIndex(nodes, 15, true, true), 1);
    EXPECT_EQ(nextFocusIndex(nodes, 11, true, false), 5);
}

TEST(FocusOrder, AFocusedElementThatIsGoneCountsAsNoFocus) {
    const auto nodes = page();
    EXPECT_EQ(nextFocusIndex(nodes, 99, true, true), 1);
    EXPECT_EQ(nextFocusIndex(nodes, 99, true, false), 5);
}

TEST(FocusOrder, GoesOnFromAnElementThatCanNoLongerBeFocused) {
    const auto nodes = page();
    EXPECT_EQ(nextFocusIndex(nodes, 14, true, true), 5);
    EXPECT_EQ(nextFocusIndex(nodes, 14, true, false), 2);
}

TEST(FocusOrder, TheOnlyFocusableElementKeepsFocus) {
    const std::vector<AccessibilityNode> nodes = {node(1, false), node(2, true)};
    EXPECT_EQ(nextFocusIndex(nodes, 2, true, true), 1);
    EXPECT_EQ(nextFocusIndex(nodes, 2, true, false), 1);
}

TEST(FocusOrder, NothingToFocus) {
    const std::vector<AccessibilityNode> nodes = {node(1, false), node(2, false)};
    EXPECT_EQ(nextFocusIndex(nodes, 0, false, true), -1);
    EXPECT_EQ(nextFocusIndex(nodes, 2, true, false), -1);
    EXPECT_EQ(nextFocusIndex({}, 0, false, true), -1);
}

// --- Radio groups: where an arrow key takes the choice ------------------------------------------

namespace {

AccessibilityNode radio(int32_t id, int32_t group, float x, bool focusable = true) {
    AccessibilityNode entry;
    entry.id = id;
    entry.role = AccessibilityRole::Radio;
    entry.group = group;
    entry.focusable = focusable;
    entry.x = x;
    entry.width = 40.0f;
    return entry;
}

// A button, three segments of one control laid out left to right, and two of another.
std::vector<AccessibilityNode> segments() {
    return {node(1, true), radio(11, 5, 0.0f), radio(12, 5, 40.0f), radio(13, 5, 80.0f), radio(21, 6, 0.0f), radio(22, 6, 40.0f)};
}

} // namespace

TEST(RadioGroup, ArrowsGoToTheNeighbourOnScreen) {
    const auto nodes = segments();
    EXPECT_EQ(radioNeighbourIndex(nodes, 12, Key::ArrowRight), 3);
    EXPECT_EQ(radioNeighbourIndex(nodes, 12, Key::ArrowLeft), 1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 12, Key::ArrowDown), 3);
    EXPECT_EQ(radioNeighbourIndex(nodes, 12, Key::ArrowUp), 1);
}

TEST(RadioGroup, HomeAndEndGoToTheEnds) {
    const auto nodes = segments();
    EXPECT_EQ(radioNeighbourIndex(nodes, 13, Key::Home), 1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 11, Key::End), 3);
}

TEST(RadioGroup, StopsAtTheEndsAndStaysInItsGroup) {
    const auto nodes = segments();
    EXPECT_EQ(radioNeighbourIndex(nodes, 13, Key::ArrowRight), -1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 11, Key::ArrowLeft), -1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 11, Key::Home), -1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 13, Key::ArrowDown), -1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 21, Key::ArrowUp), -1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 22, Key::Home), 4);
}

TEST(RadioGroup, LeftAndRightAreWhereTheRadiosAreInARightToLeftLayout) {
    // Laid out right to left: the first in reading order is the rightmost.
    const std::vector<AccessibilityNode> nodes = {radio(11, 5, 80.0f), radio(12, 5, 40.0f), radio(13, 5, 0.0f)};
    EXPECT_EQ(radioNeighbourIndex(nodes, 11, Key::ArrowLeft), 1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 11, Key::ArrowRight), -1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 13, Key::ArrowRight), 1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 11, Key::ArrowDown), 1);
}

TEST(RadioGroup, SkipsARadioThatCannotBeFocusedAndLeavesOtherKeysAndRolesAlone) {
    const std::vector<AccessibilityNode> nodes = {radio(11, 5, 0.0f), radio(12, 5, 40.0f, false), radio(13, 5, 80.0f), node(2, true)};
    EXPECT_EQ(radioNeighbourIndex(nodes, 11, Key::ArrowRight), 2);
    EXPECT_EQ(radioNeighbourIndex(nodes, 11, Key::Tab), -1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 2, Key::ArrowRight), -1);
    EXPECT_EQ(radioNeighbourIndex(nodes, 99, Key::ArrowRight), -1);
}

TEST(Roles, ASliderTakesFocusAndIsNotPressed) {
    EXPECT_TRUE(valdi_glass::host::isInteractiveRole(AccessibilityRole::Slider));
    EXPECT_FALSE(valdi_glass::host::isPressedRole(AccessibilityRole::Slider));
    EXPECT_TRUE(valdi_glass::host::isPressedRole(AccessibilityRole::Radio));
    EXPECT_FALSE(valdi_glass::host::isPressedRole(AccessibilityRole::Text));
}

TEST(TiltLight, RestsWhileAHandTremblesAndFollowsADeviceThatIsTurned) {
    valdi_glass::host::TiltLight light(0.5f, 0.3f);
    for (int i = 0; i < 200; ++i) {
        const float tremor = 0.02f * std::sin(static_cast<float>(i));
        EXPECT_FALSE(light.follow(0.5f + tremor, 0.3f - tremor, 1.0f / 30.0f));
    }
    EXPECT_EQ(light.u(), 0.5f);
    int moves = 0;
    while (light.follow(0.8f, 0.3f, 1.0f / 30.0f)) ++moves;
    EXPECT_GT(moves, 2);
    EXPECT_LT(moves, 30);
    EXPECT_NEAR(light.u(), 0.8f, valdi_glass::host::TiltLight::kArrivesAt);
    // There, it rests again.
    EXPECT_FALSE(light.follow(0.81f, 0.31f, 1.0f / 30.0f));
}

TEST(Focus, AControlTheTreeLeavesOutGetsNoKey) {
    using valdi_glass::host::offersFocusTo;
    const std::vector<AccessibilityNode> page = {node(1, true), node(2, false), node(3, true)};
    EXPECT_TRUE(offersFocusTo(page, 3));
    EXPECT_FALSE(offersFocusTo(page, 2));
    // A sheet over the page: the tree has only what is on the sheet.
    const std::vector<AccessibilityNode> sheet = {node(9, true)};
    EXPECT_FALSE(offersFocusTo(sheet, 3));
    EXPECT_FALSE(offersFocusTo({}, 3));
}
