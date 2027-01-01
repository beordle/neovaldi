#pragma once

#include <stdint.h>

// Pictures out of their files while the caller waits, which no browser does for a page. What only has to be shown is decoded by the page.

/// The pixels of a JPEG, PNG or GIF (its first picture): eight bits each of red, green, blue and opacity. Null if it is none, or broken.
/// They are given back with `pictures_free`.
uint8_t* pictures_decode(const uint8_t* file, int32_t size, int32_t* width, int32_t* height);

/// What zlib made smaller; null if that is not what it is.
uint8_t* pictures_inflate(const uint8_t* data, int32_t size, int32_t* inflated_size);

void pictures_free(uint8_t* content);
