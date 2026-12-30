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

/// Lets the user choose files with one of the extensions (".a,.b"; none for any). They come with `swiftui_files_chosen`.
NEOVALDI_IMPORT("choose_files")
void neovaldi_app_choose_files(int32_t request, const char* extensions, int32_t size, int32_t allows_multiple);

/// Gives the user a file of the app's: to share it, or to keep.
NEOVALDI_IMPORT("hand_over_file")
void neovaldi_app_hand_over_file(const char* path, int32_t size, int32_t shares);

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

// Videos, as valdi_swiftui's `_VideoDecoder` has them. The pictures come with `swiftui_video_picture`.

NEOVALDI_IMPORT("start_video")
void neovaldi_app_start_video(
    int32_t decoder, const char* codec, int32_t codec_size, const void* description, int32_t description_size);

NEOVALDI_IMPORT("decode_video")
void neovaldi_app_decode_video(int32_t decoder, const void* picture, int32_t size, int32_t is_key);

NEOVALDI_IMPORT("stop_video")
void neovaldi_app_stop_video(int32_t decoder);

/// Nothing in the app refers to a picture that the host holds any more.
NEOVALDI_IMPORT("release_picture")
void neovaldi_app_release_picture(uint32_t picture);
