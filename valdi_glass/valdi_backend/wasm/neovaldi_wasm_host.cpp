// NeoValdi 1:1 Isomorphic WebAssembly Host:
//   TahoeGlassApp.tsx -> .valdimodule (StaticResourceRegistry)
//     -> Official Valdi::RuntimeManager + QuickJS VM + Official C++ Yoga (with TextLayerClass::onMeasure!)
//     -> Zero-Skia skip_drawing (SnapDrawingViewManager + LayerRoot + TouchDispatcher + IOSScroller + 6 Optical Layers)
//     -> SkipGlassSceneBuilder::buildScene() (Direct GPU primitives + coalesce_disjoint_batches())
//     -> Zero-Copy Wasm Linear Memory -> WebGPU RHI (rhi_webgpu.mjs + shaders/valdi_glass.wgsl)!

#include "valdi/jsbridge/JavaScriptBridge.hpp"
#include "valdi/runtime/Context/ViewManagerContext.hpp"
#include "valdi/runtime/Context/ViewNodeTree.hpp"
#include "valdi/runtime/IRuntimeListener.hpp"
#include "valdi/runtime/Interfaces/IDiskCache.hpp"
#include "valdi/runtime/Interfaces/IResourceLoader.hpp"
#include "valdi/runtime/Resources/ZStdUtils.hpp"
#include "valdi/runtime/Runtime.hpp"
#include "valdi/runtime/RuntimeManager.hpp"
#include "valdi_core/cpp/Interfaces/IMainThreadDispatcher.hpp"
#include "valdi_core/cpp/Resources/StaticResourceRegistry.hpp"
#include "valdi_core/cpp/Threading/TaskQueue.hpp"
#include "valdi_core/cpp/Threading/ThreadedDispatchQueue.hpp"
#include "valdi_core/cpp/Utils/FlatMap.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Resources.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Touches/TouchEvent.hpp"
#include "valdi/snap_drawing/Glass/SkipGlassSceneBuilder.hpp"
#include "valdi/snap_drawing/SnapDrawingViewManager.hpp"
#include "valdi/snap_drawing/Utils/ValdiUtils.hpp"

#include "valdi_glass/scene.hpp"
#include "valdi_glass_host/GalleryRoot.hpp"
#include "snap_drawing/cpp/Layers/Interfaces/ITextInputHost.hpp"
#include "valdi_glass/text_atlas.hpp"

#ifdef __EMSCRIPTEN__
#include <cstddef>
#include <emscripten/emscripten.h>
#else
#define EMSCRIPTEN_KEEPALIVE
#endif

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <memory>
#include <optional>
#include <string>
#include <vector>

extern "C" void skip_register_memory_font(const uint8_t* bytes,
                                          size_t length,
                                          int ttcIndex,
                                          const char* canonicalName);

namespace {

using namespace valdi_glass;

class WasmValdiLogger final : public Valdi::ILogger {
public:
    bool isEnabledForType(Valdi::LogType type) override {
        return type >= Valdi::LogTypeInfo;
    }
    void log(Valdi::LogType type, std::string message) override {
        if (type == Valdi::LogTypeError) {
            std::fprintf(stderr, "[NeoValdi Wasm ERROR] %s\n", message.c_str());
        } else {
            std::printf("[NeoValdi Wasm] %s\n", message.c_str());
        }
    }
};

static WasmValdiLogger g_wasm_logger;

class WasmMainQueue final : public Valdi::TaskQueue {
public:
    class Dispatcher final : public Valdi::IMainThreadDispatcher {
    public:
        explicit Dispatcher(Valdi::Weak<WasmMainQueue> q) : q_(std::move(q)) {}
        void dispatch(Valdi::DispatchFunction* fn, bool sync) override {
            auto q = q_.lock();
            if (q != nullptr && !q->isDisposed()) {
                if (sync) {
                    (*fn)();
                } else {
                    q->enqueue(std::move(*fn));
                }
            }
            delete fn;
        }

    private:
        Valdi::Weak<WasmMainQueue> q_;
    };

    Valdi::Ref<Valdi::IMainThreadDispatcher> createDispatcher() {
        return Valdi::makeShared<Dispatcher>(Valdi::weakRef(this));
    }
};

class StaticModuleResourceLoader final : public Valdi::IResourceLoader {
public:
    StaticModuleResourceLoader() {
        for (const auto& res : Valdi::StaticResourceRegistry::sharedInstance().getResources()) {
            auto key = Valdi::StringCache::getGlobal().makeString(std::string_view(res.path));
            resources_.try_emplace(key, res);
        }
        std::printf("[NeoValdi Wasm] Registered %zu embedded .valdimodule resources\n", resources_.size());
    }

    Valdi::Result<Valdi::BytesView> loadModuleContent(const Valdi::StringBox& module) override {
        auto it = resources_.find(module);
        if (it == resources_.end()) {
            return Valdi::Error("Module not found in StaticResourceRegistry");
        }
        const auto& res = it->second;
        if (res.requiresDecompression) {
            auto dec = Valdi::ZStdUtils::decompress(res.bytes, res.length);
            if (!dec) return dec.moveError();
            return dec.value()->toBytesView();
        }
        return Valdi::BytesView(nullptr, res.bytes, res.length);
    }

    Valdi::StringBox resolveLocalAssetURL(const Valdi::StringBox&, const Valdi::StringBox&) override {
        return Valdi::StringBox();
    }

private:
    Valdi::FlatMap<Valdi::StringBox, Valdi::StaticResourceRegistry::Resource> resources_;
};

// Packed 16-byte batch descriptor exported directly to JS TypedArray (Uint32Array):
struct WasmBatchDesc {
    uint32_t kind;   // BatchKind (0..8)
    uint32_t offset;
    uint32_t count;
    uint32_t layer;  // CompositorLayer (0..3)
};

// Flat 44-word (176-byte) header read directly via Uint32Array / Float32Array in JS:
struct alignas(8) WasmSceneHeader {
    float viewport_w;           // [0]
    float viewport_h;           // [1]
    float scale_factor;         // [2]
    float pointer_x;            // [3]
    float pointer_y;            // [4]
    float clear_r;              // [5]
    float clear_g;              // [6]
    float clear_b;              // [7]
    float clear_a;              // [8]
    float last_build_ms;        // [9]

    uint32_t clips_ptr;         // [10]
    uint32_t clips_count;       // [11]
    uint32_t shadows_ptr;       // [12]
    uint32_t shadows_count;     // [13]
    uint32_t quads_ptr;         // [14]
    uint32_t quads_count;       // [15]
    uint32_t sprites_ptr;       // [16]
    uint32_t sprites_count;     // [17]
    uint32_t polys_ptr;         // [18]
    uint32_t polys_count;       // [19]
    uint32_t glasses_ptr;       // [20]
    uint32_t glasses_count;     // [21]
    uint32_t jfas_ptr;          // [22]
    uint32_t jfas_count;        // [23]
    uint32_t var_blurs_ptr;     // [24]
    uint32_t var_blurs_count;   // [25]
    uint32_t meshes_ptr;        // [26]
    uint32_t meshes_count;      // [27]
    uint32_t batches_ptr;       // [28]
    uint32_t batches_count;     // [29]

    uint32_t atlas_ptr;         // [30]
    uint32_t atlas_size;        // [31]
    uint32_t atlas_dirty;       // [32]
    uint32_t atlas_dirty_y0;    // [33]
    uint32_t atlas_dirty_y1;    // [34]
    uint32_t atlas_epoch;       // [35]

    uint32_t color_atlas_ptr;   // [36]
    uint32_t color_atlas_size;  // [37]
    uint32_t color_atlas_dirty; // [38]
    uint32_t frame_seq;         // [39]

    // GlassScene::background_hash(), split in two words; both zero when not reusable.
    uint32_t background_hash_lo; // [40]
    uint32_t background_hash_hi; // [41]
};
// web/rhi_webgpu.mjs reads this header by word index.
static_assert(sizeof(WasmSceneHeader) == 42 * 4, "update the header indices in web/rhi_webgpu.mjs");
static_assert(offsetof(WasmSceneHeader, clips_ptr) == 10 * 4 && offsetof(WasmSceneHeader, atlas_ptr) == 30 * 4 &&
                  offsetof(WasmSceneHeader, background_hash_lo) == 40 * 4,
              "update the header indices in web/rhi_webgpu.mjs");

// The page's side of text input: it keeps a DOM <input> over the focused field for the keyboard,
// the input method and the system's edit menu, and hands back what the input holds through
// neovaldi_text_input_*. Offsets are UTF-16 code units, as the input's own selection is.
EM_JS(void, neovaldi_js_begin_text_input, (const char* utf8_text, int selection_start, int selection_end, int secure), {
    if (Module.textInput) Module.textInput.begin(UTF8ToString(utf8_text), selection_start, selection_end, !!secure);
});
EM_JS(void, neovaldi_js_select_text_input, (int selection_start, int selection_end), {
    if (Module.textInput) Module.textInput.select(selection_start, selection_end);
});
EM_JS(void, neovaldi_js_set_text_input, (const char* utf8_text, int selection_start, int selection_end), {
    if (Module.textInput) Module.textInput.setText(UTF8ToString(utf8_text), selection_start, selection_end);
});
EM_JS(void, neovaldi_js_end_text_input, (), {
    if (Module.textInput) Module.textInput.end();
});

// Gives the focused field the browser's keyboard and input method. One field edits at a time.
class WasmTextInputHost final : public snap::drawing::ITextInputHost {
public:
    void beginTextInput(const Valdi::Ref<snap::drawing::TextInputSession>& session) override {
        if (_session != nullptr && _session != session) {
            auto previous = std::move(_session);
            previous->cancel();
        }
        _session = session;
        const auto selection = session->getInitialSelection();
        neovaldi_js_begin_text_input(
            session->getInitialText().getCStr(), selection.start, selection.end, session->isSecure() ? 1 : 0);
    }

    void endTextInput(const Valdi::Ref<snap::drawing::TextInputSession>& session) override {
        if (_session != session) return;
        _session = nullptr;
        neovaldi_js_end_text_input();
    }

    void setSelection(const Valdi::Ref<snap::drawing::TextInputSession>& session,
                      snap::drawing::TextInputRange selection) override {
        if (_session == session) neovaldi_js_select_text_input(selection.start, selection.end);
    }

    void setText(const Valdi::Ref<snap::drawing::TextInputSession>& session,
                 const Valdi::StringBox& text,
                 snap::drawing::TextInputRange selection) override {
        if (_session == session) neovaldi_js_set_text_input(text.getCStr(), selection.start, selection.end);
    }

    void update(std::string_view utf8Text,
                snap::drawing::TextInputRange selection,
                snap::drawing::TextInputRange composing) {
        if (auto session = _session; session != nullptr) {
            session->update(Valdi::StringCache::getGlobal().makeString(utf8Text), selection, composing);
        }
    }

    void commit() {
        if (auto session = _session; session != nullptr) session->commit();
    }

    void cancel() {
        if (auto session = _session; session != nullptr) session->cancel();
    }

    // The focused field's frame in points, or an empty one when no field is focused.
    snap::drawing::Rect fieldFrame() const {
        return _session != nullptr ? _session->getFieldFrame() : snap::drawing::Rect::makeEmpty();
    }

    // Where the focused field is laid out, or an empty frame when no field is focused.
    snap::drawing::Rect fieldLayoutFrame() const {
        return _session != nullptr ? _session->getFieldLayoutFrame() : snap::drawing::Rect::makeEmpty();
    }

    int32_t offsetAt(float x, float y) const {
        return _session != nullptr ? _session->getOffsetAtPoint(snap::drawing::Point::make(x, y)) : 0;
    }

private:
    Valdi::Ref<snap::drawing::TextInputSession> _session;
};

struct NeoValdiWasmSession final : public snap::drawing::LayerRootListener {
    TextAtlas atlas;
    GlassScene scene;
    snap::drawing::SkipGlassSceneBuilder scene_builder;
    std::vector<WasmBatchDesc> exported_batches;
    WasmSceneHeader header{};

    Valdi::Ref<WasmMainQueue> main_queue;
    Valdi::Shared<Valdi::IResourceLoader> resource_loader;
    Valdi::Ref<snap::drawing::FontManager> font_manager;
    Valdi::Ref<snap::drawing::Resources> skip_resources;
    Valdi::Ref<snap::drawing::SnapDrawingViewManager> view_manager;
    Valdi::Ref<snap::drawing::LayerRoot> layer_root;
    Valdi::Ref<WasmTextInputHost> text_input;

    Valdi::Ref<Valdi::RuntimeManager> runtime_manager;
    Valdi::Ref<Valdi::ViewManagerContext> view_manager_context;
    Valdi::Ref<Valdi::Runtime> runtime;
    std::shared_ptr<Valdi::IRuntimeListener> runtime_listener;
    Valdi::SharedViewNodeTree view_node_tree;

    float width_pts = 412.0f;
    float height_pts = 880.0f;
    float density = 2.0f;
    bool is_compact = true;
    // Screen edges covered by system UI (status bar, home indicator), in points.
    float safe_top = 0.0f;
    float safe_right = 0.0f;
    float safe_bottom = 0.0f;
    float safe_left = 0.0f;
    float keyboard_inset = 0.0f;
    float editing_field_bottom = 0.0f;
    float pointer_x = 0.28f;
    float pointer_y = 0.22f;
    float prev_touch_x = 0.0f;
    float prev_touch_y = 0.0f;
    double touch_clock_offset_sec = 0.0;
    bool has_touch_clock_offset = false;
    bool tree_dirty = true;
    bool frame_dirty = true;
    bool root_attached = false;
    // Hash of the scene the page last presented, to tell a frame that changed nothing.
    // Empty until a scene has been presented, and again once the page asks to be given it anew.
    std::optional<uint64_t> presented_scene_hash;
    uint32_t frame_seq = 0;

    void onNeedsProcessFrame(snap::drawing::LayerRoot&) override {
        frame_dirty = true;
    }

    void onDidDraw(snap::drawing::LayerRoot&,
                   const Valdi::Ref<snap::drawing::DisplayList>&,
                   const snap::drawing::CompositorPlaneList*) override {}

    void drainAllQueues() {
        for (int round = 0; round < 24; ++round) {
            size_t ran = 0;
#ifdef __EMSCRIPTEN__
            ran += Valdi::ThreadedDispatchQueue::wasmFlushAllQueues();
#endif
            if (main_queue != nullptr && !main_queue->isDisposed()) {
                ran += main_queue->flushUpToNow();
            }
            if (ran == 0) break;
        }
    }

    void ensureRootLayerAttached() {
        if (view_node_tree == nullptr || layer_root == nullptr) return;
        auto rootView = view_node_tree->getRootView();
        auto rootLayer = snap::drawing::valdiViewToLayer(rootView);
        if (rootLayer != nullptr && layer_root->getContentLayer() != rootLayer) {
            layer_root->setContentLayer(rootLayer, snap::drawing::ContentLayerSizingModeMatchSize);
            layer_root->setSize(snap::drawing::Size::make(width_pts, height_pts), density);
            root_attached = true;
            frame_dirty = true;
        }
    }

    Valdi::Shared<Valdi::ValueConvertible> makeRootViewModel() const {
        return valdi_glass::host::makeGalleryRootViewModel({
            .title = "NeoValdi · Zero-Skia Wasm + WebGPU",
            .compact = is_compact,
            .safeArea = {safe_top, safe_right, safe_bottom, safe_left},
            .keyboardInset = keyboard_inset,
            .editingFieldBottom = editing_field_bottom,
        });
    }

    // Returns false when no root component is mounted yet.
    bool updateRootViewModel() {
        if (view_node_tree == nullptr || view_node_tree->getContext() == nullptr) {
            return false;
        }
        view_node_tree->getContext()->setViewModel(makeRootViewModel());
        drainAllQueues();
        tree_dirty = true;
        frame_dirty = true;
        return true;
    }

    void mountRootComponent(bool compact) {
        is_compact = compact;
        root_attached = false;
        if (view_node_tree != nullptr && layer_root != nullptr) {
            layer_root->setContentLayer(nullptr, snap::drawing::ContentLayerSizingModeMatchSize);
        }
        view_node_tree = runtime->createViewNodeTreeAndContext(
            view_manager_context,
            valdi_glass::host::galleryRootComponentPath(),
            makeRootViewModel());
        view_node_tree->setRootViewWithDefaultViewClass();
        view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, width_pts, height_pts));
        view_node_tree->setLayoutSpecs(Valdi::Size(width_pts, height_pts), Valdi::LayoutDirectionLTR);
        drainAllQueues();
        view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, width_pts, height_pts));
        view_node_tree->setLayoutSpecs(Valdi::Size(width_pts, height_pts), Valdi::LayoutDirectionLTR);
        ensureRootLayerAttached();
        tree_dirty = true;
        frame_dirty = true;
    }

    void syncHeader(float build_ms) {
        exported_batches.resize(scene.batches.size());
        for (size_t i = 0; i < scene.batches.size(); ++i) {
            const auto& b = scene.batches[i];
            exported_batches[i] = {
                static_cast<uint32_t>(b.kind),
                b.offset,
                b.count,
                static_cast<uint32_t>(b.layer),
            };
        }

        header.viewport_w = scene.viewport_w;
        header.viewport_h = scene.viewport_h;
        header.scale_factor = scene.scale_factor;
        header.pointer_x = scene.pointer_x;
        header.pointer_y = scene.pointer_y;
        const uint64_t background_hash = scene.background_hash();
        header.background_hash_lo = static_cast<uint32_t>(background_hash);
        header.background_hash_hi = static_cast<uint32_t>(background_hash >> 32);
        header.clear_r = scene.clear_color.r;
        header.clear_g = scene.clear_color.g;
        header.clear_b = scene.clear_color.b;
        header.clear_a = scene.clear_color.a;
        header.last_build_ms = build_ms;

        header.clips_ptr = reinterpret_cast<uintptr_t>(scene.clips.data());
        header.clips_count = static_cast<uint32_t>(scene.clips.size());
        header.shadows_ptr = reinterpret_cast<uintptr_t>(scene.shadows.data());
        header.shadows_count = static_cast<uint32_t>(scene.shadows.size());
        header.quads_ptr = reinterpret_cast<uintptr_t>(scene.quads.data());
        header.quads_count = static_cast<uint32_t>(scene.quads.size());
        header.sprites_ptr = reinterpret_cast<uintptr_t>(scene.mono_sprites.data());
        header.sprites_count = static_cast<uint32_t>(scene.mono_sprites.size());
        header.polys_ptr = reinterpret_cast<uintptr_t>(scene.poly_sprites.data());
        header.polys_count = static_cast<uint32_t>(scene.poly_sprites.size());
        header.glasses_ptr = reinterpret_cast<uintptr_t>(scene.glasses.data());
        header.glasses_count = static_cast<uint32_t>(scene.glasses.size());
        header.jfas_ptr = reinterpret_cast<uintptr_t>(scene.jfa_glasses.data());
        header.jfas_count = static_cast<uint32_t>(scene.jfa_glasses.size());
        header.var_blurs_ptr = reinterpret_cast<uintptr_t>(scene.var_blurs.data());
        header.var_blurs_count = static_cast<uint32_t>(scene.var_blurs.size());
        header.meshes_ptr = reinterpret_cast<uintptr_t>(scene.mesh_grads.data());
        header.meshes_count = static_cast<uint32_t>(scene.mesh_grads.size());
        header.batches_ptr = reinterpret_cast<uintptr_t>(exported_batches.data());
        header.batches_count = static_cast<uint32_t>(exported_batches.size());

        header.atlas_ptr = reinterpret_cast<uintptr_t>(atlas.pixels());
        header.atlas_size = atlas.size();
        header.atlas_dirty = atlas.is_dirty() ? 1u : 0u;
        header.atlas_dirty_y0 = atlas.dirty_y0();
        header.atlas_dirty_y1 = atlas.dirty_y1();
        header.atlas_epoch = static_cast<uint32_t>(atlas.reset_epoch());

        header.color_atlas_ptr = reinterpret_cast<uintptr_t>(atlas.color_pixels());
        header.color_atlas_size = atlas.color_size();
        header.color_atlas_dirty = atlas.is_color_dirty() ? 1u : 0u;
        header.frame_seq = ++frame_seq;
    }
};

static std::unique_ptr<NeoValdiWasmSession> g_session;

} // namespace

extern "C" {

EMSCRIPTEN_KEEPALIVE
void neovaldi_register_font(const uint8_t* bytes, uint32_t length, int ttc_index, const char* family_name) {
    skip_register_memory_font(bytes, static_cast<size_t>(length), ttc_index, family_name);
}

EMSCRIPTEN_KEEPALIVE
int neovaldi_init(float width_pts, float height_pts, float scale_factor, int compact_mode) {
    g_session = std::make_unique<NeoValdiWasmSession>();
    auto* s = g_session.get();
    s->width_pts = std::max(1.0f, width_pts);
    s->height_pts = std::max(1.0f, height_pts);
    s->density = std::max(1.0f, scale_factor);
    bool compact = (compact_mode >= 0) ? (compact_mode != 0) : valdi_glass::host::isCompactWidth(s->width_pts);

    s->main_queue = Valdi::makeShared<WasmMainQueue>();
    s->resource_loader = Valdi::makeShared<StaticModuleResourceLoader>();
    auto* jsBridge = Valdi::JavaScriptBridge::get(snap::valdi_core::JavaScriptEngineType::QuickJS);
    if (jsBridge == nullptr) {
        std::fprintf(stderr, "[NeoValdi Wasm ERROR] QuickJS JavaScriptBridge unavailable!\n");
        return 0;
    }

    s->font_manager = Valdi::makeShared<snap::drawing::FontManager>(g_wasm_logger, /*enableTextShaperCache=*/true);
    s->font_manager->load();
    s->skip_resources = Valdi::makeShared<snap::drawing::Resources>(s->font_manager, s->density, g_wasm_logger);
    s->view_manager = Valdi::makeShared<snap::drawing::SnapDrawingViewManager>(
        s->skip_resources, Valdi::PlatformTypeAndroid);
    s->layer_root = snap::drawing::makeLayer<snap::drawing::LayerRoot>(s->skip_resources);
    s->layer_root->setListener(s);
    s->text_input = Valdi::makeShared<WasmTextInputHost>();
    s->layer_root->setTextInputHost(s->text_input);
    s->layer_root->setSize(snap::drawing::Size::make(s->width_pts, s->height_pts), s->density);

    struct WasmRuntimeListener final : public Valdi::IRuntimeListener {
        NeoValdiWasmSession* s;
        explicit WasmRuntimeListener(NeoValdiWasmSession* session) : s(session) {}
        void onContextCreated(Valdi::Runtime&, const Valdi::SharedContext&) override {}
        void onContextDestroyed(Valdi::Runtime&, Valdi::Context&) override {}
        void onAllContextsDestroyed(Valdi::Runtime&) override {}
        void onContextRendered(Valdi::Runtime&, const Valdi::SharedContext&) override {
            s->tree_dirty = true;
            s->frame_dirty = true;
        }
        void onContextLayoutBecameDirty(Valdi::Runtime&, const Valdi::SharedContext&) override {
            if (s->view_node_tree != nullptr) {
                s->view_node_tree->setLayoutSpecs(
                    Valdi::Size(s->width_pts, s->height_pts), Valdi::LayoutDirectionLTR);
                s->ensureRootLayerAttached();
                s->tree_dirty = true;
                s->frame_dirty = true;
            }
        }
    };
    s->runtime_listener = std::make_shared<WasmRuntimeListener>(s);

    s->runtime_manager = Valdi::makeShared<Valdi::RuntimeManager>(
        s->main_queue->createDispatcher(),
        jsBridge,
        nullptr,
        nullptr,
        nullptr,
        s->view_manager->getPlatformType(),
        Valdi::ThreadQoSClassMax,
        Valdi::strongSmallRef(&g_wasm_logger),
        /* enableDebuggerService */ false,
        /* disableHotReloader */ true,
        /* isStandalone */ true,
        std::nullopt);
    s->runtime_manager->postInit();

    s->view_manager_context = s->runtime_manager->createViewManagerContext(*s->view_manager, false);
    s->runtime = s->runtime_manager->createRuntime(s->resource_loader, static_cast<double>(s->density));
    s->runtime->setListener(s->runtime_listener);
    if (s->runtime->getJavaScriptRuntime() != nullptr) {
        s->runtime->getJavaScriptRuntime()->setDefaultViewManagerContext(s->view_manager_context);
    }
    s->runtime_manager->applicationDidResume();
    s->mountRootComponent(compact);
    return 1;
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_viewport(float width_pts, float height_pts, float scale_factor, int compact_mode) {
    auto* s = g_session.get();
    if (!s) return;
    s->width_pts = std::max(1.0f, width_pts);
    s->height_pts = std::max(1.0f, height_pts);
    s->density = std::max(1.0f, scale_factor);
    bool want_compact = (compact_mode >= 0) ? (compact_mode != 0) : valdi_glass::host::isCompactWidth(s->width_pts);

    if (s->skip_resources != nullptr) {
        s->skip_resources->setDisplayScale(s->density);
    }
    if (s->layer_root != nullptr) {
        s->layer_root->setSize(snap::drawing::Size::make(s->width_pts, s->height_pts), s->density);
    }
    if (want_compact != s->is_compact) {
        s->is_compact = want_compact;
        if (!s->updateRootViewModel()) {
            s->mountRootComponent(want_compact);
            return;
        }
    }
    if (s->view_node_tree != nullptr) {
        s->view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, s->width_pts, s->height_pts));
        s->view_node_tree->setLayoutSpecs(Valdi::Size(s->width_pts, s->height_pts), Valdi::LayoutDirectionLTR);
        s->drainAllQueues();
        s->ensureRootLayerAttached();
    }
    s->tree_dirty = true;
    s->frame_dirty = true;
}

// What the page's input holds now. An empty composing range means nothing is being composed.
EMSCRIPTEN_KEEPALIVE
void neovaldi_text_input_update(
    const char* utf8_text, int selection_start, int selection_end, int composing_start, int composing_end) {
    auto* s = g_session.get();
    if (!s || s->text_input == nullptr || utf8_text == nullptr) return;
    s->text_input->update(std::string_view(utf8_text),
                          snap::drawing::TextInputRange{selection_start, selection_end},
                          snap::drawing::TextInputRange{composing_start, composing_end});
    s->drainAllQueues();
    s->frame_dirty = true;
}

// Writes the focused field's frame in points to `out_xywh`, and returns whether a field is focused.
EMSCRIPTEN_KEEPALIVE
int neovaldi_text_input_frame(float* out_xywh) {
    auto* s = g_session.get();
    if (!s || s->text_input == nullptr || out_xywh == nullptr) return 0;
    const auto frame = s->text_input->fieldFrame();
    if (frame.isEmpty()) return 0;
    out_xywh[0] = frame.left;
    out_xywh[1] = frame.top;
    out_xywh[2] = frame.width();
    out_xywh[3] = frame.height();
    return 1;
}

// The text offset of the focused field nearest to a point of the page.
EMSCRIPTEN_KEEPALIVE
int neovaldi_text_input_offset_at(float x, float y) {
    auto* s = g_session.get();
    if (!s || s->text_input == nullptr) return 0;
    return s->text_input->offsetAt(x, y);
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_text_input_commit() {
    auto* s = g_session.get();
    if (!s || s->text_input == nullptr) return;
    s->text_input->commit();
    s->drainAllQueues();
    s->frame_dirty = true;
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_text_input_cancel() {
    auto* s = g_session.get();
    if (!s || s->text_input == nullptr) return;
    s->text_input->cancel();
    s->drainAllQueues();
    s->frame_dirty = true;
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_safe_area(float top_pts, float right_pts, float bottom_pts, float left_pts) {
    auto* s = g_session.get();
    if (!s) return;
    top_pts = std::max(0.0f, top_pts);
    right_pts = std::max(0.0f, right_pts);
    bottom_pts = std::max(0.0f, bottom_pts);
    left_pts = std::max(0.0f, left_pts);
    if (top_pts == s->safe_top && right_pts == s->safe_right && bottom_pts == s->safe_bottom &&
        left_pts == s->safe_left) {
        return;
    }
    s->safe_top = top_pts;
    s->safe_right = right_pts;
    s->safe_bottom = bottom_pts;
    s->safe_left = left_pts;
    s->updateRootViewModel();
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_keyboard_inset(float bottom_pts) {
    auto* s = g_session.get();
    if (!s) return;
    bottom_pts = std::max(0.0f, bottom_pts);
    // The field is read when the keyboard is reported, which is after it took focus.
    const float field_bottom =
        bottom_pts > 0.0f && s->text_input != nullptr ? s->text_input->fieldLayoutFrame().bottom : 0.0f;
    if (bottom_pts == s->keyboard_inset && field_bottom == s->editing_field_bottom) return;
    s->keyboard_inset = bottom_pts;
    s->editing_field_bottom = field_bottom;
    s->updateRootViewModel();
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_pointer_event(int action, float pt_x, float pt_y, double event_time_ms) {
    auto* s = g_session.get();
    if (!s || s->layer_root == nullptr) return;

    float uv_x = std::clamp(pt_x / std::max(s->width_pts, 1.0f), 0.0f, 1.0f);
    float uv_y = std::clamp(pt_y / std::max(s->height_pts, 1.0f), 0.0f, 1.0f);
    if (action == 99) {
        s->pointer_x = uv_x;
        s->pointer_y = uv_y;
        s->frame_dirty = true;
        return; // Hover specular light sweep only (isolated from active pointer-captured drags!)
    }
    s->frame_dirty = true;

    s->ensureRootLayerAttached();
    auto wallNow = snap::drawing::TimePoint::now();
    snap::drawing::TimePoint touchNow = wallNow;
    if (event_time_ms > 0.0) {
        double evSec = event_time_ms * 0.001;
        if (!s->has_touch_clock_offset || action == 0) {
            s->touch_clock_offset_sec = wallNow.getTime() - evSec;
            s->has_touch_clock_offset = true;
        }
        touchNow = snap::drawing::TimePoint::fromSeconds(evSec + s->touch_clock_offset_sec);
    }

    if (action == 3) {
        s->layer_root->getTouchDispatcher().cancelAllGestures();
        s->drainAllQueues();
        return;
    }

    snap::drawing::TouchEventType evType = snap::drawing::TouchEventTypeMoved;
    if (action == 0) {
        evType = snap::drawing::TouchEventTypeDown;
        s->prev_touch_x = pt_x;
        s->prev_touch_y = pt_y;
    } else if (action == 2) {
        evType = snap::drawing::TouchEventTypeMoved;
    } else if (action == 1) {
        evType = snap::drawing::TouchEventTypeUp;
    } else {
        return;
    }

    float dx = pt_x - s->prev_touch_x;
    float dy = pt_y - s->prev_touch_y;
    s->prev_touch_x = pt_x;
    s->prev_touch_y = pt_y;

    auto loc = snap::drawing::Point::make(pt_x, pt_y);
    snap::drawing::TouchEvent::PointerLocations pointers;
    pointers.emplace_back(loc);
    auto relTime = s->layer_root->resolveTouchTime(touchNow);

    snap::drawing::TouchEvent event(
        evType,
        loc,
        loc,
        snap::drawing::Vector::make(dx, dy),
        1,
        0,
        pointers,
        relTime,
        snap::drawing::Duration(0.0),
        nullptr);
    s->layer_root->dispatchTouchEvent(event);
    s->drainAllQueues();
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_wheel_event(float pt_x, float pt_y, float dx_pts, float dy_pts, double event_time_ms) {
    auto* s = g_session.get();
    if (!s || s->layer_root == nullptr) return;
    s->ensureRootLayerAttached();

    auto wallNow = snap::drawing::TimePoint::now();
    snap::drawing::TimePoint touchNow = wallNow;
    if (event_time_ms > 0.0) {
        double evSec = event_time_ms * 0.001;
        if (!s->has_touch_clock_offset) {
            s->touch_clock_offset_sec = wallNow.getTime() - evSec;
            s->has_touch_clock_offset = true;
        }
        touchNow = snap::drawing::TimePoint::fromSeconds(evSec + s->touch_clock_offset_sec);
    }

    auto loc = snap::drawing::Point::make(pt_x, pt_y);
    snap::drawing::TouchEvent::PointerLocations pointers;
    pointers.emplace_back(loc);
    auto relTime = s->layer_root->resolveTouchTime(touchNow);

    snap::drawing::TouchEvent event(
        snap::drawing::TouchEventTypeWheel,
        loc,
        loc,
        snap::drawing::Vector::make(dx_pts, dy_pts),
        1,
        0,
        pointers,
        relTime,
        snap::drawing::Duration(0.0),
        nullptr);
    s->layer_root->dispatchTouchEvent(event);
    s->drainAllQueues();
    s->frame_dirty = true;
}

// Steps the layer tree and builds the scene when anything may have changed, and returns whether
// the page has a new scene to present. The layer tree times its animations and the motion of
// its glass from the clock, so the page's frame interval is not used.
EMSCRIPTEN_KEEPALIVE
int neovaldi_step_frame(float /*dt_sec*/) {
    auto* s = g_session.get();
    if (!s || s->layer_root == nullptr) return 0;

    auto t0 = std::chrono::steady_clock::now();
    s->drainAllQueues();
    s->ensureRootLayerAttached();
    if (!s->root_attached && s->view_node_tree != nullptr) {
        s->view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, s->width_pts, s->height_pts));
        s->view_node_tree->setLayoutSpecs(Valdi::Size(s->width_pts, s->height_pts), Valdi::LayoutDirectionLTR);
        s->ensureRootLayerAttached();
    }

    const bool anim_pending = s->layer_root->needsProcessFrame();
    if (!s->frame_dirty && !s->tree_dirty && !anim_pending) {
        return 0;
    }
    s->frame_dirty = false;
    s->tree_dirty = false;

    bool stepped = s->layer_root->stepFrameDirect(snap::drawing::TimePoint::now());
    s->drainAllQueues();
    if (s->layer_root->needsProcessFrame()) {
        s->frame_dirty = true;
    }
    (void)stepped;

    s->atlas.begin_frame();
    s->scene_builder.setPointerNormalized(s->pointer_x, s->pointer_y);
    s->scene_builder.buildScene(*s->layer_root, s->scene, s->atlas, s->width_pts, s->height_pts, s->density);

    // Many steps change nothing on screen: a finger resting on the glass, a gesture still being
    // recognised, a state change that renders the same tree. The page presents only a scene
    // that differs from the one it last presented, or whose glyphs still need uploading.
    const uint64_t scene_hash = s->scene.content_hash();
    const bool atlas_changed = s->atlas.is_dirty() || s->atlas.is_color_dirty();
    if (s->presented_scene_hash == scene_hash && !atlas_changed) {
        return 0;
    }
    s->presented_scene_hash = scene_hash;

    auto t1 = std::chrono::steady_clock::now();
    float build_ms = static_cast<float>(std::chrono::duration<double, std::milli>(t1 - t0).count());
    s->syncHeader(build_ms);
    return 1;
}

EMSCRIPTEN_KEEPALIVE
uintptr_t neovaldi_get_header_ptr() {
    auto* s = g_session.get();
    return s ? reinterpret_cast<uintptr_t>(&s->header) : 0;
}

// Forgets what the page was last given, for a page whose GPU resources are gone (a lost
// device): the next neovaldi_step_frame presents the scene again, and both atlases are handed
// over whole.
EMSCRIPTEN_KEEPALIVE
void neovaldi_invalidate_presentation() {
    auto* s = g_session.get();
    if (!s) return;
    s->presented_scene_hash.reset();
    s->atlas.mark_all_dirty();
    s->frame_dirty = true;
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_clear_atlas_dirty() {
    auto* s = g_session.get();
    if (!s) return;
    s->atlas.clear_dirty();
    s->atlas.clear_color_dirty();
    s->header.atlas_dirty = 0;
    s->header.color_atlas_dirty = 0;
}

} // extern "C"
