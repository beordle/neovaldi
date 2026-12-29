#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import <IOSurface/IOSurfaceRef.h>
#else
#import <IOSurface/IOSurface.h>
#endif
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#include "valdi_glass/rhi.hpp"

#include <algorithm>
#include <array>
#include <cstdio>
#include <unordered_map>
#include <vector>

namespace valdi_glass {

namespace {

static MTLPixelFormat to_mtl_fmt(RhiPixelFormat fmt) {
    switch (fmt) {
        case RhiPixelFormat::R8Unorm:         return MTLPixelFormatR8Unorm;
        case RhiPixelFormat::RGBA8Unorm_sRGB: return MTLPixelFormatRGBA8Unorm_sRGB;
        case RhiPixelFormat::BGRA8Unorm:      return MTLPixelFormatBGRA8Unorm;
        case RhiPixelFormat::RGBA16Float:     return MTLPixelFormatRGBA16Float;
        case RhiPixelFormat::RGBA32Float:     return MTLPixelFormatRGBA32Float;
    }
    return MTLPixelFormatRGBA16Float;
}

static MTLLoadAction to_mtl_load(RhiLoadAction act) {
    switch (act) {
        case RhiLoadAction::DontCare: return MTLLoadActionDontCare;
        case RhiLoadAction::Clear:    return MTLLoadActionClear;
        case RhiLoadAction::Load:     return MTLLoadActionLoad;
    }
    return MTLLoadActionDontCare;
}

class MetalRhiDevice;

class MetalRhiCommandEncoder final : public IRhiCommandEncoder {
public:
    explicit MetalRhiCommandEncoder(MetalRhiDevice& dev) : dev_(dev) {}

    void reset(id<MTLCommandBuffer> cb) {
        cb_ = cb;
        enc_ = nil;
    }

    void begin_render_pass(RhiTextureHandle target, RhiLoadAction load_action, Vec4 clear_color, RhiRect render_area = {}) override;
    void set_pipeline(RhiPipelineHandle pso) override;
    void set_vertex_bytes(uint32_t slot, const void* data, size_t bytes) override;
    void set_vertex_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset) override;
    void set_fragment_bytes(uint32_t slot, const void* data, size_t bytes) override;
    void set_fragment_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset) override;
    void set_fragment_texture(uint32_t slot, RhiTextureHandle tex) override;
    void draw(uint32_t vertex_count, uint32_t instance_count, uint32_t first_instance = 0) override;
    void set_scissor(uint32_t x, uint32_t y, uint32_t width, uint32_t height) override;
    void end_render_pass() override;
    void blit_texture(RhiTextureHandle src, uint32_t src_mip,
                      RhiTextureHandle dst, uint32_t dst_mip,
                      uint32_t width, uint32_t height) override;
    void blit_texture_region(RhiTextureHandle src, uint32_t src_mip,
                             RhiTextureHandle dst, uint32_t dst_mip,
                             uint32_t x, uint32_t y, uint32_t width, uint32_t height) override;
    void blit_texture_linear(RhiTextureHandle src, RhiTextureHandle dst) override;
    bool supports_inline_upload() const override { return true; }
    void upload_texture_rows(RhiTextureHandle tex,
                             const void* all_pixels,
                             uint32_t bytes_per_row,
                             uint32_t y0,
                             uint32_t row_count) override;

private:
    MetalRhiDevice& dev_;
    id<MTLCommandBuffer> cb_ = nil;
    id<MTLRenderCommandEncoder> enc_ = nil;
};

class MetalRhiDevice final : public IRhiDevice {
public:
    MetalRhiDevice(CAMetalLayer* layer, const std::string& shader_path)
        : layer_(layer), encoder_(*this) {
        device_ = MTLCreateSystemDefaultDevice();
        if (!device_) {
            std::fprintf(stderr, "[valdi_glass] MetalRhiDevice: failed to create MTLDevice\n");
            return;
        }
        queue_ = [device_ newCommandQueue];
        caps_.backend_name = "Metal (macOS/iOS)";
        caps_.supports_edr = true;

        if (layer_) {
            layer_.device = device_;
            layer_.pixelFormat = MTLPixelFormatRGBA16Float;
            layer_.wantsExtendedDynamicRangeContent = YES;
            CGColorSpaceRef edr_cs = CGColorSpaceCreateWithName(kCGColorSpaceExtendedLinearDisplayP3);
            if (edr_cs) {
                layer_.colorspace = edr_cs;
                CGColorSpaceRelease(edr_cs);
            }
            layer_.framebufferOnly = YES;
#if !TARGET_OS_IPHONE
            layer_.displaySyncEnabled = YES;
#endif
            layer_.maximumDrawableCount = 3;
        }
        in_flight_sem_ = dispatch_semaphore_create(3);
        init_pipelines(shader_path);
    }

    const RhiCaps& caps() const override { return caps_; }
    bool is_valid() const override { return device_ != nil && queue_ != nil && valid_; }

    RhiBufferHandle create_buffer(const void* data, size_t bytes) override {
        id<MTLBuffer> buf = nil;
        if (!data || bytes == 0) {
            uint8_t dummy[64] = {0};
            buf = [device_ newBufferWithBytes:dummy length:sizeof(dummy) options:MTLResourceStorageModeShared];
        } else {
            buf = [device_ newBufferWithBytes:data length:bytes options:MTLResourceStorageModeShared];
        }
        uint32_t id = next_id_++;
        buffers_[id] = buf;
        return {id};
    }

    void destroy_buffer(RhiBufferHandle buf) override {
        buffers_.erase(buf.id);
    }

    RhiTextureHandle create_texture(uint32_t width,
                                    uint32_t height,
                                    RhiPixelFormat fmt,
                                    uint32_t mip_levels,
                                    bool render_target,
                                    bool cpu_writable) override {
        uint32_t w = std::max(1u, width);
        uint32_t h = std::max(1u, height);
        MTLTextureDescriptor* d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:to_mtl_fmt(fmt)
                                                                                     width:w
                                                                                    height:h
                                                                                 mipmapped:(mip_levels > 1)];
        d.mipmapLevelCount = std::max(1u, mip_levels);
        MTLTextureUsage usage = MTLTextureUsageShaderRead;
        if (render_target) usage |= MTLTextureUsageRenderTarget;
        d.usage = usage;
        d.storageMode = cpu_writable ? MTLStorageModeShared : MTLStorageModePrivate;
        id<MTLTexture> tex = [device_ newTextureWithDescriptor:d];
        uint32_t id = next_id_++;
        textures_[id] = tex;
        return {id, w, h};
    }

    void upload_texture(RhiTextureHandle tex, const void* pixels, uint32_t bytes_per_row) override {
        id<MTLTexture> mt = get_texture(tex);
        if (!mt || !pixels) return;
        [mt replaceRegion:MTLRegionMake2D(0, 0, tex.width, tex.height)
              mipmapLevel:0
                withBytes:pixels
              bytesPerRow:bytes_per_row];
    }

    void destroy_texture(RhiTextureHandle tex) override {
        textures_.erase(tex.id);
    }

    RhiTextureHandle import_external_texture(const ExternalTextureDescriptor& desc) override {
        if (desc.kind == ExternalTextureKind::AppleIOSurface && desc.native_handle && desc.width_px > 0 && desc.height_px > 0) {
            IOSurfaceRef surf = static_cast<IOSurfaceRef>(desc.native_handle);
            MTLTextureDescriptor* td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm_sRGB
                                                                                          width:desc.width_px
                                                                                         height:desc.height_px
                                                                                      mipmapped:NO];
            td.usage = MTLTextureUsageShaderRead;
#if TARGET_OS_IPHONE
            td.storageMode = MTLStorageModeShared;
#else
            td.storageMode = MTLStorageModeManaged;
#endif
            id<MTLTexture> t = [device_ newTextureWithDescriptor:td iosurface:surf plane:0];
            if (!t) return {};
            uint32_t id = next_id_++;
            textures_[id] = t;
            return {id, desc.width_px, desc.height_px};
        }
        if (desc.kind == ExternalTextureKind::MetalTexture && desc.native_handle) {
            id<MTLTexture> t = (__bridge id<MTLTexture>)desc.native_handle;
            uint32_t id = next_id_++;
            textures_[id] = t;
            return {id, static_cast<uint32_t>(t.width), static_cast<uint32_t>(t.height)};
        }
        return {};
    }

    RhiPipelineHandle get_pipeline(RhiShaderId shader_id) override {
        size_t idx = static_cast<size_t>(shader_id);
        if (idx >= pipelines_.size() || !pipelines_[idx]) return {0};
        return {static_cast<uint32_t>(idx + 1)};
    }

    // Effect pipelines take the handles behind those of `pipelines_`.
    RhiPipelineHandle get_effect_pipeline(uint32_t effect) override {
        const auto [found, is_new] = effect_handles_.try_emplace(effect);
        if (is_new) {
            NSString* vs = [NSString stringWithFormat:@"effect_%08x_vs", effect];
            NSString* fs = [NSString stringWithFormat:@"effect_%08x_fs", effect];
            const bool there = library_ && [library_.functionNames containsObject:vs] && [library_.functionNames containsObject:fs];
            if (id<MTLRenderPipelineState> pso = there ? make_pso(library_, vs, fs, MTLPixelFormatRGBA16Float, true) : nil) {
                effect_pipelines_.push_back(pso);
                found->second = {static_cast<uint32_t>(pipelines_.size() + effect_pipelines_.size())};
            }
        }
        return found->second;
    }

    IRhiCommandEncoder* begin_surface_frame(uint32_t px_w, uint32_t px_h, RhiTextureHandle& out_present_tex) override {
        if (!layer_) return nullptr;
        dispatch_semaphore_wait(in_flight_sem_, DISPATCH_TIME_FOREVER);
        CGSize cur_sz = layer_.drawableSize;
        if (static_cast<uint32_t>(cur_sz.width) != px_w || static_cast<uint32_t>(cur_sz.height) != px_h) {
            layer_.drawableSize = CGSizeMake(px_w, px_h);
        }
        cur_drawable_ = [layer_ nextDrawable];
        if (!cur_drawable_) {
            dispatch_semaphore_signal(in_flight_sem_);
            return nullptr;
        }
        cur_cb_ = [queue_ commandBuffer];
        dispatch_semaphore_t sem = in_flight_sem_;
        [cur_cb_ addCompletedHandler:^(id<MTLCommandBuffer>) {
            dispatch_semaphore_signal(sem);
        }];
        uint32_t id = next_id_++;
        textures_[id] = cur_drawable_.texture;
        cur_present_tex_id_ = id;
        out_present_tex = {id, px_w, px_h};
        encoder_.reset(cur_cb_);
        return &encoder_;
    }

    bool end_surface_frame(double present_target_ts = 0.0) override {
        if (!cur_cb_ || !cur_drawable_) return false;
        if (present_target_ts > 0.0) {
            [cur_cb_ presentDrawable:cur_drawable_ atTime:present_target_ts];
        } else {
            [cur_cb_ presentDrawable:cur_drawable_];
        }
        [cur_cb_ commit];
        textures_.erase(cur_present_tex_id_);
        cur_present_tex_id_ = 0;
        cur_drawable_ = nil;
        cur_cb_ = nil;
        return true;
    }

    IRhiCommandEncoder* begin_offscreen_frame(uint32_t px_w, uint32_t px_h, RhiTextureHandle& out_present_tex) override {
        MTLTextureDescriptor* desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                                        width:px_w
                                                                                       height:px_h
                                                                                    mipmapped:NO];
        desc.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
        desc.storageMode = MTLStorageModeShared;
        cur_offscreen_tex_ = [device_ newTextureWithDescriptor:desc];
        if (!cur_offscreen_tex_) return nullptr;
        cur_cb_ = [queue_ commandBuffer];
        uint32_t id = next_id_++;
        textures_[id] = cur_offscreen_tex_;
        cur_present_tex_id_ = id;
        out_present_tex = {id, px_w, px_h};
        encoder_.reset(cur_cb_);
        return &encoder_;
    }

    bool end_offscreen_frame_to_png(const std::string& out_png_path) override {
        if (!cur_cb_ || !cur_offscreen_tex_) return false;
        [cur_cb_ commit];
        [cur_cb_ waitUntilCompleted];

        uint32_t px_w = static_cast<uint32_t>(cur_offscreen_tex_.width);
        uint32_t px_h = static_cast<uint32_t>(cur_offscreen_tex_.height);
        std::vector<uint8_t> bgra(px_w * px_h * 4);
        [cur_offscreen_tex_ getBytes:bgra.data()
                         bytesPerRow:px_w * 4
                          fromRegion:MTLRegionMake2D(0, 0, px_w, px_h)
                         mipmapLevel:0];
        for (size_t i = 0; i < bgra.size(); i += 4) {
            std::swap(bgra[i], bgra[i + 2]);
        }

        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGDataProviderRef provider = CGDataProviderCreateWithData(nullptr, bgra.data(), bgra.size(), nullptr);
        CGImageRef img = CGImageCreate(px_w, px_h, 8, 32, px_w * 4, cs,
                                       static_cast<uint32_t>(kCGBitmapByteOrderDefault) | static_cast<uint32_t>(kCGImageAlphaLast),
                                       provider, nullptr, false, kCGRenderingIntentDefault);
        NSURL* url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:out_png_path.c_str()]];
        CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)url,
                                                                     (__bridge CFStringRef)UTTypePNG.identifier,
                                                                     1, nullptr);
        bool ok = false;
        if (dest && img) {
            CGImageDestinationAddImage(dest, img, nullptr);
            ok = CGImageDestinationFinalize(dest);
        }
        if (dest) CFRelease(dest);
        if (img) CFRelease(img);
        CGDataProviderRelease(provider);
        CGColorSpaceRelease(cs);

        textures_.erase(cur_present_tex_id_);
        cur_present_tex_id_ = 0;
        cur_offscreen_tex_ = nil;
        cur_cb_ = nil;
        return ok;
    }

    // Internal lookups for MetalRhiCommandEncoder
    id<MTLBuffer> get_buffer(RhiBufferHandle h) const {
        auto it = buffers_.find(h.id);
        return (it != buffers_.end()) ? it->second : nil;
    }
    id<MTLTexture> get_texture(RhiTextureHandle h) const {
        auto it = textures_.find(h.id);
        return (it != textures_.end()) ? it->second : nil;
    }
    id<MTLRenderPipelineState> get_pso(RhiPipelineHandle h) const {
        if (h.id == 0 || h.id > pipelines_.size() + effect_pipelines_.size()) return nil;
        return h.id <= pipelines_.size() ? pipelines_[h.id - 1] : effect_pipelines_[h.id - 1 - pipelines_.size()];
    }
    id<MTLSamplerState> linear_sampler() const { return linear_sampler_; }

private:
    id<MTLRenderPipelineState> make_pso(id<MTLLibrary> lib,
                                        NSString* vs_name,
                                        NSString* fs_name,
                                        MTLPixelFormat fmt,
                                        bool blend_premul) {
        MTLRenderPipelineDescriptor* d = [[MTLRenderPipelineDescriptor alloc] init];
        d.vertexFunction = [lib newFunctionWithName:vs_name];
        d.fragmentFunction = [lib newFunctionWithName:fs_name];
        d.colorAttachments[0].pixelFormat = fmt;
        if (blend_premul) {
            d.colorAttachments[0].blendingEnabled = YES;
            d.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorOne;
            d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
            d.colorAttachments[0].sourceAlphaBlendFactor = MTLBlendFactorOne;
            d.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        }
        NSError* err = nil;
        id<MTLRenderPipelineState> pso = [device_ newRenderPipelineStateWithDescriptor:d error:&err];
        if (!pso) {
            std::fprintf(stderr, "[valdi_glass] MetalRhi PSO %s/%s error: %s\n",
                         vs_name.UTF8String, fs_name.UTF8String, err.localizedDescription.UTF8String);
        }
        return pso;
    }

    void init_pipelines(const std::string& shader_path) {
        NSError* err = nil;
        id<MTLLibrary> lib = nil;
        if (shader_path.size() >= 9 &&
            shader_path.compare(shader_path.size() - 9, 9, ".metallib") == 0) {
            NSURL* url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:shader_path.c_str()]];
            lib = [device_ newLibraryWithURL:url error:&err];
            if (!lib) {
                std::fprintf(stderr, "[valdi_glass] MetalRhi failed to load AOT %s: %s\n",
                             shader_path.c_str(), err.localizedDescription.UTF8String);
                return;
            }
        } else {
            NSString* src = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:shader_path.c_str()]
                                                      encoding:NSUTF8StringEncoding
                                                         error:&err];
            if (!src) {
                std::fprintf(stderr, "[valdi_glass] MetalRhi failed to read %s\n", shader_path.c_str());
                return;
            }
            lib = [device_ newLibraryWithSource:src options:nil error:&err];
            if (!lib) {
                std::fprintf(stderr, "[valdi_glass] MetalRhi shader error:\n%s\n", err.localizedDescription.UTF8String);
                return;
            }
        }
        library_ = lib;
        MTLSamplerDescriptor* sd = [[MTLSamplerDescriptor alloc] init];
        sd.minFilter = MTLSamplerMinMagFilterLinear;
        sd.magFilter = MTLSamplerMinMagFilterLinear;
        sd.mipFilter = MTLSamplerMipFilterLinear;
        sd.sAddressMode = MTLSamplerAddressModeClampToEdge;
        sd.tAddressMode = MTLSamplerAddressModeClampToEdge;
        linear_sampler_ = [device_ newSamplerStateWithDescriptor:sd];

        auto set = [&](RhiShaderId id, NSString* vs, NSString* fs, MTLPixelFormat fmt, bool blend) {
            pipelines_[static_cast<size_t>(id)] = make_pso(lib, vs, fs, fmt, blend);
        };
        set(RhiShaderId::Quad,          @"quad_vs",           @"quad_fs",           MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::QuadSimple,    @"quad_vs",           @"quad_fs",           MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::Shadow,       @"shadow_vs",     @"shadow_fs",      MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::MonoSprite,   @"sprite_vs",     @"sprite_fs",      MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::PolySprite,   @"poly_vs",       @"poly_fs",        MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::MeshGradient, @"mesh_vs",       @"mesh_fs",        MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::Gradient,     @"gradient_vs",   @"gradient_fs",    MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::Group,        @"fullscreen_vs", @"group_fs",       MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::GroupBlend,   @"fullscreen_vs", @"group_blend_fs", MTLPixelFormatRGBA16Float, false);
        set(RhiShaderId::BlurDown,     @"fullscreen_vs", @"blur_down_fs",   MTLPixelFormatRGBA16Float, false);
        set(RhiShaderId::BlurUp,       @"fullscreen_vs", @"blur_up_fs",     MTLPixelFormatRGBA16Float, false);
        set(RhiShaderId::VarBlur,      @"var_blur_vs",   @"var_blur_fs",    MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::GlassBg,       @"glass_vs",          @"glass_bg_fs",       MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::GlassBgSingle, @"glass_vs",          @"glass_bg_fs",       MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::GlassBgRim,    @"glass_vs",          @"glass_bg_fs",       MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::GlassFg,       @"glass_fg_vs",       @"glass_fg_fs",       MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::GlassFgSingle, @"glass_fg_vs",       @"glass_fg_fs",       MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::GlassInterior, @"glass_interior_vs", @"glass_interior_fs", MTLPixelFormatRGBA16Float, false);
        set(RhiShaderId::JfaInit,      @"fullscreen_vs", @"jfa_init_fs",    MTLPixelFormatRGBA32Float, false);
        set(RhiShaderId::JfaJump,      @"fullscreen_vs", @"jfa_jump_fs",    MTLPixelFormatRGBA32Float, false);
        set(RhiShaderId::JfaComp,      @"jfa_comp_vs",   @"jfa_comp_fs",    MTLPixelFormatRGBA16Float, true);
        set(RhiShaderId::PresentSdr,   @"fullscreen_vs", @"present_sdr_fs", MTLPixelFormatBGRA8Unorm,  false);
        set(RhiShaderId::PresentEdr,   @"fullscreen_vs", @"present_edr_fs", MTLPixelFormatRGBA16Float, false);
        set(RhiShaderId::PresentDisplaySrgb, @"fullscreen_vs", @"present_display_srgb_fs", MTLPixelFormatBGRA8Unorm,  false);
        set(RhiShaderId::PresentDisplayEdr,  @"fullscreen_vs", @"present_display_edr_fs",  MTLPixelFormatRGBA16Float, false);
        valid_ = (pipelines_[static_cast<size_t>(RhiShaderId::Quad)] != nil);
    }

    CAMetalLayer* layer_ = nil;
    id<MTLDevice> device_ = nil;
    id<MTLCommandQueue> queue_ = nil;
    id<MTLSamplerState> linear_sampler_ = nil;
    RhiCaps caps_{};
    bool valid_ = false;
    std::array<id<MTLRenderPipelineState>, static_cast<size_t>(RhiShaderId::Count)> pipelines_{};
    id<MTLLibrary> library_ = nil;
    std::vector<id<MTLRenderPipelineState>> effect_pipelines_;
    std::unordered_map<uint32_t, RhiPipelineHandle> effect_handles_; // by effect; null for one that is not there
    uint32_t next_id_ = 1;
    std::unordered_map<uint32_t, id<MTLBuffer>> buffers_;
    std::unordered_map<uint32_t, id<MTLTexture>> textures_;

    MetalRhiCommandEncoder encoder_;
    id<MTLCommandBuffer> cur_cb_ = nil;
    id<CAMetalDrawable> cur_drawable_ = nil;
    id<MTLTexture> cur_offscreen_tex_ = nil;
    uint32_t cur_present_tex_id_ = 0;
    dispatch_semaphore_t in_flight_sem_ = nil;
};

void MetalRhiCommandEncoder::begin_render_pass(RhiTextureHandle target, RhiLoadAction load_action, Vec4 clear_color, RhiRect render_area) {
    MTLRenderPassDescriptor* rp = [MTLRenderPassDescriptor renderPassDescriptor];
    rp.colorAttachments[0].texture = dev_.get_texture(target);
    rp.colorAttachments[0].loadAction = to_mtl_load(load_action);
    rp.colorAttachments[0].storeAction = MTLStoreActionStore;
    if (load_action == RhiLoadAction::Clear) {
        rp.colorAttachments[0].clearColor = MTLClearColorMake(clear_color.r, clear_color.g, clear_color.b, clear_color.a);
    }
    enc_ = [cb_ renderCommandEncoderWithDescriptor:rp];
    if (render_area.valid()) {
        set_scissor(render_area.x, render_area.y, render_area.width, render_area.height);
    }
    if (dev_.linear_sampler()) {
        [enc_ setFragmentSamplerState:dev_.linear_sampler() atIndex:0];
    }
}

void MetalRhiCommandEncoder::set_pipeline(RhiPipelineHandle pso) {
    [enc_ setRenderPipelineState:dev_.get_pso(pso)];
}

void MetalRhiCommandEncoder::set_vertex_bytes(uint32_t slot, const void* data, size_t bytes) {
    [enc_ setVertexBytes:data length:bytes atIndex:slot];
}

void MetalRhiCommandEncoder::set_vertex_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset) {
    [enc_ setVertexBuffer:dev_.get_buffer(buf) offset:offset atIndex:slot];
}

void MetalRhiCommandEncoder::set_fragment_bytes(uint32_t slot, const void* data, size_t bytes) {
    [enc_ setFragmentBytes:data length:bytes atIndex:slot];
}

void MetalRhiCommandEncoder::set_fragment_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset) {
    [enc_ setFragmentBuffer:dev_.get_buffer(buf) offset:offset atIndex:slot];
}

void MetalRhiCommandEncoder::set_fragment_texture(uint32_t slot, RhiTextureHandle tex) {
    [enc_ setFragmentTexture:dev_.get_texture(tex) atIndex:slot];
}

void MetalRhiCommandEncoder::draw(uint32_t vertex_count, uint32_t instance_count, uint32_t first_instance) {
    if (first_instance == 0) {
        [enc_ drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:vertex_count instanceCount:instance_count];
    } else {
        [enc_ drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:vertex_count instanceCount:instance_count baseInstance:first_instance];
    }
}

void MetalRhiCommandEncoder::set_scissor(uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
    if (enc_ && width > 0 && height > 0) {
        MTLScissorRect sc{x, y, width, height};
        [enc_ setScissorRect:sc];
    }
}

void MetalRhiCommandEncoder::end_render_pass() {
    if (enc_) {
        [enc_ endEncoding];
        enc_ = nil;
    }
}

void MetalRhiCommandEncoder::blit_texture(RhiTextureHandle src, uint32_t src_mip,
                                          RhiTextureHandle dst, uint32_t dst_mip,
                                          uint32_t width, uint32_t height) {
    blit_texture_region(src, src_mip, dst, dst_mip, 0, 0, width, height);
}

void MetalRhiCommandEncoder::blit_texture_region(RhiTextureHandle src, uint32_t src_mip,
                                                 RhiTextureHandle dst, uint32_t dst_mip,
                                                 uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
    if (width == 0 || height == 0) return;
    id<MTLBlitCommandEncoder> blit = [cb_ blitCommandEncoder];
    [blit copyFromTexture:dev_.get_texture(src) sourceSlice:0 sourceLevel:src_mip
             sourceOrigin:MTLOriginMake(x, y, 0) sourceSize:MTLSizeMake(width, height, 1)
                toTexture:dev_.get_texture(dst) destinationSlice:0 destinationLevel:dst_mip
        destinationOrigin:MTLOriginMake(x, y, 0)];
    [blit endEncoding];
}

void MetalRhiCommandEncoder::blit_texture_linear(RhiTextureHandle src, RhiTextureHandle dst) {
    begin_render_pass(dst, RhiLoadAction::DontCare, {0.0f, 0.0f, 0.0f, 1.0f});
    set_pipeline(dev_.get_pipeline(RhiShaderId::PresentEdr));
    set_fragment_texture(0, src);
    draw(6, 1);
    end_render_pass();
}

void MetalRhiCommandEncoder::upload_texture_rows(RhiTextureHandle tex,
                                                 const void* all_pixels,
                                                 uint32_t bytes_per_row,
                                                 uint32_t y0,
                                                 uint32_t row_count) {
    id<MTLTexture> mt = dev_.get_texture(tex);
    if (!mt || !all_pixels || row_count == 0 || y0 >= tex.height) return;
    uint32_t rows = std::min(row_count, tex.height - y0);
    const uint8_t* src = static_cast<const uint8_t*>(all_pixels) + static_cast<size_t>(y0) * bytes_per_row;
    [mt replaceRegion:MTLRegionMake2D(0, y0, tex.width, rows)
          mipmapLevel:0
            withBytes:src
          bytesPerRow:bytes_per_row];
}

} // namespace

std::unique_ptr<IRhiDevice> create_metal_rhi_device(void* ca_metal_layer, const std::string& shader_path) {
    CAMetalLayer* layer = (__bridge CAMetalLayer*)ca_metal_layer;
    return std::make_unique<MetalRhiDevice>(layer, shader_path);
}

bool write_bgra_png(const std::string& out_png_path, uint32_t w, uint32_t h, const uint8_t* bgra_in) {
    if (!bgra_in || w == 0 || h == 0) return false;
    std::vector<uint8_t> rgba(w * h * 4);
    for (size_t i = 0; i < rgba.size(); i += 4) {
        rgba[i + 0] = bgra_in[i + 2];
        rgba[i + 1] = bgra_in[i + 1];
        rgba[i + 2] = bgra_in[i + 0];
        rgba[i + 3] = bgra_in[i + 3];
    }
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGDataProviderRef provider = CGDataProviderCreateWithData(nullptr, rgba.data(), rgba.size(), nullptr);
    CGImageRef img = CGImageCreate(w, h, 8, 32, w * 4, cs,
                                   static_cast<uint32_t>(kCGBitmapByteOrderDefault) | static_cast<uint32_t>(kCGImageAlphaLast),
                                   provider, nullptr, false, kCGRenderingIntentDefault);
    NSURL* url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:out_png_path.c_str()]];
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)url,
                                                                 (__bridge CFStringRef)UTTypePNG.identifier,
                                                                 1, nullptr);
    bool ok = false;
    if (dest && img) {
        CGImageDestinationAddImage(dest, img, nullptr);
        ok = CGImageDestinationFinalize(dest);
    }
    if (dest) CFRelease(dest);
    if (img) CFRelease(img);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(cs);
    return ok;
}

} // namespace valdi_glass
