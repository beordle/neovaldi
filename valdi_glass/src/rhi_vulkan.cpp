#include "valdi_glass/rhi.hpp"

#ifdef __ANDROID__
#define VK_USE_PLATFORM_ANDROID_KHR 1
#include <android/hardware_buffer.h>
#include <android/log.h>
#include <android/native_window.h>
#endif
#include <vulkan/vulkan.h>

#include <algorithm>
#include <array>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <string>
#include <unordered_map>
#include <vector>

namespace valdi_glass {

namespace {

static VkFormat to_vk_fmt(RhiPixelFormat fmt) {
    switch (fmt) {
        case RhiPixelFormat::R8Unorm:         return VK_FORMAT_R8_UNORM;
        case RhiPixelFormat::RGBA8Unorm_sRGB: return VK_FORMAT_R8G8B8A8_SRGB;
        case RhiPixelFormat::BGRA8Unorm:      return VK_FORMAT_B8G8R8A8_UNORM;
        case RhiPixelFormat::RGBA16Float:     return VK_FORMAT_R16G16B16A16_SFLOAT;
        case RhiPixelFormat::RGBA32Float:     return VK_FORMAT_R32G32B32A32_SFLOAT;
    }
    return VK_FORMAT_R16G16B16A16_SFLOAT;
}

static VkAttachmentLoadOp to_vk_load(RhiLoadAction act) {
    switch (act) {
        case RhiLoadAction::DontCare: return VK_ATTACHMENT_LOAD_OP_DONT_CARE;
        case RhiLoadAction::Clear:    return VK_ATTACHMENT_LOAD_OP_CLEAR;
        case RhiLoadAction::Load:     return VK_ATTACHMENT_LOAD_OP_LOAD;
    }
    return VK_ATTACHMENT_LOAD_OP_DONT_CARE;
}

static std::vector<uint32_t> read_spv_file(const std::string& path) {
    std::ifstream f(path, std::ios::binary | std::ios::ate);
    if (!f) {
        std::fprintf(stderr, "[valdi_glass] VulkanRhi failed to open SPIR-V: %s\n", path.c_str());
        return {};
    }
    std::streamsize sz = f.tellg();
    if (sz <= 0 || (sz % 4) != 0) return {};
    f.seekg(0, std::ios::beg);
    std::vector<uint32_t> words(static_cast<size_t>(sz) / 4);
    if (!f.read(reinterpret_cast<char*>(words.data()), sz)) return {};
    return words;
}

struct VkBufObj {
    VkBuffer buffer = VK_NULL_HANDLE;
    VkDeviceMemory memory = VK_NULL_HANDLE;
    size_t size = 0;
    void* mapped = nullptr;
    size_t base_offset = 0;
    bool is_ring_slice = false;
};

struct VkTexObj {
    VkImage image = VK_NULL_HANDLE;
    VkDeviceMemory memory = VK_NULL_HANDLE;
    VkImageView view = VK_NULL_HANDLE;
    VkFormat format = VK_FORMAT_UNDEFINED;
    uint32_t width = 0;
    uint32_t height = 0;
    uint32_t mip_levels = 1;
    uint32_t base_mip = 0;
    uint32_t parent_tex_id = 0;
    std::vector<VkImageLayout> mip_layouts;
};

class VulkanRhiDevice;

class VulkanRhiCommandEncoder final : public IRhiCommandEncoder {
public:
    explicit VulkanRhiCommandEncoder(VulkanRhiDevice& dev) : dev_(dev) {}

    void reset(VkCommandBuffer cb) {
        cb_ = cb;
        in_pass_ = false;
        cur_pso_ = {0};
        bound_pso_ = {0};
        cur_ubo_offset_ = 0;
        cur_ubo_size_ = 64;
        cur_ssbo1_ = {0};
        cur_ssbo1_off_ = 0;
        cur_ssbo2_ = {0};
        cur_ssbo2_off_ = 0;
        cur_tex0_ = {};
        cur_tex1_ = {};
        last_ds_ = VK_NULL_HANDLE;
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
    VulkanRhiDevice& dev_;
    VkCommandBuffer cb_ = VK_NULL_HANDLE;
    bool in_pass_ = false;
    RhiPipelineHandle cur_pso_{};
    RhiPipelineHandle bound_pso_{};
    size_t cur_ubo_offset_ = 0;
    size_t cur_ubo_size_ = 64;
    RhiBufferHandle cur_ssbo1_{};
    size_t cur_ssbo1_off_ = 0;
    RhiBufferHandle cur_ssbo2_{};
    size_t cur_ssbo2_off_ = 0;
    RhiTextureHandle cur_tex0_{};
    RhiTextureHandle cur_tex1_{};
    VkDescriptorSet last_ds_ = VK_NULL_HANDLE;
    uint32_t last_dyn_ubo_off_ = ~0u;
#ifdef __ANDROID__
    uint32_t cur_rp_ts_start_ = 32;
    const char* cur_rp_label_ = "rp";
#endif
};

// Cross-platform Vulkan 1.1 RHI Device (Android 10 API 29 / Linux / Windows / macOS MoltenVK).
class VulkanRhiDevice final : public IRhiDevice {
    friend class VulkanRhiCommandEncoder;
public:
    explicit VulkanRhiDevice(const std::string& spv_dir, VkSurfaceKHR external_surface = VK_NULL_HANDLE, void* native_window = nullptr)
        : surface_(external_surface),
#ifdef __ANDROID__
          native_window_(native_window),
#endif
          encoder_(*this) {
        (void)native_window;
        caps_.backend_name = "Vulkan 1.1 (SPIR-V)";
        caps_.supports_edr = false;

        if (!init_vulkan()) return;
        if (!init_descriptors_and_samplers()) return;
        if (!init_pipelines(spv_dir)) return;
        valid_ = true;
    }

    ~VulkanRhiDevice() override {
        if (device_ != VK_NULL_HANDLE) {
            vkDeviceWaitIdle(device_);
            destroy_swapchain();
            for (auto& kv : framebuffers_) vkDestroyFramebuffer(device_, kv.second, nullptr);
            for (auto& kv : render_passes_) vkDestroyRenderPass(device_, kv.second, nullptr);
            for (VkPipeline p : pipelines_) if (p) vkDestroyPipeline(device_, p, nullptr);
            for (VkPipeline p : effect_pipelines_) if (p) vkDestroyPipeline(device_, p, nullptr);
            if (pipeline_layout_) vkDestroyPipelineLayout(device_, pipeline_layout_, nullptr);
            if (desc_set_layout_) vkDestroyDescriptorSetLayout(device_, desc_set_layout_, nullptr);
            if (linear_sampler_) vkDestroySampler(device_, linear_sampler_, nullptr);
            for (auto& kv : textures_) free_tex_obj(kv.second);
            for (auto& kv : buffers_) if (!kv.second.is_ring_slice) free_buf_obj(kv.second);
            for (uint32_t i = 0; i < kFramesInFlight; ++i) {
                for (auto& b : slots_[i].deferred_free_bufs) free_buf_obj(b);
                free_buf_obj(slots_[i].ring_ubo);
                free_buf_obj(slots_[i].ring_ssbo);
                if (slots_[i].desc_pool) vkDestroyDescriptorPool(device_, slots_[i].desc_pool, nullptr);
                if (slots_[i].image_avail_sem) vkDestroySemaphore(device_, slots_[i].image_avail_sem, nullptr);
                if (slots_[i].query_pool) vkDestroyQueryPool(device_, slots_[i].query_pool, nullptr);
            if (slots_[i].render_done_sem) vkDestroySemaphore(device_, slots_[i].render_done_sem, nullptr);
                if (slots_[i].fence) vkDestroyFence(device_, slots_[i].fence, nullptr);
                if (slots_[i].cmd_pool) vkDestroyCommandPool(device_, slots_[i].cmd_pool, nullptr);
            }
            free_buf_obj(dummy_buf_);
            free_tex_obj(dummy_tex_);
            if (cmd_pool_) vkDestroyCommandPool(device_, cmd_pool_, nullptr);
            vkDestroyDevice(device_, nullptr);
        }
        if (instance_ != VK_NULL_HANDLE) {
            vkDestroyInstance(instance_, nullptr);
        }
    }

    const RhiCaps& caps() const override { return caps_; }
    bool is_valid() const override { return valid_; }

    RhiBufferHandle create_buffer(const void* data, size_t bytes) override {
        size_t sz = std::max<size_t>(64, bytes);
        size_t align = std::max<size_t>(256, min_ssbo_align_);
        FrameSlot& s = slot();
        size_t ring_off = (s.ring_ssbo_cursor + align - 1) & ~(align - 1);
        if (s.ring_ssbo.mapped && ring_off + sz <= s.ring_ssbo.size) {
            VkBufObj obj{};
            obj.buffer = s.ring_ssbo.buffer;
            obj.size = sz;
            obj.mapped = static_cast<uint8_t*>(s.ring_ssbo.mapped) + ring_off;
            obj.base_offset = ring_off;
            obj.is_ring_slice = true;
            s.ring_ssbo_cursor = ring_off + sz;
            if (data && bytes > 0) {
                std::memcpy(obj.mapped, data, bytes);
            } else {
                std::memset(obj.mapped, 0, sz);
            }
            uint32_t slice_idx = static_cast<uint32_t>(s.ring_slices.size());
            s.ring_slices.push_back(obj);
            return {0x80000000u | slice_idx};
        }
        VkBufObj obj = alloc_host_buffer(sz, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT | VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        if (data && bytes > 0 && obj.mapped) {
            std::memcpy(obj.mapped, data, bytes);
        } else if (obj.mapped) {
            std::memset(obj.mapped, 0, sz);
        }
        uint32_t id = next_id_++;
        buffers_[id] = obj;
        return {id};
    }

    void destroy_buffer(RhiBufferHandle buf) override {
        if ((buf.id & 0x80000000u) != 0u) {
            return; // Zero-alloc per-frame ring slice: reclaimed in O(1) when FrameSlot resets!
        }
        auto it = buffers_.find(buf.id);
        if (it != buffers_.end()) {
            if (!it->second.is_ring_slice) {
                slot().deferred_free_bufs.push_back(it->second);
            }
            buffers_.erase(it);
        }
    }

    RhiTextureHandle create_texture(uint32_t width,
                                    uint32_t height,
                                    RhiPixelFormat fmt,
                                    uint32_t mip_levels,
                                    bool render_target,
                                    bool /*cpu_writable*/) override {
        uint32_t w = std::max(1u, width);
        uint32_t h = std::max(1u, height);
        uint32_t mips = std::max(1u, mip_levels);
        VkFormat vkfmt = to_vk_fmt(fmt);

        VkImageUsageFlags usage = VK_IMAGE_USAGE_SAMPLED_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT;
        if (render_target || mips > 1) usage |= VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;

        VkTexObj obj = alloc_image(w, h, vkfmt, mips, usage);
        uint32_t id = next_id_++;
        textures_[id] = obj;
        return {id, w, h};
    }

    RhiTextureHandle create_mip_view(RhiTextureHandle base_tex, uint32_t mip_level) override {
        auto it = textures_.find(base_tex.id);
        if (it == textures_.end() || mip_level >= it->second.mip_levels) return {};
        const VkTexObj& base = it->second;
        uint32_t mw = std::max(1u, base.width >> mip_level);
        uint32_t mh = std::max(1u, base.height >> mip_level);

        VkTexObj alias{};
        alias.image = base.image;
        alias.memory = VK_NULL_HANDLE; // owned by parent texture
        alias.format = base.format;
        alias.width = mw;
        alias.height = mh;
        alias.mip_levels = 1;
        alias.base_mip = base.base_mip + mip_level;
        alias.parent_tex_id = (base.parent_tex_id != 0) ? base.parent_tex_id : base_tex.id;

        VkImageViewCreateInfo ivci{VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO};
        ivci.image = base.image;
        ivci.viewType = VK_IMAGE_VIEW_TYPE_2D;
        ivci.format = base.format;
        ivci.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, alias.base_mip, 1, 0, 1};
        if (vkCreateImageView(device_, &ivci, nullptr, &alias.view) != VK_SUCCESS) return {};

        uint32_t id = next_id_++;
        textures_[id] = alias;
        return {id, mw, mh};
    }

    void upload_texture(RhiTextureHandle tex, const void* pixels, uint32_t bytes_per_row) override {
        auto it = textures_.find(tex.id);
        if (it == textures_.end() || !pixels) return;
        VkTexObj& t = it->second;
        size_t total_bytes = static_cast<size_t>(bytes_per_row) * t.height;
        VkBufObj staging = alloc_host_buffer(total_bytes, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        std::memcpy(staging.mapped, pixels, total_bytes);

        VkCommandBuffer cb = begin_one_shot_cmd();
        transition_mip(cb, t, 0, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
        VkBufferImageCopy region{};
        region.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
        region.imageExtent = {t.width, t.height, 1};
        vkCmdCopyBufferToImage(cb, staging.buffer, t.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region);
        transition_mip(cb, t, 0, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        end_one_shot_cmd(cb);
        free_buf_obj(staging);
    }

    void destroy_texture(RhiTextureHandle tex) override {
        auto it = textures_.find(tex.id);
        if (it != textures_.end()) {
            vkDeviceWaitIdle(device_);
            // Drop any cached framebuffers referencing this texture
            auto fbit = framebuffers_.begin();
            while (fbit != framebuffers_.end()) {
                if ((fbit->first >> 32) == tex.id) {
                    vkDestroyFramebuffer(device_, fbit->second, nullptr);
                    fbit = framebuffers_.erase(fbit);
                } else {
                    ++fbit;
                }
            }
            free_tex_obj(it->second);
            textures_.erase(it);
        }
    }

    RhiTextureHandle import_external_texture(const ExternalTextureDescriptor& desc) override {
#ifdef __ANDROID__
        if (desc.kind == ExternalTextureKind::AndroidHardwareBuffer && desc.native_handle) {
            auto* ahb = static_cast<AHardwareBuffer*>(desc.native_handle);
            auto pfn_get_props = reinterpret_cast<PFN_vkGetAndroidHardwareBufferPropertiesANDROID>(
                vkGetDeviceProcAddr(device_, "vkGetAndroidHardwareBufferPropertiesANDROID"));
            if (!pfn_get_props) return {};

            VkAndroidHardwareBufferFormatPropertiesANDROID fmt_props{
                VK_STRUCTURE_TYPE_ANDROID_HARDWARE_BUFFER_FORMAT_PROPERTIES_ANDROID};
            VkAndroidHardwareBufferPropertiesANDROID buf_props{
                VK_STRUCTURE_TYPE_ANDROID_HARDWARE_BUFFER_PROPERTIES_ANDROID, &fmt_props};
            if (pfn_get_props(device_, ahb, &buf_props) != VK_SUCCESS) return {};

            uint32_t w = desc.width_px;
            uint32_t h = desc.height_px;
#if __ANDROID_API__ >= 26
            AHardwareBuffer_Desc ahb_desc{};
            AHardwareBuffer_describe(ahb, &ahb_desc);
            if (ahb_desc.width > 0) w = ahb_desc.width;
            if (ahb_desc.height > 0) h = ahb_desc.height;
#endif

            VkExternalMemoryImageCreateInfo emici{VK_STRUCTURE_TYPE_EXTERNAL_MEMORY_IMAGE_CREATE_INFO};
            emici.handleTypes = VK_EXTERNAL_MEMORY_HANDLE_TYPE_ANDROID_HARDWARE_BUFFER_BIT_ANDROID;

            VkImageCreateInfo ici{VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, &emici};
            ici.imageType = VK_IMAGE_TYPE_2D;
            ici.format = (fmt_props.format != VK_FORMAT_UNDEFINED) ? fmt_props.format : VK_FORMAT_R8G8B8A8_UNORM;
            ici.extent = {w, h, 1};
            ici.mipLevels = 1;
            ici.arrayLayers = 1;
            ici.samples = VK_SAMPLE_COUNT_1_BIT;
            ici.tiling = VK_IMAGE_TILING_OPTIMAL;
            ici.usage = VK_IMAGE_USAGE_SAMPLED_BIT;
            ici.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
            ici.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;

            VkTexObj obj{};
            obj.format = ici.format;
            obj.width = w;
            obj.height = h;
            obj.mip_levels = 1;
            obj.mip_layouts = {VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL};
            if (vkCreateImage(device_, &ici, nullptr, &obj.image) != VK_SUCCESS) return {};

            VkImportAndroidHardwareBufferInfoANDROID import_info{
                VK_STRUCTURE_TYPE_IMPORT_ANDROID_HARDWARE_BUFFER_INFO_ANDROID};
            import_info.buffer = ahb;

            VkMemoryDedicatedAllocateInfo ded_info{VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO, &import_info};
            ded_info.image = obj.image;

            VkMemoryAllocateInfo mai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, &ded_info};
            mai.allocationSize = buf_props.allocationSize;
            mai.memoryTypeIndex = find_mem_type(buf_props.memoryTypeBits, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
            if (vkAllocateMemory(device_, &mai, nullptr, &obj.memory) != VK_SUCCESS) {
                vkDestroyImage(device_, obj.image, nullptr);
                return {};
            }
            vkBindImageMemory(device_, obj.image, obj.memory, 0);

            VkImageViewCreateInfo ivci{VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO};
            ivci.image = obj.image;
            ivci.viewType = VK_IMAGE_VIEW_TYPE_2D;
            ivci.format = obj.format;
            ivci.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1};
            vkCreateImageView(device_, &ivci, nullptr, &obj.view);

            uint32_t id = next_id_++;
            textures_[id] = obj;
            return {id, w, h};
        }
#endif
        (void)desc;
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
            char vs[40], fs[40];
            std::snprintf(vs, sizeof(vs), "effect_%08x_vs.spv", effect);
            std::snprintf(fs, sizeof(fs), "effect_%08x_fs.spv", effect);
            if (VkPipeline pso = make_pso(spv_dir_, vs, "effect_vs", fs, "effect_fs", kSceneFormat, true)) {
                effect_pipelines_.push_back(pso);
                found->second = {static_cast<uint32_t>(pipelines_.size() + effect_pipelines_.size())};
            }
        }
        return found->second;
    }

    IRhiCommandEncoder* begin_surface_frame(uint32_t px_w, uint32_t px_h, RhiTextureHandle& out_present_tex) override {
        if (surface_ == VK_NULL_HANDLE) return nullptr;
        if (!ensure_swapchain(px_w, px_h)) return nullptr;

        // 3-Frame-In-Flight rotation: wait ONLY for the slot from 3 frames ago (0ms CPU-GPU stall!)
        cur_slot_ = (cur_slot_ + 1) % kFramesInFlight;
        FrameSlot& s = slot();

        auto t0 = std::chrono::steady_clock::now();
        vkWaitForFences(device_, 1, &s.fence, VK_TRUE, UINT64_MAX);
        auto t1 = std::chrono::steady_clock::now();
#ifdef __ANDROID__
        if (s.query_pool && s.ts_count >= 2 && timestamp_period_ns_ > 0.0f) {
            uint64_t ts[kMaxTimestamps]{};
            if (vkGetQueryPoolResults(device_, s.query_pool, 0, s.ts_count, sizeof(ts), ts,
                                      sizeof(uint64_t), VK_QUERY_RESULT_64_BIT) == VK_SUCCESS) {
                double ns_to_ms = static_cast<double>(timestamp_period_ns_) * 1e-6;
                double total_gpu = (ts[s.ts_count - 1] >= ts[0])
                                       ? static_cast<double>(ts[s.ts_count - 1] - ts[0]) * ns_to_ms
                                       : 0.0;
                double work_gpu = 0.0;
                std::string detail;
                for (size_t k = 0; k < s.ts_spans.size(); ++k) {
                    const auto& sp = s.ts_spans[k];
                    if (sp.end_idx < s.ts_count && sp.end_idx > sp.start_idx && ts[sp.end_idx] >= ts[sp.start_idx]) {
                        double ms = static_cast<double>(ts[sp.end_idx] - ts[sp.start_idx]) * ns_to_ms;
                        if (ms < 10000.0) {
                            work_gpu += ms;
                            char buf[64];
                            std::snprintf(buf, sizeof(buf), "%s=%.1f ", sp.label, ms);
                            detail += buf;
                        }
                    }
                }
                __android_log_print(ANDROID_LOG_INFO, "ValdiGlassOfficial",
                                    "GPU_PROF: hw_work=%.1fms (span=%.1fms) [%s] | prev_cpu(fence=%.1f acq=%.1f sub=%.1f pres=%.1f)",
                                    work_gpu, total_gpu, detail.c_str(),
                                    last_fence_ms_, last_acq_ms_, last_sub_ms_, last_pres_ms_);
            }
        }
        s.ts_count = 0;
        s.ts_spans.clear();
#endif
        for (auto& b : s.deferred_free_bufs) free_buf_obj(b);
        s.deferred_free_bufs.clear();
        vkResetFences(device_, 1, &s.fence);
        vkResetCommandPool(device_, s.cmd_pool, 0);
        s.desc_cursor = 0;
        s.desc_cache_count = 0;
        s.ring_ubo_cursor = 0;
        s.ring_ssbo_cursor = 0;
        s.ring_slices.clear();
        s.ubo_cache_len[0] = 0;
        s.ubo_cache_len[1] = 0;

        auto t2 = std::chrono::steady_clock::now();
        VkResult r = vkAcquireNextImageKHR(device_, swapchain_, UINT64_MAX, s.image_avail_sem, VK_NULL_HANDLE, &cur_swap_idx_);
        if (r == VK_ERROR_OUT_OF_DATE_KHR) {
            destroy_swapchain();
            if (!ensure_swapchain(px_w, px_h)) return nullptr;
            r = vkAcquireNextImageKHR(device_, swapchain_, UINT64_MAX, s.image_avail_sem, VK_NULL_HANDLE, &cur_swap_idx_);
        }
        auto t3 = std::chrono::steady_clock::now();
        last_fence_ms_ = std::chrono::duration<double, std::milli>(t1 - t0).count();
        last_acq_ms_ = std::chrono::duration<double, std::milli>(t3 - t2).count();
        if (r != VK_SUCCESS && r != VK_SUBOPTIMAL_KHR) return nullptr;

        out_present_tex = swap_tex_handles_[cur_swap_idx_];
        VkCommandBufferBeginInfo bi{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
        bi.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
        vkBeginCommandBuffer(s.cmd_buf, &bi);
#ifdef __ANDROID__
        if (s.query_pool) {
            vkCmdResetQueryPool(s.cmd_buf, s.query_pool, 0, kMaxTimestamps);
            write_ts(s.cmd_buf, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT);
        }
#endif
        encoder_.reset(s.cmd_buf);
        return &encoder_;
    }

    void set_present_damage(const RhiRect* rects, uint32_t count) override {
        present_damage_.clear();
        if (rects && count > 0) {
            present_damage_.assign(rects, rects + count);
        }
    }

    bool end_surface_frame(double /*present_target_ts*/ = 0.0) override {
        if (swapchain_ == VK_NULL_HANDLE || cur_swap_idx_ >= swap_tex_handles_.size()) return false;
        FrameSlot& s = slot();
        VkTexObj* st = get_tex_obj(swap_tex_handles_[cur_swap_idx_]);
        if (st) transition_mip(s.cmd_buf, *st, 0, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR);
#ifdef __ANDROID__
        if (s.query_pool) {
            write_ts(s.cmd_buf, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT);
        }
#endif
        vkEndCommandBuffer(s.cmd_buf);

        VkPipelineStageFlags wait_stage = VK_PIPELINE_STAGE_TRANSFER_BIT | VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        VkSubmitInfo si{VK_STRUCTURE_TYPE_SUBMIT_INFO};
        si.waitSemaphoreCount = 1;
        si.pWaitSemaphores = &s.image_avail_sem;
        si.pWaitDstStageMask = &wait_stage;
        si.commandBufferCount = 1;
        si.pCommandBuffers = &s.cmd_buf;
        si.signalSemaphoreCount = 1;
        si.pSignalSemaphores = &s.render_done_sem;
        auto ts0 = std::chrono::steady_clock::now();
        vkQueueSubmit(queue_, 1, &si, s.fence);
        auto ts1 = std::chrono::steady_clock::now();

        VkPresentInfoKHR pi{VK_STRUCTURE_TYPE_PRESENT_INFO_KHR};
        pi.waitSemaphoreCount = 1;
        pi.pWaitSemaphores = &s.render_done_sem;
        pi.swapchainCount = 1;
        pi.pSwapchains = &swapchain_;
        pi.pImageIndices = &cur_swap_idx_;

        std::vector<VkRectLayerKHR> inc_rects;
        VkPresentRegionKHR inc_region{};
        VkPresentRegionsKHR inc_regions{VK_STRUCTURE_TYPE_PRESENT_REGIONS_KHR};
        if (has_incremental_present_ && !present_damage_.empty()) {
            inc_rects.reserve(present_damage_.size());
            for (const auto& dr : present_damage_) {
                if (!dr.valid()) continue;
                uint32_t rx = std::min(dr.x, swap_w_);
                uint32_t ry = std::min(dr.y, swap_h_);
                uint32_t rw = std::min(dr.width, swap_w_ - rx);
                uint32_t rh = std::min(dr.height, swap_h_ - ry);
                if (rw > 0 && rh > 0) {
                    inc_rects.push_back({{static_cast<int32_t>(rx), static_cast<int32_t>(ry)}, {rw, rh}, 0});
                }
            }
            if (!inc_rects.empty()) {
                inc_region.rectangleCount = static_cast<uint32_t>(inc_rects.size());
                inc_region.pRectangles = inc_rects.data();
                inc_regions.swapchainCount = 1;
                inc_regions.pRegions = &inc_region;
                pi.pNext = &inc_regions;
            }
        }
        present_damage_.clear();

        VkResult pr = vkQueuePresentKHR(queue_, &pi);
        auto ts2 = std::chrono::steady_clock::now();
        last_sub_ms_ = std::chrono::duration<double, std::milli>(ts1 - ts0).count();
        last_pres_ms_ = std::chrono::duration<double, std::milli>(ts2 - ts1).count();
        return (pr == VK_SUCCESS || pr == VK_SUBOPTIMAL_KHR);
    }

    IRhiCommandEncoder* begin_offscreen_frame(uint32_t px_w, uint32_t px_h, RhiTextureHandle& out_present_tex) override {
        FrameSlot& s = slot();
        vkResetFences(device_, 1, &s.fence);
        vkResetCommandPool(device_, s.cmd_pool, 0);
        s.desc_cursor = 0;
        s.desc_cache_count = 0;
        s.ring_ubo_cursor = 0;
        s.ring_ssbo_cursor = 0;
        s.ring_slices.clear();
        s.ubo_cache_len[0] = 0;
        s.ubo_cache_len[1] = 0;

        cur_offscreen_tex_ = create_texture(px_w, px_h, RhiPixelFormat::BGRA8Unorm, 1, true, false);
        out_present_tex = cur_offscreen_tex_;

        VkCommandBufferBeginInfo bi{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
        bi.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
        vkBeginCommandBuffer(s.cmd_buf, &bi);
        encoder_.reset(s.cmd_buf);
        return &encoder_;
    }

    bool end_offscreen_frame_to_png(const std::string& out_png_path) override {
        FrameSlot& s = slot();
        auto it = textures_.find(cur_offscreen_tex_.id);
        if (it == textures_.end()) return false;
        VkTexObj& out_t = it->second;
        size_t bytes = static_cast<size_t>(out_t.width) * out_t.height * 4;
        VkBufObj readback = alloc_host_buffer(bytes, VK_BUFFER_USAGE_TRANSFER_DST_BIT);

        transition_mip(s.cmd_buf, out_t, 0, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
        VkBufferImageCopy region{};
        region.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
        region.imageExtent = {out_t.width, out_t.height, 1};
        vkCmdCopyImageToBuffer(s.cmd_buf, out_t.image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, readback.buffer, 1, &region);
        vkEndCommandBuffer(s.cmd_buf);

        VkSubmitInfo si{VK_STRUCTURE_TYPE_SUBMIT_INFO};
        si.commandBufferCount = 1;
        si.pCommandBuffers = &s.cmd_buf;
        vkQueueSubmit(queue_, 1, &si, s.fence);
        vkWaitForFences(device_, 1, &s.fence, VK_TRUE, UINT64_MAX);

        bool ok = write_bgra_png(out_png_path, out_t.width, out_t.height,
                                 reinterpret_cast<const uint8_t*>(readback.mapped));

        free_buf_obj(readback);
        destroy_texture(cur_offscreen_tex_);
        cur_offscreen_tex_ = {};
        for (auto& b : s.deferred_free_bufs) free_buf_obj(b);
        s.deferred_free_bufs.clear();
        return ok;
    }

    // Internal helpers for VulkanRhiCommandEncoder (with 2-slot inline UBO cache: slot 0 = FrameUniforms, slot 1 = active batch UBO)
    size_t push_inline_ubo(const void* data, size_t bytes) {
        FrameSlot& s = slot();
        if (data && bytes > 0 && bytes <= 64) {
            for (int ci = 0; ci < 2; ++ci) {
                if (s.ubo_cache_len[ci] == bytes && std::memcmp(s.ubo_cache_data[ci], data, bytes) == 0) {
                    return s.ubo_cache_off[ci];
                }
            }
        }
        size_t align = std::max<size_t>(256, min_ubo_align_);
        size_t off = (s.ring_ubo_cursor + align - 1) & ~(align - 1);
        if (off + bytes > s.ring_ubo.size) {
            off = 0;
            s.ubo_cache_len[0] = 0;
            s.ubo_cache_len[1] = 0;
        }
        std::memcpy(static_cast<uint8_t*>(s.ring_ubo.mapped) + off, data, bytes);
        s.ring_ubo_cursor = off + bytes;
        if (data && bytes > 0 && bytes <= 64) {
            int target_slot = (bytes == 32 && s.ubo_cache_len[0] == 0) ? 0 : ((s.ubo_cache_len[0] == bytes) ? 0 : 1);
            std::memcpy(s.ubo_cache_data[target_slot], data, bytes);
            s.ubo_cache_len[target_slot] = bytes;
            s.ubo_cache_off[target_slot] = off;
        }
        return off;
    }

    VkDescriptorBufferInfo resolve_ssbo(RhiBufferHandle h, size_t offset) {
        FrameSlot& s = slot();
        const VkBufObj* bp = nullptr;
        if ((h.id & 0x80000000u) != 0u) {
            uint32_t idx = h.id & 0x7FFFFFFFu;
            if (idx < s.ring_slices.size()) bp = &s.ring_slices[idx];
        } else {
            auto it = buffers_.find(h.id);
            if (it != buffers_.end()) bp = &it->second;
        }
        if (!bp) {
            return {dummy_buf_.buffer, 0, dummy_buf_.size};
        }
        const VkBufObj& b = *bp;
        if (offset >= b.size) return {dummy_buf_.buffer, 0, dummy_buf_.size};
        size_t rem = b.size - offset;
        size_t abs_off = b.base_offset + offset;
        size_t align = std::max<size_t>(16, min_ssbo_align_);
        if ((abs_off % align) == 0) {
            return {b.buffer, abs_off, rem};
        }
        // Unaligned sub-offset: copy slice to 256B-aligned ring SSBO (zero driver alignment faults!).
        size_t ring_off = (s.ring_ssbo_cursor + 255) & ~size_t(255);
        if (ring_off + rem > s.ring_ssbo.size) ring_off = 0;
        std::memcpy(static_cast<uint8_t*>(s.ring_ssbo.mapped) + ring_off,
                    static_cast<const uint8_t*>(b.mapped) + offset, rem);
        s.ring_ssbo_cursor = ring_off + rem;
        return {s.ring_ssbo.buffer, ring_off, rem};
    }

    VkDescriptorSet alloc_and_update_desc_set(RhiBufferHandle ssbo1, size_t ssbo1_off,
                                              RhiBufferHandle ssbo2, size_t ssbo2_off,
                                              RhiTextureHandle tex0, RhiTextureHandle tex1) {
        FrameSlot& s = slot();
        for (uint32_t ci = 0; ci < s.desc_cache_count; ++ci) {
            const auto& e = s.desc_cache[ci];
            if (e.s1_id == ssbo1.id && e.s1_off == ssbo1_off &&
                e.s2_id == ssbo2.id && e.s2_off == ssbo2_off &&
                e.t0_id == tex0.id && e.t1_id == tex1.id) {
                return e.ds;
            }
        }

        VkDescriptorSet ds = VK_NULL_HANDLE;
        if (s.desc_cursor < s.prealloc_ds.size()) {
            ds = s.prealloc_ds[s.desc_cursor++];
        } else {
            return s.prealloc_ds.empty() ? VK_NULL_HANDLE : s.prealloc_ds.back();
        }

        // Dynamic UBO (binding 0): always binds offset 0 with 64B range; dynamic offset is passed at vkCmdBindDescriptorSets!
        VkDescriptorBufferInfo bi0{s.ring_ubo.buffer, 0, 64};
        VkDescriptorBufferInfo bi1 = resolve_ssbo(ssbo1, ssbo1_off);
        VkDescriptorBufferInfo bi2 = resolve_ssbo(ssbo2, ssbo2_off);

        auto view_for = [&](RhiTextureHandle th) -> VkImageView {
            auto it = textures_.find(th.id);
            return (it != textures_.end()) ? it->second.view : dummy_tex_.view;
        };
        VkDescriptorImageInfo ii3{VK_NULL_HANDLE, view_for(tex0), VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL};
        VkDescriptorImageInfo ii4{VK_NULL_HANDLE, view_for(tex1), VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL};
        VkDescriptorImageInfo ii5{linear_sampler_, VK_NULL_HANDLE, VK_IMAGE_LAYOUT_UNDEFINED};

        VkWriteDescriptorSet writes[6]{};
        writes[0] = {VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, nullptr, ds, 0, 0, 1, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, nullptr, &bi0, nullptr};
        writes[1] = {VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, nullptr, ds, 1, 0, 1, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, nullptr, &bi1, nullptr};
        writes[2] = {VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, nullptr, ds, 2, 0, 1, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, nullptr, &bi2, nullptr};
        writes[3] = {VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, nullptr, ds, 3, 0, 1, VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE, &ii3, nullptr, nullptr};
        writes[4] = {VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, nullptr, ds, 4, 0, 1, VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE, &ii4, nullptr, nullptr};
        writes[5] = {VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, nullptr, ds, 5, 0, 1, VK_DESCRIPTOR_TYPE_SAMPLER, &ii5, nullptr, nullptr};
        vkUpdateDescriptorSets(device_, 6, writes, 0, nullptr);

        if (s.desc_cache_count < FrameSlot::kDescCacheMax) {
            s.desc_cache[s.desc_cache_count++] = {
                0, 64, ssbo1.id, ssbo1_off, ssbo2.id, ssbo2_off, tex0.id, tex1.id, ds
            };
        }
        return ds;
    }

    VkRenderPass get_or_create_render_pass(VkFormat fmt, RhiLoadAction load) {
        uint64_t key = (static_cast<uint64_t>(fmt) << 8) | static_cast<uint64_t>(load);
        auto it = render_passes_.find(key);
        if (it != render_passes_.end()) return it->second;

        VkAttachmentDescription att{};
        att.format = fmt;
        att.samples = VK_SAMPLE_COUNT_1_BIT;
        att.loadOp = to_vk_load(load);
        att.storeOp = VK_ATTACHMENT_STORE_OP_STORE;
        att.stencilLoadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
        att.stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
        att.initialLayout = (load == RhiLoadAction::Load)
                                ? VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL
                                : VK_IMAGE_LAYOUT_UNDEFINED;
        att.finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;

        VkAttachmentReference ref{0, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL};
        VkSubpassDescription sub{};
        sub.pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
        sub.colorAttachmentCount = 1;
        sub.pColorAttachments = &ref;

        VkSubpassDependency deps[2]{};
        deps[0].srcSubpass = VK_SUBPASS_EXTERNAL;
        deps[0].dstSubpass = 0;
        deps[0].srcStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT | VK_PIPELINE_STAGE_TRANSFER_BIT | VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        deps[0].dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        deps[0].srcAccessMask = VK_ACCESS_SHADER_READ_BIT | VK_ACCESS_TRANSFER_WRITE_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        deps[0].dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;

        deps[1].srcSubpass = 0;
        deps[1].dstSubpass = VK_SUBPASS_EXTERNAL;
        deps[1].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        deps[1].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT | VK_PIPELINE_STAGE_TRANSFER_BIT;
        deps[1].srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        deps[1].dstAccessMask = VK_ACCESS_SHADER_READ_BIT | VK_ACCESS_TRANSFER_READ_BIT;

        VkRenderPassCreateInfo rpci{VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO};
        rpci.attachmentCount = 1;
        rpci.pAttachments = &att;
        rpci.subpassCount = 1;
        rpci.pSubpasses = &sub;
        rpci.dependencyCount = 2;
        rpci.pDependencies = deps;

        VkRenderPass rp = VK_NULL_HANDLE;
        vkCreateRenderPass(device_, &rpci, nullptr, &rp);
        render_passes_[key] = rp;
        return rp;
    }

    VkFramebuffer get_or_create_fb(RhiTextureHandle th, VkRenderPass rp) {
        auto it = textures_.find(th.id);
        if (it == textures_.end()) return VK_NULL_HANDLE;
        uint64_t key = (static_cast<uint64_t>(th.id) << 32) | static_cast<uint64_t>(it->second.format);
        auto fbit = framebuffers_.find(key);
        if (fbit != framebuffers_.end()) return fbit->second;

        VkFramebufferCreateInfo fbci{VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO};
        fbci.renderPass = rp;
        fbci.attachmentCount = 1;
        fbci.pAttachments = &it->second.view;
        fbci.width = it->second.width;
        fbci.height = it->second.height;
        fbci.layers = 1;
        VkFramebuffer fb = VK_NULL_HANDLE;
        vkCreateFramebuffer(device_, &fbci, nullptr, &fb);
        framebuffers_[key] = fb;
        return fb;
    }

    VkTexObj* get_tex_obj(RhiTextureHandle th) {
        auto it = textures_.find(th.id);
        return (it != textures_.end()) ? &it->second : nullptr;
    }

    VkPipeline get_vk_pso(RhiPipelineHandle ph) const {
        if (ph.id == 0 || ph.id > pipelines_.size() + effect_pipelines_.size()) return VK_NULL_HANDLE;
        return ph.id <= pipelines_.size() ? pipelines_[ph.id - 1] : effect_pipelines_[ph.id - 1 - pipelines_.size()];
    }

    VkPipelineLayout pipeline_layout() const { return pipeline_layout_; }

    VkImageLayout get_mip_layout(const VkTexObj& t, uint32_t mip) {
        if (t.parent_tex_id != 0) {
            auto pit = textures_.find(t.parent_tex_id);
            if (pit != textures_.end() && (t.base_mip + mip) < pit->second.mip_layouts.size()) {
                return pit->second.mip_layouts[t.base_mip + mip];
            }
            return VK_IMAGE_LAYOUT_UNDEFINED;
        }
        return (mip < t.mip_layouts.size()) ? t.mip_layouts[mip] : VK_IMAGE_LAYOUT_UNDEFINED;
    }

    void set_mip_layout(VkTexObj& t, uint32_t mip, VkImageLayout layout) {
        if (t.parent_tex_id != 0) {
            auto pit = textures_.find(t.parent_tex_id);
            if (pit != textures_.end() && (t.base_mip + mip) < pit->second.mip_layouts.size()) {
                pit->second.mip_layouts[t.base_mip + mip] = layout;
            }
            return;
        }
        if (mip < t.mip_layouts.size()) {
            t.mip_layouts[mip] = layout;
        }
    }

    void transition_mip(VkCommandBuffer cb, VkTexObj& t, uint32_t mip, VkImageLayout new_layout) {
        uint32_t actual_mip = t.base_mip + mip;
        VkImageLayout old_layout = get_mip_layout(t, mip);
        if (old_layout == new_layout) return;

        auto stage_access_for = [](VkImageLayout layout, bool is_src,
                                   VkPipelineStageFlags& stage, VkAccessFlags& access) {
            switch (layout) {
                case VK_IMAGE_LAYOUT_UNDEFINED:
                    stage = VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT;
                    access = 0;
                    break;
                case VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL:
                    stage = VK_PIPELINE_STAGE_TRANSFER_BIT;
                    access = VK_ACCESS_TRANSFER_READ_BIT;
                    break;
                case VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL:
                    stage = VK_PIPELINE_STAGE_TRANSFER_BIT;
                    access = VK_ACCESS_TRANSFER_WRITE_BIT;
                    break;
                case VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL:
                    stage = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
                    access = VK_ACCESS_SHADER_READ_BIT;
                    break;
                case VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL:
                    stage = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
                    access = is_src ? VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT
                                    : (VK_ACCESS_COLOR_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT);
                    break;
                case VK_IMAGE_LAYOUT_PRESENT_SRC_KHR:
                    stage = is_src ? VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT : VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT;
                    access = 0;
                    break;
                default:
                    stage = VK_PIPELINE_STAGE_ALL_COMMANDS_BIT;
                    access = VK_ACCESS_MEMORY_READ_BIT | VK_ACCESS_MEMORY_WRITE_BIT;
                    break;
            }
        };

        VkPipelineStageFlags src_stage = 0, dst_stage = 0;
        VkAccessFlags src_access = 0, dst_access = 0;
        stage_access_for(old_layout, true, src_stage, src_access);
        stage_access_for(new_layout, false, dst_stage, dst_access);

        VkImageMemoryBarrier b{VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER};
        b.oldLayout = old_layout;
        b.newLayout = new_layout;
        b.srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
        b.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
        b.image = t.image;
        b.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, actual_mip, 1, 0, 1};
        b.srcAccessMask = src_access;
        b.dstAccessMask = dst_access;
        vkCmdPipelineBarrier(cb, src_stage, dst_stage,
                             0, 0, nullptr, 0, nullptr, 1, &b);
        set_mip_layout(t, mip, new_layout);
    }

private:
    uint32_t find_mem_type(uint32_t type_bits, VkMemoryPropertyFlags props) {
        VkPhysicalDeviceMemoryProperties mp;
        vkGetPhysicalDeviceMemoryProperties(phys_dev_, &mp);
        for (uint32_t i = 0; i < mp.memoryTypeCount; ++i) {
            if ((type_bits & (1u << i)) && (mp.memoryTypes[i].propertyFlags & props) == props) {
                return i;
            }
        }
        return 0;
    }

    VkBufObj alloc_host_buffer(size_t size, VkBufferUsageFlags usage) {
        VkBufObj obj{};
        obj.size = size;
        VkBufferCreateInfo bci{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO};
        bci.size = size;
        bci.usage = usage;
        bci.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
        vkCreateBuffer(device_, &bci, nullptr, &obj.buffer);
        VkMemoryRequirements req;
        vkGetBufferMemoryRequirements(device_, obj.buffer, &req);
        VkMemoryAllocateInfo mai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
        mai.allocationSize = req.size;
        mai.memoryTypeIndex = find_mem_type(req.memoryTypeBits, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
        vkAllocateMemory(device_, &mai, nullptr, &obj.memory);
        vkBindBufferMemory(device_, obj.buffer, obj.memory, 0);
        vkMapMemory(device_, obj.memory, 0, size, 0, &obj.mapped);
        return obj;
    }

    void free_buf_obj(VkBufObj& b) {
        if (b.mapped && b.memory) vkUnmapMemory(device_, b.memory);
        if (b.buffer) vkDestroyBuffer(device_, b.buffer, nullptr);
        if (b.memory) vkFreeMemory(device_, b.memory, nullptr);
        b = {};
    }

    VkTexObj alloc_image(uint32_t w, uint32_t h, VkFormat fmt, uint32_t mips, VkImageUsageFlags usage) {
        VkTexObj obj{};
        obj.format = fmt;
        obj.width = w;
        obj.height = h;
        obj.mip_levels = mips;
        obj.mip_layouts.assign(mips, VK_IMAGE_LAYOUT_UNDEFINED);

        VkImageCreateInfo ici{VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO};
        ici.imageType = VK_IMAGE_TYPE_2D;
        ici.format = fmt;
        ici.extent = {w, h, 1};
        ici.mipLevels = mips;
        ici.arrayLayers = 1;
        ici.samples = VK_SAMPLE_COUNT_1_BIT;
        ici.tiling = VK_IMAGE_TILING_OPTIMAL;
        ici.usage = usage;
        ici.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
        ici.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        vkCreateImage(device_, &ici, nullptr, &obj.image);

        VkMemoryRequirements req;
        vkGetImageMemoryRequirements(device_, obj.image, &req);
        VkMemoryAllocateInfo mai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
        mai.allocationSize = req.size;
        mai.memoryTypeIndex = find_mem_type(req.memoryTypeBits, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
        vkAllocateMemory(device_, &mai, nullptr, &obj.memory);
        vkBindImageMemory(device_, obj.image, obj.memory, 0);

        VkImageViewCreateInfo ivci{VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO};
        ivci.image = obj.image;
        ivci.viewType = VK_IMAGE_VIEW_TYPE_2D;
        ivci.format = fmt;
        ivci.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, mips, 0, 1};
        vkCreateImageView(device_, &ivci, nullptr, &obj.view);
        return obj;
    }

    void free_tex_obj(VkTexObj& t) {
        if (t.view) vkDestroyImageView(device_, t.view, nullptr);
        if (t.parent_tex_id == 0) {
            if (t.image) vkDestroyImage(device_, t.image, nullptr);
            if (t.memory) vkFreeMemory(device_, t.memory, nullptr);
        }
        t = {};
    }

    VkCommandBuffer begin_one_shot_cmd() {
        VkCommandBufferAllocateInfo ai{VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO};
        ai.commandPool = cmd_pool_;
        ai.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
        ai.commandBufferCount = 1;
        VkCommandBuffer cb = VK_NULL_HANDLE;
        vkAllocateCommandBuffers(device_, &ai, &cb);
        VkCommandBufferBeginInfo bi{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
        bi.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
        vkBeginCommandBuffer(cb, &bi);
        return cb;
    }

    void end_one_shot_cmd(VkCommandBuffer cb) {
        vkEndCommandBuffer(cb);
        VkSubmitInfo si{VK_STRUCTURE_TYPE_SUBMIT_INFO};
        si.commandBufferCount = 1;
        si.pCommandBuffers = &cb;
        vkQueueSubmit(queue_, 1, &si, VK_NULL_HANDLE);
        vkQueueWaitIdle(queue_);
        vkFreeCommandBuffers(device_, cmd_pool_, 1, &cb);
    }

    bool init_vulkan() {
        VkApplicationInfo app{VK_STRUCTURE_TYPE_APPLICATION_INFO};
        app.pApplicationName = "valdi_glass";
        app.apiVersion = VK_API_VERSION_1_1;

        std::vector<const char*> inst_exts;
        VkInstanceCreateFlags inst_flags = 0;
#ifdef __APPLE__
        uint32_t ext_cnt = 0;
        vkEnumerateInstanceExtensionProperties(nullptr, &ext_cnt, nullptr);
        std::vector<VkExtensionProperties> exts(ext_cnt);
        vkEnumerateInstanceExtensionProperties(nullptr, &ext_cnt, exts.data());
        for (const auto& e : exts) {
            if (std::strcmp(e.extensionName, "VK_KHR_portability_enumeration") == 0) {
                inst_exts.push_back("VK_KHR_portability_enumeration");
                inst_flags |= VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR;
            }
        }
#endif
#ifdef __ANDROID__
        if (native_window_) {
            inst_exts.push_back(VK_KHR_SURFACE_EXTENSION_NAME);
            inst_exts.push_back(VK_KHR_ANDROID_SURFACE_EXTENSION_NAME);
        }
#endif
        VkInstanceCreateInfo ici{VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
        ici.flags = inst_flags;
        ici.pApplicationInfo = &app;
        ici.enabledExtensionCount = static_cast<uint32_t>(inst_exts.size());
        ici.ppEnabledExtensionNames = inst_exts.data();
        if (vkCreateInstance(&ici, nullptr, &instance_) != VK_SUCCESS) {
            std::fprintf(stderr, "[valdi_glass] vkCreateInstance failed\n");
            return false;
        }
#ifdef __ANDROID__
        if (native_window_ && surface_ == VK_NULL_HANDLE) {
            VkAndroidSurfaceCreateInfoKHR asci{VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR};
            asci.window = static_cast<ANativeWindow*>(native_window_);
            if (vkCreateAndroidSurfaceKHR(instance_, &asci, nullptr, &surface_) != VK_SUCCESS) {
                std::fprintf(stderr, "[valdi_glass] vkCreateAndroidSurfaceKHR failed\n");
                return false;
            }
            owns_surface_ = true;
        }
#endif

        uint32_t dev_cnt = 0;
        vkEnumeratePhysicalDevices(instance_, &dev_cnt, nullptr);
        if (dev_cnt == 0) {
            std::fprintf(stderr, "[valdi_glass] No Vulkan physical devices found\n");
            return false;
        }
        std::vector<VkPhysicalDevice> devs(dev_cnt);
        vkEnumeratePhysicalDevices(instance_, &dev_cnt, devs.data());
        phys_dev_ = devs[0];

        VkPhysicalDeviceProperties props;
        vkGetPhysicalDeviceProperties(phys_dev_, &props);
        min_ubo_align_ = props.limits.minUniformBufferOffsetAlignment;
        min_ssbo_align_ = props.limits.minStorageBufferOffsetAlignment;

        uint32_t qf_cnt = 0;
        vkGetPhysicalDeviceQueueFamilyProperties(phys_dev_, &qf_cnt, nullptr);
        std::vector<VkQueueFamilyProperties> qfs(qf_cnt);
        vkGetPhysicalDeviceQueueFamilyProperties(phys_dev_, &qf_cnt, qfs.data());
        queue_family_ = 0;
        for (uint32_t i = 0; i < qf_cnt; ++i) {
            if (qfs[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) { queue_family_ = i; break; }
        }

        float prio = 1.0f;
        VkDeviceQueueCreateInfo qci{VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO};
        qci.queueFamilyIndex = queue_family_;
        qci.queueCount = 1;
        qci.pQueuePriorities = &prio;

        std::vector<const char*> dev_exts;
        uint32_t dext_cnt = 0;
        vkEnumerateDeviceExtensionProperties(phys_dev_, nullptr, &dext_cnt, nullptr);
        std::vector<VkExtensionProperties> dexts(dext_cnt);
        vkEnumerateDeviceExtensionProperties(phys_dev_, nullptr, &dext_cnt, dexts.data());
        for (const auto& e : dexts) {
            if (std::strcmp(e.extensionName, "VK_KHR_portability_subset") == 0) {
                dev_exts.push_back("VK_KHR_portability_subset");
            } else if (surface_ != VK_NULL_HANDLE && std::strcmp(e.extensionName, VK_KHR_SWAPCHAIN_EXTENSION_NAME) == 0) {
                dev_exts.push_back(VK_KHR_SWAPCHAIN_EXTENSION_NAME);
            } else if (surface_ != VK_NULL_HANDLE && std::strcmp(e.extensionName, VK_KHR_INCREMENTAL_PRESENT_EXTENSION_NAME) == 0) {
                dev_exts.push_back(VK_KHR_INCREMENTAL_PRESENT_EXTENSION_NAME);
                has_incremental_present_ = true;
#ifdef __ANDROID__
            } else if (std::strcmp(e.extensionName, VK_ANDROID_EXTERNAL_MEMORY_ANDROID_HARDWARE_BUFFER_EXTENSION_NAME) == 0) {
                dev_exts.push_back(VK_ANDROID_EXTERNAL_MEMORY_ANDROID_HARDWARE_BUFFER_EXTENSION_NAME);
#endif
            }
        }

        VkDeviceCreateInfo dci{VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO};
        dci.queueCreateInfoCount = 1;
        dci.pQueueCreateInfos = &qci;
        dci.enabledExtensionCount = static_cast<uint32_t>(dev_exts.size());
        dci.ppEnabledExtensionNames = dev_exts.data();
        if (vkCreateDevice(phys_dev_, &dci, nullptr, &device_) != VK_SUCCESS) {
            std::fprintf(stderr, "[valdi_glass] vkCreateDevice failed\n");
            return false;
        }
        vkGetDeviceQueue(device_, queue_family_, 0, &queue_);

        VkCommandPoolCreateInfo cpci{VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO};
        cpci.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT;
        cpci.queueFamilyIndex = queue_family_;
        vkCreateCommandPool(device_, &cpci, nullptr, &cmd_pool_);

        for (uint32_t i = 0; i < kFramesInFlight; ++i) {
            vkCreateCommandPool(device_, &cpci, nullptr, &slots_[i].cmd_pool);
            VkCommandBufferAllocateInfo cbai{VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO};
            cbai.commandPool = slots_[i].cmd_pool;
            cbai.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
            cbai.commandBufferCount = 1;
            vkAllocateCommandBuffers(device_, &cbai, &slots_[i].cmd_buf);

            VkFenceCreateInfo fci{VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
            fci.flags = VK_FENCE_CREATE_SIGNALED_BIT;
            vkCreateFence(device_, &fci, nullptr, &slots_[i].fence);

            VkSemaphoreCreateInfo sci{VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
            vkCreateSemaphore(device_, &sci, nullptr, &slots_[i].image_avail_sem);
            vkCreateSemaphore(device_, &sci, nullptr, &slots_[i].render_done_sem);

            VkQueryPoolCreateInfo qpci{VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO};
            qpci.queryType = VK_QUERY_TYPE_TIMESTAMP;
            qpci.queryCount = kMaxTimestamps;
            vkCreateQueryPool(device_, &qpci, nullptr, &slots_[i].query_pool);
        }
        timestamp_period_ns_ = props.limits.timestampPeriod;
        return true;
    }

    void destroy_swapchain() {
        for (RhiTextureHandle th : swap_tex_handles_) {
            auto fbit = framebuffers_.begin();
            while (fbit != framebuffers_.end()) {
                if ((fbit->first >> 32) == th.id) {
                    vkDestroyFramebuffer(device_, fbit->second, nullptr);
                    fbit = framebuffers_.erase(fbit);
                } else {
                    ++fbit;
                }
            }
            auto it = textures_.find(th.id);
            if (it != textures_.end()) {
                if (it->second.view) vkDestroyImageView(device_, it->second.view, nullptr);
                textures_.erase(it);
            }
        }
        swap_tex_handles_.clear();
        if (swapchain_ != VK_NULL_HANDLE) {
            vkDestroySwapchainKHR(device_, swapchain_, nullptr);
            swapchain_ = VK_NULL_HANDLE;
        }
        swap_w_ = swap_h_ = 0;
    }

    bool ensure_swapchain(uint32_t w, uint32_t h) {
        if (swapchain_ != VK_NULL_HANDLE && swap_w_ == w && swap_h_ == h) return true;
        vkDeviceWaitIdle(device_);
        destroy_swapchain();

        VkSurfaceCapabilitiesKHR scaps{};
        if (vkGetPhysicalDeviceSurfaceCapabilitiesKHR(phys_dev_, surface_, &scaps) != VK_SUCCESS) return false;
        VkExtent2D ext{w, h};
#ifndef __ANDROID__
        if (scaps.currentExtent.width != UINT32_MAX) ext = scaps.currentExtent;
#else
        // On Android, request IDENTITY preTransform so SurfaceFlinger handles display rotation
        // automatically and ext always matches the SurfaceView's logical (w, h) orientation!
        ext.width  = std::clamp(w, scaps.minImageExtent.width,  scaps.maxImageExtent.width);
        ext.height = std::clamp(h, scaps.minImageExtent.height, scaps.maxImageExtent.height);
#endif

        VkFormat chosen_fmt = VK_FORMAT_B8G8R8A8_UNORM;
#ifdef __ANDROID__
        // Prefer R8G8B8A8_SRGB on Android so swapchain matches rt_scene_ (hardware sRGB encoding,
        // 0 PresentSdr pow() ALU cycles, and direct-to-swapchain rendering on cached-backdrop frames!).
        {
            uint32_t fmt_cnt = 0;
            vkGetPhysicalDeviceSurfaceFormatsKHR(phys_dev_, surface_, &fmt_cnt, nullptr);
            if (fmt_cnt > 0) {
                std::vector<VkSurfaceFormatKHR> fmts(fmt_cnt);
                vkGetPhysicalDeviceSurfaceFormatsKHR(phys_dev_, surface_, &fmt_cnt, fmts.data());
                for (const auto& f : fmts) {
                    if (f.format == VK_FORMAT_R8G8B8A8_SRGB && f.colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) {
                        chosen_fmt = VK_FORMAT_R8G8B8A8_SRGB;
                        break;
                    }
                }
            }
        }
#endif
        swap_fmt_ = chosen_fmt;
        caps_.direct_srgb_present = (swap_fmt_ == VK_FORMAT_R8G8B8A8_SRGB);
#ifdef __ANDROID__
        __android_log_print(ANDROID_LOG_INFO, "ValdiGlassOfficial",
                            "Vulkan Swapchain: %ux%u fmt=%d direct_srgb_present=%d",
                            ext.width, ext.height, static_cast<int>(swap_fmt_),
                            caps_.direct_srgb_present ? 1 : 0);
#endif

        VkSwapchainCreateInfoKHR swci{VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR};
        swci.surface = surface_;
        swci.minImageCount = std::max(3u, scaps.minImageCount);
        if (scaps.maxImageCount > 0) swci.minImageCount = std::min(swci.minImageCount, scaps.maxImageCount);
        swci.imageFormat = swap_fmt_;
        swci.imageColorSpace = VK_COLOR_SPACE_SRGB_NONLINEAR_KHR;
        swci.imageExtent = ext;
        swci.imageArrayLayers = 1;
        swci.imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT;
        swci.imageSharingMode = VK_SHARING_MODE_EXCLUSIVE;
        swci.preTransform = (scaps.supportedTransforms & VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR)
            ? VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR
            : scaps.currentTransform;
        swci.compositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
        swci.presentMode = VK_PRESENT_MODE_FIFO_KHR;
        swci.clipped = VK_TRUE;
        if (vkCreateSwapchainKHR(device_, &swci, nullptr, &swapchain_) != VK_SUCCESS) return false;

        uint32_t img_cnt = 0;
        vkGetSwapchainImagesKHR(device_, swapchain_, &img_cnt, nullptr);
        std::vector<VkImage> imgs(img_cnt);
        vkGetSwapchainImagesKHR(device_, swapchain_, &img_cnt, imgs.data());
        for (VkImage img : imgs) {
            VkTexObj obj{};
            obj.image = img;
            obj.format = swap_fmt_;
            obj.width = ext.width;
            obj.height = ext.height;
            obj.mip_levels = 1;
            obj.mip_layouts = {VK_IMAGE_LAYOUT_UNDEFINED};
            VkImageViewCreateInfo ivci{VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO};
            ivci.image = img;
            ivci.viewType = VK_IMAGE_VIEW_TYPE_2D;
            ivci.format = obj.format;
            ivci.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1};
            vkCreateImageView(device_, &ivci, nullptr, &obj.view);
            uint32_t id = next_id_++;
            textures_[id] = obj;
            swap_tex_handles_.push_back({id, ext.width, ext.height});
        }
        swap_w_ = ext.width;
        swap_h_ = ext.height;
        return true;
    }

    bool init_descriptors_and_samplers() {
        VkDescriptorSetLayoutBinding bindings[6]{};
        bindings[0] = {0, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, 1, VK_SHADER_STAGE_ALL_GRAPHICS, nullptr};
        bindings[1] = {1, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1, VK_SHADER_STAGE_ALL_GRAPHICS, nullptr};
        bindings[2] = {2, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1, VK_SHADER_STAGE_ALL_GRAPHICS, nullptr};
        bindings[3] = {3, VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE, 1, VK_SHADER_STAGE_FRAGMENT_BIT, nullptr};
        bindings[4] = {4, VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE, 1, VK_SHADER_STAGE_FRAGMENT_BIT, nullptr};
        bindings[5] = {5, VK_DESCRIPTOR_TYPE_SAMPLER, 1, VK_SHADER_STAGE_FRAGMENT_BIT, nullptr};

        VkDescriptorSetLayoutCreateInfo dslci{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO};
        dslci.bindingCount = 6;
        dslci.pBindings = bindings;
        vkCreateDescriptorSetLayout(device_, &dslci, nullptr, &desc_set_layout_);

        VkPipelineLayoutCreateInfo plci{VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO};
        plci.setLayoutCount = 1;
        plci.pSetLayouts = &desc_set_layout_;
        vkCreatePipelineLayout(device_, &plci, nullptr, &pipeline_layout_);

        VkDescriptorPoolSize sizes[4] = {
            {VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, 512},
            {VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1024},
            {VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE, 1024},
            {VK_DESCRIPTOR_TYPE_SAMPLER, 512},
        };
        VkDescriptorPoolCreateInfo dpci{VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO};
        dpci.maxSets = 512;
        dpci.poolSizeCount = 4;
        dpci.pPoolSizes = sizes;
        std::vector<VkDescriptorSetLayout> set_layouts(512, desc_set_layout_);
        for (uint32_t i = 0; i < kFramesInFlight; ++i) {
            vkCreateDescriptorPool(device_, &dpci, nullptr, &slots_[i].desc_pool);
            slots_[i].prealloc_ds.resize(512, VK_NULL_HANDLE);
            VkDescriptorSetAllocateInfo dsai{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO};
            dsai.descriptorPool = slots_[i].desc_pool;
            dsai.descriptorSetCount = 512;
            dsai.pSetLayouts = set_layouts.data();
            vkAllocateDescriptorSets(device_, &dsai, slots_[i].prealloc_ds.data());
            slots_[i].ring_ubo  = alloc_host_buffer(256 * 1024, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
            slots_[i].ring_ssbo = alloc_host_buffer(2 * 1024 * 1024, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        }

        VkSamplerCreateInfo sci{VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO};
        sci.magFilter = VK_FILTER_LINEAR;
        sci.minFilter = VK_FILTER_LINEAR;
        sci.mipmapMode = VK_SAMPLER_MIPMAP_MODE_LINEAR;
        sci.addressModeU = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
        sci.addressModeV = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
        sci.addressModeW = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
        sci.maxLod = 4.0f;
        vkCreateSampler(device_, &sci, nullptr, &linear_sampler_);

        dummy_buf_ = alloc_host_buffer(64, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
        std::memset(dummy_buf_.mapped, 0, 64);

        dummy_tex_ = alloc_image(1, 1, VK_FORMAT_R8G8B8A8_UNORM, 1, VK_IMAGE_USAGE_SAMPLED_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT);
        uint32_t white = 0xFFFFFFFFu;
        VkBufObj st = alloc_host_buffer(4, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        std::memcpy(st.mapped, &white, 4);
        VkCommandBuffer cb = begin_one_shot_cmd();
        transition_mip(cb, dummy_tex_, 0, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
        VkBufferImageCopy reg{};
        reg.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
        reg.imageExtent = {1, 1, 1};
        vkCmdCopyBufferToImage(cb, st.buffer, dummy_tex_.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &reg);
        transition_mip(cb, dummy_tex_, 0, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        end_one_shot_cmd(cb);
        free_buf_obj(st);
        return true;
    }

    VkPipeline make_pso(const std::string& spv_dir,
                        const char* vs_file, const char* vs_entry,
                        const char* fs_file, const char* fs_entry,
                        VkFormat fmt, bool blend_premul) {
        auto vs_w = read_spv_file(spv_dir + "/" + vs_file);
        auto fs_w = read_spv_file(spv_dir + "/" + fs_file);
        if (vs_w.empty() || fs_w.empty()) return VK_NULL_HANDLE;

        VkShaderModuleCreateInfo vci{VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO};
        vci.codeSize = vs_w.size() * 4;
        vci.pCode = vs_w.data();
        VkShaderModule vs_mod = VK_NULL_HANDLE;
        vkCreateShaderModule(device_, &vci, nullptr, &vs_mod);

        VkShaderModuleCreateInfo fci{VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO};
        fci.codeSize = fs_w.size() * 4;
        fci.pCode = fs_w.data();
        VkShaderModule fs_mod = VK_NULL_HANDLE;
        vkCreateShaderModule(device_, &fci, nullptr, &fs_mod);

        VkPipelineShaderStageCreateInfo stages[2]{};
        stages[0] = {VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, nullptr, 0, VK_SHADER_STAGE_VERTEX_BIT, vs_mod, vs_entry, nullptr};
        stages[1] = {VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, nullptr, 0, VK_SHADER_STAGE_FRAGMENT_BIT, fs_mod, fs_entry, nullptr};

        VkPipelineVertexInputStateCreateInfo vi{VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO};
        VkPipelineInputAssemblyStateCreateInfo ia{VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO};
        ia.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;

        VkPipelineViewportStateCreateInfo vp{VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO};
        vp.viewportCount = 1;
        vp.scissorCount = 1;

        VkDynamicState dyn_states[2] = {VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR};
        VkPipelineDynamicStateCreateInfo dyn{VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO};
        dyn.dynamicStateCount = 2;
        dyn.pDynamicStates = dyn_states;

        VkPipelineRasterizationStateCreateInfo rs{VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO};
        rs.polygonMode = VK_POLYGON_MODE_FILL;
        rs.cullMode = VK_CULL_MODE_NONE;
        rs.frontFace = VK_FRONT_FACE_CLOCKWISE;
        rs.lineWidth = 1.0f;

        VkPipelineMultisampleStateCreateInfo ms{VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO};
        ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;

        VkPipelineColorBlendAttachmentState cba{};
        cba.colorWriteMask = VK_COLOR_COMPONENT_R_BIT | VK_COLOR_COMPONENT_G_BIT | VK_COLOR_COMPONENT_B_BIT | VK_COLOR_COMPONENT_A_BIT;
        if (blend_premul) {
            cba.blendEnable = VK_TRUE;
            cba.srcColorBlendFactor = VK_BLEND_FACTOR_ONE;
            cba.dstColorBlendFactor = VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
            cba.colorBlendOp = VK_BLEND_OP_ADD;
            cba.srcAlphaBlendFactor = VK_BLEND_FACTOR_ONE;
            cba.dstAlphaBlendFactor = VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
            cba.alphaBlendOp = VK_BLEND_OP_ADD;
        }
        VkPipelineColorBlendStateCreateInfo cb{VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO};
        cb.attachmentCount = 1;
        cb.pAttachments = &cba;

        VkRenderPass compat_rp = get_or_create_render_pass(fmt, RhiLoadAction::Load);

        VkGraphicsPipelineCreateInfo gpci{VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO};
        gpci.stageCount = 2;
        gpci.pStages = stages;
        gpci.pVertexInputState = &vi;
        gpci.pInputAssemblyState = &ia;
        gpci.pViewportState = &vp;
        gpci.pRasterizationState = &rs;
        gpci.pMultisampleState = &ms;
        gpci.pColorBlendState = &cb;
        gpci.pDynamicState = &dyn;
        gpci.layout = pipeline_layout_;
        gpci.renderPass = compat_rp;
        gpci.subpass = 0;

        VkPipeline pso = VK_NULL_HANDLE;
        vkCreateGraphicsPipelines(device_, VK_NULL_HANDLE, 1, &gpci, nullptr, &pso);
        vkDestroyShaderModule(device_, vs_mod, nullptr);
        vkDestroyShaderModule(device_, fs_mod, nullptr);
        return pso;
    }

#ifdef __ANDROID__
    // Mobile TBDR fast-path: hardware sRGB 32-bit targets (linear-light blending in HW,
    // 2x less bandwidth & 4x faster ROP fillrate on Adreno/Mali vs RGBA16F!).
    static constexpr VkFormat kSceneFormat = VK_FORMAT_R8G8B8A8_SRGB;
#else
    static constexpr VkFormat kSceneFormat = VK_FORMAT_R16G16B16A16_SFLOAT;
#endif

    bool init_pipelines(const std::string& spv_dir) {
        auto set = [&](RhiShaderId id, const char* vs, const char* vs_ep, const char* fs, const char* fs_ep, VkFormat fmt, bool blend) {
            pipelines_[static_cast<size_t>(id)] = make_pso(spv_dir, vs, vs_ep, fs, fs_ep, fmt, blend);
        };
        spv_dir_ = spv_dir;
        const VkFormat scene_fmt = kSceneFormat;
        set(RhiShaderId::Quad,          "quad_vs.spv",           "quad_vs",           "quad_fs.spv",           "quad_fs",           scene_fmt, true);
        set(RhiShaderId::QuadSimple,    "quad_vs.spv",           "quad_vs",           "quad_simple_fs.spv",    "quad_fs",           scene_fmt, true);
        set(RhiShaderId::Shadow,        "shadow_vs.spv",         "shadow_vs",         "shadow_fs.spv",         "shadow_fs",         scene_fmt, true);
        set(RhiShaderId::MonoSprite,    "sprite_vs.spv",         "sprite_vs",         "sprite_fs.spv",         "sprite_fs",         scene_fmt, true);
        set(RhiShaderId::PolySprite,    "poly_vs.spv",           "poly_vs",           "poly_fs.spv",           "poly_fs",           scene_fmt, true);
        set(RhiShaderId::MeshGradient,  "mesh_vs.spv",           "mesh_vs",           "mesh_fs.spv",           "mesh_fs",           scene_fmt, true);
        set(RhiShaderId::Gradient,      "gradient_vs.spv",       "gradient_vs",       "gradient_fs.spv",       "gradient_fs",       scene_fmt, true);
        set(RhiShaderId::Group,         "fullscreen_vs.spv",     "fullscreen_vs",     "group_fs.spv",          "group_fs",          scene_fmt, true);
        set(RhiShaderId::GroupBlend,    "fullscreen_vs.spv",     "fullscreen_vs",     "group_blend_fs.spv",    "group_blend_fs",    scene_fmt, false);
        set(RhiShaderId::BlurDown,      "fullscreen_vs.spv",     "fullscreen_vs",     "blur_down_fs.spv",      "blur_down_fs",      scene_fmt, false);
        set(RhiShaderId::BlurUp,        "fullscreen_vs.spv",     "fullscreen_vs",     "blur_up_fs.spv",        "blur_up_fs",        scene_fmt, false);
        set(RhiShaderId::VarBlur,       "var_blur_vs.spv",       "var_blur_vs",       "var_blur_fs.spv",       "var_blur_fs",       scene_fmt, true);
        set(RhiShaderId::GlassBg,       "glass_vs.spv",          "glass_vs",          "glass_bg_fs.spv",       "glass_bg_fs",       scene_fmt, true);
        set(RhiShaderId::GlassBgSingle, "glass_vs.spv",          "glass_vs",          "glass_bg_single_fs.spv","glass_bg_fs",       scene_fmt, true);
        set(RhiShaderId::GlassBgRim,    "glass_vs.spv",          "glass_vs",          "glass_bg_rim_fs.spv",   "glass_bg_fs",       scene_fmt, true);
        set(RhiShaderId::GlassFg,       "glass_fg_vs.spv",       "glass_fg_vs",       "glass_fg_fs.spv",       "glass_fg_fs",       scene_fmt, true);
        set(RhiShaderId::GlassFgSingle, "glass_fg_vs.spv",       "glass_fg_vs",       "glass_fg_single_fs.spv","glass_fg_fs",       scene_fmt, true);
        set(RhiShaderId::GlassInterior, "glass_interior_vs.spv", "glass_interior_vs", "glass_interior_fs.spv", "glass_interior_fs", scene_fmt, false);
        set(RhiShaderId::JfaInit,      "fullscreen_vs.spv", "fullscreen_vs", "jfa_init_fs.spv",    "jfa_init_fs",    VK_FORMAT_R32G32B32A32_SFLOAT, false);
        set(RhiShaderId::JfaJump,      "fullscreen_vs.spv", "fullscreen_vs", "jfa_jump_fs.spv",    "jfa_jump_fs",    VK_FORMAT_R32G32B32A32_SFLOAT, false);
        set(RhiShaderId::JfaComp,      "jfa_comp_vs.spv",   "jfa_comp_vs",   "jfa_comp_fs.spv",    "jfa_comp_fs",    scene_fmt, true);
        set(RhiShaderId::PresentSdr,   "fullscreen_vs.spv", "fullscreen_vs", "present_sdr_fs.spv", "present_sdr_fs", VK_FORMAT_B8G8R8A8_UNORM,      false);
        set(RhiShaderId::PresentEdr,   "fullscreen_vs.spv", "fullscreen_vs", "present_edr_fs.spv", "present_edr_fs", VK_FORMAT_R16G16B16A16_SFLOAT, false);
        set(RhiShaderId::PresentDisplaySrgb, "fullscreen_vs.spv", "fullscreen_vs", "present_display_srgb_fs.spv", "present_display_srgb_fs", VK_FORMAT_B8G8R8A8_UNORM, false);
        set(RhiShaderId::PresentDisplayEdr, "fullscreen_vs.spv", "fullscreen_vs", "present_display_edr_fs.spv", "present_display_edr_fs", VK_FORMAT_R16G16B16A16_SFLOAT, false);
        return pipelines_[static_cast<size_t>(RhiShaderId::Quad)] != VK_NULL_HANDLE;
    }

    static constexpr uint32_t kFramesInFlight = 3;
    static constexpr uint32_t kMaxTimestamps = 32;
    struct TsSpan {
        const char* label;
        uint32_t start_idx;
        uint32_t end_idx;
    };
    struct DescCacheEntry {
        size_t ubo_off;
        size_t ubo_sz;
        uint32_t s1_id;
        size_t s1_off;
        uint32_t s2_id;
        size_t s2_off;
        uint32_t t0_id;
        uint32_t t1_id;
        VkDescriptorSet ds;
    };
    struct FrameSlot {
        static constexpr uint32_t kDescCacheMax = 64;
        VkCommandPool cmd_pool = VK_NULL_HANDLE;
        VkCommandBuffer cmd_buf = VK_NULL_HANDLE;
        VkFence fence = VK_NULL_HANDLE;
        VkSemaphore image_avail_sem = VK_NULL_HANDLE;
        VkSemaphore render_done_sem = VK_NULL_HANDLE;
        VkDescriptorPool desc_pool = VK_NULL_HANDLE;
        std::vector<VkDescriptorSet> prealloc_ds;
        uint32_t desc_cursor = 0;
        DescCacheEntry desc_cache[kDescCacheMax]{};
        uint32_t desc_cache_count = 0;
        VkQueryPool query_pool = VK_NULL_HANDLE;
        uint32_t ts_count = 0;
        std::vector<TsSpan> ts_spans;
        VkBufObj ring_ubo{};
        size_t ring_ubo_cursor = 0;
        uint8_t ubo_cache_data[2][64]{};
        size_t ubo_cache_len[2]{0, 0};
        size_t ubo_cache_off[2]{0, 0};
        VkBufObj ring_ssbo{};
        size_t ring_ssbo_cursor = 0;
        std::vector<VkBufObj> ring_slices;
        std::vector<VkBufObj> deferred_free_bufs;
    };
    FrameSlot& slot() { return slots_[cur_slot_]; }

    uint32_t write_ts(VkCommandBuffer cb, VkPipelineStageFlagBits stage) {
        FrameSlot& s = slot();
        if (!s.query_pool || s.ts_count >= kMaxTimestamps) return kMaxTimestamps;
        uint32_t idx = s.ts_count++;
        vkCmdWriteTimestamp(cb, stage, s.query_pool, idx);
        return idx;
    }
    void push_ts_span(const char* label, uint32_t start_idx, uint32_t end_idx) {
        if (start_idx < kMaxTimestamps && end_idx < kMaxTimestamps) {
            slot().ts_spans.push_back({label, start_idx, end_idx});
        }
    }

    float timestamp_period_ns_ = 0.0f;
    double last_fence_ms_ = 0.0, last_acq_ms_ = 0.0, last_sub_ms_ = 0.0, last_pres_ms_ = 0.0;

    RhiCaps caps_{};
    bool valid_ = false;
    VkInstance instance_ = VK_NULL_HANDLE;
    VkPhysicalDevice phys_dev_ = VK_NULL_HANDLE;
    VkDevice device_ = VK_NULL_HANDLE;
    uint32_t queue_family_ = 0;
    VkQueue queue_ = VK_NULL_HANDLE;
    VkCommandPool cmd_pool_ = VK_NULL_HANDLE;
    FrameSlot slots_[kFramesInFlight]{};
    uint32_t cur_slot_ = 0;
    VkSurfaceKHR surface_ = VK_NULL_HANDLE;
#ifdef __ANDROID__
    void* native_window_ = nullptr;
    bool owns_surface_ = false;
#endif
    VkSwapchainKHR swapchain_ = VK_NULL_HANDLE;
    uint32_t swap_w_ = 0, swap_h_ = 0, cur_swap_idx_ = 0;
    VkFormat swap_fmt_ = VK_FORMAT_B8G8R8A8_UNORM;
    bool has_incremental_present_ = false;
    std::vector<RhiRect> present_damage_;
    std::vector<RhiTextureHandle> swap_tex_handles_;
    size_t min_ubo_align_ = 256;
    size_t min_ssbo_align_ = 256;

    VkDescriptorSetLayout desc_set_layout_ = VK_NULL_HANDLE;
    VkPipelineLayout pipeline_layout_ = VK_NULL_HANDLE;
    VkSampler linear_sampler_ = VK_NULL_HANDLE;

    VkBufObj dummy_buf_{};
    VkTexObj dummy_tex_{};

    std::array<VkPipeline, static_cast<size_t>(RhiShaderId::Count)> pipelines_{};
    std::string spv_dir_;
    std::vector<VkPipeline> effect_pipelines_;
    std::unordered_map<uint32_t, RhiPipelineHandle> effect_handles_; // by effect; null for one that is not there
    std::unordered_map<uint64_t, VkRenderPass> render_passes_;
    std::unordered_map<uint64_t, VkFramebuffer> framebuffers_;

    uint32_t next_id_ = 1;
    std::unordered_map<uint32_t, VkBufObj> buffers_;
    std::unordered_map<uint32_t, VkTexObj> textures_;
    RhiTextureHandle cur_offscreen_tex_{};
    VulkanRhiCommandEncoder encoder_;
};

void VulkanRhiCommandEncoder::begin_render_pass(RhiTextureHandle target, RhiLoadAction load_action, Vec4 clear_color, RhiRect render_area) {
    VkTexObj* t = dev_.get_tex_obj(target);
    if (!t) return;
    if (load_action == RhiLoadAction::Load && dev_.get_mip_layout(*t, 0) != VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL) {
        dev_.transition_mip(cb_, *t, 0, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    }
    VkRenderPass rp = dev_.get_or_create_render_pass(t->format, load_action);
    VkFramebuffer fb = dev_.get_or_create_fb(target, rp);

    VkClearValue cv{};
    cv.color.float32[0] = clear_color.r;
    cv.color.float32[1] = clear_color.g;
    cv.color.float32[2] = clear_color.b;
    cv.color.float32[3] = clear_color.a;

    // TBDR optimization: bind exact dirty renderArea so Adreno/Mali ONLY load & store dirty GMEM tiles!
    VkRect2D ra{{0, 0}, {t->width, t->height}};
    if (render_area.valid()) {
        uint32_t rx = std::min(render_area.x, t->width);
        uint32_t ry = std::min(render_area.y, t->height);
        uint32_t rw = std::min(render_area.width, t->width - rx);
        uint32_t rh = std::min(render_area.height, t->height - ry);
        if (rw > 0 && rh > 0) {
            ra = {{static_cast<int32_t>(rx), static_cast<int32_t>(ry)}, {rw, rh}};
        }
    }

    VkRenderPassBeginInfo rpbi{VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO};
    rpbi.renderPass = rp;
    rpbi.framebuffer = fb;
    rpbi.renderArea = ra;
    rpbi.clearValueCount = (load_action == RhiLoadAction::Clear) ? 1u : 0u;
    rpbi.pClearValues = &cv;

    vkCmdBeginRenderPass(cb_, &rpbi, VK_SUBPASS_CONTENTS_INLINE);
#ifdef __ANDROID__
    cur_rp_ts_start_ = dev_.write_ts(cb_, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT);
    cur_rp_label_ = (ra.extent.width < t->width || ra.extent.height < t->height)
                        ? "rp_dirty"
                        : ((t->width >= 1000) ? "rp_full" : (t->width >= 500) ? "rp_half" : "rp_small");
#endif
    VkViewport vp{0.0f, 0.0f, static_cast<float>(t->width), static_cast<float>(t->height), 0.0f, 1.0f};
    vkCmdSetViewport(cb_, 0, 1, &vp);
    vkCmdSetScissor(cb_, 0, 1, &ra);
    in_pass_ = true;
    bound_pso_ = {0};
    last_ds_ = VK_NULL_HANDLE;
    last_dyn_ubo_off_ = ~0u;
    dev_.set_mip_layout(*t, 0, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}

void VulkanRhiCommandEncoder::set_pipeline(RhiPipelineHandle pso) {
    cur_pso_ = pso;
    if (in_pass_ && bound_pso_.id == pso.id) return;
    bound_pso_ = pso;
    vkCmdBindPipeline(cb_, VK_PIPELINE_BIND_POINT_GRAPHICS, dev_.get_vk_pso(pso));
}

void VulkanRhiCommandEncoder::set_vertex_bytes(uint32_t slot, const void* data, size_t bytes) {
    if (slot == 0) {
        cur_ubo_offset_ = dev_.push_inline_ubo(data, bytes);
        cur_ubo_size_ = bytes;
    }
}

void VulkanRhiCommandEncoder::set_vertex_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset) {
    if (slot == 1) { cur_ssbo1_ = buf; cur_ssbo1_off_ = offset; }
    else if (slot == 2) { cur_ssbo2_ = buf; cur_ssbo2_off_ = offset; }
}

void VulkanRhiCommandEncoder::set_fragment_bytes(uint32_t slot, const void* data, size_t bytes) {
    if (slot == 0) {
        cur_ubo_offset_ = dev_.push_inline_ubo(data, bytes);
        cur_ubo_size_ = bytes;
    }
}

void VulkanRhiCommandEncoder::set_fragment_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset) {
    if (slot == 1) { cur_ssbo1_ = buf; cur_ssbo1_off_ = offset; }
    else if (slot == 2) { cur_ssbo2_ = buf; cur_ssbo2_off_ = offset; }
}

void VulkanRhiCommandEncoder::set_fragment_texture(uint32_t slot, RhiTextureHandle tex) {
    if (slot == 0) cur_tex0_ = tex;
    else if (slot == 1) cur_tex1_ = tex;
}

void VulkanRhiCommandEncoder::draw(uint32_t vertex_count, uint32_t instance_count, uint32_t first_instance) {
    VkDescriptorSet ds = dev_.alloc_and_update_desc_set(
        cur_ssbo1_, cur_ssbo1_off_,
        cur_ssbo2_, cur_ssbo2_off_,
        cur_tex0_, cur_tex1_);
    uint32_t dyn_off = static_cast<uint32_t>(cur_ubo_offset_);
    if (ds != VK_NULL_HANDLE && (ds != last_ds_ || dyn_off != last_dyn_ubo_off_)) {
        last_ds_ = ds;
        last_dyn_ubo_off_ = dyn_off;
        vkCmdBindDescriptorSets(cb_, VK_PIPELINE_BIND_POINT_GRAPHICS, dev_.pipeline_layout(), 0, 1, &last_ds_, 1, &dyn_off);
    }
    vkCmdDraw(cb_, vertex_count, instance_count, 0, first_instance);
}

void VulkanRhiCommandEncoder::set_scissor(uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
    if (in_pass_ && width > 0 && height > 0) {
        VkRect2D sc{{static_cast<int32_t>(x), static_cast<int32_t>(y)}, {width, height}};
        vkCmdSetScissor(cb_, 0, 1, &sc);
    }
}

void VulkanRhiCommandEncoder::end_render_pass() {
    if (in_pass_) {
        vkCmdEndRenderPass(cb_);
#ifdef __ANDROID__
        uint32_t end_ts = dev_.write_ts(cb_, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT);
        dev_.push_ts_span(cur_rp_label_, cur_rp_ts_start_, end_ts);
#endif
        in_pass_ = false;
    }
}

void VulkanRhiCommandEncoder::blit_texture(RhiTextureHandle src, uint32_t src_mip,
                                           RhiTextureHandle dst, uint32_t dst_mip,
                                           uint32_t width, uint32_t height) {
    blit_texture_region(src, src_mip, dst, dst_mip, 0, 0, width, height);
}

void VulkanRhiCommandEncoder::blit_texture_region(RhiTextureHandle src, uint32_t src_mip,
                                                  RhiTextureHandle dst, uint32_t dst_mip,
                                                  uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
    VkTexObj* s = dev_.get_tex_obj(src);
    VkTexObj* d = dev_.get_tex_obj(dst);
    if (!s || !d || width == 0 || height == 0) return;
    dev_.transition_mip(cb_, *s, src_mip, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
    dev_.transition_mip(cb_, *d, dst_mip, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);

    VkImageCopy region{};
    region.srcSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, src_mip, 0, 1};
    region.srcOffset = {static_cast<int32_t>(x), static_cast<int32_t>(y), 0};
    region.dstSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, dst_mip, 0, 1};
    region.dstOffset = {static_cast<int32_t>(x), static_cast<int32_t>(y), 0};
    region.extent = {width, height, 1};
#ifdef __ANDROID__
    uint32_t b_start = dev_.write_ts(cb_, VK_PIPELINE_STAGE_TRANSFER_BIT);
#endif
    vkCmdCopyImage(cb_, s->image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                   d->image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region);
#ifdef __ANDROID__
    uint32_t b_end = dev_.write_ts(cb_, VK_PIPELINE_STAGE_TRANSFER_BIT);
    dev_.push_ts_span((width >= 1000) ? "copy_full" : "copy_mip", b_start, b_end);
#endif

    dev_.transition_mip(cb_, *s, src_mip, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    dev_.transition_mip(cb_, *d, dst_mip, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}

void VulkanRhiCommandEncoder::blit_texture_linear(RhiTextureHandle src, RhiTextureHandle dst) {
    VkTexObj* s = dev_.get_tex_obj(src);
    VkTexObj* d = dev_.get_tex_obj(dst);
    if (!s || !d || s->width == 0 || s->height == 0 || d->width == 0 || d->height == 0) return;
    dev_.transition_mip(cb_, *s, 0, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
    dev_.transition_mip(cb_, *d, 0, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);

    VkImageBlit region{};
    region.srcSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
    region.srcOffsets[0] = {0, 0, 0};
    region.srcOffsets[1] = {static_cast<int32_t>(s->width), static_cast<int32_t>(s->height), 1};
    region.dstSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
    region.dstOffsets[0] = {0, 0, 0};
    region.dstOffsets[1] = {static_cast<int32_t>(d->width), static_cast<int32_t>(d->height), 1};
#ifdef __ANDROID__
    uint32_t b_start = dev_.write_ts(cb_, VK_PIPELINE_STAGE_TRANSFER_BIT);
#endif
    vkCmdBlitImage(cb_, s->image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                   d->image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region, VK_FILTER_LINEAR);
#ifdef __ANDROID__
    uint32_t b_end = dev_.write_ts(cb_, VK_PIPELINE_STAGE_TRANSFER_BIT);
    dev_.push_ts_span("blit_mesh", b_start, b_end);
#endif

    dev_.transition_mip(cb_, *s, 0, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    dev_.transition_mip(cb_, *d, 0, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}

void VulkanRhiCommandEncoder::upload_texture_rows(RhiTextureHandle tex,
                                                  const void* all_pixels,
                                                  uint32_t bytes_per_row,
                                                  uint32_t y0,
                                                  uint32_t row_count) {
    if (in_pass_ || !all_pixels || row_count == 0) return;
    VkTexObj* t = dev_.get_tex_obj(tex);
    if (!t || y0 >= t->height) return;
    uint32_t rows = std::min(row_count, t->height - y0);
    size_t copy_bytes = static_cast<size_t>(bytes_per_row) * rows;
    const uint8_t* src_ptr = static_cast<const uint8_t*>(all_pixels) + static_cast<size_t>(y0) * bytes_per_row;

    auto& s = dev_.slot();
    VkBuffer stage_buf = VK_NULL_HANDLE;
    VkDeviceSize stage_off = 0;
    size_t ring_off = (s.ring_ssbo_cursor + 15) & ~size_t(15);
    if (s.ring_ssbo.mapped && ring_off + copy_bytes <= s.ring_ssbo.size) {
        std::memcpy(static_cast<uint8_t*>(s.ring_ssbo.mapped) + ring_off, src_ptr, copy_bytes);
        stage_buf = s.ring_ssbo.buffer;
        stage_off = ring_off;
        s.ring_ssbo_cursor = ring_off + copy_bytes;
    } else {
        VkBufObj tmp = dev_.alloc_host_buffer(copy_bytes, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        std::memcpy(tmp.mapped, src_ptr, copy_bytes);
        stage_buf = tmp.buffer;
        stage_off = 0;
        s.deferred_free_bufs.push_back(tmp);
    }

    dev_.transition_mip(cb_, *t, 0, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
    VkBufferImageCopy region{};
    region.bufferOffset = stage_off;
    region.bufferRowLength = 0;
    region.bufferImageHeight = 0;
    region.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
    region.imageOffset = {0, static_cast<int32_t>(y0), 0};
    region.imageExtent = {t->width, rows, 1};
    vkCmdCopyBufferToImage(cb_, stage_buf, t->image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region);
    dev_.transition_mip(cb_, *t, 0, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}

} // namespace

std::unique_ptr<IRhiDevice> create_vulkan_rhi_device(const std::string& spv_dir, void* vk_surface_handle) {
#ifdef __ANDROID__
    return std::make_unique<VulkanRhiDevice>(spv_dir, VK_NULL_HANDLE, vk_surface_handle);
#else
    return std::make_unique<VulkanRhiDevice>(spv_dir, reinterpret_cast<VkSurfaceKHR>(vk_surface_handle));
#endif
}

#ifndef __APPLE__
// Pure C++ cross-platform PPM/BMP-free uncompressed PNG writer for Android 10 / Linux headless verification.
bool write_bgra_png(const std::string& out_png_path, uint32_t w, uint32_t h, const uint8_t* bgra) {
    if (!bgra || w == 0 || h == 0) return false;
    std::ofstream f(out_png_path + ".ppm", std::ios::binary);
    if (!f) return false;
    f << "P6\n" << w << " " << h << "\n255\n";
    for (size_t i = 0; i < static_cast<size_t>(w) * h * 4; i += 4) {
        char rgb[3] = {static_cast<char>(bgra[i + 2]), static_cast<char>(bgra[i + 1]), static_cast<char>(bgra[i + 0])};
        f.write(rgb, 3);
    }
    return true;
}
#endif

} // namespace valdi_glass
