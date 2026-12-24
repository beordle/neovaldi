// Unified Android Vulkan 1.1 Host powered by `valdi_glass::host::EngineSession` + `IHostPlatform`.
// Mirrors `valdi_glass/ios/NeoValdiMetalView.mm` 1:1 so iOS and Android share the exact same
// EngineSession, IME lifecycle (including pointer-outside dismissal), keyboard avoidance, and WGSL shaders.

#include <android/log.h>
#include <android/native_window.h>
#include <android/native_window_jni.h>
#include <jni.h>

#include "valdi_core/cpp/Interfaces/IMainThreadDispatcher.hpp"
#include "valdi_core/cpp/Threading/Thread.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass_host/EngineSession.hpp"
#include "valdi_glass_host/GalleryRoot.hpp"
#include "valdi_glass_host/IHostPlatform.hpp"

#include <algorithm>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "ValdiGlassAndroid", __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "ValdiGlassAndroid", __VA_ARGS__)

namespace valdi_glass {
void android_text_atlas_init_jni(JNIEnv* env, jclass view_class);
} // namespace valdi_glass

namespace {

using valdi_glass::host::EngineSession;
using valdi_glass::host::IHostPlatform;
using valdi_glass::host::PointerAction;
using valdi_glass::host::SurfaceMetrics;
using valdi_glass::host::TextInputKind;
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

class AndroidMainThreadDispatcher final : public Valdi::IMainThreadDispatcher {
public:
    void dispatch(Valdi::DispatchFunction* function, bool sync) override {
        if (!function) return;
        if (sync) {
            (*function)();
            delete function;
            return;
        }
        std::lock_guard<std::mutex> lock(_mu);
        if (_shutdown) {
            delete function;
            return;
        }
        _queue.push_back(function);
    }

    size_t drain() {
        std::deque<Valdi::DispatchFunction*> batch;
        {
            std::lock_guard<std::mutex> lock(_mu);
            batch.swap(_queue);
        }
        size_t ran = 0;
        for (Valdi::DispatchFunction* fn : batch) {
            if (fn) {
                (*fn)();
                delete fn;
                ++ran;
            }
        }
        return ran;
    }

    void shutdown() {
        std::deque<Valdi::DispatchFunction*> dropped;
        {
            std::lock_guard<std::mutex> lock(_mu);
            _shutdown = true;
            dropped.swap(_queue);
        }
        for (Valdi::DispatchFunction* fn : dropped) {
            delete fn;
        }
    }

private:
    std::mutex _mu;
    std::deque<Valdi::DispatchFunction*> _queue;
    bool _shutdown = false;
};

class AndroidHostPlatform final : public IHostPlatform {
public:
    AndroidHostPlatform(JavaVM* jvm, jobject viewRef, jclass viewCls)
        : _jvm(jvm),
          _viewRef(viewRef),
          _dispatcher(Valdi::makeShared<AndroidMainThreadDispatcher>()) {
        JNIEnv* env = getEnv();
        if (env && viewCls) {
            _beginTextMid = env->GetMethodID(viewCls, "hostBeginTextInput", "(Ljava/lang/String;IIZ)V");
            _endTextMid = env->GetMethodID(viewCls, "hostEndTextInput", "()V");
            _setSelMid = env->GetMethodID(viewCls, "hostSetTextInputSelection", "(II)V");
            _setTextMid = env->GetMethodID(viewCls, "hostSetTextInputText", "(Ljava/lang/String;II)V");
            if (env->ExceptionCheck()) {
                env->ExceptionClear();
            }
        }
    }

    ~AndroidHostPlatform() override {
        if (_viewRef) {
            if (JNIEnv* env = getEnv()) {
                env->DeleteGlobalRef(_viewRef);
            }
            _viewRef = nullptr;
        }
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

    void beginTextInput(const Valdi::StringBox& text, TextRange selection, TextInputKind kind) override {
        JNIEnv* env = getEnv();
        if (!env || !_viewRef || !_beginTextMid) return;
        jstring jText = env->NewStringUTF(text.getCStr());
        const jboolean secure = (kind == TextInputKind::Password) ? JNI_TRUE : JNI_FALSE;
        env->CallVoidMethod(_viewRef, _beginTextMid, jText, selection.start, selection.end, secure);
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
        jstring jText = env->NewStringUTF(text.getCStr());
        env->CallVoidMethod(_viewRef, _setTextMid, jText, selection.start, selection.end);
        if (jText) env->DeleteLocalRef(jText);
        if (env->ExceptionCheck()) env->ExceptionClear();
    }

private:
    JNIEnv* getEnv() const {
        if (!_jvm) return nullptr;
        JNIEnv* env = nullptr;
        if (_jvm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) == JNI_OK) {
            return env;
        }
        return nullptr;
    }

    JavaVM* _jvm = nullptr;
    jobject _viewRef = nullptr;
    jmethodID _beginTextMid = nullptr;
    jmethodID _endTextMid = nullptr;
    jmethodID _setSelMid = nullptr;
    jmethodID _setTextMid = nullptr;
    Valdi::Ref<AndroidMainThreadDispatcher> _dispatcher;
};

struct AndroidGlassHost {
    ANativeWindow* window = nullptr;
    std::shared_ptr<AndroidHostPlatform> platform;
    std::unique_ptr<EngineSession> session;
    std::unique_ptr<valdi_glass::IGlassRenderer> renderer;
    SurfaceMetrics metrics;

    ~AndroidGlassHost() {
        session.reset();
        renderer.reset();
        platform.reset();
        if (window) {
            ANativeWindow_release(window);
            window = nullptr;
        }
    }
};

static std::string jstringToUtf8(JNIEnv* env, jstring jstr) {
    if (!env || !jstr) return {};
    const char* chars = env->GetStringUTFChars(jstr, nullptr);
    std::string out(chars ? chars : "");
    if (chars) env->ReleaseStringUTFChars(jstr, chars);
    return out;
}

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
    host->session->apply(host->metrics);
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
    host->session->apply(host->metrics);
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

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeTextInputCommit(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jlong handle) {
    auto* host = reinterpret_cast<AndroidGlassHost*>(handle);
    if (!host || !host->session) return;
    host->session->textInputCommit();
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
