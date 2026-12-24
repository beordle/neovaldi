#include "AndroidPlatformServices.hpp"

#include "valdi_core/Cancelable.hpp"
#include "valdi_core/HTTPRequest.hpp"
#include "valdi_core/HTTPRequestManagerCompletion.hpp"
#include "valdi_core/HTTPResponse.hpp"
#include "valdi_core/cpp/Text/UTF16Utils.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"

#include <algorithm>
#include <atomic>
#include <condition_variable>
#include <deque>
#include <mutex>
#include <thread>
#include <utility>
#include <vector>

namespace valdi_glass::android {

std::string jstringToUtf8(JNIEnv* env, jstring string) {
    if (env == nullptr || string == nullptr) return {};
    const jsize length = env->GetStringLength(string);
    const jchar* chars = env->GetStringChars(string, nullptr);
    if (chars == nullptr) return {};
    const auto utf8 = Valdi::utf16ToUtf8(reinterpret_cast<const char16_t*>(chars), static_cast<size_t>(length));
    std::string out(utf8.first, utf8.second);
    env->ReleaseStringChars(string, chars);
    return out;
}

jstring utf8ToJstring(JNIEnv* env, std::string_view text) {
    const auto utf16 = Valdi::utf8ToUtf16(text.data(), text.size());
    return env->NewString(reinterpret_cast<const jchar*>(utf16.first), static_cast<jsize>(utf16.second));
}

namespace {

// The thread's JNIEnv, attaching it for as long as this lives if it was not, and a frame that
// lets go of the local references made meanwhile.
class JniScope {
public:
    explicit JniScope(JavaVM* jvm) : _jvm(jvm) {
        if (_jvm->GetEnv(reinterpret_cast<void**>(&_env), JNI_VERSION_1_6) != JNI_OK) {
            _attached = _jvm->AttachCurrentThread(&_env, nullptr) == JNI_OK;
            if (!_attached) _env = nullptr;
        }
        if (_env != nullptr && _env->PushLocalFrame(kLocalReferences) != 0) {
            _env->ExceptionClear();
            _framed = false;
        }
    }
    ~JniScope() {
        if (_env != nullptr && _framed) _env->PopLocalFrame(nullptr);
        if (_attached) _jvm->DetachCurrentThread();
    }
    JniScope(const JniScope&) = delete;
    JniScope& operator=(const JniScope&) = delete;

    JNIEnv* env() const {
        return _framed ? _env : nullptr;
    }

private:
    static constexpr jint kLocalReferences = 64;
    JavaVM* _jvm;
    JNIEnv* _env = nullptr;
    bool _attached = false;
    bool _framed = true;
};

// Calls Java methods by name and signature. Once one has thrown, or was not found, the ones after
// it do nothing and return nothing, so that a sequence of them needs checking once, at its end.
class Java {
public:
    explicit Java(JNIEnv* env) : _env(env) {}

    jclass find(const char* name) {
        if (failed()) return nullptr;
        jclass cls = _env->FindClass(name);
        check();
        return cls;
    }
    template<typename... Args>
    jobject construct(const char* cls, const char* signature, Args... args) {
        jclass found = find(cls);
        const jmethodID id = method(found, "<init>", signature);
        if (failed()) return nullptr;
        jobject made = _env->NewObject(found, id, args...);
        check();
        return made;
    }
    template<typename... Args>
    jobject callStatic(const char* cls, const char* name, const char* signature, Args... args) {
        jclass found = find(cls);
        if (failed()) return nullptr;
        const jmethodID id = _env->GetStaticMethodID(found, name, signature);
        check();
        if (failed()) return nullptr;
        jobject result = _env->CallStaticObjectMethod(found, id, args...);
        check();
        return result;
    }
    template<typename... Args>
    jobject object(jobject on, const char* name, const char* signature, Args... args) {
        const jmethodID id = methodOf(on, name, signature);
        if (failed()) return nullptr;
        jobject result = _env->CallObjectMethod(on, id, args...);
        check();
        return result;
    }
    template<typename... Args>
    jint integer(jobject on, const char* name, const char* signature, Args... args) {
        const jmethodID id = methodOf(on, name, signature);
        if (failed()) return 0;
        const jint result = _env->CallIntMethod(on, id, args...);
        check();
        return failed() ? 0 : result;
    }
    template<typename... Args>
    void run(jobject on, const char* name, const char* signature, Args... args) {
        const jmethodID id = methodOf(on, name, signature);
        if (failed()) return;
        _env->CallVoidMethod(on, id, args...);
        check();
    }
    jstring string(std::string_view text) {
        if (failed()) return nullptr;
        jstring made = utf8ToJstring(_env, text);
        check();
        return made;
    }

    // Notes what was thrown by a call made directly.
    void check() {
        jthrowable thrown = _env->ExceptionOccurred();
        if (thrown == nullptr) return;
        _env->ExceptionClear();
        jclass cls = _env->GetObjectClass(thrown);
        const jmethodID toString = _env->GetMethodID(cls, "toString", "()Ljava/lang/String;");
        auto text = static_cast<jstring>(_env->CallObjectMethod(thrown, toString));
        if (_env->ExceptionCheck() == JNI_TRUE) {
            _env->ExceptionClear();
            text = nullptr;
        }
        _error = text != nullptr ? jstringToUtf8(_env, text) : std::string("A Java exception");
    }
    void fail(std::string error) {
        if (!failed()) _error = std::move(error);
    }
    bool failed() const {
        return !_error.empty();
    }
    const std::string& error() const {
        return _error;
    }

private:
    jmethodID method(jclass cls, const char* name, const char* signature) {
        if (failed()) return nullptr;
        const jmethodID id = _env->GetMethodID(cls, name, signature);
        check();
        return id;
    }
    jmethodID methodOf(jobject on, const char* name, const char* signature) {
        if (failed()) return nullptr;
        if (on == nullptr) {
            fail(std::string("Nothing to call ") + name + " on");
            return nullptr;
        }
        return method(_env->GetObjectClass(on), name, signature);
    }

    JNIEnv* _env;
    std::string _error;
};

using Completion = std::shared_ptr<snap::valdi_core::HTTPRequestManagerCompletion>;

// --- HTTP ---------------------------------------------------------------------------------------

constexpr size_t kMaxThreads = 4;
constexpr jint kConnectTimeoutMs = 15000;
constexpr jint kReadTimeoutMs = 30000;
constexpr jsize kReadChunk = 64 * 1024;
constexpr size_t kMaxBodyBytes = 128u * 1024u * 1024u;

struct HttpTask final : public snap::valdi_core::Cancelable {
    HttpTask(snap::valdi_core::HTTPRequest request_, Completion completion_)
        : request(std::move(request_)), completion(std::move(completion_)) {}

    void cancel() override {
        cancelled = true;
    }

    const snap::valdi_core::HTTPRequest request;
    const Completion completion;
    std::atomic<bool> cancelled = false;
};

// The threads own what they use, the queue included, and are never waited for: one may be inside
// a read that takes until its timeout when the session goes away. A thread that has nothing to do
// ends, and the next request starts another.
struct HttpQueue {
    explicit HttpQueue(JavaVM* jvm_) : jvm(jvm_) {}

    JavaVM* const jvm;
    std::mutex mutex;
    std::deque<std::shared_ptr<HttpTask>> waiting;
    size_t threads = 0;
    std::atomic<bool> closed = false;
};

void performHttp(JNIEnv* env, HttpTask& task, const std::atomic<bool>& closed) {
    const auto stopped = [&] { return task.cancelled.load() || closed.load(); };
    Java java(env);
    jobject url = java.construct("java/net/URL", "(Ljava/lang/String;)V", java.string(task.request.url.toStringView()));
    jobject connection = java.object(url, "openConnection", "()Ljava/net/URLConnection;");
    jclass http = java.find("java/net/HttpURLConnection");
    if (!java.failed() && env->IsInstanceOf(connection, http) == JNI_FALSE) java.fail("Not an HTTP URL");
    java.run(connection, "setRequestMethod", "(Ljava/lang/String;)V", java.string(task.request.method.toStringView()));
    java.run(connection, "setConnectTimeout", "(I)V", kConnectTimeoutMs);
    java.run(connection, "setReadTimeout", "(I)V", kReadTimeoutMs);
    if (task.request.headers.isMap()) {
        for (const auto& it : *task.request.headers.getMap()) {
            jstring name = java.string(it.first.toStringView());
            jstring value = java.string(it.second.toString());
            java.run(connection, "setRequestProperty", "(Ljava/lang/String;Ljava/lang/String;)V", name, value);
            env->DeleteLocalRef(name);
            env->DeleteLocalRef(value);
        }
    }
    if (task.request.body.has_value() && !java.failed()) {
        const auto& body = *task.request.body;
        java.run(connection, "setDoOutput", "(Z)V", JNI_TRUE);
        java.run(connection, "setFixedLengthStreamingMode", "(I)V", static_cast<jint>(body.size()));
        jobject output = java.object(connection, "getOutputStream", "()Ljava/io/OutputStream;");
        if (!java.failed()) {
            jbyteArray array = env->NewByteArray(static_cast<jsize>(body.size()));
            java.check();
            if (!java.failed()) {
                env->SetByteArrayRegion(array, 0, static_cast<jsize>(body.size()), reinterpret_cast<const jbyte*>(body.data()));
            }
            java.run(output, "write", "([B)V", array);
        }
        java.run(output, "close", "()V");
    }

    const jint status = java.integer(connection, "getResponseCode", "()I");
    auto& strings = Valdi::StringCache::getGlobal();
    auto headers = Valdi::makeShared<Valdi::ValueMap>();
    for (jint i = 0; !java.failed(); ++i) {
        // The status line may stand first, as a value without a name.
        auto name = static_cast<jstring>(java.object(connection, "getHeaderFieldKey", "(I)Ljava/lang/String;", i));
        auto value = static_cast<jstring>(java.object(connection, "getHeaderField", "(I)Ljava/lang/String;", i));
        if (value == nullptr) break;
        if (name != nullptr) {
            (*headers)[strings.makeString(std::string_view(jstringToUtf8(env, name)))] =
                Valdi::Value(strings.makeString(std::string_view(jstringToUtf8(env, value))));
        }
        env->DeleteLocalRef(name);
        env->DeleteLocalRef(value);
    }

    auto body = Valdi::makeShared<Valdi::Bytes>();
    // An error's body is read from a stream of its own, which is null when there is none.
    jobject input = java.object(connection, status >= 400 ? "getErrorStream" : "getInputStream", "()Ljava/io/InputStream;");
    if (input != nullptr && !java.failed()) {
        jbyteArray chunk = env->NewByteArray(kReadChunk);
        java.check();
        while (!java.failed() && !stopped()) {
            const jint read = java.integer(input, "read", "([B)I", chunk);
            if (java.failed() || read < 0) break;
            const size_t before = body->size();
            if (before + static_cast<size_t>(read) > kMaxBodyBytes) {
                java.fail("The response is too large");
                break;
            }
            body->resize(before + static_cast<size_t>(read));
            env->GetByteArrayRegion(chunk, 0, read, reinterpret_cast<jbyte*>(body->data() + before));
        }
        Java closing(env);
        closing.run(input, "close", "()V");
    }
    if (connection != nullptr) {
        Java closing(env);
        closing.run(connection, "disconnect", "()V");
    }

    if (stopped()) return;
    if (java.failed()) {
        task.completion->onFail(java.error());
    } else {
        task.completion->onComplete(snap::valdi_core::HTTPResponse(status, Valdi::Value(headers), Valdi::BytesView(body)));
    }
}

void runHttpThread(const std::shared_ptr<HttpQueue>& queue) {
    while (true) {
        std::shared_ptr<HttpTask> task;
        {
            std::lock_guard<std::mutex> lock(queue->mutex);
            if (queue->waiting.empty()) {
                --queue->threads;
                return;
            }
            task = std::move(queue->waiting.front());
            queue->waiting.pop_front();
        }
        if (task->cancelled) continue;
        JniScope scope(queue->jvm);
        if (scope.env() == nullptr) {
            task->completion->onFail("No Java environment for the request");
        } else {
            performHttp(scope.env(), *task, queue->closed);
        }
    }
}

class UrlConnectionRequestManager final : public snap::valdi_core::HTTPRequestManager {
public:
    explicit UrlConnectionRequestManager(JavaVM* jvm) : _queue(std::make_shared<HttpQueue>(jvm)) {}

    ~UrlConnectionRequestManager() override {
        _queue->closed = true;
        std::lock_guard<std::mutex> lock(_queue->mutex);
        _queue->waiting.clear();
    }

    std::shared_ptr<snap::valdi_core::Cancelable> performRequest(const snap::valdi_core::HTTPRequest& request,
                                                                 const Completion& completion) override {
        auto task = std::make_shared<HttpTask>(request, completion);
        std::lock_guard<std::mutex> lock(_queue->mutex);
        _queue->waiting.push_back(task);
        if (_queue->threads < kMaxThreads) {
            ++_queue->threads;
            std::thread([queue = _queue] { runHttpThread(queue); }).detach();
        }
        return task;
    }

private:
    std::shared_ptr<HttpQueue> _queue;
};

} // namespace

std::shared_ptr<snap::valdi_core::HTTPRequestManager> makeHttpRequestManager(JavaVM* jvm) {
    return std::make_shared<UrlConnectionRequestManager>(jvm);
}

// --- Images -------------------------------------------------------------------------------------

Valdi::Result<host::IHostPlatform::DecodedImage> decodeImage(JavaVM* jvm,
                                                             const Valdi::BytesView& bytes,
                                                             uint32_t maxSide) {
    JniScope scope(jvm);
    JNIEnv* env = scope.env();
    if (env == nullptr) return Valdi::Error("No Java environment to decode the image in");
    Java java(env);

    // ImageDecoder also turns a photograph the way its metadata says. Without a listener, which
    // would have to be a Java class, it decodes to graphics memory; the copy brings it to pixels.
    jobject encoded = env->NewDirectByteBuffer(const_cast<Valdi::Byte*>(bytes.data()), static_cast<jlong>(bytes.size()));
    java.check();
    jobject source = java.callStatic("android/graphics/ImageDecoder", "createSource",
                                     "(Ljava/nio/ByteBuffer;)Landroid/graphics/ImageDecoder$Source;", encoded);
    jobject decoded = java.callStatic("android/graphics/ImageDecoder", "decodeBitmap",
                                      "(Landroid/graphics/ImageDecoder$Source;)Landroid/graphics/Bitmap;", source);
    jobject argb8888 = java.callStatic("android/graphics/Bitmap$Config", "valueOf",
                                       "(Ljava/lang/String;)Landroid/graphics/Bitmap$Config;", java.string("ARGB_8888"));
    jobject bitmap = java.object(decoded, "copy", "(Landroid/graphics/Bitmap$Config;Z)Landroid/graphics/Bitmap;", argb8888, JNI_FALSE);
    Java releasing(env);
    if (decoded != nullptr) releasing.run(decoded, "recycle", "()V");

    jint width = java.integer(bitmap, "getWidth", "()I");
    jint height = java.integer(bitmap, "getHeight", "()I");
    if (!java.failed() && static_cast<uint32_t>(std::max(width, height)) > maxSide) {
        const double scale = static_cast<double>(maxSide) / std::max(width, height);
        width = std::max(1, static_cast<jint>(width * scale + 0.5));
        height = std::max(1, static_cast<jint>(height * scale + 0.5));
        jobject reduced = java.callStatic("android/graphics/Bitmap", "createScaledBitmap",
                                          "(Landroid/graphics/Bitmap;IIZ)Landroid/graphics/Bitmap;", bitmap, width, height, JNI_TRUE);
        releasing.run(bitmap, "recycle", "()V");
        bitmap = reduced;
    }
    if (!java.failed() && java.integer(bitmap, "getRowBytes", "()I") != width * 4) {
        java.fail("The decoded image is not laid out as expected");
    }

    host::IHostPlatform::DecodedImage image;
    if (!java.failed()) {
        image.width = static_cast<uint32_t>(width);
        image.height = static_cast<uint32_t>(height);
        image.rgba.resize(static_cast<size_t>(width) * static_cast<size_t>(height) * 4u);
        jobject pixels = env->NewDirectByteBuffer(image.rgba.data(), static_cast<jlong>(image.rgba.size()));
        java.check();
        java.run(bitmap, "copyPixelsToBuffer", "(Ljava/nio/Buffer;)V", pixels);
    }
    if (bitmap != nullptr) releasing.run(bitmap, "recycle", "()V");
    if (java.failed()) return Valdi::Error(std::string_view(java.error()));

    // A Bitmap's colours are premultiplied.
    for (size_t i = 0; i < image.rgba.size(); i += 4) {
        const uint32_t alpha = image.rgba[i + 3];
        if (alpha == 0 || alpha == 255) continue;
        for (size_t c = 0; c < 3; ++c) {
            image.rgba[i + c] = static_cast<uint8_t>(std::min(255u, (image.rgba[i + c] * 255u + alpha / 2u) / alpha));
        }
    }
    return image;
}

} // namespace valdi_glass::android
