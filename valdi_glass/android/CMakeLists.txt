cmake_minimum_required(VERSION 3.20)
project(valdi_glass_android LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

include(FetchContent)

# Pull in quickjs-ng (lightweight zero-JIT ES2023 engine, ~350KB stripped on arm64-v8a)
FetchContent_Declare(
    quickjs_ng
    GIT_REPOSITORY https://github.com/quickjs-ng/quickjs.git
    GIT_TAG        v0.18.0
    GIT_SHALLOW    TRUE
)
set(QJS_BUILD_CLI OFF CACHE BOOL "" FORCE)
set(QJS_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(quickjs_ng)

# Pull in the cross-platform Valdi-Glass C++ core (Zero-Skia, Vulkan 1.1)
add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/.. ${CMAKE_CURRENT_BINARY_DIR}/valdi_glass_core_build)

add_library(valdi_glass_android SHARED
    jni/valdi_glass_jni.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/../src/quickjs_host.cpp
)

target_include_directories(valdi_glass_android PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../include
)

target_link_libraries(valdi_glass_android PRIVATE
    valdi_glass_core
    qjs
    vulkan
    android
    log
)
