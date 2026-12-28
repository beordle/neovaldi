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

/// Lets the user choose files with one of the extensions (".a,.b"; none for any). They come with `swiftui_files_chosen`.
NEOVALDI_IMPORT("choose_files")
void neovaldi_app_choose_files(int32_t request, const char* extensions, int32_t size, int32_t allows_multiple);

/// Gives the user a file of the app's: to share it, or to keep.
NEOVALDI_IMPORT("hand_over_file")
void neovaldi_app_hand_over_file(const char* path, int32_t size, int32_t shares);
