#pragma once

#include "valdi_core/cpp/Utils/Function.hpp"
#include "valdi_core/cpp/Utils/Shared.hpp"
#include "valdi_core/cpp/Utils/StringBox.hpp"
#include "valdi_core/cpp/Utils/ValueConvertible.hpp"
#include "valdi_glass_host/SurfaceMetrics.hpp"

namespace valdi_glass::host {

// The component an EngineSession mounts, and what it is told about the surface. The session
// knows neither the component nor the names in its view model: it calls `makeViewModel` with the
// metrics in force and gives the component a new view model whenever the result differs.
struct RootSpec {
    Valdi::StringBox componentPath;
    Valdi::Function<Valdi::Shared<Valdi::ValueConvertible>(const SurfaceMetrics&)> makeViewModel;
};

} // namespace valdi_glass::host
