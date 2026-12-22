cmake_minimum_required(VERSION 3.20)
if(APPLE)
    project(valdi_glass LANGUAGES CXX OBJCXX)
    set(CMAKE_OBJCXX_STANDARD 20)
    set(CMAKE_OBJCXX_STANDARD_REQUIRED ON)
else()
    project(valdi_glass LANGUAGES CXX)
endif()

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Cross-platform Vulkan 1.1 discovery (Android NDK / Linux / Windows / macOS Homebrew MoltenVK)
if(APPLE)
    list(APPEND CMAKE_PREFIX_PATH "/opt/homebrew" "/usr/local")
endif()
find_package(Vulkan QUIET)
if(NOT ANDROID)
    find_package(PkgConfig QUIET)
    if(PkgConfig_FOUND)
        pkg_check_modules(HARFBUZZ_FT QUIET IMPORTED_TARGET harfbuzz freetype2)
    endif()
endif()

set(VALDI_GLASS_CORE_SRCS
    src/scene.cpp
    src/retained_scene.cpp
    src/valdi_bridge.cpp
    src/virtual_list.cpp
    src/glass_renderer.cpp
)

if(APPLE)
    list(APPEND VALDI_GLASS_CORE_SRCS
        src/text_atlas_macos.mm
        src/rhi_metal.mm
    )
elseif(ANDROID)
    list(APPEND VALDI_GLASS_CORE_SRCS
        android/jni/text_atlas_android.cpp
    )
else()
    list(APPEND VALDI_GLASS_CORE_SRCS
        src/text_atlas_fallback.cpp
    )
endif()

if(Vulkan_FOUND OR ANDROID)
    list(APPEND VALDI_GLASS_CORE_SRCS src/rhi_vulkan.cpp)
endif()
if(HARFBUZZ_FT_FOUND)
    list(APPEND VALDI_GLASS_CORE_SRCS src/glyph_atlas_hb.cpp)
endif()

add_library(valdi_glass_core STATIC ${VALDI_GLASS_CORE_SRCS})

target_include_directories(valdi_glass_core PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/include
)

if(APPLE)
    target_compile_options(valdi_glass_core PRIVATE
        -Wall -Wextra -Wno-unused-parameter -Wno-missing-field-initializers -fobjc-arc
    )
    target_link_libraries(valdi_glass_core PUBLIC
        "-framework AppKit"
        "-framework CoreGraphics"
        "-framework CoreText"
        "-framework ImageIO"
        "-framework Metal"
        "-framework QuartzCore"
        "-framework UniformTypeIdentifiers"
    )
else()
    target_compile_options(valdi_glass_core PRIVATE
        -Wall -Wextra -Wno-unused-parameter -Wno-missing-field-initializers
    )
endif()

if(ANDROID)
    target_compile_definitions(valdi_glass_core PUBLIC VALDI_GLASS_HAS_VULKAN=1)
    target_link_libraries(valdi_glass_core PUBLIC vulkan android log)
elseif(Vulkan_FOUND)
    target_compile_definitions(valdi_glass_core PUBLIC VALDI_GLASS_HAS_VULKAN=1)
    target_link_libraries(valdi_glass_core PUBLIC Vulkan::Vulkan)
endif()
if(HARFBUZZ_FT_FOUND)
    target_compile_definitions(valdi_glass_core PUBLIC VALDI_GLASS_HAS_HARFBUZZ_FT=1)
    target_link_libraries(valdi_glass_core PUBLIC PkgConfig::HARFBUZZ_FT)
endif()

# Unified AOT Shader SSOT build target (WGSL -> naga -> Vulkan 1.1 SPIR-V + Apple Metal MSL/.metallib)
find_program(NODE_EXECUTABLE node)
if(NODE_EXECUTABLE)
    add_custom_target(valdi_glass_shaders
        COMMAND ${NODE_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/tools/compile_shaders.mjs
        BYPRODUCTS ${CMAKE_CURRENT_BINARY_DIR}/spv/quad_vs.spv
        COMMENT "AOT compiling SSOT WGSL shaders via naga (SPIR-V + Metal MSL + metallib)"
    )
endif()

if(APPLE)
    add_executable(valdi_glass_demo demo/macos_showcase.mm)
    target_compile_options(valdi_glass_demo PRIVATE
        -Wall -Wextra -Wno-unused-parameter -fobjc-arc
    )
    target_link_libraries(valdi_glass_demo PRIVATE valdi_glass_core)
    target_compile_definitions(valdi_glass_demo PRIVATE
        VALDI_GLASS_SHADER_PATH="${CMAKE_CURRENT_BINARY_DIR}/valdi_glass.metallib"
        VALDI_GLASS_SPV_DIR="${CMAKE_CURRENT_BINARY_DIR}/spv"
    )
    if(TARGET valdi_glass_shaders)
        add_dependencies(valdi_glass_demo valdi_glass_shaders)
    endif()

    add_executable(valdi_glass_gallery demo/macos_gallery_app.mm)
    target_compile_options(valdi_glass_gallery PRIVATE
        -Wall -Wextra -Wno-unused-parameter -fobjc-arc
    )
    target_link_libraries(valdi_glass_gallery PRIVATE
        valdi_glass_core
        "-framework JavaScriptCore"
    )
    target_compile_definitions(valdi_glass_gallery PRIVATE
        VALDI_GLASS_SHADER_PATH="${CMAKE_CURRENT_BINARY_DIR}/valdi_glass.metallib"
        VALDI_GALLERY_JSCORE_BUNDLE="${CMAKE_CURRENT_BINARY_DIR}/valdi_gallery_jscore.js"
    )
    if(TARGET valdi_glass_shaders)
        add_dependencies(valdi_glass_gallery valdi_glass_shaders)
    endif()
endif()

add_executable(test_virtual_list tests/test_virtual_list.cpp)
target_link_libraries(test_virtual_list PRIVATE valdi_glass_core)

add_executable(test_valdi_official_backend tests/test_valdi_official_backend.cpp)
target_link_libraries(test_valdi_official_backend PRIVATE valdi_glass_core)
target_compile_definitions(test_valdi_official_backend PRIVATE
    VALDI_GLASS_SPV_DIR="${CMAKE_CURRENT_BINARY_DIR}/spv"
)
if(TARGET valdi_glass_shaders)
    add_dependencies(test_valdi_official_backend valdi_glass_shaders)
endif()

if(HARFBUZZ_FT_FOUND)
    add_executable(test_glyph_atlas_hb tests/test_glyph_atlas_hb.cpp)
    target_link_libraries(test_glyph_atlas_hb PRIVATE valdi_glass_core)
endif()

# Optional QuickJS-NG host test (exercises the exact same QuickJsGalleryHost used by Android 10 JNI!)
find_path(QJS_INCLUDE_DIR quickjs.h HINTS /opt/homebrew/include /opt/homebrew/opt/quickjs-ng/include /usr/local/include)
find_library(QJS_LIBRARY NAMES qjs quickjs HINTS /opt/homebrew/lib /opt/homebrew/opt/quickjs-ng/lib /usr/local/lib)
if(QJS_INCLUDE_DIR AND QJS_LIBRARY)
    message(STATUS "Valdi-Glass: Found QuickJS (${QJS_LIBRARY}) -> building test_quickjs_gallery")
    add_executable(test_quickjs_gallery tests/test_quickjs_gallery.cpp src/quickjs_host.cpp)
    target_include_directories(test_quickjs_gallery PRIVATE ${QJS_INCLUDE_DIR})
    target_link_libraries(test_quickjs_gallery PRIVATE valdi_glass_core ${QJS_LIBRARY})
    target_compile_definitions(test_quickjs_gallery PRIVATE
        VALDI_GLASS_SHADER_PATH="${CMAKE_CURRENT_BINARY_DIR}/valdi_glass.metallib"
        VALDI_GLASS_SPV_DIR="${CMAKE_CURRENT_BINARY_DIR}/spv"
        VALDI_GALLERY_JSCORE_BUNDLE="${CMAKE_CURRENT_BINARY_DIR}/valdi_gallery_jscore.js"
    )
    if(TARGET valdi_glass_shaders)
        add_dependencies(test_quickjs_gallery valdi_glass_shaders)
    endif()
endif()
