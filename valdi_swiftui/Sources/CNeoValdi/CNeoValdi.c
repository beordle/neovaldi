#include "CNeoValdi.h"

#if !defined(__wasm__)
#include <stdlib.h>

// The engine's library has the real ones. These let a build without it, such as the tests', link.
#define NEOVALDI_ABSENT __attribute__((weak))

NEOVALDI_ABSENT void neovaldi_app_submit(const uint8_t* edits, int32_t size) {
    (void)edits, (void)size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_measure_text(const char* text, int32_t text_size, const char* font, int32_t font_size,
                                               float max_width, int32_t max_lines, float letter_spacing, float* out_size) {
    (void)text, (void)text_size, (void)font, (void)font_size, (void)max_width, (void)max_lines, (void)letter_spacing, (void)out_size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_request_update(void) { abort(); }
NEOVALDI_ABSENT void neovaldi_app_open_url(const char* url, int32_t size) {
    (void)url, (void)size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_describe_field(const char* purpose, int32_t size) {
    (void)purpose, (void)size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_end_editing(void) { abort(); }
NEOVALDI_ABSENT void neovaldi_app_vibrate(const int32_t* milliseconds, int32_t count) {
    (void)milliseconds, (void)count;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_copy(const char* text, int32_t size) {
    (void)text, (void)size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_describe(uint32_t element, const char* details, int32_t size) {
    (void)element, (void)details, (void)size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_call_service(int32_t call, const char* function, int32_t function_size, const void* values, int32_t values_size,
                                               const void* content, int32_t content_size) {
    (void)call, (void)function, (void)function_size, (void)values, (void)values_size, (void)content, (void)content_size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_cancel_service(int32_t call) {
    (void)call;
    abort();
}
// Without an engine there is nothing that draws meshes, so the others are not called.
NEOVALDI_ABSENT int32_t neovaldi_app_draws_meshes(void) { return 0; }
NEOVALDI_ABSENT void neovaldi_app_set_program(uint32_t id, const char* source, int32_t size) {
    (void)id, (void)source, (void)size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_set_mesh(uint32_t id, const void* corners, int32_t corners_size, const void* indices, int32_t indices_size) {
    (void)id, (void)corners, (void)corners_size, (void)indices, (void)indices_size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_set_picture(uint32_t id, int32_t kind, const void* content, int32_t size) {
    (void)id, (void)kind, (void)content, (void)size;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_show_picture(uint32_t id, int32_t kind, const void* content, int32_t size, int32_t width, int32_t height, int32_t smoothing) {
    (void)id, (void)kind, (void)content, (void)size, (void)width, (void)height, (void)smoothing;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_drop(uint32_t id) {
    (void)id;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_draw_meshes(uint32_t id, float width, float height, const float* background, const int32_t* draws,
                                              int32_t count, const void* uniforms, int32_t uniforms_size) {
    (void)id, (void)width, (void)height, (void)background, (void)draws, (void)count, (void)uniforms, (void)uniforms_size;
    abort();
}
#endif
