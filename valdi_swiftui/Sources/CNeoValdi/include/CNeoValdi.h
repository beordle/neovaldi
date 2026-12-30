#pragma once

#include <stdint.h>

// The engine as a Swift app calls it. On the web the page supplies these to the app's module
// (valdi_glass/web/page_native_app.mjs); elsewhere the engine's library has them.
#if defined(__wasm__)
#define NEOVALDI_IMPORT(name) __attribute__((import_module("neovaldi"), import_name(name)))
#else
#define NEOVALDI_IMPORT(name)
#endif

NEOVALDI_IMPORT("submit")
void neovaldi_app_submit(const uint8_t* edits, int32_t size);

/// Writes width, height and first baseline to `out_size`. A negative `max_width` is no bound.
NEOVALDI_IMPORT("measure_text")
void neovaldi_app_measure_text(const char* text,
                               int32_t text_size,
                               const char* font,
                               int32_t font_size,
                               float max_width,
                               int32_t max_lines,
                               float letter_spacing,
                               float* out_size);

/// Asks for `swiftui_update` before the next frame.
NEOVALDI_IMPORT("request_update")
void neovaldi_app_request_update(void);

/// Shows a page outside the app.
NEOVALDI_IMPORT("open_url")
void neovaldi_app_open_url(const char* url, int32_t size);

/// The text field that is typed in is for this, by a name that HTML has for it (`autocomplete`).
NEOVALDI_IMPORT("describe_field")
void neovaldi_app_describe_field(const char* purpose, int32_t size);

/// Has the user type no more, wherever that was.
NEOVALDI_IMPORT("end_editing")
void neovaldi_app_end_editing(void);

/// Has the device vibrate, be still, vibrate and so on, for so many milliseconds each, if it can.
NEOVALDI_IMPORT("vibrate")
void neovaldi_app_vibrate(const int32_t* milliseconds, int32_t count);

/// Puts a text on the clipboard. The host calls `swiftui_clipboard_was_left` when something else may be there.
NEOVALDI_IMPORT("copy")
void neovaldi_app_copy(const char* text, int32_t size);

/// Has a function of one of the page's services ("camera.open") do something, as `HostServices` has it. `values` is a JSON object, and
/// `content` whatever bytes belong to it. The answers come with `swiftui_service_answer`; for the call 0 there are none.
NEOVALDI_IMPORT("call_service")
void neovaldi_app_call_service(int32_t call,
                               const char* function,
                               int32_t function_size,
                               const void* values,
                               int32_t values_size,
                               const void* content,
                               int32_t content_size);

/// Nobody waits for the call any more.
NEOVALDI_IMPORT("cancel_service")
void neovaldi_app_cancel_service(int32_t call);

/// What a screen reader is told of an element beside the engine's own tree, as JSON (`SpokenDetails.json`); empty for nothing.
NEOVALDI_IMPORT("describe")
void neovaldi_app_describe(uint32_t element, const char* details, int32_t size);

// Meshes, as valdi_swiftui's `_MeshRenderer` has them.

/// Whether there is something that draws them.
NEOVALDI_IMPORT("draws_meshes")
int32_t neovaldi_app_draws_meshes(void);

NEOVALDI_IMPORT("set_program")
void neovaldi_app_set_program(uint32_t id, const char* source, int32_t size);

NEOVALDI_IMPORT("set_mesh")
void neovaldi_app_set_mesh(
    uint32_t id, const void* corners, int32_t corners_size, const void* indices, int32_t indices_size);

/// A picture's content is, by `kind`: 0 a JSON object of drawing steps (CGImage._source), 1 an image file, 2 none,
/// and `size` is the number of a picture that the host holds, 3 the path of an image file.
NEOVALDI_IMPORT("set_picture")
void neovaldi_app_set_picture(uint32_t id, int32_t kind, const void* content, int32_t size);

/// Makes the picture `id`, for an ExternalTextureView, one with this content and so many pixels; 0 for those that it has.
/// `smoothing` says how they become others: 0 not at all, 1 low, 2 medium, 3 high.
NEOVALDI_IMPORT("show_picture")
void neovaldi_app_show_picture(
    uint32_t id, int32_t kind, const void* content, int32_t size, int32_t width, int32_t height, int32_t smoothing);

NEOVALDI_IMPORT("drop")
void neovaldi_app_drop(uint32_t id);

/// A draw is six numbers: program, mesh, picture, first index, number of indices, options.
NEOVALDI_IMPORT("draw_meshes")
void neovaldi_app_draw_meshes(uint32_t id,
                              float width,
                              float height,
                              const float* background,
                              const int32_t* draws,
                              int32_t count,
                              const void* uniforms,
                              int32_t uniforms_size);
