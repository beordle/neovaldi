#pragma once

#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"
#include "valdi_glass_host/RootSpec.hpp"
#include "valdi_glass_host/SurfaceMetrics.hpp"

#include <string>
#include <string_view>

// What every host tells the gallery's root component, and how. A host owns its surface, input
// and window insets; the root component's path and the shape of its view model live here so the
// hosts cannot drift apart.
namespace valdi_glass::host {

// The root component of valdi_tsx_app.
inline constexpr std::string_view kGalleryRootComponent = "TahoeGlassApp@valdi_tsx_app/src/TahoeGlassApp";

// A window narrower than this gets the phone layout. The desktop layout spends 596 points on its
// sidebar, its fixed column and its gaps, and the column left over holds cards made for a phone,
// 361 points wide at the least: below 960 it would squeeze them.
inline constexpr float kCompactMaxWidthPts = 960.0f;

inline bool isCompactWidth(float widthPts) {
    return widthPts < kCompactMaxWidthPts;
}

struct GalleryRootMetrics {
    std::string_view title;
    bool compact = true;
    SafeArea safeArea;
    // How much of the surface's bottom the on-screen keyboard covers, in points. Zero while hidden.
    float keyboardInset = 0.0f;
    // The bottom edge of the field being edited where it is laid out, in points from the top of the surface:
    // scrolled as it is, without any transform. Meaningful while the keyboard is up.
    float editingFieldBottom = 0.0f;
};

inline Valdi::StringBox galleryRootComponentPath() {
    return Valdi::StringCache::getGlobal().makeString(kGalleryRootComponent);
}

// The root component's view model: everything the host knows that the layout depends on.
inline Valdi::Shared<Valdi::ValueConvertible> makeGalleryRootViewModel(const GalleryRootMetrics& metrics) {
    struct ViewModel : public Valdi::ValueConvertible {
        Valdi::Value value;
        explicit ViewModel(Valdi::Value v) : value(std::move(v)) {}
        Valdi::Value toValue() override { return value; }
    };
    auto map = Valdi::makeShared<Valdi::ValueMap>();
    (*map)[STRING_LITERAL("title")] = Valdi::Value(Valdi::StringCache::getGlobal().makeString(metrics.title));
    (*map)[STRING_LITERAL("compact")] = Valdi::Value(metrics.compact);
    (*map)[STRING_LITERAL("safeAreaTop")] = Valdi::Value(static_cast<double>(metrics.safeArea.top));
    (*map)[STRING_LITERAL("safeAreaRight")] = Valdi::Value(static_cast<double>(metrics.safeArea.right));
    (*map)[STRING_LITERAL("safeAreaBottom")] = Valdi::Value(static_cast<double>(metrics.safeArea.bottom));
    (*map)[STRING_LITERAL("safeAreaLeft")] = Valdi::Value(static_cast<double>(metrics.safeArea.left));
    (*map)[STRING_LITERAL("keyboardInset")] = Valdi::Value(static_cast<double>(metrics.keyboardInset));
    (*map)[STRING_LITERAL("editingFieldBottom")] = Valdi::Value(static_cast<double>(metrics.editingFieldBottom));
    return Valdi::makeShared<ViewModel>(Valdi::Value(map));
}

// A screen of valdi_tsx_app as the root of an EngineSession (valdi_glass/host): the gallery, or
// another root component that takes the gallery's view model. `isCompact` decides the phone
// layout from the metrics; without one the width decides.
inline RootSpec appRootSpec(Valdi::StringBox componentPath,
                            std::string title,
                            Valdi::Function<bool(const SurfaceMetrics&)> isCompact = {}) {
    return RootSpec{
        std::move(componentPath),
        [title = std::move(title), isCompact = std::move(isCompact)](const SurfaceMetrics& metrics) {
            return makeGalleryRootViewModel({
                .title = title,
                .compact = isCompact ? isCompact(metrics) : isCompactWidth(metrics.widthPts),
                .safeArea = metrics.safeArea,
                .keyboardInset = metrics.keyboardInset,
                .editingFieldBottom = metrics.editingFieldBottom,
            });
        },
    };
}

inline RootSpec galleryRootSpec(std::string title,
                                Valdi::Function<bool(const SurfaceMetrics&)> isCompact = {}) {
    return appRootSpec(galleryRootComponentPath(), std::move(title), std::move(isCompact));
}

} // namespace valdi_glass::host
