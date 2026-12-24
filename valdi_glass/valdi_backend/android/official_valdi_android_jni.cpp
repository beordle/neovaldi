// Official Snapchat Valdi C++ Runtime + Hermes/QuickJS VM + Official C++ Yoga + skip_drawing
// (Zero-Skia SnapDrawingViewManager + HarfBuzz 12.2 + FreeType 2 + 10-Gesture TouchDispatcher + Two-Way Scroll)
// + Vulkan 1.1 RGBA16F RhiGlassRenderer JNI Host for Android 10+ (API 29+, arm64-v8a)!
// ZERO Skia, ZERO 8-bit Bitmap Cache, ZERO WebView!
// Pipeline:
//   TahoeGlassApp.tsx -> .valdimodule (StaticResourceRegistry)
//     -> Official Valdi::RuntimeManager + Hermes/QuickJS VM + Official C++ Yoga (with TextLayerClass::onMeasure!)
//     -> skip_drawing (SnapDrawingViewManager + LayerRoot + TouchDispatcher + IOSScroller + 6 LiquidGlass Layers)
//     -> SkipGlassSceneBuilder::buildScene() (Direct RGBA16F GPU primitives, GlassBg -> Children -> GlassFg sandwich)
//     -> Vulkan 1.1 RhiGlassRenderer (SSOT shaders/valdi_glass.wgsl -> 23 .spv, Compositor3L TBDR dirty rects)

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
#include "valdi_core/cpp/Threading/Thread.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"
#include "valdi_core/cpp/Utils/FlatMap.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Resources.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Touches/TouchEvent.hpp"
#include "valdi/snap_drawing/Glass/SkipGlassSceneBuilder.hpp"
#include "valdi/snap_drawing/SnapDrawingLayerHolder.hpp"
#include "valdi/snap_drawing/SnapDrawingViewManager.hpp"
#include "valdi/snap_drawing/Utils/ValdiUtils.hpp"

#include "valdi_glass_host/GalleryRoot.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <android/log.h>
#include <android/looper.h>
#include <android/native_window_jni.h>
#include <android/trace.h>
#include <jni.h>
#include <sys/eventfd.h>
#include <unistd.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <future>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "ValdiGlassOfficial", __VA_ARGS__)
#define LOGT(...) __android_log_print(ANDROID_LOG_INFO, "ValdiGlassTrace", __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "ValdiGlassOfficial", __VA_ARGS__)

struct ScopedATrace {
    explicit ScopedATrace(const char* name) { ATrace_beginSection(name); }
    ~ScopedATrace() { ATrace_endSection(); }
};

namespace valdi_glass {
void android_text_atlas_init_jni(JNIEnv* env, jclass view_class);
}

using namespace valdi_glass;

namespace {

class AndroidValdiLogger final : public Valdi::ILogger {
public:
    bool isEnabledForType(Valdi::LogType /*type*/) override { return true; }
    void log(Valdi::LogType type, std::string message) override {
        int prio = (type == Valdi::LogTypeError) ? ANDROID_LOG_ERROR : ANDROID_LOG_INFO;
        __android_log_print(prio, "ValdiGlassOfficial", "[SkipDrawing] %s", message.c_str());
    }
};

static AndroidValdiLogger g_android_valdi_logger;

class StdPlatformThreadFactory final : public Valdi::PlatformThreadFactory {
public:
    Valdi::PlatformThread* create(const Valdi::StringBox& /*name*/,
                                  Valdi::ThreadQoSClass /*qosClass*/,
                                  Valdi::Thread* handler) override {
        auto* t = new std::thread([handler]() { handler->handler(); });
        return reinterpret_cast<Valdi::PlatformThread*>(t);
    }
    void destroy(Valdi::PlatformThread* thread) override {
        auto* t = reinterpret_cast<std::thread*>(thread);
        if (t) {
            if (t->joinable()) t->join();
            delete t;
        }
    }
    void setQoSClass(Valdi::PlatformThread* /*thread*/, Valdi::ThreadQoSClass /*qosClass*/) override {}
};

static StdPlatformThreadFactory g_android_thread_factory;

class AndroidMainQueue;

class AndroidMainThreadDispatcher final : public Valdi::IMainThreadDispatcher {
public:
    explicit AndroidMainThreadDispatcher(Valdi::Weak<AndroidMainQueue> q) : q_(std::move(q)) {}
    void dispatch(Valdi::DispatchFunction* fn, bool sync) final;

private:
    Valdi::Weak<AndroidMainQueue> q_;
};

class AndroidMainQueue final : public Valdi::TaskQueue {
public:
    explicit AndroidMainQueue(std::recursive_mutex& treeMutex)
        : tree_mutex_(treeMutex), ui_thread_id_(std::this_thread::get_id()) {
        wake_fd_ = ::eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC);
        ui_looper_ = ALooper_forThread();
        if (ui_looper_ != nullptr && wake_fd_ >= 0) {
            ALooper_acquire(ui_looper_);
            ALooper_addFd(ui_looper_, wake_fd_, ALOOPER_POLL_CALLBACK, ALOOPER_EVENT_INPUT, &AndroidMainQueue::onLooperWake, this);
        }
    }

    ~AndroidMainQueue() override {
        detachLooper();
    }

    void detachLooper() {
        tearing_down_.store(true, std::memory_order_release);
        if (ui_looper_ != nullptr && wake_fd_ >= 0) {
            ALooper_removeFd(ui_looper_, wake_fd_);
            ALooper_release(ui_looper_);
            ui_looper_ = nullptr;
        }
        if (wake_fd_ >= 0) {
            ::close(wake_fd_);
            wake_fd_ = -1;
        }
    }

    Valdi::Ref<Valdi::IMainThreadDispatcher> createDispatcher() {
        return Valdi::makeShared<AndroidMainThreadDispatcher>(Valdi::weakRef(this));
    }

    bool isUiThread() const {
        return std::this_thread::get_id() == ui_thread_id_;
    }

    bool isTearingDown() const {
        return tearing_down_.load(std::memory_order_acquire);
    }

    void enqueueOnUiLooper(Valdi::DispatchFunction fn) {
        enqueue(std::move(fn));
        signalWake();
    }

    size_t drainOnUiThreadLocked() {
        if (isDisposed()) return 0;
        if (wake_fd_ >= 0) {
            uint64_t val = 0;
            while (::read(wake_fd_, &val, sizeof(val)) > 0) {}
        }
        return flushUpToNow();
    }

    void stop() {
        detachLooper();
        dispose();
    }

    std::recursive_mutex& treeMutex() { return tree_mutex_; }

private:
    static int onLooperWake(int fd, int /*events*/, void* data) {
        uint64_t val = 0;
        while (::read(fd, &val, sizeof(val)) > 0) {}
        auto* self = static_cast<AndroidMainQueue*>(data);
        if (self != nullptr && !self->isDisposed()) {
            ScopedATrace tr("VG.MainLooperFlush");
            std::lock_guard<std::recursive_mutex> lk(self->tree_mutex_);
            self->flushUpToNow();
        }
        return 1; // keep registered
    }

    void signalWake() {
        if (wake_fd_ >= 0) {
            uint64_t one = 1;
            (void)::write(wake_fd_, &one, sizeof(one));
        }
    }

    std::recursive_mutex& tree_mutex_;
    std::thread::id ui_thread_id_;
    ALooper* ui_looper_ = nullptr;
    int wake_fd_ = -1;
    std::atomic<bool> tearing_down_{false};
};

void AndroidMainThreadDispatcher::dispatch(Valdi::DispatchFunction* fn, bool sync) {
    auto q = q_.lock();
    if (q != nullptr && !q->isDisposed()) {
        if (sync) {
            if (q->isUiThread() || q->isTearingDown()) {
                std::lock_guard<std::recursive_mutex> lk(q->treeMutex());
                (*fn)();
            } else {
                std::promise<void> p;
                auto f = p.get_future();
                q->enqueueOnUiLooper([&]() {
                    (*fn)();
                    p.set_value();
                });
                f.get();
            }
        } else {
            Valdi::DispatchFunction moved = std::move(*fn);
            q->enqueueOnUiLooper(std::move(moved));
        }
    }
    delete fn;
}

class StaticModuleResourceLoader final : public Valdi::IResourceLoader {
public:
    StaticModuleResourceLoader() {
        for (const auto& res : Valdi::StaticResourceRegistry::sharedInstance().getResources()) {
            auto key = Valdi::StringCache::getGlobal().makeString(std::string_view(res.path));
            resources_.try_emplace(key, res);
            LOGI("  embedded module: '%s' (%zu bytes, zstd=%d)", res.path, res.length, res.requiresDecompression ? 1 : 0);
        }
        LOGI("StaticModuleResourceLoader registered %zu embedded .valdimodule resources", resources_.size());
    }

    Valdi::Result<Valdi::BytesView> loadModuleContent(const Valdi::StringBox& module) override {
        auto it = resources_.find(module);
        if (it == resources_.end()) {
            LOGE("loadModuleContent('%s') -> NOT FOUND!", module.getCStr());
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

    Valdi::StringBox resolveLocalAssetURL(const Valdi::StringBox& /*moduleName*/,
                                          const Valdi::StringBox& /*resourcePath*/) override {
        return Valdi::StringBox();
    }

private:
    Valdi::FlatMap<Valdi::StringBox, Valdi::StaticResourceRegistry::Resource> resources_;
};

struct OfficialAndroidValdiSession final : public snap::drawing::LayerRootListener {
    std::recursive_mutex tree_mutex;
    ANativeWindow* window = nullptr;
    std::unique_ptr<IGlassRenderer> renderer;
    TextAtlas atlas;
    GlassScene scene;
    snap::drawing::SkipGlassSceneBuilder scene_builder;

    Valdi::Ref<AndroidMainQueue> main_queue;
    Valdi::Ref<snap::drawing::FontManager> font_manager;
    Valdi::Ref<snap::drawing::Resources> skip_resources;
    Valdi::Ref<snap::drawing::SnapDrawingViewManager> view_manager;
    Valdi::Ref<snap::drawing::LayerRoot> layer_root;

    Valdi::Ref<Valdi::RuntimeManager> runtime_manager;
    Valdi::Ref<Valdi::ViewManagerContext> view_manager_context;
    Valdi::Ref<Valdi::Runtime> runtime;
    std::shared_ptr<Valdi::IRuntimeListener> runtime_listener;
    Valdi::SharedViewNodeTree view_node_tree;

    std::thread main_queue_thread;
    std::atomic<bool> tree_dirty{true};
    std::atomic<bool> frame_dirty{true};
    bool atlas_shortfall_reported = false; // Read and written where the scene is built.
    std::atomic<bool> root_attached{false};
    std::atomic<bool> layout_task_queued{false};
    std::atomic<bool> move_task_queued{false};
    std::atomic<float> pending_move_pt_x{0.0f};
    std::atomic<float> pending_move_pt_y{0.0f};
    std::atomic<int64_t> pending_move_time_ms{0};
    std::atomic<bool> pending_move_valid{false};
    std::atomic<uint32_t> coalesced_move_count{0};
    std::chrono::steady_clock::time_point last_vsync_tp{};

    float width_pts = 392.0f;
    float height_pts = 800.0f;
    float density = 2.75f;
    bool is_compact = true;
    valdi_glass::host::SafeArea safe_area;

    Valdi::Shared<Valdi::ValueConvertible> makeRootViewModel() const {
        return valdi_glass::host::makeGalleryRootViewModel({
            .title = "skip_drawing · Zero-Skia Vulkan 1.1",
            .compact = is_compact,
            .safeArea = safe_area,
        });
    }
    std::atomic<float> pointer_x{0.28f};
    std::atomic<float> pointer_y{0.22f};
    float gyro_x = 0.28f;
    float gyro_y = 0.22f;
    float prev_touch_x = 0.0f;
    float prev_touch_y = 0.0f;
    double touch_clock_offset_sec = 0.0;
    bool has_touch_clock_offset = false;

    void onNeedsProcessFrame(snap::drawing::LayerRoot& /*root*/) override {
        frame_dirty.store(true, std::memory_order_release);
    }

    void onDidDraw(snap::drawing::LayerRoot& /*root*/,
                   const Valdi::Ref<snap::drawing::DisplayList>& /*displayList*/,
                   const snap::drawing::CompositorPlaneList* /*planeList*/) override {}

    void ensureRootLayerAttachedLocked() {
        if (view_node_tree == nullptr || layer_root == nullptr) return;
        auto rootView = view_node_tree->getRootView();
        auto rootLayer = snap::drawing::valdiViewToLayer(rootView);
        if (rootLayer != nullptr && layer_root->getContentLayer() != rootLayer) {
            layer_root->setContentLayer(rootLayer, snap::drawing::ContentLayerSizingModeMatchSize);
            layer_root->setSize(snap::drawing::Size::make(width_pts, height_pts), density);
            root_attached.store(true, std::memory_order_release);
            frame_dirty.store(true, std::memory_order_release);
            LOGI("Attached skip_drawing LayerRoot (%.1fx%.1f pt @ %.2fx)", width_pts, height_pts, density);
        }
    }

    ~OfficialAndroidValdiSession() override {
        if (main_queue != nullptr) {
            main_queue->detachLooper();
            {
                std::lock_guard<std::recursive_mutex> lk(tree_mutex);
                main_queue->drainOnUiThreadLocked();
                if (layer_root != nullptr) {
                    layer_root->destroy();
                }
            }
            if (runtime_manager != nullptr) {
                runtime_manager->fullTeardown();
            }
            main_queue->stop();
        }
        renderer.reset();
        if (window) {
            ANativeWindow_release(window);
            window = nullptr;
        }
    }
};

static std::string jstr_to_utf8(JNIEnv* env, jstring js) {
    if (!js) return {};
    const char* c = env->GetStringUTFChars(js, nullptr);
    std::string out = c ? std::string(c) : std::string();
    if (c) env->ReleaseStringUTFChars(js, c);
    return out;
}

} // namespace

extern "C" {

JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* /*vm*/, void* /*reserved*/) {
    Valdi::PlatformThreadFactory::set(&g_android_thread_factory);
    return JNI_VERSION_1_6;
}

JNIEXPORT jlong JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeCreate(
    JNIEnv* env, jobject thiz, jobject surface, jstring spv_dir_js, jstring /*js_bundle_js*/,
    jint px_w, jint px_h, jfloat density) {
    jclass view_cls = env->GetObjectClass(thiz);
    android_text_atlas_init_jni(env, view_cls);
    env->DeleteLocalRef(view_cls);

    auto* s = new OfficialAndroidValdiSession();
    s->window = ANativeWindow_fromSurface(env, surface);
    if (!s->window) {
        LOGE("ANativeWindow_fromSurface failed");
        delete s;
        return 0;
    }

    s->density = std::max(1.0f, static_cast<float>(density));
    s->width_pts = std::max(1.0f, static_cast<float>(px_w) / s->density);
    s->height_pts = std::max(1.0f, static_cast<float>(px_h) / s->density);
    s->pointer_x.store(0.28f, std::memory_order_relaxed);
    s->pointer_y.store(0.22f, std::memory_order_relaxed);

    std::string spv_dir = jstr_to_utf8(env, spv_dir_js);
    LOGI("Booting Zero-Skia skip_drawing + HarfBuzz 12.2 + FreeType 2 + Valdi Yoga + Vulkan 1.1 (%dx%d @ %.2fx, %.1fx%.1fpt)",
         px_w, px_h, s->density, s->width_pts, s->height_pts);

    s->renderer = create_vulkan_renderer(spv_dir, static_cast<void*>(s->window));
    if (!s->renderer) {
        LOGE("create_vulkan_renderer failed!");
        delete s;
        return 0;
    }

    s->main_queue = Valdi::makeShared<AndroidMainQueue>(s->tree_mutex);
    auto resourceLoader = Valdi::makeShared<StaticModuleResourceLoader>();
    auto* jsBridge = Valdi::JavaScriptBridge::get(snap::valdi_core::JavaScriptEngineType::Hermes);

    // Initialize Zero-Skia skip_drawing Resources, FreeType/HarfBuzz FontManager, SnapDrawingViewManager, and LayerRoot!
    s->font_manager = Valdi::makeShared<snap::drawing::FontManager>(g_android_valdi_logger, /*enableTextShaperCache=*/true);
    s->font_manager->load();
    s->skip_resources = Valdi::makeShared<snap::drawing::Resources>(
        s->font_manager, s->density, g_android_valdi_logger);
    s->view_manager = Valdi::makeShared<snap::drawing::SnapDrawingViewManager>(
        s->skip_resources, Valdi::PlatformTypeAndroid);
    s->layer_root = snap::drawing::makeLayer<snap::drawing::LayerRoot>(s->skip_resources);
    s->layer_root->setListener(s);
    s->layer_root->setSize(snap::drawing::Size::make(s->width_pts, s->height_pts), s->density);

    struct AndroidRuntimeListener final : public Valdi::IRuntimeListener {
        OfficialAndroidValdiSession* s;
        explicit AndroidRuntimeListener(OfficialAndroidValdiSession* session) : s(session) {}
        void onContextCreated(Valdi::Runtime&, const Valdi::SharedContext&) override {}
        void onContextDestroyed(Valdi::Runtime&, Valdi::Context&) override {}
        void onAllContextsDestroyed(Valdi::Runtime&) override {}
        void onContextRendered(Valdi::Runtime&, const Valdi::SharedContext&) override {
            s->tree_dirty.store(true, std::memory_order_release);
            s->frame_dirty.store(true, std::memory_order_release);
        }
        void onContextLayoutBecameDirty(Valdi::Runtime&, const Valdi::SharedContext&) override {
            if (s->main_queue != nullptr && !s->layout_task_queued.exchange(true, std::memory_order_acq_rel)) {
                s->main_queue->enqueueOnUiLooper([s = this->s]() {
                    ScopedATrace tr("VG.YogaLayout");
                    auto tl0 = std::chrono::steady_clock::now();
                    s->layout_task_queued.store(false, std::memory_order_release);
                    if (s->view_node_tree != nullptr) {
                        s->view_node_tree->setLayoutSpecs(
                            Valdi::Size(s->width_pts, s->height_pts), Valdi::LayoutDirectionLTR);
                        s->ensureRootLayerAttachedLocked();
                    }
                    double layout_ms = std::chrono::duration<double, std::milli>(
                        std::chrono::steady_clock::now() - tl0).count();
                    if (layout_ms >= 0.35) {
                        LOGT("VG_TRACE [YogaLayout] %.2f ms", layout_ms);
                    }
                });
            }
        }
    };
    s->runtime_listener = std::make_shared<AndroidRuntimeListener>(s);

    s->runtime_manager = Valdi::makeShared<Valdi::RuntimeManager>(
        s->main_queue->createDispatcher(),
        jsBridge,
        nullptr,
        nullptr,
        nullptr,
        s->view_manager->getPlatformType(),
        Valdi::ThreadQoSClassMax,
        Valdi::strongSmallRef(&g_android_valdi_logger),
        /* enableDebuggerService */ false,
        /* disableHotReloader */ true,
        /* isStandalone */ true,
        std::nullopt);
    s->runtime_manager->postInit();

    s->view_manager_context = s->runtime_manager->createViewManagerContext(*s->view_manager, false);
    s->runtime = s->runtime_manager->createRuntime(resourceLoader, static_cast<double>(s->density));
    s->runtime->setListener(s->runtime_listener);
    if (s->runtime->getJavaScriptRuntime() != nullptr) {
        s->runtime->getJavaScriptRuntime()->setDefaultViewManagerContext(s->view_manager_context);
    }
    s->runtime_manager->applicationDidResume();

    float init_w = s->width_pts;
    float init_h = s->height_pts;
    s->is_compact = valdi_glass::host::isCompactWidth(init_w);
    bool is_compact = s->is_compact;
    {
        std::lock_guard<std::recursive_mutex> lk(s->tree_mutex);
        s->view_node_tree = s->runtime->createViewNodeTreeAndContext(
            s->view_manager_context,
            valdi_glass::host::galleryRootComponentPath(),
            s->makeRootViewModel());
        s->view_node_tree->setRootViewWithDefaultViewClass();
        s->view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, init_w, init_h));
        s->view_node_tree->setLayoutSpecs(Valdi::Size(init_w, init_h), Valdi::LayoutDirectionLTR);
        s->main_queue->drainOnUiThreadLocked();
        s->ensureRootLayerAttachedLocked();
        LOGI("Mounted TahoeGlassApp via Official 2-Thread UI-MainLooper (compact=%d)", is_compact ? 1 : 0);
    }

    return reinterpret_cast<jlong>(s);
}

JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeResize(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong handle, jint px_w, jint px_h, jfloat density) {
    auto* s = reinterpret_cast<OfficialAndroidValdiSession*>(handle);
    if (!s || px_w <= 0 || px_h <= 0) return;
    s->density = std::max(1.0f, static_cast<float>(density));
    s->width_pts = static_cast<float>(px_w) / s->density;
    s->height_pts = static_cast<float>(px_h) / s->density;
    float w = s->width_pts;
    float h = s->height_pts;
    float d = s->density;
    std::lock_guard<std::recursive_mutex> lk(s->tree_mutex);
    if (s->skip_resources != nullptr) {
        s->skip_resources->setDisplayScale(d);
    }
    if (s->layer_root != nullptr) {
        s->layer_root->setSize(snap::drawing::Size::make(w, h), d);
    }
    if (s->view_node_tree != nullptr) {
        // A resize can cross the width at which the gallery changes layout (a fold, a split
        // screen, a rotation).
        const bool compact = valdi_glass::host::isCompactWidth(w);
        if (compact != s->is_compact) {
            s->is_compact = compact;
            if (s->view_node_tree->getContext() != nullptr) {
                s->view_node_tree->getContext()->setViewModel(s->makeRootViewModel());
            }
        }
        s->view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, w, h));
        s->view_node_tree->setLayoutSpecs(Valdi::Size(w, h), Valdi::LayoutDirectionLTR);
        if (s->main_queue != nullptr) {
            s->main_queue->drainOnUiThreadLocked();
        }
        s->ensureRootLayerAttachedLocked();
        s->tree_dirty.store(true, std::memory_order_release);
        s->frame_dirty.store(true, std::memory_order_release);
    }
}

// The edges of the surface that system bars and cutouts cover, in pixels.
JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeSetSafeArea(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong handle, jint px_top, jint px_right, jint px_bottom, jint px_left) {
    auto* s = reinterpret_cast<OfficialAndroidValdiSession*>(handle);
    if (!s) return;
    std::lock_guard<std::recursive_mutex> lk(s->tree_mutex);
    const float d = std::max(1.0f, s->density);
    const valdi_glass::host::SafeArea area{
        std::max(0.0f, static_cast<float>(px_top) / d),
        std::max(0.0f, static_cast<float>(px_right) / d),
        std::max(0.0f, static_cast<float>(px_bottom) / d),
        std::max(0.0f, static_cast<float>(px_left) / d),
    };
    if (area == s->safe_area) return;
    s->safe_area = area;
    if (s->view_node_tree == nullptr || s->view_node_tree->getContext() == nullptr) return;
    s->view_node_tree->getContext()->setViewModel(s->makeRootViewModel());
    if (s->main_queue != nullptr) {
        s->main_queue->drainOnUiThreadLocked();
    }
    s->tree_dirty.store(true, std::memory_order_release);
    s->frame_dirty.store(true, std::memory_order_release);
}

JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeTouch(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong handle, jint action, jfloat px_x, jfloat px_y, jlong event_time_ms) {
    auto* s = reinterpret_cast<OfficialAndroidValdiSession*>(handle);
    if (!s) return;
    float pt_x = px_x / s->density;
    float pt_y = px_y / s->density;
    float uv_x = std::clamp(pt_x / std::max(s->width_pts, 1.0f), 0.0f, 1.0f);
    float uv_y = std::clamp(pt_y / std::max(s->height_pts, 1.0f), 0.0f, 1.0f);

    if (action == 99) {
        // Gyroscope ambient light update in normalized UV space
        float dx = uv_x - s->gyro_x;
        float dy = uv_y - s->gyro_y;
        if (dx * dx + dy * dy > 0.0025f) {
            s->gyro_x = uv_x;
            s->gyro_y = uv_y;
            s->pointer_x.store(uv_x, std::memory_order_release);
            s->pointer_y.store(uv_y, std::memory_order_release);
            s->frame_dirty.store(true, std::memory_order_release);
        }
        return;
    }

    // Single-Ownership Pointer Capture Specular Isolation:
    // Global ambient Fresnel light (`pointer_x/y`) is owned exclusively by gyroscope (`action == 99`).
    // Local widget touch/drag NEVER mutates global `pointer_x/y`, so dragging any slider/sheet/list
    // hits 100% `rp_dirty` (~1.3ms) incremental TBDR tiles without ever invalidating all 16 glass cards!
    s->frame_dirty.store(true, std::memory_order_release);

    auto dispatchSingleTouchLocked = [](OfficialAndroidValdiSession* sess,
                                        int act,
                                        float tx,
                                        float ty,
                                        int64_t ev_ms,
                                        snap::drawing::TimePoint wall_tp) {
        if (sess->layer_root == nullptr) return;
        sess->ensureRootLayerAttachedLocked();

        snap::drawing::TimePoint touchNow = wall_tp;
        if (ev_ms > 0) {
            double evSec = static_cast<double>(ev_ms) * 0.001;
            if (!sess->has_touch_clock_offset || act == 0) {
                sess->touch_clock_offset_sec = wall_tp.getTime() - evSec;
                sess->has_touch_clock_offset = true;
            }
            touchNow = snap::drawing::TimePoint::fromSeconds(evSec + sess->touch_clock_offset_sec);
        }

        if (act == 3) {
            sess->layer_root->getTouchDispatcher().cancelAllGestures();
            sess->frame_dirty.store(true, std::memory_order_release);
            return;
        }

        snap::drawing::TouchEventType evType = snap::drawing::TouchEventTypeMoved;
        if (act == 0) {
            evType = snap::drawing::TouchEventTypeDown;
            sess->prev_touch_x = tx;
            sess->prev_touch_y = ty;
        } else if (act == 2) {
            evType = snap::drawing::TouchEventTypeMoved;
        } else if (act == 1 || act == 6) {
            evType = snap::drawing::TouchEventTypeUp;
        } else {
            return;
        }

        float dx = tx - sess->prev_touch_x;
        float dy = ty - sess->prev_touch_y;
        sess->prev_touch_x = tx;
        sess->prev_touch_y = ty;

        auto loc = snap::drawing::Point::make(tx, ty);
        snap::drawing::TouchEvent::PointerLocations pointers;
        pointers.emplace_back(loc);
        auto relTime = sess->layer_root->resolveTouchTime(touchNow);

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

        ScopedATrace trTouch(act == 2 ? "VG.TouchMove" : "VG.TouchDownUp");
        sess->layer_root->dispatchTouchEvent(event);
        sess->frame_dirty.store(true, std::memory_order_release);
    };

    // Official Valdi SnapDrawingLayerRootHost MainThread Contract:
    // Both `onTouchEvent` and `Choreographer.doFrame` run sequentially on the Android UI Looper Thread!
    // Coalesce intra-frame 240~360Hz `ACTION_MOVE` bursts while flushing immediately before `DOWN`/`UP`/`CANCEL`
    // so event ordering (`DOWN -> MOVE -> UP`) is 100% strictly FIFO by construction!
    if (action == 2) {
        s->pending_move_pt_x.store(pt_x, std::memory_order_relaxed);
        s->pending_move_pt_y.store(pt_y, std::memory_order_relaxed);
        s->pending_move_time_ms.store(static_cast<int64_t>(event_time_ms), std::memory_order_relaxed);
        uint32_t prevCnt = s->coalesced_move_count.fetch_add(1, std::memory_order_relaxed);
        s->pending_move_valid.store(true, std::memory_order_release);
        // Dispatch the FIRST move of each VSync interval immediately on UI thread so Hermes JS thread starts
        // computing `setState` ~6ms BEFORE VSync `doFrame` arrives (same-VSync zero-frame-lag response!),
        // while coalescing trailing 240~360Hz micro-moves until VSync!
        if (prevCnt == 0) {
            std::lock_guard<std::recursive_mutex> lk(s->tree_mutex);
            if (s->main_queue != nullptr) {
                s->main_queue->drainOnUiThreadLocked();
            }
            if (s->pending_move_valid.exchange(false, std::memory_order_acq_rel)) {
                dispatchSingleTouchLocked(s, 2, pt_x, pt_y, static_cast<int64_t>(event_time_ms), snap::drawing::TimePoint::now());
            }
        }
    } else {
        std::lock_guard<std::recursive_mutex> lk(s->tree_mutex);
        if (s->main_queue != nullptr) {
            s->main_queue->drainOnUiThreadLocked();
        }
        auto wallNow = snap::drawing::TimePoint::now();
        if ((action == 1 || action == 6) && s->pending_move_valid.exchange(false, std::memory_order_acq_rel)) {
            float mx = s->pending_move_pt_x.load(std::memory_order_relaxed);
            float my = s->pending_move_pt_y.load(std::memory_order_relaxed);
            int64_t mt = s->pending_move_time_ms.load(std::memory_order_relaxed);
            dispatchSingleTouchLocked(s, 2, mx, my, mt, wallNow);
        }
        s->pending_move_valid.store(false, std::memory_order_release);
        s->coalesced_move_count.store(0, std::memory_order_relaxed);
        dispatchSingleTouchLocked(s, action, pt_x, pt_y, static_cast<int64_t>(event_time_ms), wallNow);
    }
}

JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeImeCommit(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong /*handle*/, jstring /*text*/) {}

JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeImeMarked(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong /*handle*/, jstring /*text*/) {}

JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeEditCommand(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong /*handle*/, jstring /*cmd*/, jstring /*payload*/) {}

JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeRenderFrame(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong handle, jfloat /*dt_sec*/) {
    auto* s = reinterpret_cast<OfficialAndroidValdiSession*>(handle);
    if (!s || !s->renderer || s->layer_root == nullptr) return;
    ScopedATrace trFrame("VG.NativeRenderFrame");

    auto t_enter = std::chrono::steady_clock::now();
    double vsync_dt_ms = 0.0;
    if (s->last_vsync_tp.time_since_epoch().count() > 0) {
        vsync_dt_ms = std::chrono::duration<double, std::milli>(t_enter - s->last_vsync_tp).count();
    }
    s->last_vsync_tp = t_enter;

    double lock_ms = 0.0, touch_ms = 0.0, step_ms = 0.0, build_ms = 0.0;
    uint32_t moves_consumed = 0;
    bool has_work = false;
    {
        std::lock_guard<std::recursive_mutex> lk(s->tree_mutex);
        auto t_locked = std::chrono::steady_clock::now();
        lock_ms = std::chrono::duration<double, std::milli>(t_locked - t_enter).count();

        if (s->main_queue != nullptr) {
            s->main_queue->drainOnUiThreadLocked();
        }
        if (!s->root_attached.load(std::memory_order_acquire) && s->view_node_tree != nullptr) {
            s->view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, s->width_pts, s->height_pts));
            s->view_node_tree->setLayoutSpecs(Valdi::Size(s->width_pts, s->height_pts), Valdi::LayoutDirectionLTR);
            s->ensureRootLayerAttachedLocked();
        }
        if (!s->root_attached.load(std::memory_order_acquire)) {
            return;
        }

        // Phase 1 (CALLBACK_INPUT): Reset per-VSync coalescing counter and consume any trailing sub-frame touch move!
        moves_consumed = s->coalesced_move_count.exchange(0, std::memory_order_relaxed);
        if (s->pending_move_valid.exchange(false, std::memory_order_acq_rel)) {
            ScopedATrace trMove("VG.VSyncTouchMove");
            float mx = s->pending_move_pt_x.load(std::memory_order_relaxed);
            float my = s->pending_move_pt_y.load(std::memory_order_relaxed);
            int64_t mt = s->pending_move_time_ms.load(std::memory_order_relaxed);

            auto wallNow = snap::drawing::TimePoint::now();
            snap::drawing::TimePoint touchNow = wallNow;
            if (mt > 0) {
                double evSec = static_cast<double>(mt) * 0.001;
                if (!s->has_touch_clock_offset) {
                    s->touch_clock_offset_sec = wallNow.getTime() - evSec;
                    s->has_touch_clock_offset = true;
                }
                touchNow = snap::drawing::TimePoint::fromSeconds(evSec + s->touch_clock_offset_sec);
            }
            float dx = mx - s->prev_touch_x;
            float dy = my - s->prev_touch_y;
            s->prev_touch_x = mx;
            s->prev_touch_y = my;
            auto loc = snap::drawing::Point::make(mx, my);
            snap::drawing::TouchEvent::PointerLocations pointers;
            pointers.emplace_back(loc);
            auto relTime = s->layer_root->resolveTouchTime(touchNow);
            snap::drawing::TouchEvent ev(
                snap::drawing::TouchEventTypeMoved,
                loc, loc, snap::drawing::Vector::make(dx, dy),
                1, 0, pointers, relTime, snap::drawing::Duration(0.0), nullptr);
            s->layer_root->dispatchTouchEvent(ev);
            if (s->main_queue != nullptr) {
                s->main_queue->drainOnUiThreadLocked();
            }
            s->frame_dirty.store(true, std::memory_order_release);
        }
        auto t_after_touch = std::chrono::steady_clock::now();
        touch_ms = std::chrono::duration<double, std::milli>(t_after_touch - t_locked).count();

        const bool f_dirty = s->frame_dirty.exchange(false, std::memory_order_acq_rel);
        const bool t_dirty = s->tree_dirty.exchange(false, std::memory_order_acq_rel);
        const bool anim_pending = s->layer_root->needsProcessFrame();
        if (!f_dirty && !t_dirty && !anim_pending) {
            return;
        }

        // Phase 2 (CALLBACK_ANIMATION): Step springs, scroll physics, and layer animations
        bool stepped_dirty = false;
        {
            ScopedATrace trStep("VG.StepAnimations");
            stepped_dirty = s->layer_root->stepFrameDirect(snap::drawing::TimePoint::now());
            if (s->layer_root->needsProcessFrame()) {
                s->frame_dirty.store(true, std::memory_order_release);
            }
        }
        auto t_after_step = std::chrono::steady_clock::now();
        step_ms = std::chrono::duration<double, std::milli>(t_after_step - t_after_touch).count();

        has_work = f_dirty || t_dirty || stepped_dirty || anim_pending;
        if (!has_work) {
            return;
        }

        // Phase 3 (SCENE_BUILD): Emit GlassScene + hardware-instanced spatial batches
        {
            ScopedATrace trBuild("VG.BuildScene");
            s->atlas.begin_frame();
            s->scene_builder.setPointerNormalized(
                s->pointer_x.load(std::memory_order_acquire),
                s->pointer_y.load(std::memory_order_acquire));
            s->scene_builder.buildScene(
                *s->layer_root, s->scene, s->atlas, s->width_pts, s->height_pts, s->density);
            if (s->atlas.wants_frame()) {
                // Something had no room in the atlas, and has once it is packed again.
                s->frame_dirty.store(true, std::memory_order_release);
            } else {
                const AtlasShortfall& shortfall = s->atlas.shortfall();
                if (shortfall.count != 0 && !s->atlas_shortfall_reported) {
                    LOGE("The sprite atlas is full: %u glyphs or images are missing from this frame, the largest %ux%u px",
                         shortfall.count, shortfall.width, shortfall.height);
                }
                s->atlas_shortfall_reported = shortfall.count != 0;
            }
        }
        auto t_after_build = std::chrono::steady_clock::now();
        build_ms = std::chrono::duration<double, std::milli>(t_after_build - t_after_step).count();
    }

    auto t_gpu0 = std::chrono::steady_clock::now();
    {
        ScopedATrace trGpu("VG.VulkanSubmitPresent");
        s->renderer->render_to_surface(s->scene, s->atlas);
    }
    auto t_gpu1 = std::chrono::steady_clock::now();
    double gpu_ms = std::chrono::duration<double, std::milli>(t_gpu1 - t_gpu0).count();
    double fps_inst = (vsync_dt_ms > 0.5) ? (1000.0 / vsync_dt_ms) : 0.0;
    LOGT("VG_TRACE vsync=%.2fms(%.0fHz) | lock=%.2f touch=%.2f(n=%u) anim=%.2f build=%.2f gpu=%.2fms | batches=%zu glass=%zu glyphs=%zu",
         vsync_dt_ms, fps_inst, lock_ms, touch_ms, moves_consumed, step_ms, build_ms, gpu_ms,
         s->scene.batches.size(), s->scene.glasses.size(), s->scene.mono_sprites.size());
}

JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeDestroy(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong handle) {
    auto* s = reinterpret_cast<OfficialAndroidValdiSession*>(handle);
    delete s;
}

} // extern "C"
