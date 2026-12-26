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
          _viewRef(viewRef),
          _dispatcher(Valdi::makeShared<EngineThreadQueue>()) {
        JNIEnv* env = getEnv();
        if (env && viewCls) {
            // The last argument is the field's TextInputKind.
            _beginTextMid = viewMethod(env, viewCls, "hostBeginTextInput", "(Ljava/lang/String;III)V");
            _endTextMid = viewMethod(env, viewCls, "hostEndTextInput", "()V");
            _setSelMid = viewMethod(env, viewCls, "hostSetTextInputSelection", "(II)V");
            _setTextMid = viewMethod(env, viewCls, "hostSetTextInputText", "(Ljava/lang/String;II)V");
            _onEventMid = viewMethod(env, viewCls, "hostOnEvent", "(Ljava/lang/String;Ljava/lang/String;)V");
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
        JNIEnv* env = getEnv();
        if (!env || !_viewRef || !_onEventMid) return;
        jstring jType = utf8ToJstring(env, type);
        jstring jVal = utf8ToJstring(env, value);
        env->CallVoidMethod(_viewRef, _onEventMid, jType, jVal);
        if (jType) env->DeleteLocalRef(jType);
        if (jVal) env->DeleteLocalRef(jVal);
        if (env->ExceptionCheck()) env->ExceptionClear();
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

    JavaVM* _jvm = nullptr;
    jobject _viewRef = nullptr;
    jmethodID _beginTextMid = nullptr;
    jmethodID _endTextMid = nullptr;
    jmethodID _setSelMid = nullptr;
    jmethodID _setTextMid = nullptr;
    jmethodID _onEventMid = nullptr;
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
            std::string type = callContext.getParametersSize() > 0 ? callContext.getParameter(0).toString() : "";
            std::string val = callContext.getParametersSize() > 1 ? callContext.getParameter(1).toString() : "";
            p->emitHostEvent(type, val);
            return Valdi::Value::undefined();
        });

    valdi_glass::host::RootSpec spec{
        Valdi::StringCache::getGlobal().makeString(std::string_view("LightVelaGlassRoot@valdi_tsx_app/src/LightVelaGlassRoot")),
        [rootJsonPtr, onEventFn](const SurfaceMetrics& metrics) -> Valdi::Shared<Valdi::ValueConvertible> {
            struct VM : public Valdi::ValueConvertible {
                Valdi::Value value;
                explicit VM(Valdi::Value v) : value(std::move(v)) {}
                Valdi::Value toValue() override { return value; }
            };
            auto map = Valdi::makeShared<Valdi::ValueMap>();
            (*map)[STRING_LITERAL("rootJson")] = Valdi::Value(Valdi::StringCache::getGlobal().makeString(*rootJsonPtr));
            (*map)[STRING_LITERAL("safeAreaTop")] = Valdi::Value(static_cast<double>(metrics.safeArea.top));
            (*map)[STRING_LITERAL("safeAreaRight")] = Valdi::Value(static_cast<double>(metrics.safeArea.right));
            (*map)[STRING_LITERAL("safeAreaBottom")] = Valdi::Value(static_cast<double>(metrics.safeArea.bottom));
            (*map)[STRING_LITERAL("safeAreaLeft")] = Valdi::Value(static_cast<double>(metrics.safeArea.left));
            (*map)[STRING_LITERAL("keyboardInset")] = Valdi::Value(static_cast<double>(metrics.keyboardInset));
            (*map)[STRING_LITERAL("editingFieldBottom")] = Valdi::Value(static_cast<double>(metrics.editingFieldBottom));
            (*map)[STRING_LITERAL("onEvent")] = Valdi::Value(onEventFn);
            return Valdi::makeShared<VM>(Valdi::Value(map));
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

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeRenderFrame(
    JNIEnv* env, jobject thiz, jlong handle, jfloat dtSec) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeRenderFrame(env, thiz, handle, dtSec);
}

extern "C" JNIEXPORT void JNICALL
Java_expo_modules_velaglass_NeoValdiWorkbenchView_nativeDestroy(
    JNIEnv* env, jobject thiz, jlong handle) {
    Java_com_valdiglass_ValdiGlassSurfaceView_nativeDestroy(env, thiz, handle);
}
