#pragma once

#include "valdi_glass/retained_scene.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <functional>
#include <memory>
#include <string>

namespace valdi_glass {

// Cross-platform QuickJS host for running unmodified Valdi TSX bundles
// (build/valdi_gallery_jscore.js) on Android 10+, Linux, Windows, and macOS.
// Implements Contract A (IPlatformHost) & Contract B (ISceneSink) directly into GlassScene + TextAtlas.
class QuickJsGalleryHost {
public:
    struct Callbacks {
        std::function<void()> on_request_frame;
        std::function<void(const std::string& value, const std::string& content_type,
                           float x, float y, float w, float h)> on_focus_ime;
        std::function<void()> on_blur_ime;
    };

    explicit QuickJsGalleryHost(const std::string& js_bundle_source, Callbacks cb = {});
    ~QuickJsGalleryHost();

    QuickJsGalleryHost(const QuickJsGalleryHost&) = delete;
    QuickJsGalleryHost& operator=(const QuickJsGalleryHost&) = delete;

    bool is_valid() const;
    const std::string& last_error() const;

    void set_page(const std::string& page, bool dark);

    // Steps PresentationLayer springs + scroll physics and emits into `scene` / `atlas`.
    // Returns true if a new frame was emitted.
    bool step_and_emit(GlassScene& scene,
                       TextAtlas& atlas,
                       float width_pts,
                       float height_pts,
                       float scale,
                       float time_sec,
                       float dt_sec,
                       bool force_emit = false);

    // Retained Valdi path: JS runs ONLY when app state changes and captures into RetainedScene.
    // Returns: 0 = no emit (retained untouched!), 1 = emitted & JS idle, 2 = emitted & JS spring active.
    int step_and_capture(RetainedScene& retained,
                         TextAtlas& atlas,
                         float width_pts,
                         float height_pts,
                         float scale,
                         float time_sec,
                         float dt_sec,
                         Vec4 clear_color,
                         bool force_emit = false);

    // Sync C++ RetainedScene scroll offset into JS right before dispatching a tap.
    void sync_scroll_y(float scroll_y);

    // Input & IME events (Contract A -> L2 ValdiDesignSystemEngine)
    void pointer_down(float x_pts, float y_pts);
    void pointer_move(float x_pts, float y_pts);
    void pointer_up(float x_pts, float y_pts);
    void wheel(float x_pts, float y_pts, float delta_y);
    void on_marked_text(const std::string& text);
    void on_commit_text(const std::string& text);
    void on_edit_command(const std::string& cmd, const std::string& payload = "");

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

} // namespace valdi_glass
