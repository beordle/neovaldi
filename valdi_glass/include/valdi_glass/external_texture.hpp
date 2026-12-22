#pragma once

#include <cstdint>

namespace valdi_glass {

// Cross-platform zero-copy External Texture handle for embedding Video Players,
// Camera Previews, WebViews, or 3D/Map Views directly inside the Valdi-Glass
// self-drawing Z-order (enabling arbitrary sandwiching + real-time Liquid Glass
// refraction over live video/WebView content with ZERO CPU readback).
enum class ExternalTextureKind : uint32_t {
    None = 0,
    AppleIOSurface = 1,       // macOS / iOS: IOSurfaceRef / CVPixelBufferRef -> MTLTexture
    AndroidHardwareBuffer = 2,// Android 10+: AHardwareBuffer* / SurfaceTexture -> VkImage
    VulkanImage = 3,          // Direct VkImage handle
    MetalTexture = 4,         // Direct id<MTLTexture> handle
    WebGpuExternalTexture = 5,// Browser: GPUExternalTexture / HTMLVideoElement
};

struct ExternalTextureDescriptor {
    ExternalTextureKind kind = ExternalTextureKind::None;
    uint64_t texture_id = 0;        // Registered external texture slot in IRhiDevice
    void* native_handle = nullptr;  // Platform handle (IOSurfaceRef / AHardwareBuffer* / etc.)
    uint32_t width_px = 0;
    uint32_t height_px = 0;
    float u0 = 0.0f;
    float v0 = 0.0f;
    float u1 = 1.0f;
    float v1 = 1.0f;
    float opacity = 1.0f;
    bool flipped_y = false;
};

} // namespace valdi_glass
