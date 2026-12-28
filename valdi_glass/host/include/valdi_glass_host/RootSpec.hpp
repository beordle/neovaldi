#pragma once

#include "valdi_core/cpp/Utils/Function.hpp"
#include "valdi_core/cpp/Utils/Shared.hpp"
#include "valdi_core/cpp/Utils/StringBox.hpp"
#include "valdi_core/cpp/Utils/ValueConvertible.hpp"
#include "valdi_glass_host/NativeTree.hpp"
#include "valdi_glass_host/SurfaceMetrics.hpp"

#include <utility>

namespace valdi_glass::host {

// The component an EngineSession mounts, and what it is told about the surface. The session
// knows neither the component nor the names in its view model: it calls `makeViewModel` with the
// metrics in force and gives the component a new view model whenever the result differs.
struct RootSpec {
    Valdi::StringBox componentPath;
    Valdi::Function<Valdi::Shared<Valdi::ValueConvertible>(const SurfaceMetrics&)> makeViewModel;
    // Set, the session mounts no component: the app builds the element tree itself through
    // EngineSession::submitNativeEdits, and this is told of its elements' events.
    NativeEventSink nativeEvents;

    bool isNative() const {
        return static_cast<bool>(nativeEvents);
    }
    static RootSpec native(NativeEventSink events) {
        RootSpec spec;
        spec.nativeEvents = std::move(events);
        return spec;
    }
};

} // namespace valdi_glass::host
