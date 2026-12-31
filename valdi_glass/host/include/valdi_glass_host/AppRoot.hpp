#pragma once

#include "valdi_core/cpp/Utils/Function.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"
#include "valdi_glass_host/RootSpec.hpp"

#include <memory>
#include <string>
#include <string_view>

namespace valdi_glass::host {

// What an app gives the host it runs in: its root component, that component's properties, and who
// hears its events. A host knows no app; the app names its component when it creates the host's
// view, and links its own modules together with the host.
//
// The component's view model is the app's properties with the host's own on top, which win over
// properties of the same name:
//   viewportWidth, viewportHeight                                   the surface, in points
//   safeAreaTop, safeAreaRight, safeAreaBottom, safeAreaLeft        what system UI covers of it
//   keyboardInset, editingFieldBottom                               see SurfaceMetrics
//   onEvent(type: string, value?: unknown)                          to the app's native side, which
//       is given a value that is not a string as JSON, and none as ""
//
// Lives on the engine thread, as the session does.
class AppRoot {
public:
    using EventSink = Valdi::Function<void(const std::string& type, const std::string& value)>;

    // `componentPath` is as in "App@my_module/src/App".
    AppRoot(std::string_view componentPath, EventSink events);
    ~AppRoot();

    // Replaces the app's properties with those of a JSON object; an empty text is none. Returns
    // false for a text that is not one, which changes nothing. A session under way takes them up
    // at its next EngineSession::apply().
    [[nodiscard]] bool setPropertiesJson(std::string_view json);

    void setProperties(Valdi::Ref<Valdi::ValueMap> properties);

    // What an EngineSession mounts. It shares the state of this object and may outlive it.
    RootSpec spec() const;

private:
    struct State;
    std::shared_ptr<State> _state;
};

} // namespace valdi_glass::host
