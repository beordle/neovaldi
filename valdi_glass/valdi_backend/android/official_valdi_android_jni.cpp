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

#include "valdi_glass/renderer.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <android/log.h>
#include <android/native_window_jni.h>
#include <jni.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <future>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "ValdiGlassOfficial", __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "ValdiGlassOfficial", __VA_ARGS__)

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
    explicit AndroidMainQueue(std::recursive_mutex& treeMutex) : tree_mutex_(treeMutex) {}

    Valdi::Ref<Valdi::IMainThreadDispatcher> createDispatcher() {
        return Valdi::makeShared<AndroidMainThreadDispatcher>(Valdi::weakRef(this));
    }

    bool isCurrentThread() const {
        return owner_thread_id_.load(std::memory_order_acquire) == std::this_thread::get_id();
    }

    void enqueueGuarded(Valdi::DispatchFunction fn) {
        enqueue([this, f = std::move(fn)]() mutable {
            std::lock_guard<std::recursive_mutex> lk(tree_mutex_);
            f();
        });
    }

    void runLoop() {
        owner_thread_id_.store(std::this_thread::get_id(), std::memory_order_release);
        while (!isDisposed()) {
            runNextTask(std::chrono::steady_clock::now() + std::chrono::seconds(60));
        }
    }
    void stop() { dispose(); }

    std::recursive_mutex& treeMutex() { return tree_mutex_; }

private:
    std::recursive_mutex& tree_mutex_;
    std::atomic<std::thread::id> owner_thread_id_{};
};

void AndroidMainThreadDispatcher::dispatch(Valdi::DispatchFunction* fn, bool sync) {
    auto q = q_.lock();
    if (q != nullptr && !q->isDisposed()) {
        if (sync) {
            if (q->isCurrentThread()) {
                std::lock_guard<std::recursive_mutex> lk(q->treeMutex());
                (*fn)();
            } else {
                std::promise<void> p;
                auto f = p.get_future();
                q->enqueueGuarded([&]() {
                    (*fn)();
                    p.set_value();
                });
                f.get();
            }
        } else {
            Valdi::DispatchFunction moved = std::move(*fn);
            q->enqueueGuarded(std::move(moved));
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
    std::atomic<bool> root_attached{false};

    float width_pts = 392.0f;
    float height_pts = 800.0f;
    float density = 2.75f;
    std::atomic<float> pointer_x{0.28f};
    std::atomic<float> pointer_y{0.22f};
    float gyro_x = 0.28f;
    float gyro_y = 0.22f;
    float prev_touch_x = 0.0f;
    float prev_touch_y = 0.0f;
    double touch_clock_offset_sec = 0.0;
    bool has_touch_clock_offset = false;
    float time_sec = 0.0f;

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
            main_queue->enqueueGuarded([this]() {
                if (layer_root != nullptr) {
                    layer_root->destroy();
                }
                if (runtime_manager != nullptr) {
                    runtime_manager->fullTeardown();
                }
                main_queue->stop();
            });
            if (main_queue_thread.joinable()) {
                main_queue_thread.join();
            }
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
            if (s->main_queue != nullptr) {
                s->main_queue->enqueueGuarded([s = this->s]() {
                    if (s->view_node_tree != nullptr) {
                        s->view_node_tree->setLayoutSpecs(
                            Valdi::Size(s->width_pts, s->height_pts), Valdi::LayoutDirectionLTR);
                        s->ensureRootLayerAttachedLocked();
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
    bool is_compact = (init_w < 600.0f);
    s->main_queue->enqueueGuarded([s, init_w, init_h, is_compact]() {
        struct SimpleValueConvertible : public Valdi::ValueConvertible {
            Valdi::Value val;
            explicit SimpleValueConvertible(Valdi::Value v) : val(std::move(v)) {}
            Valdi::Value toValue() override { return val; }
        };
        auto vm = Valdi::makeShared<Valdi::ValueMap>();
        (*vm)[STRING_LITERAL("title")] = Valdi::Value(STRING_LITERAL("skip_drawing · Zero-Skia Vulkan 1.1"));
        (*vm)[STRING_LITERAL("compact")] = Valdi::Value(is_compact);

        s->view_node_tree = s->runtime->createViewNodeTreeAndContext(
            s->view_manager_context,
            Valdi::StringCache::getGlobal().makeString(std::string_view("TahoeGlassApp@valdi_tsx_app/src/TahoeGlassApp")),
            Valdi::makeShared<SimpleValueConvertible>(Valdi::Value(vm)));
        s->view_node_tree->setRootViewWithDefaultViewClass();
        s->view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, init_w, init_h));
        s->view_node_tree->setLayoutSpecs(Valdi::Size(init_w, init_h), Valdi::LayoutDirectionLTR);
        s->ensureRootLayerAttachedLocked();
        LOGI("Mounted TahoeGlassApp via skip_drawing (compact=%d)", is_compact ? 1 : 0);
    });

    s->main_queue_thread = std::thread([mq = s->main_queue]() {
        mq->runLoop();
    });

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
    if (s->main_queue != nullptr) {
        s->main_queue->enqueueGuarded([s, w, h, d]() {
            if (s->skip_resources != nullptr) {
                s->skip_resources->setDisplayScale(d);
            }
            if (s->layer_root != nullptr) {
                s->layer_root->setSize(snap::drawing::Size::make(w, h), d);
            }
            if (s->view_node_tree != nullptr) {
                s->view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, w, h));
                s->view_node_tree->setLayoutSpecs(Valdi::Size(w, h), Valdi::LayoutDirectionLTR);
                s->ensureRootLayerAttachedLocked();
                s->tree_dirty.store(true, std::memory_order_release);
                s->frame_dirty.store(true, std::memory_order_release);
            }
        });
    }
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

    // Real-time pointer specular tracking (Red Line #4: live dual-light Fresnel rim sweep!)
    s->pointer_x.store(uv_x, std::memory_order_release);
    s->pointer_y.store(uv_y, std::memory_order_release);
    s->frame_dirty.store(true, std::memory_order_release);

    auto wallNow = snap::drawing::TimePoint::now();
    if (s->main_queue != nullptr) {
        // Strict single-queue FIFO ordering across ALL touch phases (DOWN, MOVE, UP, CANCEL) into TouchDispatcher!
        s->main_queue->enqueueGuarded([s, action, pt_x, pt_y, event_time_ms, wallNow]() {
            if (s->layer_root == nullptr) return;
            s->ensureRootLayerAttachedLocked();

            // Anchor hardware MotionEvent.getEventTime() (ms) to LayerRoot's steady_clock epoch once on ACTION_DOWN
            // so batched touch samples preserve exact kernel sampling intervals without UI-thread Looper burst collapse!
            snap::drawing::TimePoint touchNow = wallNow;
            if (event_time_ms > 0) {
                double evSec = static_cast<double>(event_time_ms) * 0.001;
                if (!s->has_touch_clock_offset || action == 0) {
                    s->touch_clock_offset_sec = wallNow.getTime() - evSec;
                    s->has_touch_clock_offset = true;
                }
                touchNow = snap::drawing::TimePoint::fromSeconds(evSec + s->touch_clock_offset_sec);
            }

            if (action == 3) { // ACTION_CANCEL
                s->layer_root->getTouchDispatcher().cancelAllGestures();
                s->frame_dirty.store(true, std::memory_order_release);
                return;
            }

            snap::drawing::TouchEventType evType = snap::drawing::TouchEventTypeMoved;
            if (action == 0) {
                evType = snap::drawing::TouchEventTypeDown;
                s->prev_touch_x = pt_x;
                s->prev_touch_y = pt_y;
            } else if (action == 2) {
                evType = snap::drawing::TouchEventTypeMoved;
            } else if (action == 1 || action == 6) {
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
            s->frame_dirty.store(true, std::memory_order_release);
        });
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
    JNIEnv* /*env*/, jobject /*thiz*/, jlong handle, jfloat dt_sec) {
    auto* s = reinterpret_cast<OfficialAndroidValdiSession*>(handle);
    if (!s || !s->renderer || s->layer_root == nullptr) return;

    float clamped_dt = std::clamp(static_cast<float>(dt_sec), 0.001f, 0.05f);
    s->time_sec += clamped_dt;

    if (!s->root_attached.load(std::memory_order_acquire) && s->main_queue != nullptr) {
        float w = s->width_pts;
        float h = s->height_pts;
        s->main_queue->enqueueGuarded([s, w, h]() {
            if (s->view_node_tree != nullptr) {
                s->view_node_tree->setViewport(Valdi::Frame(0.0f, 0.0f, w, h));
                s->view_node_tree->setLayoutSpecs(Valdi::Size(w, h), Valdi::LayoutDirectionLTR);
                s->ensureRootLayerAttachedLocked();
            }
        });
        return;
    }

    auto t0 = std::chrono::steady_clock::now();
    bool has_work = false;
    {
        std::unique_lock<std::recursive_mutex> lk(s->tree_mutex, std::try_to_lock);
        if (!lk.owns_lock()) {
            // JS/Yoga is currently laying out a heavy batch on main_queue_thread: never stall VSync!
            s->frame_dirty.store(true, std::memory_order_release);
            return;
        }
        s->ensureRootLayerAttachedLocked();
        const bool f_dirty = s->frame_dirty.exchange(false, std::memory_order_acq_rel);
        const bool t_dirty = s->tree_dirty.exchange(false, std::memory_order_acq_rel);
        const bool anim_pending = s->layer_root->needsProcessFrame();
        if (!f_dirty && !t_dirty && !anim_pending) {
            return;
        }
        bool stepped_dirty = s->layer_root->stepFrameDirect(snap::drawing::TimePoint::now());
        if (s->layer_root->needsProcessFrame()) {
            s->frame_dirty.store(true, std::memory_order_release);
        }
        has_work = f_dirty || t_dirty || stepped_dirty || anim_pending;
        if (!has_work) {
            return;
        }

        s->atlas.begin_frame();
        s->scene_builder.setPointerNormalized(
            s->pointer_x.load(std::memory_order_acquire),
            s->pointer_y.load(std::memory_order_acquire));
        s->scene_builder.buildScene(
            *s->layer_root, s->scene, s->atlas, s->width_pts, s->height_pts, s->density, clamped_dt);
    }
    auto t_build = std::chrono::steady_clock::now();

    // Keep mesh time steady at 0 so Layer 0 Backdrop Pyramid Caching hits 100% during UI animations & scrolling.
    for (auto& mg : s->scene.mesh_grads) {
        mg.time_sec = 0.0f;
    }

    s->renderer->render_to_surface(s->scene, s->atlas);
    auto t1 = std::chrono::steady_clock::now();
    double build_ms = std::chrono::duration<double, std::milli>(t_build - t0).count();
    double gpu_ms = std::chrono::duration<double, std::milli>(t1 - t_build).count();
    LOGI("SkipDrawing Frame: build=%.2f ms, gpu=%.2f ms (quads=%zu glasses=%zu jfa=%zu glyphs=%zu)",
         build_ms, gpu_ms, s->scene.quads.size(), s->scene.glasses.size(),
         s->scene.jfa_glasses.size(), s->scene.mono_sprites.size());
}

JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeDestroy(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong handle) {
    auto* s = reinterpret_cast<OfficialAndroidValdiSession*>(handle);
    delete s;
}

} // extern "C"
