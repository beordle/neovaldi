#pragma once

#include "valdi_core/HTTPRequestManager.hpp"
#include "valdi_glass_host/IHostPlatform.hpp"

#include <jni.h>

#include <memory>
#include <string>
#include <string_view>

// What the Android host has from the framework's own classes, called through JNI so that no app
// that embeds the engine has to bring Java code for it.
namespace valdi_glass::android {

// Strings cross as UTF-16. The UTF functions of JNI use a modified UTF-8 of their own, in which an
// emoji is not what it is in the engine's UTF-8.
std::string jstringToUtf8(JNIEnv* env, jstring string);
jstring utf8ToJstring(JNIEnv* env, std::string_view text);

// HttpURLConnection on a few threads. The app needs the INTERNET permission.
std::shared_ptr<snap::valdi_core::HTTPRequestManager> makeHttpRequestManager(JavaVM* jvm);

// android.graphics.ImageDecoder. Called from any thread, which it keeps busy meanwhile.
Valdi::Result<host::IHostPlatform::DecodedImage> decodeImage(JavaVM* jvm,
                                                             const Valdi::BytesView& bytes,
                                                             uint32_t maxSide);

} // namespace valdi_glass::android
