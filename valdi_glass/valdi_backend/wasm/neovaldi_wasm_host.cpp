// The Web host of the gallery: TahoeGlassApp.tsx, compiled into embedded .valdimodule resources,
// runs on the Valdi runtime with QuickJS inside an EngineSession (valdi_glass/host), which turns
// each frame into a Glass scene. This file is what is specific to a page: the exported C
// functions the page calls, the DOM <input> behind text fields, the engine thread's queue (the
// page's one thread), and the scene header and frame plan the page's WebGPU RHI
// (web/rhi_webgpu.mjs) reads straight out of Wasm memory.

#include "valdi_core/Cancelable.hpp"
#include "valdi_core/HTTPRequest.hpp"
#include "valdi_core/HTTPRequestManager.hpp"
#include "valdi_core/HTTPRequestManagerCompletion.hpp"
#include "valdi_core/HTTPResponse.hpp"
#include "valdi_core/cpp/Threading/ThreadedDispatchQueue.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"
#include "valdi_core/cpp/Utils/ValueUtils.hpp"

#include "valdi_glass/frame_plan.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"
#include "valdi_glass_host/EngineSession.hpp"
#include "valdi_glass_host/EngineThreadQueue.hpp"
#include "valdi_glass_host/GalleryRoot.hpp"

#ifdef __EMSCRIPTEN__
#include <cstddef>
#include <emscripten/emscripten.h>
#else
#define EMSCRIPTEN_KEEPALIVE
#endif

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <limits>
#include <memory>
#include <string>
#include <string_view>
#include <unordered_map>
#include <utility>
#include <vector>

extern "C" void skip_register_memory_font(const uint8_t* bytes,
                                          size_t length,
                                          int ttcIndex,
                                          const char* canonicalName);

using SkipWebMeasureGlyphFn = float (*)(uint32_t codepoint, float pixelSize, int weight);
using SkipWebRasterizeGlyphFn = bool (*)(uint32_t codepoint,
                                         float designSize,
                                         float pixelSize,
                                         int weight,
                                         float subpixelX,
                                         int* outW,
                                         int* outH,
                                         int* outBearingX,
                                         int* outBearingY,
                                         uint8_t** outAlpha,
                                         size_t* outAlphaLen);
extern "C" void skip_set_web_system_font_callbacks(SkipWebMeasureGlyphFn measureFn,
                                                   SkipWebRasterizeGlyphFn rasterFn);
extern "C" void skip_register_web_system_font(const char* canonicalName, bool isTextFont);

namespace {

using namespace valdi_glass;

// What the page reads out of Wasm memory each frame: one WasmSceneHeader, which points at the
// scene's instance arrays, at an array of WasmBatchDesc and, once the page has asked for it
// (neovaldi_plan_frame), at the FramePlanStep array that says how to render them. All are
// generated from valdi_glass/abi/scene_abi.json, as are the word indices web/rhi_webgpu.mjs
// reads them by.
using valdi_glass::WasmBatchDesc;
using valdi_glass::WasmImageTexture;
using valdi_glass::WasmSceneHeader;

// The page's side of text input: it keeps a DOM <input>, or a <textarea> when `kind` is
// host::TextInputKind::Multiline, over the focused field for the keyboard, the input method and
// the system's edit menu, and hands back what the control holds through neovaldi_text_input_*.
// Offsets are UTF-16 code units, as the control's own selection is.
EM_JS(void, neovaldi_js_begin_text_input, (const char* utf8_text, int selection_start, int selection_end, int kind, int content, int return_key), {
    if (Module.textInput) Module.textInput.begin(UTF8ToString(utf8_text), selection_start, selection_end, kind, content, return_key);
});
EM_JS(void, neovaldi_js_set_text_input_field, (int kind, int content, int return_key), {
    if (Module.textInput) Module.textInput.setField(kind, content, return_key);
});
EM_JS(void, neovaldi_js_select_text_input, (int selection_start, int selection_end), {
    if (Module.textInput) Module.textInput.select(selection_start, selection_end);
});
EM_JS(void, neovaldi_js_set_text_input, (const char* utf8_text, int selection_start, int selection_end), {
    if (Module.textInput) Module.textInput.setText(UTF8ToString(utf8_text), selection_start, selection_end);
});
EM_JS(void, neovaldi_js_end_text_input, (), {
    if (Module.textInput) Module.textInput.end();
});
EM_JS(void, neovaldi_js_on_workbench_event, (const char* type, const char* value), {
    if (Module.onWorkbenchEvent) Module.onWorkbenchEvent(UTF8ToString(type), UTF8ToString(value));
});

// The page's side of a native tree: an app that builds the element tree itself (NativeTree.hpp) is
// told of its elements' events here.
EM_JS(void, neovaldi_js_native_event, (uint32_t element, const char* name, int name_size, const char* json, int json_size), {
    if (Module.nativeApp) Module.nativeApp.event(element, UTF8ToString(name, name_size), UTF8ToString(json, json_size));
});

EM_JS(float, neovaldi_js_measure_system_glyph, (uint32_t codepoint, float pixel_size, int weight), {
    if (!Module.systemFontRaster) return pixel_size;
    return Module.systemFontRaster.measure(codepoint, pixel_size, weight);
});

// Draws a system-font glyph into a tight R8 alpha buffer and writes [w, h, bearingX, bearingY, ptr].
EM_JS(int, neovaldi_js_rasterize_system_glyph, (uint32_t codepoint, float design_size, float pixel_size, int weight, float subpixel_x, int* out_info), {
    if (!Module.systemFontRaster) return 0;
    const g = Module.systemFontRaster.rasterize(codepoint, design_size, pixel_size, weight, subpixel_x);
    if (!g) return 0;
    let ptr = 0;
    if (g.alpha && g.alpha.byteLength > 0) {
        ptr = _malloc(g.alpha.byteLength);
        if (!ptr) return 0;
        HEAPU8.set(g.alpha, ptr);
    }
    const base = out_info >> 2;
    HEAP32[base + 0] = g.width | 0;
    HEAP32[base + 1] = g.height | 0;
    HEAP32[base + 2] = Math.round(g.bearingX) | 0;
    HEAP32[base + 3] = Math.round(g.bearingY) | 0;
    HEAP32[base + 4] = ptr | 0;
    return 1;
});

// The page's side of colour emoji: Module.emojiRaster (web/emoji_raster.mjs) draws a cluster with
// the browser's emoji font on a canvas of its own and reads it back. The first call draws and
// writes width, height, advance, left and top to `out_metrics`; the second copies the pixels,
// which are width * height * 4 bytes of straight-alpha sRGB RGBA, as the colour atlas holds them.
EM_JS(int, neovaldi_js_rasterize_emoji, (const char* utf8_cluster, float pixel_size, float* out_metrics), {
    var result = Module.emojiRaster ? Module.emojiRaster(UTF8ToString(utf8_cluster), pixel_size) : null;
    Module.emojiRasterResult = result;
    if (!result) return 0;
    HEAPF32.set([result.width, result.height, result.advance, result.left, result.top], out_metrics >> 2);
    return 1;
});
EM_JS(int, neovaldi_js_read_emoji_pixels, (uint8_t* out_rgba, int capacity), {
    var result = Module.emojiRasterResult;
    Module.emojiRasterResult = null;
    if (!result || result.data.length !== capacity) return 0;
    HEAPU8.set(result.data, out_rgba);
    return 1;
});

// The colour space of the canvases that pictures are drawn on to be read back, emoji included.
EM_JS(void, neovaldi_js_set_picture_color_space, (int is_display_p3), {
    Module.pictureColorSpace = is_display_p3 ? 'display-p3' : 'srgb';
});

// The page's side of the pointer's shape: Module.setCursor (web/page_input.mjs) puts it on the canvas.
EM_JS(void, neovaldi_js_set_cursor, (int shape), {
    if (Module.setCursor) Module.setCursor(shape);
});

// The page's side of the frame loop (web/page_frame_loop.mjs), which sleeps while the engine has
// nothing to do: Module.requestFrame asks it for a frame, from wherever it is.
EM_JS(void, neovaldi_js_request_frame, (), {
    if (Module.requestFrame) Module.requestFrame();
});

// The page's side of requests and image decoding: web/page_network.mjs. Both answer later, by the
// id given here, through neovaldi_http_response / _failure and neovaldi_image_decoded. The bytes
// passed are the page's only until the call returns.
EM_JS(void, neovaldi_js_http_request, (int id, const char* url, const char* method, const char* headers, const uint8_t* body, int body_size), {
    Module.httpRequest(id, UTF8ToString(url), UTF8ToString(method), UTF8ToString(headers),
                       body ? HEAPU8.slice(body, body + body_size) : null);
});
EM_JS(void, neovaldi_js_http_cancel, (int id), { Module.httpCancel(id); });
EM_JS(void, neovaldi_js_decode_image, (int id, const uint8_t* bytes, int size, int max_side), {
    Module.decodeImage(id, HEAPU8.slice(bytes, bytes + size), max_side);
});

// The page's side of choosing an image: web/page_image_picker.mjs, which answers through
// neovaldi_image_picked.
EM_JS(int, neovaldi_js_can_pick_image, (), { return Module.pickImage ? 1 : 0; });
EM_JS(void, neovaldi_js_pick_image, (int id), { Module.pickImage(id); });
EM_JS(void, neovaldi_js_place_changed, (const char* place), {
    if (Module.placeChanged) Module.placeChanged(UTF8ToString(place));
});

// What the page has been asked for and not answered yet, by id. Of the page, not of a session:
// an answer that comes after its session is gone finds a completion that knows as much.
template<typename Completion>
class PageRequests {
public:
    int add(Completion completion) {
        _waiting.emplace(++_lastId, std::move(completion));
        return _lastId;
    }
    // The completion, which is then no longer waited for; an empty one when it was cancelled.
    Completion take(int id) {
        auto it = _waiting.find(id);
        if (it == _waiting.end()) return {};
        Completion completion = std::move(it->second);
        _waiting.erase(it);
        return completion;
    }

private:
    std::unordered_map<int, Completion> _waiting;
    int _lastId = 0;
};

PageRequests<std::shared_ptr<snap::valdi_core::HTTPRequestManagerCompletion>> g_http_requests;
PageRequests<Valdi::Function<void(Valdi::Result<host::IHostPlatform::DecodedImage>)>> g_image_decodes;
PageRequests<Valdi::Function<void(Valdi::StringBox)>> g_image_picks;

// The browser bounds how many requests it makes at a time.
class PageHttpRequestManager final : public snap::valdi_core::HTTPRequestManager {
public:
    std::shared_ptr<snap::valdi_core::Cancelable> performRequest(
        const snap::valdi_core::HTTPRequest& request,
        const std::shared_ptr<snap::valdi_core::HTTPRequestManagerCompletion>& completion) override {
        std::string headers; // "name: value" lines.
        if (request.headers.isMap()) {
            for (const auto& it : *request.headers.getMap()) {
                headers += it.first.slowToString() + ": " + it.second.toString() + "\n";
            }
        }
        const int id = g_http_requests.add(completion);
        neovaldi_js_http_request(id, request.url.getCStr(), request.method.getCStr(), headers.c_str(),
                                 request.body ? request.body->data() : nullptr,
                                 request.body ? static_cast<int>(request.body->size()) : 0);
        return std::make_shared<Request>(id);
    }

private:
    class Request final : public snap::valdi_core::Cancelable {
    public:
        explicit Request(int id) : _id(id) {}
        void cancel() override {
            if (g_http_requests.take(_id) != nullptr) neovaldi_js_http_cancel(_id);
        }

    private:
        int _id;
    };
};

class WasmPlatform final : public host::IHostPlatform {
public:
    Valdi::Ref<Valdi::IMainThreadDispatcher> mainThreadDispatcher() override {
        return _mainQueue;
    }

    // Without threads nothing else runs the runtime's own queues (JS, workers): they are run
    // here, with the main queue.
    size_t drain() override {
        size_t ran = 0;
#ifdef __EMSCRIPTEN__
        ran += Valdi::ThreadedDispatchQueue::wasmFlushAllQueues();
#endif
        ran += _mainQueue->drain();
        return ran;
    }

    void shutdownDispatcher() override {
        _mainQueue->shutdown();
    }

    snap::valdi_core::JavaScriptEngineType javaScriptEngine() const override {
        return snap::valdi_core::JavaScriptEngineType::QuickJS;
    }

    // The Web host has always registered as Android. Which platform it should be is an open
    // decision (PLAN.md B9, F5): it changes the scroller and class-name resolution.
    Valdi::PlatformType platformType() const override {
        return Valdi::PlatformTypeAndroid;
    }

    bool isLogEnabled(Valdi::LogType type) const override {
        return type >= Valdi::LogTypeInfo;
    }

    void log(Valdi::LogType type, const std::string& message) override {
        if (type == Valdi::LogTypeError) {
            std::fprintf(stderr, "[NeoValdi Wasm ERROR] %s\n", message.c_str());
        } else if (type == Valdi::LogTypeWarn) {
            std::printf("[NeoValdi Wasm WARN] %s\n", message.c_str());
        } else {
            std::printf("[NeoValdi Wasm] %s\n", message.c_str());
        }
    }

    void beginTextInput(const Valdi::StringBox& text, host::TextRange selection, const host::TextInputField& field) override {
        neovaldi_js_begin_text_input(text.getCStr(),
                                     selection.start,
                                     selection.end,
                                     static_cast<int>(field.kind),
                                     static_cast<int>(field.traits.content),
                                     static_cast<int>(field.traits.returnKey));
    }
    void setTextInputField(const host::TextInputField& field) override {
        neovaldi_js_set_text_input_field(static_cast<int>(field.kind),
                                         static_cast<int>(field.traits.content),
                                         static_cast<int>(field.traits.returnKey));
    }
    void endTextInput() override {
        neovaldi_js_end_text_input();
    }
    void setTextInputSelection(host::TextRange selection) override {
        neovaldi_js_select_text_input(selection.start, selection.end);
    }
    void setTextInputText(const Valdi::StringBox& text, host::TextRange selection) override {
        neovaldi_js_set_text_input(text.getCStr(), selection.start, selection.end);
    }

    void setCursor(host::CursorShape shape) override {
        neovaldi_js_set_cursor(static_cast<int>(shape));
    }

    void setColorModel(ColorModel colorModel) override {
        neovaldi_js_set_picture_color_space(colorModel == ColorModel::Display ? 1 : 0);
    }

    bool rasterizeEmoji(std::string_view utf8Cluster, float pixelSize, EmojiBitmap& out) override {
        const std::string cluster(utf8Cluster);
        float metrics[5] = {0.0f, 0.0f, 0.0f, 0.0f, 0.0f};
        if (neovaldi_js_rasterize_emoji(cluster.c_str(), pixelSize, metrics) == 0) {
            return false;
        }
        out.width = static_cast<int>(metrics[0]);
        out.height = static_cast<int>(metrics[1]);
        out.advance = metrics[2];
        out.left = metrics[3];
        out.top = metrics[4];
        if (out.width <= 0 || out.height <= 0 || out.width > kMaxEmojiBitmapSide ||
            out.height > kMaxEmojiBitmapSide) {
            // Dropping the page's result, which the read below would otherwise do.
            neovaldi_js_read_emoji_pixels(nullptr, -1);
            return false;
        }
        out.rgba.resize(static_cast<size_t>(out.width) * static_cast<size_t>(out.height) * 4u);
        return neovaldi_js_read_emoji_pixels(out.rgba.data(), static_cast<int>(out.rgba.size())) != 0;
    }

    void decodeImage(const Valdi::BytesView& bytes,
                     uint32_t maxSide,
                     Valdi::Function<void(Valdi::Result<DecodedImage>)> completion) override {
        neovaldi_js_decode_image(g_image_decodes.add(std::move(completion)), bytes.data(),
                                 static_cast<int>(bytes.size()), static_cast<int>(maxSide));
    }

    bool canPickImage() const override {
        return neovaldi_js_can_pick_image() != 0;
    }
    void pickImage(Valdi::Function<void(Valdi::StringBox)> completion) override {
        neovaldi_js_pick_image(g_image_picks.add(std::move(completion)));
    }

    void requestFrame() override {
        neovaldi_js_request_frame();
    }

    void onPlaceChanged(const Valdi::StringBox& place) override {
        neovaldi_js_place_changed(place.getCStr());
    }

    std::shared_ptr<snap::valdi_core::HTTPRequestManager> httpRequestManager() override {
        return std::make_shared<PageHttpRequestManager>();
    }

private:
    Valdi::Ref<host::EngineThreadQueue> _mainQueue =
        Valdi::makeShared<host::EngineThreadQueue>([] { neovaldi_js_request_frame(); });
};

// The page's engine and what the page is shown of it.
// See neovaldi_set_retained_layers.
bool g_retained_layers = true;

struct WasmHost {
    std::unique_ptr<host::EngineSession> session;
    std::vector<WasmBatchDesc> exported_batches;
    std::vector<WasmImageTexture> exported_image_textures;
    WasmSceneHeader header{};
    uint32_t frame_seq = 0;
    // The page's choice of layout: phone (1), desktop (0), or by width (negative).
    int compact_mode = -1;
    // Arbitrary root component JSON viewModel payload (for custom non-gallery app hosts).
    std::shared_ptr<std::string> root_json;
    // The accessibility tree as the page reads it, and the revision of the tree it was written from.
    std::string accessibility_json;
    uint32_t accessibility_json_revision = 0;
    bool accessibility_json_written = false;

    void syncHeader(const GlassScene& scene, TextAtlas& atlas, float build_ms) {
        exported_batches.resize(scene.batches.size());
        for (size_t i = 0; i < scene.batches.size(); ++i) {
            const auto& b = scene.batches[i];
            exported_batches[i] = {
                static_cast<uint32_t>(b.kind),
                b.offset,
                b.count,
                static_cast<uint32_t>(b.layer),
                b.image_texture,
                b.image2_texture,
                static_cast<uint32_t>(b.texture_id),
            };
        }
        exported_image_textures.clear();
        for (const auto& t : atlas.image_textures().all()) {
            exported_image_textures.push_back({
                t.id,
                t.width,
                t.height,
                t.pixels.empty() ? 0u : static_cast<uint32_t>(reinterpret_cast<uintptr_t>(t.pixels.data())),
            });
        }
        header.image_textures_ptr = reinterpret_cast<uintptr_t>(exported_image_textures.data());
        header.image_textures_count = static_cast<uint32_t>(exported_image_textures.size());

        header.viewport_w = scene.viewport_w;
        header.viewport_h = scene.viewport_h;
        header.scale_factor = scene.scale_factor;
        header.pointer_x = scene.pointer_x;
        header.pointer_y = scene.pointer_y;
        const uint64_t background_hash = scene.background_hash();
        header.background_hash_lo = static_cast<uint32_t>(background_hash);
        header.background_hash_hi = static_cast<uint32_t>(background_hash >> 32);
        const valdi_glass::Vec4 clear = scene.clear_layer_color();
        header.clear_r = clear.r;
        header.clear_g = clear.g;
        header.clear_b = clear.b;
        header.clear_a = clear.a;
        header.color_model = static_cast<uint32_t>(scene.color_model);
        header.last_build_ms = build_ms;
        const valdi_glass::SurfaceEdgeColors edges = scene.edge_colors();
        header.edge_top_r = edges.top.r;
        header.edge_top_g = edges.top.g;
        header.edge_top_b = edges.top.b;
        header.edge_bottom_r = edges.bottom.r;
        header.edge_bottom_g = edges.bottom.g;
        header.edge_bottom_b = edges.bottom.b;

        header.clips_ptr = reinterpret_cast<uintptr_t>(scene.clips.data());
        header.clips_count = static_cast<uint32_t>(scene.clips.size());
        header.shadows_ptr = reinterpret_cast<uintptr_t>(scene.shadows.data());
        header.shadows_count = static_cast<uint32_t>(scene.shadows.size());
        header.quads_ptr = reinterpret_cast<uintptr_t>(scene.quads.data());
        header.quads_count = static_cast<uint32_t>(scene.quads.size());
        header.sprites_ptr = reinterpret_cast<uintptr_t>(scene.mono_sprites.data());
        header.sprites_count = static_cast<uint32_t>(scene.mono_sprites.size());
        header.polys_ptr = reinterpret_cast<uintptr_t>(scene.poly_sprites.data());
        header.polys_count = static_cast<uint32_t>(scene.poly_sprites.size());
        header.glasses_ptr = reinterpret_cast<uintptr_t>(scene.glasses.data());
        header.glasses_count = static_cast<uint32_t>(scene.glasses.size());
        header.jfas_ptr = reinterpret_cast<uintptr_t>(scene.jfa_glasses.data());
        header.jfas_count = static_cast<uint32_t>(scene.jfa_glasses.size());
        header.var_blurs_ptr = reinterpret_cast<uintptr_t>(scene.var_blurs.data());
        header.var_blurs_count = static_cast<uint32_t>(scene.var_blurs.size());
        header.meshes_ptr = reinterpret_cast<uintptr_t>(scene.mesh_grads.data());
        header.meshes_count = static_cast<uint32_t>(scene.mesh_grads.size());
        header.gradients_ptr = reinterpret_cast<uintptr_t>(scene.gradients.data());
        header.gradients_count = static_cast<uint32_t>(scene.gradients.size());
        header.effects_ptr = reinterpret_cast<uintptr_t>(scene.effects.data());
        header.effects_count = static_cast<uint32_t>(scene.effects.size());
        header.group_looks_ptr = reinterpret_cast<uintptr_t>(scene.group_looks.data());
        header.group_looks_count = static_cast<uint32_t>(scene.group_looks.size());
        header.batches_ptr = reinterpret_cast<uintptr_t>(exported_batches.data());
        header.batches_count = static_cast<uint32_t>(exported_batches.size());

        header.atlas_ptr = reinterpret_cast<uintptr_t>(atlas.pixels());
        header.atlas_size = atlas.size();
        header.atlas_dirty_y0 = atlas.dirty_rows().y0;
        header.atlas_dirty_y1 = atlas.dirty_rows().y1;

        header.color_atlas_ptr = reinterpret_cast<uintptr_t>(atlas.color_pixels());
        header.color_atlas_size = atlas.color_size();
        header.color_atlas_dirty_y0 = atlas.color_dirty_rows().y0;
        header.color_atlas_dirty_y1 = atlas.color_dirty_rows().y1;
        header.frame_seq = ++frame_seq;

        const valdi_glass::FrameTargetSize target = valdi_glass::FramePlanner::target_size(scene);
        header.target_w = target.w;
        header.target_h = target.h;
        // The plan of this scene is made when the page is about to render it.
        header.plan_ptr = 0;
        header.plan_count = 0;
    }
};

static std::unique_ptr<WasmHost> g_host;

host::EngineSession* session() {
    return g_host != nullptr ? g_host->session.get() : nullptr;
}

// The session, for something that happens to it: input, an answer, a change of its surroundings. What
// that starts may only be queued, so a frame is asked for whatever it does. What only reads the
// engine takes session(), and lets the page sleep.
host::EngineSession* disturb() {
    neovaldi_js_request_frame();
    return session();
}

void appendJsonString(std::string& out, const std::string& text) {
    out.push_back('"');
    for (const char c : text) {
        switch (c) {
            case '"':
                out += "\\\"";
                break;
            case '\\':
                out += "\\\\";
                break;
            case '\n':
                out += "\\n";
                break;
            case '\r':
                out += "\\r";
                break;
            case '\t':
                out += "\\t";
                break;
            default:
                if (static_cast<unsigned char>(c) < 0x20) {
                    char escaped[8];
                    std::snprintf(escaped, sizeof(escaped), "\\u%04x", static_cast<unsigned>(static_cast<unsigned char>(c)));
                    out += escaped;
                } else {
                    out.push_back(c);
                }
        }
    }
    out.push_back('"');
}

// The tree as JSON: an array of nodes in reading order, each an array
// [id, role, flags, x, y, width, height, label, value, hint, identifier, container]. `flags` is 1 disabled, 2 selected,
// 4 live region, 8 focusable, 16 hittable. web/page_accessibility.mjs reads it by these positions.
void writeAccessibilityJson(const std::vector<host::AccessibilityNode>& nodes, std::string& out) {
    out.clear();
    out.push_back('[');
    char numbers[160];
    for (size_t i = 0; i < nodes.size(); ++i) {
        const auto& node = nodes[i];
        const int flags = (node.disabled ? 1 : 0) | (node.selected ? 2 : 0) | (node.liveRegion ? 4 : 0) |
                          (node.focusable ? 8 : 0) | (node.hittable ? 16 : 0);
        std::snprintf(numbers,
                      sizeof(numbers),
                      "%s[%d,%d,%d,%.1f,%.1f,%.1f,%.1f,",
                      i == 0 ? "" : ",",
                      node.id,
                      static_cast<int>(node.role),
                      flags,
                      static_cast<double>(node.x),
                      static_cast<double>(node.y),
                      static_cast<double>(node.width),
                      static_cast<double>(node.height));
        out += numbers;
        appendJsonString(out, node.label);
        out.push_back(',');
        appendJsonString(out, node.value);
        out.push_back(',');
        appendJsonString(out, node.hint);
        out.push_back(',');
        appendJsonString(out, node.identifier);
        out.push_back(',');
        out += std::to_string(node.container);
        out.push_back(']');
    }
    out.push_back(']');
}

bool wantsCompact(const host::SurfaceMetrics& metrics) {
    const int mode = g_host != nullptr ? g_host->compact_mode : -1;
    return mode >= 0 ? mode != 0 : host::isCompactWidth(metrics.widthPts);
}

} // namespace

extern "C" {

EMSCRIPTEN_KEEPALIVE
void neovaldi_register_font(const uint8_t* bytes, uint32_t length, int ttc_index, const char* family_name) {
    skip_register_memory_font(bytes, static_cast<size_t>(length), ttc_index, family_name);
}

static float wasmMeasureSystemGlyph(uint32_t codepoint, float pixelSize, int weight) {
    return neovaldi_js_measure_system_glyph(codepoint, pixelSize, weight);
}

static bool wasmRasterizeSystemGlyph(uint32_t codepoint,
                                     float designSize,
                                     float pixelSize,
                                     int weight,
                                     float subpixelX,
                                     int* outW,
                                     int* outH,
                                     int* outBearingX,
                                     int* outBearingY,
                                     uint8_t** outAlpha,
                                     size_t* outAlphaLen) {
    int info[5] = {0, 0, 0, 0, 0};
    if (!neovaldi_js_rasterize_system_glyph(codepoint, designSize, pixelSize, weight, subpixelX, info)) {
        return false;
    }
    *outW = info[0];
    *outH = info[1];
    *outBearingX = info[2];
    *outBearingY = info[3];
    const uintptr_t ptr = static_cast<uintptr_t>(static_cast<uint32_t>(info[4]));
    *outAlpha = reinterpret_cast<uint8_t*>(ptr);
    *outAlphaLen = (info[0] > 0 && info[1] > 0) ? static_cast<size_t>(info[0]) * static_cast<size_t>(info[1]) : 0;
    return true;
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_register_web_system_font(const char* family_name, int is_text_font) {
    skip_set_web_system_font_callbacks(&wasmMeasureSystemGlyph, &wasmRasterizeSystemGlyph);
    skip_register_web_system_font(family_name && family_name[0] ? family_name : "PingFang SC", is_text_font != 0);
}

// Starts the engine on a screen of valdi_tsx_app, by its name in Showrooms.ts; null or empty is
// the gallery. Called again, it first tears the running engine down, in order.
EMSCRIPTEN_KEEPALIVE
int neovaldi_init(
    float width_pts, float height_pts, float scale_factor, int compact_mode, const char* screen) {
    g_host.reset();
    g_host = std::make_unique<WasmHost>();
    g_host->compact_mode = compact_mode;

    host::SurfaceMetrics metrics;
    metrics.widthPts = width_pts;
    metrics.heightPts = height_pts;
    metrics.density = scale_factor;
    g_host->session = host::EngineSession::create(
        std::make_shared<WasmPlatform>(),
        host::galleryRootSpec("NeoValdi · Zero-Skia Wasm + WebGPU", wantsCompact, screen != nullptr ? screen : ""),
        metrics);
    return g_host->session != nullptr ? 1 : 0;
}

// Mounts an arbitrary Valdi root component (e.g. "MyAppRoot@my_app/src/MyAppRoot")
// with a JSON viewModel payload and forwards `onEvent(type, value)` back to `Module.onWorkbenchEvent`.
EMSCRIPTEN_KEEPALIVE
int neovaldi_init_root(float width_pts,
                       float height_pts,
                       float scale_factor,
                       const char* root_component_path,
                       const char* initial_root_json) {
    g_host.reset();
    g_host = std::make_unique<WasmHost>();
    g_host->root_json = std::make_shared<std::string>(initial_root_json != nullptr ? initial_root_json : "{}");

    host::SurfaceMetrics metrics;
    metrics.widthPts = width_pts;
    metrics.heightPts = height_pts;
    metrics.density = scale_factor;

    auto rootJsonPtr = g_host->root_json;
    auto toPlainString = [](const Valdi::Value& v) -> std::string {
        if (v.isString()) return v.toStringBox().slowToString();
        if (v.isNullOrUndefined()) return "";
        return v.toString();
    };
    auto onEventFn = Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
        [toPlainString](const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
            std::string type = callContext.getParametersSize() > 0 ? toPlainString(callContext.getParameter(0)) : "";
            std::string val = callContext.getParametersSize() > 1 ? toPlainString(callContext.getParameter(1)) : "";
            neovaldi_js_on_workbench_event(type.c_str(), val.c_str());
            return Valdi::Value::undefined();
        });
    auto onCommandFn = Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
        [toPlainString](const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
            std::string val = callContext.getParametersSize() > 0 ? toPlainString(callContext.getParameter(0)) : "";
            neovaldi_js_on_workbench_event("command", val.c_str());
            return Valdi::Value::undefined();
        });

    struct CachedRootVm {
        std::string lastJson;
        bool hasLastJson = false;
        Valdi::Ref<Valdi::ValueMap> parsedMap;
        host::SafeArea lastSafeArea{};
        float lastKeyboardInset = -1.0f;
        float lastEditingFieldBottom = -1.0f;
        Valdi::Shared<Valdi::ValueConvertible> cachedVm;
    };
    auto vmCache = std::make_shared<CachedRootVm>();
    const double initialWidthPts = static_cast<double>(metrics.widthPts);
    const double initialHeightPts = static_cast<double>(metrics.heightPts);

    host::RootSpec spec{
        Valdi::StringCache::getGlobal().makeString(std::string_view(root_component_path != nullptr ? root_component_path : "")),
        [rootJsonPtr, vmCache, initialWidthPts, initialHeightPts, onEventFn, onCommandFn](const host::SurfaceMetrics& m) -> Valdi::Shared<Valdi::ValueConvertible> {
            struct VM : public Valdi::ValueConvertible {
                Valdi::Value value;
                explicit VM(Valdi::Value v) : value(std::move(v)) {}
                Valdi::Value toValue() override { return value; }
            };
            const std::string& curJson = rootJsonPtr ? *rootJsonPtr : vmCache->lastJson;
            const bool jsonChanged = !vmCache->hasLastJson || curJson != vmCache->lastJson;
            const bool insetsChanged =
                m.safeArea.top != vmCache->lastSafeArea.top ||
                m.safeArea.right != vmCache->lastSafeArea.right ||
                m.safeArea.bottom != vmCache->lastSafeArea.bottom ||
                m.safeArea.left != vmCache->lastSafeArea.left ||
                m.keyboardInset != vmCache->lastKeyboardInset ||
                m.editingFieldBottom != vmCache->lastEditingFieldBottom;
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
                (*map)[STRING_LITERAL("platform")] = Valdi::Value(STRING_LITERAL("web"));
            }
            if (map->find(STRING_LITERAL("initialViewportWidth")) == map->end()) {
                (*map)[STRING_LITERAL("initialViewportWidth")] = Valdi::Value(initialWidthPts);
            }
            if (map->find(STRING_LITERAL("viewportHeight")) == map->end()) {
                (*map)[STRING_LITERAL("viewportHeight")] = Valdi::Value(initialHeightPts);
            }
            if (m.safeArea.top > 0.0f) (*map)[STRING_LITERAL("safeAreaTop")] = Valdi::Value(static_cast<double>(m.safeArea.top));
            if (m.safeArea.right > 0.0f) (*map)[STRING_LITERAL("safeAreaRight")] = Valdi::Value(static_cast<double>(m.safeArea.right));
            if (m.safeArea.bottom > 0.0f) (*map)[STRING_LITERAL("safeAreaBottom")] = Valdi::Value(static_cast<double>(m.safeArea.bottom));
            if (m.safeArea.left > 0.0f) (*map)[STRING_LITERAL("safeAreaLeft")] = Valdi::Value(static_cast<double>(m.safeArea.left));
            if (m.keyboardInset > 0.0f) {
                (*map)[STRING_LITERAL("keyboardInset")] = Valdi::Value(static_cast<double>(m.keyboardInset));
                (*map)[STRING_LITERAL("keyboardVisible")] = Valdi::Value(true);
            }
            (*map)[STRING_LITERAL("editingFieldBottom")] = Valdi::Value(static_cast<double>(m.editingFieldBottom));
            (*map)[STRING_LITERAL("onEvent")] = Valdi::Value(onEventFn);
            (*map)[STRING_LITERAL("onCommand")] = Valdi::Value(onCommandFn);
            vmCache->lastSafeArea = m.safeArea;
            vmCache->lastKeyboardInset = m.keyboardInset;
            vmCache->lastEditingFieldBottom = m.editingFieldBottom;
            vmCache->cachedVm = Valdi::makeShared<VM>(Valdi::Value(map));
            return vmCache->cachedVm;
        },
    };

    g_host->session = host::EngineSession::create(std::make_shared<WasmPlatform>(), std::move(spec), metrics);
    return g_host->session != nullptr ? 1 : 0;
}

// Starts a session without a component: the app builds the element tree with
// neovaldi_native_submit, and Module.nativeApp.event(element, name, argumentsJson) is told of events.
EMSCRIPTEN_KEEPALIVE
int neovaldi_init_native(float width_pts, float height_pts, float scale_factor) {
    g_host.reset();
    g_host = std::make_unique<WasmHost>();
    host::SurfaceMetrics metrics;
    metrics.widthPts = width_pts;
    metrics.heightPts = height_pts;
    metrics.density = scale_factor;
    g_host->session = host::EngineSession::create(
        std::make_shared<WasmPlatform>(),
        host::RootSpec::native([](uint32_t element, std::string_view name, std::string_view arguments) {
            neovaldi_js_native_event(element,
                                     name.data(),
                                     static_cast<int>(name.size()),
                                     arguments.data(),
                                     static_cast<int>(arguments.size()));
        }),
        metrics);
    return g_host->session != nullptr ? 1 : 0;
}

// Applies a batch of edits. Returns 0 for a malformed one, which changes nothing.
EMSCRIPTEN_KEEPALIVE
int neovaldi_native_submit(const uint8_t* edits, int size) {
    auto* s = disturb();
    return s != nullptr && s->submitNativeEdits(edits, static_cast<size_t>(size)) ? 1 : 0;
}

// Writes the width, height and first baseline of a text, in points, to `out_size`. A negative
// `max_width_pts` is no bound.
EMSCRIPTEN_KEEPALIVE
void neovaldi_native_measure_text(const char* text,
                                  int text_size,
                                  const char* font,
                                  int font_size,
                                  float max_width_pts,
                                  int max_lines,
                                  float letter_spacing_pts,
                                  float* out_size) {
    host::EngineSession::TextSize size;
    if (auto* s = session()) {
        size = s->measureText({text, static_cast<size_t>(text_size)},
                              {font, static_cast<size_t>(font_size)},
                              max_width_pts < 0.0f ? std::numeric_limits<float>::infinity() : max_width_pts,
                              max_lines,
                              letter_spacing_pts);
    }
    out_size[0] = size.widthPts;
    out_size[1] = size.heightPts;
    out_size[2] = size.baselinePts;
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_root_json(const char* root_json) {
    auto* s = disturb();
    if (!s || !g_host->root_json) return;
    *g_host->root_json = root_json != nullptr ? root_json : "{}";
    s->apply(s->metrics());
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_viewport(float width_pts, float height_pts, float scale_factor, int compact_mode) {
    auto* s = disturb();
    if (!s) return;
    g_host->compact_mode = compact_mode;
    auto metrics = s->metrics();
    metrics.widthPts = width_pts;
    metrics.heightPts = height_pts;
    metrics.density = scale_factor;
    s->apply(metrics);
}

// How many pixels are drawn for one of the screen, in each direction.
EMSCRIPTEN_KEEPALIVE
void neovaldi_set_pixels_per_screen_pixel(float pixels) {
    auto* s = disturb();
    if (!s) return;
    auto metrics = s->metrics();
    metrics.pixelsPerScreenPixel = pixels;
    s->apply(metrics);
}

// What the page's input holds now. An empty composing range means nothing is being composed.
EMSCRIPTEN_KEEPALIVE
void neovaldi_text_input_update(
    const char* utf8_text, int selection_start, int selection_end, int composing_start, int composing_end) {
    auto* s = disturb();
    if (!s || utf8_text == nullptr) return;
    s->textInputUpdate(
        std::string_view(utf8_text), {selection_start, selection_end}, {composing_start, composing_end});
}

// Writes the focused field's frame in points to `out_xywh`, and returns whether a field is focused.
EMSCRIPTEN_KEEPALIVE
int neovaldi_text_input_frame(float* out_xywh) {
    auto* s = session();
    if (!s || out_xywh == nullptr) return 0;
    const auto frame = s->textInputFieldFrame();
    if (frame.isEmpty()) return 0;
    out_xywh[0] = frame.left;
    out_xywh[1] = frame.top;
    out_xywh[2] = frame.width();
    out_xywh[3] = frame.height();
    return 1;
}

// The text offset of the focused field nearest to a point of the page.
EMSCRIPTEN_KEEPALIVE
int neovaldi_text_input_offset_at(float x, float y) {
    auto* s = session();
    return s ? s->textInputOffsetAt(x, y) : 0;
}

// Where the caret goes from `offset` by the lines the focused field shows. `motion` is a
// snap::drawing::TextCaretMotion.
EMSCRIPTEN_KEEPALIVE
int neovaldi_text_input_offset_after(int offset, int motion) {
    auto* s = session();
    return s ? s->textInputOffsetAfter(offset, static_cast<snap::drawing::TextCaretMotion>(motion)) : offset;
}

// Scrolls the text of the focused field. Returns whether it moved.
EMSCRIPTEN_KEEPALIVE
int neovaldi_text_input_scroll(float delta_x, float delta_y) {
    auto* s = disturb();
    return s && s->textInputScroll(delta_x, delta_y) ? 1 : 0;
}

// The return key. Returns whether the page's control is to add a newline, and report it, itself.
EMSCRIPTEN_KEEPALIVE
int neovaldi_text_input_commit() {
    auto* s = disturb();
    return s && s->textInputCommit() ? 1 : 0;
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_text_input_cancel() {
    if (auto* s = disturb()) s->textInputCancel();
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_safe_area(float top_pts, float right_pts, float bottom_pts, float left_pts) {
    auto* s = disturb();
    if (!s) return;
    auto metrics = s->metrics();
    metrics.safeArea = {top_pts, right_pts, bottom_pts, left_pts};
    s->apply(metrics);
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_reduced_motion(int reduced) {
    if (auto* s = disturb()) s->setReducedMotion(reduced != 0);
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_dark_mode(int dark) {
    if (auto* s = disturb()) s->setDarkMode(dark != 0);
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_set_keyboard_inset(float bottom_pts) {
    if (auto* s = disturb()) s->setKeyboardInset(bottom_pts);
}

// `action` is 0 down, 1 up, 2 move, 3 cancel; 99 for a pointer that hovers at the point with no
// button down, which is not a touch (a mouse or a pen: never a finger); 98 when that pointer has
// left the page.
EMSCRIPTEN_KEEPALIVE
void neovaldi_pointer_event(int action, float pt_x, float pt_y, double event_time_ms) {
    auto* s = disturb();
    if (!s) return;
    switch (action) {
        case 0:
            s->pointer(host::PointerAction::Down, pt_x, pt_y, event_time_ms);
            break;
        case 1:
            s->pointer(host::PointerAction::Up, pt_x, pt_y, event_time_ms);
            break;
        case 2:
            s->pointer(host::PointerAction::Move, pt_x, pt_y, event_time_ms);
            break;
        case 3:
            s->pointer(host::PointerAction::Cancel, pt_x, pt_y, event_time_ms);
            break;
        case 98:
            s->pointerLeft();
            break;
        case 99:
            s->pointerHover(pt_x, pt_y);
            break;
        default:
            break;
    }
}

// How the device is held: see EngineSession::gravity.
EMSCRIPTEN_KEEPALIVE
void neovaldi_gravity(float x, float y, float z) {
    if (auto* s = disturb()) s->gravity(x, y, z);
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_gravity_stopped() {
    if (auto* s = disturb()) s->gravityStopped();
}

EMSCRIPTEN_KEEPALIVE
uint32_t neovaldi_wants_gravity() {
    auto* s = session();
    return s ? static_cast<uint32_t>(s->wantsGravity()) : 0;
}

// A key went down. `key` is a host::Key; `modifiers` is 1 for Shift, 2 for Control, Alt or the
// command key. Returns whether the engine acted on it, in which case the page keeps the browser
// from acting on it too.
EMSCRIPTEN_KEEPALIVE
int neovaldi_key_event(int key, int modifiers, int character) {
    auto* s = disturb();
    if (!s || key < 0 || key > static_cast<int>(host::Key::Text)) return 0;
    host::KeyEvent event;
    event.key = static_cast<host::Key>(key);
    event.shift = (modifiers & 1) != 0;
    event.modified = (modifiers & 2) != 0;
    event.character = static_cast<char32_t>(character);
    return s->key(event) ? 1 : 0;
}

// Whether the page mirrors the accessibility tree. Off, the engine does not keep one.
EMSCRIPTEN_KEEPALIVE
void neovaldi_set_accessibility_observed(int observed) {
    if (auto* s = disturb()) s->setAccessibilityObserved(observed != 0);
}

// Changes exactly when the tree does: the page compares it each frame and reads the tree again
// only when it differs.
EMSCRIPTEN_KEEPALIVE
uint32_t neovaldi_accessibility_revision() {
    auto* s = session();
    return s ? s->accessibilityRevision() : 0;
}

// The tree as a JSON string; see writeAccessibilityJson. Valid until the next call.
EMSCRIPTEN_KEEPALIVE
const char* neovaldi_accessibility_json() {
    auto* s = session();
    if (!s) return "[]";
    if (!g_host->accessibility_json_written || g_host->accessibility_json_revision != s->accessibilityRevision()) {
        writeAccessibilityJson(s->accessibility(), g_host->accessibility_json);
        g_host->accessibility_json_revision = s->accessibilityRevision();
        g_host->accessibility_json_written = true;
    }
    return g_host->accessibility_json.c_str();
}

// An element of the page's mirror took the browser's focus, or was activated there: the same
// focus and the same press a key gives.
EMSCRIPTEN_KEEPALIVE
void neovaldi_accessibility_focus(int node_id, int show_indicator) {
    if (auto* s = disturb()) s->accessibilityFocus(node_id, show_indicator != 0);
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_accessibility_activate(int node_id) {
    if (auto* s = disturb()) s->accessibilityActivate(node_id);
}

// The element that has focus, or -1.
EMSCRIPTEN_KEEPALIVE
int neovaldi_focused_node() {
    auto* s = session();
    return s ? s->focusedNode() : -1;
}

// The answers to Module.httpRequest and Module.decodeImage. What is pointed to stays the page's.
EMSCRIPTEN_KEEPALIVE
void neovaldi_http_response(int id, int status, const char* headers, const uint8_t* body, int body_size) {
    neovaldi_js_request_frame();
    auto completion = g_http_requests.take(id);
    if (completion == nullptr) return;
    auto map = Valdi::makeShared<Valdi::ValueMap>();
    std::string_view lines(headers);
    while (!lines.empty()) {
        const auto line = lines.substr(0, lines.find('\n'));
        lines.remove_prefix(std::min(lines.size(), line.size() + 1));
        const auto colon = line.find(": ");
        if (colon == std::string_view::npos) continue;
        auto& strings = Valdi::StringCache::getGlobal();
        (*map)[strings.makeString(line.substr(0, colon))] = Valdi::Value(strings.makeString(line.substr(colon + 2)));
    }
    auto bytes = Valdi::makeShared<Valdi::Bytes>();
    bytes->assignData(body, static_cast<size_t>(body_size));
    completion->onComplete(snap::valdi_core::HTTPResponse(status, Valdi::Value(map), Valdi::BytesView(bytes)));
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_http_failure(int id, const char* message) {
    neovaldi_js_request_frame();
    if (auto completion = g_http_requests.take(id)) completion->onFail(message);
}

// Null pixels for an image the browser cannot decode.
EMSCRIPTEN_KEEPALIVE
void neovaldi_image_decoded(int id, int width, int height, const uint8_t* rgba) {
    neovaldi_js_request_frame();
    auto completion = g_image_decodes.take(id);
    if (!completion) return;
    if (rgba == nullptr) {
        completion(Valdi::Error("The browser cannot decode this image"));
        return;
    }
    host::IHostPlatform::DecodedImage image;
    image.width = static_cast<uint32_t>(width);
    image.height = static_cast<uint32_t>(height);
    image.rgba.assign(rgba, rgba + static_cast<size_t>(width) * static_cast<size_t>(height) * 4u);
    completion(std::move(image));
}

// The image the person chose for request `id`, as a URL; an empty one when they chose none.
EMSCRIPTEN_KEEPALIVE
void neovaldi_image_picked(int id, const char* url) {
    neovaldi_js_request_frame();
    if (auto completion = g_image_picks.take(id)) completion(Valdi::StringCache::getGlobal().makeString(std::string_view(url)));
}

// `action` is 0 when the finger with this index came down beside the one that was, 1 when it is
// about to lift, 2 when one of the two moved. The first and the last finger go by neovaldi_pointer_event.
EMSCRIPTEN_KEEPALIVE
void neovaldi_pointer_pair_event(int action, float x0, float y0, float x1, float y1, int index, double event_time_ms) {
    if (action < 0 || action > 2 || index < 0 || index > 1) return;
    if (auto* s = disturb()) {
        s->pointerPair(static_cast<host::EngineSession::PairAction>(action),
                       {x0, y0, x1, y1},
                       static_cast<size_t>(index),
                       event_time_ms);
    }
}

// The page drew another picture into a texture of its own that an ExternalTextureView may show.
EMSCRIPTEN_KEEPALIVE
void neovaldi_external_picture_changed() {
    if (auto* s = disturb()) s->externalPictureChanged();
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_wheel_event(float pt_x, float pt_y, float dx_pts, float dy_pts, double event_time_ms) {
    if (auto* s = disturb()) s->wheel(pt_x, pt_y, dx_pts, dy_pts, event_time_ms);
}

// Steps the engine and returns whether the page has a new scene to present. The layer tree times
// its animations and the motion of its glass from the clock, so the page's frame interval is
// not used.
EMSCRIPTEN_KEEPALIVE
int neovaldi_step_frame(float /*dt_sec*/) {
    auto* s = session();
    if (!s) return 0;
    const auto frame = s->stepAndBuild();
    if (!frame.changed) return 0;
    g_host->syncHeader(*frame.scene, *frame.atlas, frame.buildMs);
    return 1;
}

// How long, in milliseconds, the page may leave the engine alone after a step: 0 for a step in the
// next frame, negative when there is nothing to wait for but what happens to it, and the engine
// asks for that frame itself (Module.requestFrame).
EMSCRIPTEN_KEEPALIVE
double neovaldi_next_step_delay() {
    auto* s = session();
    if (!s) return -1.0;
    if (s->needsFrame()) return 0.0;
#ifdef __EMSCRIPTEN__
    if (const auto due = Valdi::ThreadedDispatchQueue::wasmNextTaskTime()) {
        const std::chrono::duration<double, std::milli> wait = *due - std::chrono::steady_clock::now();
        return std::max(0.0, wait.count());
    }
#endif
    return -1.0;
}

EMSCRIPTEN_KEEPALIVE
uintptr_t neovaldi_get_header_ptr() {
    return g_host != nullptr ? reinterpret_cast<uintptr_t>(&g_host->header) : 0;
}

// Forgets what the page was last given, for a page whose GPU resources are gone (a lost
// device): the next neovaldi_step_frame presents the scene again, and both atlases are handed
// over whole.
EMSCRIPTEN_KEEPALIVE
void neovaldi_invalidate_presentation() {
    if (auto* s = disturb()) s->invalidatePresentation();
}

// Whether the page keeps the Content and Composite targets between frames
// (FramePlanInputs::retained_layers), so that a plan redraws only what changed. On unless the
// page says otherwise (`?retain=0`); the same build runs both ways, and a page may change it
// between any two frames. It outlives neovaldi_init: it says what the page does, not the engine.
EMSCRIPTEN_KEEPALIVE
void neovaldi_set_retained_layers(int on) {
    g_retained_layers = on != 0;
}

// Plans the frame of the scene the header describes and points the header at the steps. The page
// calls this when it is about to render that scene, once per render, and executes every step:
// the planner counts on what the steps leave in the page's GPU resources. `lost_resources` is
// the kFrameLost* bits of what the page no longer holds from the frames before.
EMSCRIPTEN_KEEPALIVE
void neovaldi_plan_frame(uint32_t lost_resources) {
    auto* s = session();
    if (!s) return;
    valdi_glass::FramePlanInputs inputs;
    inputs.lost = lost_resources;
    inputs.retained_layers = g_retained_layers;
    const auto& steps = s->planFrame(inputs);
    g_host->header.plan_ptr = reinterpret_cast<uintptr_t>(steps.data());
    g_host->header.plan_count = static_cast<uint32_t>(steps.size());
}

EMSCRIPTEN_KEEPALIVE
void neovaldi_clear_atlas_dirty() {
    auto* s = session();
    if (!s) return;
    s->atlas().clear_dirty();
    s->atlas().clear_color_dirty();
    g_host->header.atlas_dirty_y0 = g_host->header.atlas_dirty_y1 = 0;
    g_host->header.color_atlas_dirty_y0 = g_host->header.color_atlas_dirty_y1 = 0;
    for (auto& t : g_host->exported_image_textures) t.pixels_ptr = 0;
}

} // extern "C"
