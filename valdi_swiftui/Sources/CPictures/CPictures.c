#include "CPictures.h"

#include <stdlib.h>

#define STB_IMAGE_IMPLEMENTATION
#define STB_IMAGE_STATIC
#define STBI_ONLY_JPEG
#define STBI_ONLY_PNG
#define STBI_ONLY_GIF
#define STBI_NO_STDIO
#define STBI_NO_LINEAR
#define STBI_NO_FAILURE_STRINGS
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-function"
#include "stb_image.h"
#pragma clang diagnostic pop

uint8_t* pictures_decode(const uint8_t* file, int32_t size, int32_t* width, int32_t* height) {
    int w = 0, h = 0, channels = 0;
    uint8_t* pixels = stbi_load_from_memory(file, size, &w, &h, &channels, 4);
    *width = w;
    *height = h;
    return pixels;
}

uint8_t* pictures_inflate(const uint8_t* data, int32_t size, int32_t* inflated_size) {
    int length = 0;
    uint8_t* content = (uint8_t*)stbi_zlib_decode_malloc((const char*)data, size, &length);
    *inflated_size = length;
    return content;
}

void pictures_free(uint8_t* content) { free(content); }
