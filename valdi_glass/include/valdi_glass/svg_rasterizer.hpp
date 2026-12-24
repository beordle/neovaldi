#pragma once

#include <cstddef>
#include <cstdint>
#include <string_view>
#include <utility>
#include <vector>

namespace valdi_glass::svg {

// Returns true if the byte buffer begins with an SVG or XML document header.
bool is_svg(std::string_view data);

// Parses the intrinsic (width, height) from the root <svg> element.
// Returns {0, 0} if explicit width/height attributes are absent (viewBox-only).
// Returns {-1, -1} if the document is not a valid <svg> root.
std::pair<int, int> get_size(std::string_view data);

// Rasterizes an SVG document into straight (unpremultiplied) RGBA8888 pixels.
// If preferred_width / preferred_height are > 0, scales to fit while preserving
// aspect ratio (unless preserveAspectRatio="none" is set on <svg>).
// On success, populates out_rgba (out_width * out_height * 4 bytes) and returns true.
bool rasterize(std::string_view data,
               int preferred_width,
               int preferred_height,
               int& out_width,
               int& out_height,
               std::vector<uint8_t>& out_rgba);

} // namespace valdi_glass::svg
