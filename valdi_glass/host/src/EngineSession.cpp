#include "valdi_glass_host/EngineSession.hpp"

#include "valdi/jsbridge/JavaScriptBridge.hpp"
#include "valdi/runtime/Context/ViewManagerContext.hpp"
#include "valdi/runtime/Context/ViewNodeTree.hpp"
#include "valdi/runtime/IRuntimeListener.hpp"
#include "valdi/runtime/Interfaces/IDiskCache.hpp"
#include "valdi/runtime/Interfaces/IResourceLoader.hpp"
#include "valdi/runtime/Resources/ZStdUtils.hpp"
#include "valdi/runtime/Runtime.hpp"
#include "valdi/runtime/RuntimeManager.hpp"
#include "valdi_core/cpp/Resources/StaticResourceRegistry.hpp"
#include "valdi_core/cpp/Utils/FlatMap.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"

#include "snap_drawing/cpp/Layers/Interfaces/ITextInputHost.hpp"
#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Resources.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Touches/TouchEvent.hpp"
#include "valdi/snap_drawing/SnapDrawingViewManager.hpp"
#include "valdi/snap_drawing/Utils/ValdiUtils.hpp"

#include <cassert>
#include <chrono>

namespace valdi_glass::host {

namespace {

// The modules the build embedded in the binary.
class StaticModuleResourceLoader final : public Valdi::IResourceLoader {
public:
    StaticModuleResourceLoader() {
        for (const auto& res : Valdi::StaticResourceRegistry::sharedInstance().getResources()) {
            auto key = Valdi::StringCache::getGlobal().makeString(std::string_view(res.path));
            _resources.try_emplace(key, res);
        }
    }

    size_t size() const {
        return _resources.size();
    }

    Valdi::Result<Valdi::BytesView> loadModuleContent(const Valdi::StringBox& module) override {
        auto it = _resources.find(module);
        if (it == _resources.end()) {
            return Valdi::Error("Module not found in StaticResourceRegistry");
        }
        const auto& res = it->second;
        if (res.requiresDecompression) {
            auto dec = Valdi::ZStdUtils::decompress(res.bytes, res.length);
            if (!dec) {
                return dec.moveError();
            }
            return dec.value()->toBytesView();
        }
        return Valdi::BytesView(nullptr, res.bytes, res.length);
    }

    Valdi::StringBox resolveLocalAssetURL(const Valdi::StringBox&, const Valdi::StringBox&) override {
        return Valdi::StringBox();
    }

private:
    Valdi::FlatMap<Valdi::StringBox, Valdi::StaticResourceRegistry::Resource> _resources;
};

snap::drawing::TouchEvent makeTouchEvent(snap::drawing::TouchEventType type,
                                         float x,
                                         float y,
                                         float dx,
                                         float dy,
                                         snap::drawing::TimePoint time) {
    const auto location = snap::drawing::Point::make(x, y);
    snap::drawing::TouchEvent::PointerLocations pointers;
    pointers.emplace_back(location);
    return snap::drawing::TouchEvent(type,
                                     location,
                                     location,
                                     snap::drawing::Vector::make(dx, dy),
                                     1,
                                     0,
                                     pointers,
                                     time,
                                     snap::drawing::Duration(0.0),
                                     nullptr);
}

} // namespace

// Listeners and queued tasks can outlive the session (the runtime holds its listener, a queue
// holds its tasks), so they hold this instead of the session. Read and cleared on the engine
// thread only.
struct EngineSession::Link {
    EngineSession* session = nullptr;
};

// The runtime's and the drawing library's log, sent to the platform. It keeps the platform
// alive, as the runtime's threads may log after the session is gone.
class EngineSession::LoggerAdapter final : public Valdi::ILogger {
public:
    explicit LoggerAdapter(std::shared_ptr<IHostPlatform> platform) : _platform(std::move(platform)) {}

    bool isEnabledForType(Valdi::LogType type) override {
        return _platform->isLogEnabled(type);
    }
    void log(Valdi::LogType type, std::string message) override {
        _platform->log(type, message);
    }

private:
    std::shared_ptr<IHostPlatform> _platform;
};

class EngineSession::LayerListener final : public snap::drawing::LayerRootListener {
public:
    explicit LayerListener(std::shared_ptr<Link> link) : _link(std::move(link)) {}

    void onNeedsProcessFrame(snap::drawing::LayerRoot&) override {
        if (auto* session = _link->session) {
            session->onNeedsProcessFrame();
        }
    }
    void onDidDraw(snap::drawing::LayerRoot&,
                   const Valdi::Ref<snap::drawing::DisplayList>&,
                   const snap::drawing::CompositorPlaneList*) override {}

private:
    std::shared_ptr<Link> _link;
};

class EngineSession::RuntimeListener final : public Valdi::IRuntimeListener {
public:
    explicit RuntimeListener(std::shared_ptr<Link> link) : _link(std::move(link)) {}

    void onContextCreated(Valdi::Runtime&, const Valdi::SharedContext&) override {}
    void onContextDestroyed(Valdi::Runtime&, Valdi::Context&) override {}
    void onAllContextsDestroyed(Valdi::Runtime&) override {}
    void onContextRendered(Valdi::Runtime&, const Valdi::SharedContext&) override {
        if (auto* session = _link->session) {
            session->onContextRendered();
        }
    }
    void onContextLayoutBecameDirty(Valdi::Runtime&, const Valdi::SharedContext&) override {
        if (auto* session = _link->session) {
            session->onContextLayoutBecameDirty();
        }
    }

private:
    std::shared_ptr<Link> _link;
};

// Gives the focused field the platform's input method. One field edits at a time.
class EngineSession::TextInputAdapter final : public snap::drawing::ITextInputHost {
public:
    explicit TextInputAdapter(IHostPlatform* platform) : _platform(platform) {}

    void beginTextInput(const Valdi::Ref<snap::drawing::TextInputSession>& session) override {
        if (_session != nullptr && _session != session) {
            auto previous = std::move(_session);
            previous->cancel();
        }
        _session = session;
        if (_platform != nullptr) {
            const auto selection = session->getInitialSelection();
            _platform->beginTextInput(
                session->getInitialText(), {selection.start, selection.end}, session->isSecure());
        }
    }

    void endTextInput(const Valdi::Ref<snap::drawing::TextInputSession>& session) override {
        if (_session != session) {
            return;
        }
        _session = nullptr;
        if (_platform != nullptr) {
            _platform->endTextInput();
        }
    }

    void setSelection(const Valdi::Ref<snap::drawing::TextInputSession>& session,
                      snap::drawing::TextInputRange selection) override {
        if (_session == session && _platform != nullptr) {
            _platform->setTextInputSelection({selection.start, selection.end});
        }
    }

    void setText(const Valdi::Ref<snap::drawing::TextInputSession>& session,
                 const Valdi::StringBox& text,
                 snap::drawing::TextInputRange selection) override {
        if (_session == session && _platform != nullptr) {
            _platform->setTextInputText(text, {selection.start, selection.end});
        }
    }

    const Valdi::Ref<snap::drawing::TextInputSession>& session() const {
        return _session;
    }

    // The engine is going away: the platform's input method is dismissed, and the field, which
    // goes with the tree, is not told.
    void detach() {
        if (_session != nullptr && _platform != nullptr) {
            _platform->endTextInput();
        }
        _session = nullptr;
        _platform = nullptr;
    }

private:
    IHostPlatform* _platform;
    Valdi::Ref<snap::drawing::TextInputSession> _session;
};

std::unique_ptr<EngineSession> EngineSession::create(std::shared_ptr<IHostPlatform> platform,
                                                     RootSpec root,
                                                     const SurfaceMetrics& metrics) {
    std::unique_ptr<EngineSession> session(new EngineSession(std::move(platform), std::move(root), metrics));
    if (!session->boot()) {
        return nullptr;
    }
    return session;
}

EngineSession::EngineSession(std::shared_ptr<IHostPlatform> platform, RootSpec root, const SurfaceMetrics& metrics)
    : _platform(std::move(platform)),
      _root(std::move(root)),
      _metrics(metrics.sanitized()),
      _engineThread(std::this_thread::get_id()),
      _link(std::make_shared<Link>()) {
    _link->session = this;
}

EngineSession::~EngineSession() {
    teardown();
}

void EngineSession::assertEngineThread() const {
    assert(std::this_thread::get_id() == _engineThread);
}

bool EngineSession::boot() {
    _logger = Valdi::makeShared<LoggerAdapter>(_platform);
    _dispatcher = _platform->mainThreadDispatcher();

    auto resourceLoader = Valdi::makeShared<StaticModuleResourceLoader>();
    _platform->log(Valdi::LogTypeInfo,
                   "Registered " + std::to_string(resourceLoader->size()) + " embedded .valdimodule resources");
    _resourceLoader = resourceLoader;

    auto* jsBridge = Valdi::JavaScriptBridge::get(_platform->javaScriptEngine());
    if (jsBridge == nullptr) {
        _platform->log(Valdi::LogTypeError, "The platform's JavaScript engine is not linked in");
        return false;
    }

    _fontManager = Valdi::makeShared<snap::drawing::FontManager>(*_logger, /*enableTextShaperCache=*/true);
    _fontManager->load();
    _resources = Valdi::makeShared<snap::drawing::Resources>(_fontManager, _metrics.density, *_logger);
    _viewManager =
        Valdi::makeShared<snap::drawing::SnapDrawingViewManager>(_resources, _platform->platformType());
    _layerRoot = snap::drawing::makeLayer<snap::drawing::LayerRoot>(_resources);
    _layerListener = std::make_unique<LayerListener>(_link);
    _layerRoot->setListener(_layerListener.get());
    _textInput = Valdi::makeShared<TextInputAdapter>(_platform.get());
    _layerRoot->setTextInputHost(_textInput);
    _layerRoot->setSize(snap::drawing::Size::make(_metrics.widthPts, _metrics.heightPts), _metrics.density);

    _runtimeListener = std::make_shared<RuntimeListener>(_link);

    _runtimeManager = Valdi::makeShared<Valdi::RuntimeManager>(_dispatcher,
                                                               jsBridge,
                                                               nullptr,
                                                               nullptr,
                                                               nullptr,
                                                               _viewManager->getPlatformType(),
                                                               Valdi::ThreadQoSClassMax,
                                                               Valdi::Ref<Valdi::ILogger>(_logger),
                                                               /* enableDebuggerService */ false,
                                                               /* disableHotReloader */ true,
                                                               /* isStandalone */ true,
                                                               std::nullopt);
    _runtimeManager->postInit();

    _viewManagerContext = _runtimeManager->createViewManagerContext(*_viewManager, false);
    // TODO(PLAN.md B8 H2): the runtime keeps the density it is created with; apply() does not
    // update it when the surface's density changes.
    _runtime = _runtimeManager->createRuntime(_resourceLoader, static_cast<double>(_metrics.density));
    _runtime->setListener(_runtimeListener);
    if (_runtime->getJavaScriptRuntime() != nullptr) {
        _runtime->getJavaScriptRuntime()->setDefaultViewManagerContext(_viewManagerContext);
    }
    _runtimeManager->applicationDidResume();
    mountRoot();
    return true;
}

void EngineSession::teardown() {
    if (_tornDown) {
        return;
    }
    assertEngineThread();
    _tornDown = true;

    // Stop listening: nothing the runtime or a queued task does from here on reaches the session.
    _link->session = nullptr;
    if (_runtime != nullptr) {
        _runtime->setListener(nullptr);
    }
    if (_layerRoot != nullptr) {
        _layerRoot->setListener(nullptr);
    }
    if (_textInput != nullptr) {
        _textInput->detach();
    }

    // Run what is already queued while everything it may touch is still alive.
    drain();

    if (_layerRoot != nullptr) {
        _layerRoot->destroy();
    }
    if (_runtimeManager != nullptr) {
        _runtimeManager->fullTeardown();
    }
    _platform->shutdownDispatcher();

    _viewNodeTree = nullptr;
    _runtime = nullptr;
    _runtimeListener = nullptr;
    _viewManagerContext = nullptr;
    _runtimeManager = nullptr;
    _layerRoot = nullptr;
    _layerListener = nullptr;
    _textInput = nullptr;
    _viewManager = nullptr;
    _resources = nullptr;
    _fontManager = nullptr;
    _resourceLoader = nullptr;
    _dispatcher = nullptr;
}

void EngineSession::drain() {
    for (int round = 0; round < 24; ++round) {
        if (_platform->drain() == 0) {
            break;
        }
    }
}

void EngineSession::markDirty() {
    _treeDirty = true;
    _frameDirty = true;
}

void EngineSession::ensureRootLayerAttached() {
    if (_viewNodeTree == nullptr || _layerRoot == nullptr) {
        return;
    }
    auto rootView = _viewNodeTree->getRootView();
    auto rootLayer = snap::drawing::valdiViewToLayer(rootView);
    if (rootLayer != nullptr && _layerRoot->getContentLayer() != rootLayer) {
        _layerRoot->setContentLayer(rootLayer, snap::drawing::ContentLayerSizingModeMatchSize);
        _layerRoot->setSize(snap::drawing::Size::make(_metrics.widthPts, _metrics.heightPts), _metrics.density);
        _rootAttached = true;
        _frameDirty = true;
    }
}

void EngineSession::layoutTree() {
    _viewNodeTree->setViewport(Valdi::Frame(0.0f, 0.0f, _metrics.widthPts, _metrics.heightPts));
    _viewNodeTree->setLayoutSpecs(Valdi::Size(_metrics.widthPts, _metrics.heightPts), Valdi::LayoutDirectionLTR);
}

void EngineSession::mountRoot() {
    _rootAttached = false;
    if (_viewNodeTree != nullptr && _layerRoot != nullptr) {
        _layerRoot->setContentLayer(nullptr, snap::drawing::ContentLayerSizingModeMatchSize);
    }
    auto viewModel = _root.makeViewModel(_metrics);
    _rootViewModel = viewModel != nullptr ? viewModel->toValue() : Valdi::Value();
    _viewNodeTree = _runtime->createViewNodeTreeAndContext(_viewManagerContext, _root.componentPath, viewModel);
    _viewNodeTree->setRootViewWithDefaultViewClass();
    layoutTree();
    drain();
    layoutTree();
    ensureRootLayerAttached();
    markDirty();
}

// Gives the root component the view model of the metrics in force, if it is not the one it has.
bool EngineSession::syncRootViewModel() {
    if (_viewNodeTree == nullptr || _viewNodeTree->getContext() == nullptr) {
        mountRoot();
        return true;
    }
    auto viewModel = _root.makeViewModel(_metrics);
    auto value = viewModel != nullptr ? viewModel->toValue() : Valdi::Value();
    if (value == _rootViewModel) {
        return false;
    }
    _rootViewModel = std::move(value);
    _viewNodeTree->getContext()->setViewModel(viewModel);
    drain();
    markDirty();
    return true;
}

void EngineSession::apply(const SurfaceMetrics& metrics) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    const SurfaceMetrics next = metrics.sanitized();
    const bool surfaceChanged = !next.sameSurface(_metrics);
    _metrics = next;

    if (surfaceChanged) {
        _resources->setDisplayScale(_metrics.density);
        _layerRoot->setSize(snap::drawing::Size::make(_metrics.widthPts, _metrics.heightPts), _metrics.density);
    }
    const bool hadRoot = _viewNodeTree != nullptr && _viewNodeTree->getContext() != nullptr;
    syncRootViewModel();
    if (!hadRoot) {
        // Mounting laid the tree out already.
        return;
    }
    if (surfaceChanged) {
        layoutTree();
        drain();
        ensureRootLayerAttached();
        markDirty();
    }
}

void EngineSession::setKeyboardInset(float bottomPts) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    SurfaceMetrics next = _metrics;
    next.keyboardInset = std::max(0.0f, bottomPts);
    // The field is read when the keyboard is reported, which is after it took focus.
    const auto& editing = _textInput->session();
    next.editingFieldBottom =
        next.keyboardInset > 0.0f && editing != nullptr ? editing->getFieldLayoutFrame().bottom : 0.0f;
    apply(next);
}

void EngineSession::pointer(PointerAction action, float xPts, float yPts, double eventTimeMs) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    _frameDirty = true;
    ensureRootLayerAttached();

    const bool startsGesture = action == PointerAction::Down;
    const auto wallNow = _platform->now();
    auto touchNow = wallNow;
    if (eventTimeMs > 0.0) {
        touchNow = snap::drawing::TimePoint::fromSeconds(
            _pointerTimeline.engineSeconds(wallNow.getTime(), eventTimeMs, startsGesture));
    }

    if (action == PointerAction::Cancel) {
        _layerRoot->getTouchDispatcher().cancelAllGestures();
        drain();
        return;
    }

    auto type = snap::drawing::TouchEventTypeMoved;
    if (action == PointerAction::Down) {
        type = snap::drawing::TouchEventTypeDown;
    } else if (action == PointerAction::Up) {
        type = snap::drawing::TouchEventTypeUp;
    }
    const auto delta = _pointerTimeline.advance(xPts, yPts, startsGesture);
    const auto event =
        makeTouchEvent(type, xPts, yPts, delta.dx, delta.dy, _layerRoot->resolveTouchTime(touchNow));
    _layerRoot->dispatchTouchEvent(event);
    drain();
}

void EngineSession::wheel(float xPts, float yPts, float dxPts, float dyPts, double eventTimeMs) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    ensureRootLayerAttached();

    const auto wallNow = _platform->now();
    auto touchNow = wallNow;
    if (eventTimeMs > 0.0) {
        touchNow = snap::drawing::TimePoint::fromSeconds(
            _pointerTimeline.engineSeconds(wallNow.getTime(), eventTimeMs, /*startsGesture=*/false));
    }
    const auto event = makeTouchEvent(
        snap::drawing::TouchEventTypeWheel, xPts, yPts, dxPts, dyPts, _layerRoot->resolveTouchTime(touchNow));
    _layerRoot->dispatchTouchEvent(event);
    drain();
    _frameDirty = true;
}

void EngineSession::hover(float u, float v) {
    assertEngineThread();
    _lightU = u;
    _lightV = v;
    _frameDirty = true;
}

void EngineSession::textInputUpdate(std::string_view utf8Text, TextRange selection, TextRange composing) {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    if (auto session = _textInput->session(); session != nullptr) {
        session->update(Valdi::StringCache::getGlobal().makeString(utf8Text),
                        snap::drawing::TextInputRange{selection.start, selection.end},
                        snap::drawing::TextInputRange{composing.start, composing.end});
    }
    drain();
    _frameDirty = true;
}

void EngineSession::textInputCommit() {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    if (auto session = _textInput->session(); session != nullptr) {
        session->commit();
    }
    drain();
    _frameDirty = true;
}

void EngineSession::textInputCancel() {
    assertEngineThread();
    if (_tornDown) {
        return;
    }
    if (auto session = _textInput->session(); session != nullptr) {
        session->cancel();
    }
    drain();
    _frameDirty = true;
}

snap::drawing::Rect EngineSession::textInputFieldFrame() const {
    assertEngineThread();
    if (_tornDown || _textInput->session() == nullptr) {
        return snap::drawing::Rect::makeEmpty();
    }
    return _textInput->session()->getFieldFrame();
}

int32_t EngineSession::textInputOffsetAt(float xPts, float yPts) const {
    assertEngineThread();
    if (_tornDown || _textInput->session() == nullptr) {
        return 0;
    }
    return _textInput->session()->getOffsetAtPoint(snap::drawing::Point::make(xPts, yPts));
}

FrameResult EngineSession::stepAndBuild() {
    assertEngineThread();
    FrameResult result{false, &_scene, &_atlas, 0.0f};
    if (_tornDown) {
        return result;
    }

    const auto t0 = std::chrono::steady_clock::now();
    drain();
    ensureRootLayerAttached();
    if (!_rootAttached && _viewNodeTree != nullptr) {
        layoutTree();
        ensureRootLayerAttached();
    }

    const bool animationPending = _layerRoot->needsProcessFrame();
    if (!_frameDirty && !_treeDirty && !animationPending) {
        return result;
    }
    _frameDirty = false;
    _treeDirty = false;

    _layerRoot->stepFrameDirect(_platform->now());
    drain();
    if (_layerRoot->needsProcessFrame()) {
        _frameDirty = true;
    }

    _atlas.begin_frame();
    _sceneBuilder.setPointerNormalized(_lightU, _lightV);
    _sceneBuilder.buildScene(
        *_layerRoot, _scene, _atlas, _metrics.widthPts, _metrics.heightPts, _metrics.density);

    // Many steps change nothing on screen: a finger resting on the glass, a gesture still being
    // recognised, a state change that renders the same tree. A host presents only a scene that
    // differs from the one it was last given, or whose glyphs still need uploading.
    const uint64_t sceneHash = _scene.content_hash();
    const bool atlasChanged = _atlas.is_dirty() || _atlas.is_color_dirty();
    if (_presentedSceneHash == sceneHash && !atlasChanged) {
        return result;
    }
    _presentedSceneHash = sceneHash;

    result.changed = true;
    result.buildMs = static_cast<float>(
        std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
    return result;
}

const std::vector<FramePlanStep>& EngineSession::planFrame(const FramePlanInputs& inputs) {
    assertEngineThread();
    return _framePlanner.plan(_scene, inputs);
}

void EngineSession::invalidatePresentation() {
    assertEngineThread();
    _presentedSceneHash.reset();
    _atlas.mark_all_dirty();
    _frameDirty = true;
}

void EngineSession::onContextRendered() {
    markDirty();
    _platform->requestFrame();
}

// Runs inside the runtime's callback, as the Web host always did. The callback comes from within
// the tree's view transaction (ViewNodeTree::runUpdates, before it ends the transaction), so
// laying out here puts the frames into the transaction that created the views. The Android host
// defers this to its queue instead; unifying the two is PLAN.md B8 H2 and needs a frame-by-frame
// comparison, which settled screenshots are not.
void EngineSession::onContextLayoutBecameDirty() {
    if (_viewNodeTree != nullptr) {
        _viewNodeTree->setLayoutSpecs(
            Valdi::Size(_metrics.widthPts, _metrics.heightPts), Valdi::LayoutDirectionLTR);
        ensureRootLayerAttached();
        markDirty();
        _platform->requestFrame();
    }
}

void EngineSession::onNeedsProcessFrame() {
    _frameDirty = true;
    _platform->requestFrame();
}

} // namespace valdi_glass::host
