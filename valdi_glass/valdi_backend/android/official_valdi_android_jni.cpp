// Unified Android Vulkan 1.1 Host powered by `valdi_glass::host::EngineSession` + `IHostPlatform`.
// Mirrors `valdi_glass/ios/NeoValdiMetalView.mm` 1:1 so iOS and Android share the exact same
// EngineSession, IME lifecycle (including pointer-outside dismissal), keyboard avoidance, and WGSL shaders.

#include <android/log.h>
#include <android/native_window.h>
#include <android/native_window_jni.h>
#include <jni.h>

#include "AndroidPlatformServices.hpp"
#include "valdi_core/cpp/Threading/Thread.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"
#include "valdi_core/cpp/Utils/ValueUtils.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass_host/EngineSession.hpp"
#include "valdi_glass_host/EngineThreadQueue.hpp"
#include "valdi_glass_host/GalleryRoot.hpp"
#include "valdi_glass_host/IHostPlatform.hpp"

#include <algorithm>
#include <memory>
#include <string>
#include <string_view>
#include <thread>

#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "ValdiGlassAndroid", __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "ValdiGlassAndroid", __VA_ARGS__)

namespace valdi_glass {
void android_text_atlas_init_jni(JNIEnv* env, jclass view_class);
} // namespace valdi_glass

namespace {

using valdi_glass::android::jstringToUtf8;
using valdi_glass::android::utf8ToJstring;
using valdi_glass::host::EngineSession;
using valdi_glass::host::EngineThreadQueue;
using valdi_glass::host::IHostPlatform;
using valdi_glass::host::PointerAction;
using valdi_glass::host::SurfaceMetrics;
using valdi_glass::host::TextInputField;
using valdi_glass::host::TextRange;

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

class AndroidHostPlatform final : public IHostPlatform {
public:
    AndroidHostPlatform(JavaVM* jvm, jobject viewRef, jclass viewCls)
        : _jvm(jvm),
          _viewRef(viewRef) {
        JNIEnv* env = getEnv();
        if (env && viewCls) {
            // The last argument is the field's TextInputKind.
            _beginTextMid = viewMethod(env, viewCls, "hostBeginTextInput", "(Ljava/lang/String;III)V");
            _endTextMid = viewMethod(env, viewCls, "hostEndTextInput", "()V");
            _setSelMid = viewMethod(env, viewCls, "hostSetTextInputSelection", "(II)V");
            _setTextMid = viewMethod(env, viewCls, "hostSetTextInputText", "(Ljava/lang/String;II)V");
            _onEventMid = viewMethod(env, viewCls, "hostOnEvent", "(Ljava/lang/String;Ljava/lang/String;)V");
            _requestFrameMid = env->GetMethodID(viewCls, "hostRequestFrame", "()V");
            if (env->ExceptionCheck()) {
                env->ExceptionClear();
                _requestFrameMid = nullptr;
            }
            _viewClassRef = static_cast<jclass>(env->NewGlobalRef(viewCls));
            _rasterizeEmojiMid = env->GetStaticMethodID(viewCls, "rasterizeEmojiRgba", "(Ljava/lang/String;F[F)[B");
            if (env->ExceptionCheck()) {
                env->ExceptionClear();
                _rasterizeEmojiMid = nullptr;
            }
        }
        Valdi::Function<void()> wake;
        if (_requestFrameMid && _viewRef) {
            JavaVM* jvmCopy = _jvm;
            jobject viewRefCopy = _viewRef;
            jmethodID reqMid = _requestFrameMid;
            wake = [jvmCopy, viewRefCopy, reqMid]() {
                ScopedJniEnv jni(jvmCopy);
                if (JNIEnv* e = jni.env()) {
                    e->CallVoidMethod(viewRefCopy, reqMid);
                    if (e->ExceptionCheck()) e->ExceptionClear();
                }
            };
        }
        _dispatcher = Valdi::makeShared<EngineThreadQueue>(std::move(wake));
    }

    ~AndroidHostPlatform() override {
        ScopedJniEnv jni(_jvm);
        JNIEnv* env = jni.env();
        if (env) {
            if (_viewRef) env->DeleteGlobalRef(_viewRef);
            if (_viewClassRef) env->DeleteGlobalRef(_viewClassRef);
        }
        _viewRef = nullptr;
        _viewClassRef = nullptr;
    }

    Valdi::Ref<Valdi::IMainThreadDispatcher> mainThreadDispatcher() override {
        return _dispatcher;
    }

    size_t drain() override {
        return _dispatcher->drain();
    }

    void shutdownDispatcher() override {
        _dispatcher->shutdown();
    }

    snap::valdi_core::JavaScriptEngineType javaScriptEngine() const override {
        return snap::valdi_core::JavaScriptEngineType::QuickJS;
    }

    Valdi::PlatformType platformType() const override {
        return Valdi::PlatformTypeAndroid;
    }

    void log(Valdi::LogType type, const std::string& message) override {
        if (type == Valdi::LogTypeError) {
            LOGE("%s", message.c_str());
        } else if (type == Valdi::LogTypeWarn) {
            LOGI("[WARN] %s", message.c_str());
        }
    }

    void beginTextInput(const Valdi::StringBox& text, TextRange selection, const TextInputField& field) override {
        JNIEnv* env = getEnv();
        if (!env || !_viewRef || !_beginTextMid) return;
        jstring jText = utf8ToJstring(env, text.toStringView());
        env->CallVoidMethod(_viewRef, _beginTextMid, jText, selection.start, selection.end, static_cast<jint>(field.kind));
        if (jText) env->DeleteLocalRef(jText);
        if (env->ExceptionCheck()) env->ExceptionClear();
    }

    void endTextInput() override {
        JNIEnv* env = getEnv();
        if (!env || !_viewRef || !_endTextMid) return;
        env->CallVoidMethod(_viewRef, _endTextMid);
        if (env->ExceptionCheck()) env->ExceptionClear();
    }

    void setTextInputSelection(TextRange selection) override {
        JNIEnv* env = getEnv();
        if (!env || !_viewRef || !_setSelMid) return;
        env->CallVoidMethod(_viewRef, _setSelMid, selection.start, selection.end);
        if (env->ExceptionCheck()) env->ExceptionClear();
    }

    void setTextInputText(const Valdi::StringBox& text, TextRange selection) override {
        JNIEnv* env = getEnv();
        if (!env || !_viewRef || !_setTextMid) return;
        jstring jText = utf8ToJstring(env, text.toStringView());
        env->CallVoidMethod(_viewRef, _setTextMid, jText, selection.start, selection.end);
        if (jText) env->DeleteLocalRef(jText);
        if (env->ExceptionCheck()) env->ExceptionClear();
    }

    void emitHostEvent(const std::string& type, const std::string& value) {
        ScopedJniEnv jni(_jvm);
        JNIEnv* env = jni.env();
        if (!env || !_viewRef || !_onEventMid) return;
        jstring jType = utf8ToJstring(env, type);
        jstring jVal = utf8ToJstring(env, value);
        env->CallVoidMethod(_viewRef, _onEventMid, jType, jVal);
        if (jType) env->DeleteLocalRef(jType);
        if (jVal) env->DeleteLocalRef(jVal);
        if (env->ExceptionCheck()) env->ExceptionClear();
    }

    bool rasterizeEmoji(std::string_view utf8Cluster, float pixelSize, valdi_glass::EmojiBitmap& out) override {
        if (utf8Cluster.empty() || !_viewClassRef || !_rasterizeEmojiMid) return false;
        ScopedJniEnv jni(_jvm);
        JNIEnv* env = jni.env();
        if (!env) return false;

        std::string clusterStr(utf8Cluster);
        jstring jCluster = env->NewStringUTF(clusterStr.c_str());
        if (!jCluster) return false;
        jfloatArray jMetrics = env->NewFloatArray(5);
        if (!jMetrics) {
            env->DeleteLocalRef(jCluster);
            return false;
        }

        auto jRgba = static_cast<jbyteArray>(env->CallStaticObjectMethod(
            _viewClassRef, _rasterizeEmojiMid, jCluster, static_cast<jfloat>(pixelSize), jMetrics));
        if (env->ExceptionCheck()) {
            env->ExceptionClear();
            jRgba = nullptr;
        }

        bool ok = false;
        if (jRgba) {
            jfloat m[5] = {0, 0, 0, 0, 0};
            env->GetFloatArrayRegion(jMetrics, 0, 5, m);
            const int w = static_cast<int>(m[0]);
            const int h = static_cast<int>(m[1]);
            const jsize rgbaLen = env->GetArrayLength(jRgba);
            if (w > 0 && h > 0 && rgbaLen == w * h * 4) {
                out.width = w;
                out.height = h;
                out.advance = m[2];
                out.left = m[3];
                out.top = m[4];
                out.rgba.resize(static_cast<size_t>(rgbaLen));
                env->GetByteArrayRegion(jRgba, 0, rgbaLen, reinterpret_cast<jbyte*>(out.rgba.data()));
                ok = true;
            }
            env->DeleteLocalRef(jRgba);
        }
        env->DeleteLocalRef(jMetrics);
        env->DeleteLocalRef(jCluster);
        return ok;
    }

    void decodeImage(const Valdi::BytesView& bytes,
                     uint32_t maxSide,
                     Valdi::Function<void(Valdi::Result<DecodedImage>)> completion) override {
        completion(valdi_glass::android::decodeImage(_jvm, bytes, maxSide));
    }

    std::shared_ptr<snap::valdi_core::HTTPRequestManager> httpRequestManager() override {
        return valdi_glass::android::makeHttpRequestManager(_jvm);
    }

private:
    // Says so when the view lacks one: what needs it then does nothing.
    static jmethodID viewMethod(JNIEnv* env, jclass viewCls, const char* name, const char* signature) {
        jmethodID method = env->GetMethodID(viewCls, name, signature);
        if (env->ExceptionCheck()) {
            env->ExceptionClear();
            LOGE("The view has no method %s%s", name, signature);
            return nullptr;
        }
        return method;
    }

    JNIEnv* getEnv() const {
        if (!_jvm) return nullptr;
        JNIEnv* env = nullptr;
        if (_jvm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) == JNI_OK) {
            return env;
        }
        return nullptr;
    }

    class ScopedJniEnv {
    public:
        explicit ScopedJniEnv(JavaVM* jvm) : _jvm(jvm) {
            if (!_jvm) return;
            jint status = _jvm->GetEnv(reinterpret_cast<void**>(&_env), JNI_VERSION_1_6);
            if (status == JNI_EDETACHED) {
                if (_jvm->AttachCurrentThread(&_env, nullptr) == JNI_OK) {
                    _attached = true;
                } else {
                    _env = nullptr;
                }
            } else if (status != JNI_OK) {
                _env = nullptr;
            }
        }
        ~ScopedJniEnv() {
            if (_attached && _jvm) _jvm->DetachCurrentThread();
        }
        JNIEnv* env() const { return _env; }
    private:
        JavaVM* _jvm = nullptr;
        JNIEnv* _env = nullptr;
        bool _attached = false;
    };

    JavaVM* _jvm = nullptr;
    jobject _viewRef = nullptr;
    jclass _viewClassRef = nullptr;
    jmethodID _beginTextMid = nullptr;
    jmethodID _endTextMid = nullptr;
    jmethodID _setSelMid = nullptr;
    jmethodID _setTextMid = nullptr;
    jmethodID _onEventMid = nullptr;
    jmethodID _requestFrameMid = nullptr;
    jmethodID _rasterizeEmojiMid = nullptr;
    Valdi::Ref<EngineThreadQueue> _dispatcher;
};

struct AndroidGlassHost {
    ANativeWindow* window = nullptr;
    std::shared_ptr<AndroidHostPlatform> platform;
    std::unique_ptr<EngineSession> session;
    std::unique_ptr<valdi_glass::IGlassRenderer> renderer;
    SurfaceMetrics metrics;
    std::shared_ptr<std::string> rootJson = std::make_shared<std::string>();

    ~AndroidGlassHost() {
        session.reset();
        renderer.reset();
        platform.reset();
        if (window) {
            ANativeWindow_release(window);
            window = nullptr;
        }
    }

    // The keyboard's part of the metrics is the session's (setKeyboardInset), so it goes back as it is.
    void applyMetrics() {
        metrics.keyboardInset = session->metrics().keyboardInset;
        metrics.editingFieldBottom = session->metrics().editingFieldBottom;
        session->apply(metrics);
    }
};

} // namespace

extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* /*vm*/, void* /*reserved*/) {
    Valdi::PlatformThreadFactory::set(&g_android_thread_factory);
    return JNI_VERSION_1_6;
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeCreate(
    JNIEnv* env,
    jobject thiz,
    jobject jSurface,
    jstring jSpvDir,
    jstring /*jJsBundle*/,
    jint pxW,
    jint pxH,
    jfloat density) {
    jclass viewCls = env->GetObjectClass(thiz);
    valdi_glass::android_text_atlas_init_jni(env, viewCls);

    ANativeWindow* window = ANativeWindow_fromSurface(env, jSurface);
    if (!window) {
        LOGE("ANativeWindow_fromSurface returned null");
        return 0;
    }

    JavaVM* jvm = nullptr;
    env->GetJavaVM(&jvm);
    jobject globalView = env->NewGlobalRef(thiz);

    const std::string spvDir = jstringToUtf8(env, jSpvDir);
    const float safeDensity = std::max(1.0f, static_cast<float>(density));

    auto* host = new AndroidGlassHost();
    host->window = window;
    host->metrics.density = safeDensity;
    host->metrics.widthPts = std::max(1.0f, static_cast<float>(pxW) / safeDensity);
    host->metrics.heightPts = std::max(1.0f, static_cast<float>(pxH) / safeDensity);

    host->renderer = valdi_glass::create_vulkan_renderer(spvDir, static_cast<void*>(window));
    if (!host->renderer) {
        LOGE("create_vulkan_renderer failed (spvDir=%s)", spvDir.c_str());
        delete host;
        return 0;
    }

    host->platform = std::make_shared<AndroidHostPlatform>(jvm, globalView, viewCls);
    host->session = EngineSession::create(
        host->platform,
        valdi_glass::host::galleryRootSpec("NeoValdi Android"),
        host->metrics);

    if (!host->session) {
        LOGE("EngineSession::create failed");
        delete host;
        return 0;
    }

    LOGI("Unified EngineSession + Vulkan 1.1 initialized (%.1fx%.1f @ %.2fx)",
         host->metrics.widthPts, host->metrics.heightPts, safeDensity);
    return reinterpret_cast<jlong>(host);
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeResize(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle,
    jint pxW,
    jint pxH,
    jfloat density) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    const float safeDensity = std::max(1.0f, static_cast<float>(density));
    host->metrics.density = safeDensity;
    host->metrics.widthPts = std::max(1.0f, static_cast<float>(pxW) / safeDensity);
    host->metrics.heightPts = std::max(1.0f, static_cast<float>(pxH) / safeDensity);
    host->applyMetrics();
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeSetSafeArea(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle,
    jint pxTop,
    jint pxRight,
    jint pxBottom,
    jint pxLeft) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    const float invD = 1.0f / std::max(1.0f, host->metrics.density);
    host->metrics.safeArea = {
        std::max(0.0f, static_cast<float>(pxTop) * invD),
        std::max(0.0f, static_cast<float>(pxRight) * invD),
        std::max(0.0f, static_cast<float>(pxBottom) * invD),
        std::max(0.0f, static_cast<float>(pxLeft) * invD),
    };
    host->applyMetrics();
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeSetKeyboardInset(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle,
    jint pxBottom) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    const float invD = 1.0f / std::max(1.0f, host->metrics.density);
    host->session->setKeyboardInset(std::max(0.0f, static_cast<float>(pxBottom) * invD));
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeSetReducedMotion(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle,
    jboolean reduced) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    host->session->setReducedMotion(reduced == JNI_TRUE);
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeSetDarkMode(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle,
    jboolean dark) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    host->session->setDarkMode(dark == JNI_TRUE);
}

// Which way gravity pulls, in the axes of the screen as it is shown: x right, y down, z into it.
// Asked for by the effects that go by it alone (EngineSession::wantsGravity).
extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeGravity(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle,
    jfloat x,
    jfloat y,
    jfloat z) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    if (host->session->wantsGravity() == EngineSession::GravityWanted::No) {
        host->session->gravityStopped();
    } else {
        host->session->gravity(x, y, z);
    }
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeTouch(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle,
    jint action,
    jfloat pxX,
    jfloat pxY,
    jlong eventTimeMs) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    const float invD = 1.0f / std::max(1.0f, host->metrics.density);
    const float xPts = pxX * invD;
    const float yPts = pxY * invD;

    if (action == 99) {
        host->session->hover(xPts / std::max(1.0f, host->metrics.widthPts),
                             yPts / std::max(1.0f, host->metrics.heightPts));
        return;
    }

    PointerAction pa = PointerAction::Move;
    if (action == 0) pa = PointerAction::Down;
    else if (action == 1) pa = PointerAction::Up;
    else if (action == 2) pa = PointerAction::Move;
    else if (action == 3) pa = PointerAction::Cancel;
    host->session->pointer(pa, xPts, yPts, static_cast<double>(eventTimeMs));
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeTextInputUpdate(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle,
    jstring jText,
    jint selStart,
    jint selEnd,
    jint compStart,
    jint compEnd) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    const std::string text = jstringToUtf8(env, jText);
    host->session->textInputUpdate(text, {selStart, selEnd}, {compStart, compEnd});
}

// Returns whether the return key also types a newline.
extern "C" JNIEXPORT jboolean JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeTextInputCommit(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return JNI_FALSE;
    return host->session->textInputCommit() ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeTextInputCancel(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    host->session->textInputCancel();
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeRenderFrame(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle,
    jfloat /*dtSec*/) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session || !host->renderer) return;
    auto frame = host->session->stepAndBuild();
    if (frame.changed && frame.scene && frame.atlas) {
        host->renderer->render_to_surface(*frame.scene, *frame.atlas, 0.0);
    }
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeDestroy(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    delete host;
}

// =============================================================================
// LightVela Embedded Unified Workbench Host (expo.modules.velaglass.NeoValdiWorkbenchView)
// =============================================================================

extern "C" JNIEXPORT jlong JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeCreateWorkbench(
    JNIEnv* env,
    jobject thiz,
    jobject jSurface,
    jstring jSpvDir,
    jint pxW,
    jint pxH,
    jfloat density) {
    jclass viewCls = env->GetObjectClass(thiz);
    valdi_glass::android_text_atlas_init_jni(env, viewCls);

    ANativeWindow* window = ANativeWindow_fromSurface(env, jSurface);
    if (!window) {
        LOGE("NeoValdiWorkbenchView: ANativeWindow_fromSurface returned null");
        return 0;
    }

    JavaVM* jvm = nullptr;
    env->GetJavaVM(&jvm);
    jobject globalView = env->NewGlobalRef(thiz);

    const std::string spvDir = jstringToUtf8(env, jSpvDir);
    const float safeDensity = std::max(1.0f, static_cast<float>(density));

    auto* host = new AndroidGlassHost();
    host->window = window;
    host->metrics.density = safeDensity;
    host->metrics.widthPts = std::max(1.0f, static_cast<float>(pxW) / safeDensity);
    host->metrics.heightPts = std::max(1.0f, static_cast<float>(pxH) / safeDensity);

    host->renderer = valdi_glass::create_vulkan_renderer(spvDir, static_cast<void*>(window));
    if (!host->renderer) {
        LOGE("NeoValdiWorkbenchView: create_vulkan_renderer failed (spvDir=%s)", spvDir.c_str());
        delete host;
        return 0;
    }

    host->platform = std::make_shared<AndroidHostPlatform>(jvm, globalView, viewCls);
    auto rootJsonPtr = host->rootJson;
    std::weak_ptr<AndroidHostPlatform> weakPlatform = host->platform;

    auto onEventFn = Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
        [weakPlatform](const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
            auto p = weakPlatform.lock();
            if (!p) return Valdi::Value::undefined();
            auto toPlainString = [](const Valdi::Value& v) -> std::string {
                if (v.isString()) return v.toStringBox().slowToString();
                if (v.isNullOrUndefined()) return "";
                return v.toString();
            };
            std::string type = callContext.getParametersSize() > 0 ? toPlainString(callContext.getParameter(0)) : "";
            std::string val = callContext.getParametersSize() > 1 ? toPlainString(callContext.getParameter(1)) : "";
            p->emitHostEvent(type, val);
            return Valdi::Value::undefined();
        });

    struct CachedAndroidRootVm {
        std::string lastJson;
        bool hasLastJson = false;
        Valdi::Ref<Valdi::ValueMap> parsedMap;
        valdi_glass::host::SafeArea lastSafeArea{};
        float lastKeyboardInset = -1.0f;
        float lastEditingFieldBottom = -1.0f;
        Valdi::Shared<Valdi::ValueConvertible> cachedVm;
    };
    auto vmCache = std::make_shared<CachedAndroidRootVm>();
    const double initialWidthPts = static_cast<double>(host->metrics.widthPts);
    const double initialHeightPts = static_cast<double>(host->metrics.heightPts);

    valdi_glass::host::RootSpec spec{
        Valdi::StringCache::getGlobal().makeString(std::string_view("VelaWorkbenchRoot@vela_model_picker/src/VelaWorkbenchRoot")),
        [rootJsonPtr, vmCache, initialWidthPts, initialHeightPts, onEventFn](const SurfaceMetrics& metrics) -> Valdi::Shared<Valdi::ValueConvertible> {
            struct VM : public Valdi::ValueConvertible {
                Valdi::Value value;
                explicit VM(Valdi::Value v) : value(std::move(v)) {}
                Valdi::Value toValue() override { return value; }
            };
            const std::string& curJson = *rootJsonPtr;
            const bool jsonChanged = !vmCache->hasLastJson || curJson != vmCache->lastJson;
            const bool insetsChanged =
                metrics.safeArea.top != vmCache->lastSafeArea.top ||
                metrics.safeArea.right != vmCache->lastSafeArea.right ||
                metrics.safeArea.bottom != vmCache->lastSafeArea.bottom ||
                metrics.safeArea.left != vmCache->lastSafeArea.left ||
                metrics.keyboardInset != vmCache->lastKeyboardInset ||
                metrics.editingFieldBottom != vmCache->lastEditingFieldBottom;
            if (!jsonChanged && !insetsChanged && vmCache->cachedVm != nullptr) {
                return vmCache->cachedVm;
            }
            if (jsonChanged) {
                vmCache->lastJson = curJson;
                vmCache->hasLastJson = true;
                vmCache->parsedMap = nullptr;
                if (!curJson.empty()) {
                    auto parsed = Valdi::jsonToValue(std::string_view(curJson));
                    if (parsed && parsed.value().isMap()) {
                        vmCache->parsedMap = parsed.value().getMapRef();
                    }
                }
            }
            auto map = Valdi::makeShared<Valdi::ValueMap>();
            if (vmCache->parsedMap != nullptr) {
                for (const auto& entry : *vmCache->parsedMap) {
                    (*map)[entry.first] = entry.second;
                }
            }
            if (map->find(STRING_LITERAL("platform")) == map->end()) {
                (*map)[STRING_LITERAL("platform")] = Valdi::Value(STRING_LITERAL("android"));
            }
            if (map->find(STRING_LITERAL("initialViewportWidth")) == map->end()) {
                (*map)[STRING_LITERAL("initialViewportWidth")] = Valdi::Value(initialWidthPts);
            }
            if (map->find(STRING_LITERAL("viewportHeight")) == map->end()) {
                (*map)[STRING_LITERAL("viewportHeight")] = Valdi::Value(initialHeightPts);
            }
            if (metrics.safeArea.top > 0.0f) (*map)[STRING_LITERAL("safeAreaTop")] = Valdi::Value(static_cast<double>(metrics.safeArea.top));
            if (metrics.safeArea.right > 0.0f) (*map)[STRING_LITERAL("safeAreaRight")] = Valdi::Value(static_cast<double>(metrics.safeArea.right));
            if (metrics.safeArea.bottom > 0.0f) (*map)[STRING_LITERAL("safeAreaBottom")] = Valdi::Value(static_cast<double>(metrics.safeArea.bottom));
            if (metrics.safeArea.left > 0.0f) (*map)[STRING_LITERAL("safeAreaLeft")] = Valdi::Value(static_cast<double>(metrics.safeArea.left));
            if (metrics.keyboardInset > 0.0f) {
                (*map)[STRING_LITERAL("keyboardInset")] = Valdi::Value(static_cast<double>(metrics.keyboardInset));
                (*map)[STRING_LITERAL("keyboardVisible")] = Valdi::Value(true);
            }
            (*map)[STRING_LITERAL("editingFieldBottom")] = Valdi::Value(static_cast<double>(metrics.editingFieldBottom));
            (*map)[STRING_LITERAL("onEvent")] = Valdi::Value(onEventFn);
            vmCache->lastSafeArea = metrics.safeArea;
            vmCache->lastKeyboardInset = metrics.keyboardInset;
            vmCache->lastEditingFieldBottom = metrics.editingFieldBottom;
            vmCache->cachedVm = Valdi::makeShared<VM>(Valdi::Value(map));
            return vmCache->cachedVm;
        },
    };

    host->session = EngineSession::create(host->platform, std::move(spec), host->metrics);
    if (!host->session) {
        LOGE("NeoValdiWorkbenchView: EngineSession::create failed");
        delete host;
        return 0;
    }

    LOGI("LightVela unified NeoValdi Vulkan workbench initialized (%.1fx%.1f @ %.2fx)",
         host->metrics.widthPts, host->metrics.heightPts, safeDensity);
    return reinterpret_cast<jlong>(host);
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeSetRootJson(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle,
    jstring jRootJson) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    *host->rootJson = jstringToUtf8(env, jRootJson);
    host->applyMetrics();
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeResize(
    JNIEnv* env, jobject thiz, jlong handle, jint pxW, jint pxH, jfloat density) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeResize(env, thiz, handle, pxW, pxH, density);
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeSetSafeArea(
    JNIEnv* env, jobject thiz, jlong handle, jint pxTop, jint pxRight, jint pxBottom, jint pxLeft) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeSetSafeArea(env, thiz, handle, pxTop, pxRight, pxBottom, pxLeft);
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeSetKeyboardInset(
    JNIEnv* env, jobject thiz, jlong handle, jint pxBottom) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeSetKeyboardInset(env, thiz, handle, pxBottom);
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeSetReducedMotion(
    JNIEnv* env, jobject thiz, jlong handle, jboolean reduced) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeSetReducedMotion(env, thiz, handle, reduced);
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeTouch(
    JNIEnv* env, jobject thiz, jlong handle, jint action, jfloat pxX, jfloat pxY, jlong eventTimeMs) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeTouch(env, thiz, handle, action, pxX, pxY, eventTimeMs);
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeTextInputUpdate(
    JNIEnv* env, jobject thiz, jlong handle, jstring jText, jint selStart, jint selEnd, jint compStart, jint compEnd) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeTextInputUpdate(env, thiz, handle, jText, selStart, selEnd, compStart, compEnd);
}

extern "C" JNIEXPORT jboolean JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeTextInputCommit(
    JNIEnv* env, jobject thiz, jlong handle) {
    return Java_com_valdiglass_ValdiGlassSurfaceView_nativeTextInputCommit(env, thiz, handle);
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeTextInputCancel(
    JNIEnv* env, jobject thiz, jlong handle) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeTextInputCancel(env, thiz, handle);
}

extern "C" JNIEXPORT jboolean JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeRenderFrame(
    JNIEnv* /*env*/, jobject /*thiz*/, jlong handle, jfloat /*dtSec*/) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session || !host->renderer) return JNI_FALSE;
    auto frame = host->session->stepAndBuild();
    if (frame.changed && frame.scene && frame.atlas) {
        host->renderer->render_to_surface(*frame.scene, *frame.atlas, 0.0);
    }
    return (frame.changed || host->session->needsFrame()) ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeDestroy(
    JNIEnv* env, jobject thiz, jlong handle) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeDestroy(env, thiz, handle);
}
