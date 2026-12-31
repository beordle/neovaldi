#include "valdi_glass_host/AppRoot.hpp"

#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueArray.hpp"
#include "valdi_core/cpp/Utils/ValueFunction.hpp"

#include <gtest/gtest.h>

#include <string>
#include <utility>
#include <vector>

using namespace valdi_glass::host;

namespace {

class AppRootTest : public ::testing::Test {
protected:
    std::vector<std::pair<std::string, std::string>> events;
    AppRoot root{"App@my_module/src/App",
                 [this](const std::string& type, const std::string& value) { events.emplace_back(type, value); }};
    RootSpec spec = root.spec();
    SurfaceMetrics metrics;

    Valdi::Value viewModel() {
        return spec.makeViewModel(metrics)->toValue();
    }
    Valdi::Value property(std::string_view name) {
        return viewModel().getMapValue(name);
    }
};

TEST_F(AppRootTest, MountsTheComponentTheAppNames) {
    EXPECT_EQ(spec.componentPath.toStringView(), "App@my_module/src/App");
    EXPECT_FALSE(spec.isNative());
}

TEST_F(AppRootTest, TellsTheComponentOfTheSurface) {
    metrics.widthPts = 390;
    metrics.heightPts = 844;
    metrics.safeArea = {47, 1, 34, 2};
    metrics.keyboardInset = 300;
    metrics.editingFieldBottom = 700;
    EXPECT_EQ(property("viewportWidth").toDouble(), 390);
    EXPECT_EQ(property("viewportHeight").toDouble(), 844);
    EXPECT_EQ(property("safeAreaTop").toDouble(), 47);
    EXPECT_EQ(property("safeAreaRight").toDouble(), 1);
    EXPECT_EQ(property("safeAreaBottom").toDouble(), 34);
    EXPECT_EQ(property("safeAreaLeft").toDouble(), 2);
    EXPECT_EQ(property("keyboardInset").toDouble(), 300);
    EXPECT_EQ(property("editingFieldBottom").toDouble(), 700);

    // Hiding the keyboard is news too.
    metrics.keyboardInset = 0;
    EXPECT_TRUE(property("keyboardInset").isNumber());
    EXPECT_EQ(property("keyboardInset").toDouble(), 0);
}

TEST_F(AppRootTest, ReplacesThePropertiesUnderASpecAlreadyGiven) {
    ASSERT_TRUE(root.setPropertiesJson(R"({"title":"One","nested":{"a":[1]}})"));
    EXPECT_EQ(property("title").toStringBox().toStringView(), "One");
    EXPECT_TRUE(property("nested").isMap());
    ASSERT_TRUE(root.setPropertiesJson(R"({"other":2})"));
    EXPECT_TRUE(property("title").isNullOrUndefined());
    EXPECT_EQ(property("other").toDouble(), 2);
    ASSERT_TRUE(root.setPropertiesJson(""));
    EXPECT_TRUE(property("other").isNullOrUndefined());
}

TEST_F(AppRootTest, KeepsThePropertiesWhenGivenWhatIsNotAnObject) {
    ASSERT_TRUE(root.setPropertiesJson(R"({"title":"One"})"));
    EXPECT_FALSE(root.setPropertiesJson("{\"title\":"));
    EXPECT_FALSE(root.setPropertiesJson("[1]"));
    EXPECT_EQ(property("title").toStringBox().toStringView(), "One");
}

TEST_F(AppRootTest, TheHostsOwnPropertiesWin) {
    metrics.safeArea.top = 47;
    ASSERT_TRUE(root.setPropertiesJson(R"({"safeAreaTop":1,"onEvent":"mine"})"));
    EXPECT_EQ(property("safeAreaTop").toDouble(), 47);
    EXPECT_TRUE(property("onEvent").isFunction());
}

TEST_F(AppRootTest, MakesAViewModelOnlyWhenSomethingChanged) {
    const auto first = spec.makeViewModel(metrics);
    EXPECT_EQ(spec.makeViewModel(metrics), first);
    metrics.widthPts = 100;
    const auto second = spec.makeViewModel(metrics);
    EXPECT_NE(second, first);
    ASSERT_TRUE(root.setPropertiesJson("{}"));
    EXPECT_NE(spec.makeViewModel(metrics), second);
}

TEST_F(AppRootTest, HandsEventsToTheApp) {
    const auto onEvent = property("onEvent");
    const auto text = [](std::string_view value) {
        return Valdi::Value(Valdi::StringCache::getGlobal().makeString(value));
    };
    (*onEvent.getFunction())({text("open"), text("a")});
    (*onEvent.getFunction())({text("close")});
    (*onEvent.getFunction())({text("pick"), Valdi::Value().setMapValue("id", Valdi::Value(7))});
    ASSERT_EQ(events.size(), 3u);
    EXPECT_EQ(events[0], (std::pair<std::string, std::string>("open", "a")));
    EXPECT_EQ(events[1], (std::pair<std::string, std::string>("close", "")));
    EXPECT_EQ(events[2], (std::pair<std::string, std::string>("pick", R"({"id":7})")));
}

} // namespace
