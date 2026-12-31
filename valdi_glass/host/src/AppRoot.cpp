#include "valdi_glass_host/AppRoot.hpp"

#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueConvertible.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"
#include "valdi_core/cpp/Utils/ValueUtils.hpp"

#include <utility>

namespace valdi_glass::host {

namespace {

struct ViewModel final : public Valdi::ValueConvertible {
    Valdi::Value value;
    explicit ViewModel(Valdi::Value v) : value(std::move(v)) {}
    Valdi::Value toValue() override {
        return value;
    }
};

std::string eventText(const Valdi::ValueFunctionCallContext& call, size_t index) {
    if (index >= call.getParametersSize()) {
        return {};
    }
    const Valdi::Value& value = call.getParameter(index);
    if (value.isNullOrUndefined()) {
        return {};
    }
    return value.isString() ? value.toStringBox().slowToString() : Valdi::valueToJsonString(value);
}

} // namespace

struct AppRoot::State {
    Valdi::StringBox componentPath;
    Valdi::Value onEvent;
    Valdi::Ref<Valdi::ValueMap> properties;

    // The view model last made and the surface it was made for; null once the properties change.
    Valdi::Shared<Valdi::ValueConvertible> viewModel;
    SurfaceMetrics viewModelMetrics;

    Valdi::Shared<Valdi::ValueConvertible> viewModelFor(const SurfaceMetrics& metrics) {
        if (viewModel == nullptr || !(metrics == viewModelMetrics)) {
            viewModel = Valdi::makeShared<ViewModel>(Valdi::Value(merged(metrics)));
            viewModelMetrics = metrics;
        }
        return viewModel;
    }

    Valdi::Ref<Valdi::ValueMap> merged(const SurfaceMetrics& metrics) const {
        auto map = Valdi::makeShared<Valdi::ValueMap>();
        if (properties != nullptr) {
            for (const auto& [name, value] : *properties) {
                (*map)[name] = value;
            }
        }
        const auto number = [](float value) { return Valdi::Value(static_cast<double>(value)); };
        (*map)[STRING_LITERAL("viewportWidth")] = number(metrics.widthPts);
        (*map)[STRING_LITERAL("viewportHeight")] = number(metrics.heightPts);
        (*map)[STRING_LITERAL("safeAreaTop")] = number(metrics.safeArea.top);
        (*map)[STRING_LITERAL("safeAreaRight")] = number(metrics.safeArea.right);
        (*map)[STRING_LITERAL("safeAreaBottom")] = number(metrics.safeArea.bottom);
        (*map)[STRING_LITERAL("safeAreaLeft")] = number(metrics.safeArea.left);
        (*map)[STRING_LITERAL("keyboardInset")] = number(metrics.keyboardInset);
        (*map)[STRING_LITERAL("editingFieldBottom")] = number(metrics.editingFieldBottom);
        (*map)[STRING_LITERAL("onEvent")] = onEvent;
        return map;
    }
};

AppRoot::AppRoot(std::string_view componentPath, EventSink events) : _state(std::make_shared<State>()) {
    _state->componentPath = Valdi::StringCache::getGlobal().makeString(componentPath);
    _state->onEvent = Valdi::Value(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
        [events = std::move(events)](const Valdi::ValueFunctionCallContext& call) -> Valdi::Value {
            if (events) {
                events(eventText(call, 0), eventText(call, 1));
            }
            return Valdi::Value::undefined();
        }));
}

AppRoot::~AppRoot() = default;

bool AppRoot::setPropertiesJson(std::string_view json) {
    if (json.empty()) {
        setProperties(nullptr);
        return true;
    }
    auto parsed = Valdi::jsonToValue(json);
    if (!parsed || !parsed.value().isMap()) {
        return false;
    }
    setProperties(parsed.value().getMapRef());
    return true;
}

void AppRoot::setProperties(Valdi::Ref<Valdi::ValueMap> properties) {
    _state->properties = std::move(properties);
    _state->viewModel = nullptr;
}

RootSpec AppRoot::spec() const {
    RootSpec spec;
    spec.componentPath = _state->componentPath;
    spec.makeViewModel = [state = _state](const SurfaceMetrics& metrics) { return state->viewModelFor(metrics); };
    return spec;
}

} // namespace valdi_glass::host
