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
NEOVALDI_ABSENT void neovaldi_app_choose_files(int32_t request, const char* extensions, int32_t size, int32_t allows_multiple) {
    (void)request, (void)extensions, (void)size, (void)allows_multiple;
    abort();
}
NEOVALDI_ABSENT void neovaldi_app_hand_over_file(const char* path, int32_t size, int32_t shares) {
    (void)path, (void)size, (void)shares;
    abort();
}
#endif
