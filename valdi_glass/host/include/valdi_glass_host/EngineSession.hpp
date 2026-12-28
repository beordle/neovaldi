#pragma once

#include "valdi_glass/device_tilt.hpp"
#include "valdi_glass/frame_plan.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"
#include "valdi_glass_host/IHostPlatform.hpp"
#include "valdi_glass_host/PointerTimeline.hpp"
#include "valdi_glass_host/RootSpec.hpp"
#include "valdi_glass_host/SurfaceMetrics.hpp"

#include "snap_drawing/cpp/Utils/Geometry.hpp"
#include "valdi/snap_drawing/Glass/SkipGlassSceneBuilder.hpp"
#include "valdi_core/cpp/Utils/Shared.hpp"
#include "valdi_core/cpp/Utils/Value.hpp"

#include <cstdint>
#include <memory>
#include <optional>
#include <string_view>
#include <thread>
#include <vector>

namespace Valdi {
class DispatchQueue;
class IDiskCache;
class IResourceLoader;
class IRuntimeListener;
class DeviceModule;
class Runtime;
class RuntimeManager;
class ViewManagerContext;
class ViewNodeTree;
} // namespace Valdi

namespace snap::drawing {
class FontManager;
class LayerRoot;
class Resources;
class SnapDrawingViewManager;
} // namespace snap::drawing

namespace valdi_glass::host {

enum class PointerAction { Down, Up, Move, Cancel };

// What one step of the session produced. The scene and the atlas are the session's and stay
// valid until its next step; a host presents them only when `changed` is set.
struct FrameResult {
    bool changed = false;
    const GlassScene* scene = nullptr;
    TextAtlas* atlas = nullptr;
    // How long the step and the scene build took, for a host's diagnostics.
    float buildMs = 0.0f;
};

// One running Valdi app drawn as a Glass scene: the runtime, its root component, the layer tree
// it renders into, and the scene built from that tree each frame. A host owns one, feeds it the
// surface's metrics and input, steps it once per frame and presents what comes back.
//
// Single-threaded by contract: the thread that creates a session is its engine thread, and every
// method, the destructor included, is called on it. Other threads reach the session only through
// the platform's main-thread dispatcher.
class EngineSession final {
public:
    // Boots the runtime and mounts `root`. Null when the platform's JavaScript engine is not
    // linked in.
    static std::unique_ptr<EngineSession> create(std::shared_ptr<IHostPlatform> platform,
                                                 RootSpec root,
                                                 const SurfaceMetrics& metrics);
    // Tears down in order; see teardown().
    ~EngineSession();

    EngineSession(const EngineSession&) = delete;
    EngineSession& operator=(const EngineSession&) = delete;

    // --- Surface --------------------------------------------------------------------------

    const SurfaceMetrics& metrics() const {
        return _metrics;
    }
    // The one way metrics reach the engine: the drawing resources, the layer root, the view
    // tree's viewport and layout, and the root component's view model when RootSpec makes a
    // different one from them. Also the way to have the view model made again after something
    // else it depends on changed.
    void apply(const SurfaceMetrics& metrics);
    // The keyboard covers `bottomPts` of the surface. Noted here and applied by the next
    // stepAndBuild(), which from then on also keeps SurfaceMetrics::editingFieldBottom at the
    // bottom of the field being edited as each frame lays it out. Safe to call from inside one
    // of the session's calls to the platform.
    void setKeyboardInset(float bottomPts);

    // Whether the system is set to show less motion, which the kit is told of. A host reports it
    // when it has a session and whenever the setting changes.
    void setReducedMotion(bool reduced);
    // Whether the system is set to dark, which the app reads through Valdi's own
    // `Device.observeDarkMode`. Reported as reduced motion is. Light until a host says otherwise.
    void setDarkMode(bool dark);

    // --- Native tree ------------------------------------------------------------------------
    // For a session whose root is native (RootSpec::native).

    // Applies a batch of edits (NativeTree.hpp) to the element tree. Returns whether the batch was
    // well formed; one that is not changes nothing.
    bool submitNativeEdits(const uint8_t* data, size_t size);
    // The size, in points, of a text laid out as a `label` with these attributes lays it out:
    // `maxWidthPts` wide at the most (infinite for one that never wraps) and `maxLines` lines at
    // the most, or 0 for any number. `font` is a font attribute, such as "system-bold 17".
    // `baselinePts` is given how far the first line's baseline lies below the top.
    struct TextSize {
        float widthPts = 0.0f;
        float heightPts = 0.0f;
        float baselinePts = 0.0f;
    };
    TextSize measureText(
        std::string_view text, std::string_view font, float maxWidthPts, int maxLines, float letterSpacingPts);

    // --- Pointer --------------------------------------------------------------------------
    // Positions are in points. `eventTimeMs` is the platform's stamp of the event on any
    // monotonic clock, or zero for "now".

    void pointer(PointerAction action, float xPts, float yPts, double eventTimeMs);
    // The same while two fingers are down, both of which are given: one of them moved, or the one
    // with this index came down or is about to lift. A gesture begins and ends with one finger, by
    // the call above.
    enum class PairAction : uint8_t { Added, Removed, Moved };
    struct PointerPair {
        float x0, y0, x1, y1;
    };
    void pointerPair(PairAction action, const PointerPair& pair, size_t index, double eventTimeMs);
    void wheel(float xPts, float yPts, float dxPts, float dyPts, double eventTimeMs);
    // Where the light the glass reflects comes from, as a fraction of the surface. Not a touch.
    void hover(float u, float v);
    // A pointer that can hover (a mouse, a pen, a hand ray) is at this point with no button
    // down. The layer under it that listens for hover (Valdi's `onHoverChange`) is told, the
    // platform is given the pointer's shape (IHostPlatform::setCursor), and the light follows. A
    // finger never hovers: a host does not call this for touch, so nothing stays hovered after
    // a tap.
    void pointerHover(float xPts, float yPts);
    // The hovering pointer left the surface, or stopped being one that hovers.
    void pointerLeft();

    // Which way gravity pulls, in the axes of the screen as it is shown (valdi_glass::DeviceTilt),
    // for the effects that go by how the device is held. A host reports it only while they ask
    // for it, so that the sensor costs nothing the rest of the time, and says when it stops.
    void gravity(float x, float y, float z);
    void gravityStopped();
    enum class GravityWanted : uint32_t {
        No = 0,
        Yes = 1,
        // Something that goes by it is being touched: the moment to ask the person for leave,
        // on a platform that wants it.
        YesAndTouched = 2,
    };
    GravityWanted wantsGravity() const;

    // --- Keyboard and focus -----------------------------------------------------------------
    // One focus for the whole session, over the accessibility tree: the element a key acts on,
    // the element a screen reader is on, and the text field being edited are the same element.

    // A key went down. Tab and Shift+Tab move focus through the focusable elements in reading
    // order and scroll the one reached into view; Enter and Space press the focused element,
    // as a tap in its middle would; Escape ends a text edit. Every other press, and Escape when
    // no text is edited, goes to the app (the kit's key observers). Returns whether the session
    // acted on the key itself, for a host whose platform would otherwise act on it too.
    bool key(const KeyEvent& event);
    // Moves focus to an element of the tree, as a screen reader or the platform's own focus
    // does. `showIndicator` draws the focus ring, as keyboard focus does. An element that
    // cannot be focused, or is not there, is ignored.
    void accessibilityFocus(int32_t nodeId, bool showIndicator);
    // Presses an element of the tree, as Enter does the focused one.
    void accessibilityActivate(int32_t nodeId);
    // The element that has focus, or -1.
    int32_t focusedNode() const {
        return _hasFocus ? _focusId : -1;
    }

    // --- Accessibility ----------------------------------------------------------------------

    // Whether the platform wants the tree kept up to date and to hear when it changed
    // (IHostPlatform::accessibilityChanged). Off until asked for: a platform with no
    // accessibility service connected pays nothing.
    void setAccessibilityObserved(bool observed);
    // The accessibility tree of what is on screen, in reading order. Brought up to date by the
    // steps while observed, and by the calls above that need it. The revision changes exactly
    // when the nodes do.
    const std::vector<AccessibilityNode>& accessibility() const {
        return _accessibility;
    }
    uint32_t accessibilityRevision() const {
        return _accessibilityRevision;
    }

    // --- Text input: what the platform's input method reports back -------------------------

    // What the input method holds now. An empty composing range means nothing is being composed.
    void textInputUpdate(std::string_view utf8Text, TextRange selection, TextRange composing);
    // The return key. Returns whether it also types a newline: the input method then adds one to
    // the text it holds and reports that, as it does anything typed.
    bool textInputCommit();
    void textInputCancel();
    // Selection geometry of the focused text field in root points, for native selection handles and edit menus.
    struct TextSelectionGeometry {
        bool active = false;
        bool hasSelection = false;
        snap::drawing::Rect fieldFrame = snap::drawing::Rect::makeEmpty();
        snap::drawing::Rect anchorRect = snap::drawing::Rect::makeEmpty();
        snap::drawing::Point startHandle = snap::drawing::Point::makeEmpty();
        snap::drawing::Point endHandle = snap::drawing::Point::makeEmpty();
        TextRange selection{0, 0};
    };

    // The focused field's frame in points; empty when no field is focused.
    snap::drawing::Rect textInputFieldFrame() const;
    // Selection rects and handle anchors of the focused field in root points.
    TextSelectionGeometry textInputSelectionGeometry() const;
    // The text offset of the focused field nearest to a point of the surface.
    int32_t textInputOffsetAt(float xPts, float yPts) const;
    // Where the caret goes from a text offset by the lines the focused field shows, which the
    // input method does not know: see TextInputSession::getOffsetAfterMotion.
    int32_t textInputOffsetAfter(int32_t offset, snap::drawing::TextCaretMotion motion) const;
    // Scrolls the text of the focused field, as a wheel over it does. Returns whether it moved.
    bool textInputScroll(float deltaXPts, float deltaYPts);

    // --- Frames ---------------------------------------------------------------------------

    // Runs what is queued, steps the layer tree to the platform's clock and builds the scene if
    // anything may have changed. `changed` is set only when the scene differs from the one last
    // handed out, or glyphs still need uploading.
    FrameResult stepAndBuild();
    // True when the session still has pending dirty state, layout, or active animations that
    // require another VSync tick. Hosts can pause their VSync loop when this is false and
    // resume when input arrives or the main-thread dispatcher receives new work.
    bool needsFrame() const;
    // The steps that render the current scene. The list lasts until the next call.
    const std::vector<FramePlanStep>& planFrame(const FramePlanInputs& inputs);
    // The host lost what it was last given (a lost GPU device): the next step hands the scene
    // out again and both atlases whole.
    void invalidatePresentation();
    // Something else drew another picture into an external texture: the scene that shows it is handed
    // out again as it is.
    void externalPictureChanged();

    const GlassScene& scene() const {
        return _scene;
    }
    TextAtlas& atlas() {
        return _atlas;
    }

    // Stops listening, runs what is queued, destroys the layer root, tears the runtime down and
    // shuts the platform's queue, in that order. After it every method does nothing. The
    // destructor calls it.
    void teardown();

private:
    struct Link;
    class LoggerAdapter;
    class LayerListener;
    class RuntimeListener;
    class TextInputAdapter;
    class EmojiAdapter;
    class HostBridge;

    EngineSession(std::shared_ptr<IHostPlatform> platform, RootSpec root, const SurfaceMetrics& metrics);

    bool boot();
    void registerImageLoading(const Valdi::Ref<Valdi::IDiskCache>& sessionFiles);
    void assertEngineThread() const;
    void drain();
    void markDirty();
    void wantFrame();
    void ensureRootLayerAttached();
    void layoutTree();
    void syncDeviceModule();
    void mountRoot();
    bool syncRootViewModel();
    void relayoutForDensity();
    void placeViewsOnPixelGrid();
    void syncKeyboardMetrics();
    void onContextRendered();
    void onContextLayoutBecameDirty();
    void onNeedsProcessFrame();

    void updateCursor();
    void refreshAccessibility();
    bool focusIsReached();
    void reportNamelessControls();
    void syncAccessibility();
    void setFocus(int32_t nodeId, bool showIndicator);
    void clearFocus();
    void applyFocusRequest();
    void syncFocusIndicator();
    void reportAtlasShortfall();
    void rememberFocus();
    bool refocusAfterRebuild();
    void tapNode(int32_t nodeId);
    void onTextInputBegan();
    void onPointerDown(float xPts, float yPts);

    std::shared_ptr<IHostPlatform> _platform;
    RootSpec _root;
    SurfaceMetrics _metrics;
    // A keyboard inset reported since the last step, which the next one applies.
    std::optional<float> _pendingKeyboardInset;
    std::thread::id _engineThread;
    // What listeners and queued tasks hold instead of the session; cleared on teardown.
    std::shared_ptr<Link> _link;

    TextAtlas _atlas;
    // The pictures the platform has drawn of emoji clusters. Shared with the font manager, which
    // text layouts reach it through, and the scene builder; `_emojiAdapter` is how it reaches
    // the platform, until teardown.
    std::shared_ptr<EmojiSprites> _emojiSprites;
    std::unique_ptr<EmojiAdapter> _emojiAdapter;
    GlassScene _scene;
    FramePlanner _framePlanner;
    snap::drawing::SkipGlassSceneBuilder _sceneBuilder;

    Valdi::Ref<LoggerAdapter> _logger;
    Valdi::Ref<Valdi::IMainThreadDispatcher> _dispatcher;
    Valdi::Shared<Valdi::IResourceLoader> _resourceLoader;
    // Where images are decoded.
    Valdi::Ref<Valdi::DispatchQueue> _imageQueue;
    Valdi::Ref<snap::drawing::FontManager> _fontManager;
    Valdi::Ref<snap::drawing::Resources> _resources;
    Valdi::Ref<snap::drawing::SnapDrawingViewManager> _viewManager;
    Valdi::Ref<snap::drawing::LayerRoot> _layerRoot;
    std::unique_ptr<LayerListener> _layerListener;
    Valdi::Ref<TextInputAdapter> _textInput;

    Valdi::Ref<Valdi::RuntimeManager> _runtimeManager;
    Valdi::Ref<Valdi::ViewManagerContext> _viewManagerContext;
    Valdi::Ref<Valdi::Runtime> _runtime;
    std::shared_ptr<Valdi::IRuntimeListener> _runtimeListener;
    Valdi::Ref<Valdi::ViewNodeTree> _viewNodeTree;
    // The value of the view model the root component was last given.
    Valdi::Value _rootViewModel;

    // The kit's side of the input model: who in the app listens for keys and for the focus ring.
    Valdi::Ref<HostBridge> _hostBridge;
    // The element the app asked focus to be moved to, until the next step or key moves it.
    std::optional<int32_t> _focusRequest;
    // Whether the person last used a key, not the pointer: a focus the app moves then shows.
    bool _keysInUse = false;
    Valdi::Ref<Valdi::DeviceModule> _deviceModule;

    // Where the hovering pointer is, while there is one.
    std::optional<snap::drawing::Point> _hoverPoint;
    CursorShape _cursor = CursorShape::Default;
    valdi_glass::DeviceTilt _deviceTilt;

    std::vector<AccessibilityNode> _accessibility;
    uint32_t _accessibilityRevision = 0;
    bool _accessibilityObserved = false;
    // The app rendered, the tree was laid out or the scene changed since the tree was last walked.
    bool _accessibilityStale = true;
    double _accessibilityWalkedAt = -1.0;
    // When the scene last changed with a scroll moving in it.
    double _scrollMovedAt = -1.0;
    // The controls already logged as having no name.
    std::vector<int32_t> _namelessReported;

    int32_t _focusId = 0;
    bool _hasFocus = false;
    // Whether the focus is shown: it is when a key or a screen reader put it there, not when a
    // press of the pointer did.
    bool _focusIndicated = false;
    FocusIndicator _focusIndicator;
    // The focused element as the tree last described it, by which it is found again when the
    // app builds it anew: a control that is rendered again under another key is another element.
    AccessibilityNode _focusMemory;
    bool _hasFocusMemory = false;

    PointerTimeline _pointerTimeline;
    float _lightU = 0.28f;
    float _lightV = 0.22f;
    bool _treeDirty = true;
    bool _frameDirty = true;
    bool _rootAttached = false;
    bool _tornDown = false;
    // Hash of the scene last handed out, to tell a step that changed nothing. Empty until a
    // scene has been handed out, and again once the host asks to be given it anew.
    std::optional<uint64_t> _presentedSceneHash;
    bool _atlasShortfallReported = false;
};

} // namespace valdi_glass::host
