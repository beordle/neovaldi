#include "valdi_glass/text_atlas.hpp"

// The hosts that link this one lay text out themselves (HarfBuzz) and hand the atlas glyphs their
// own FreeType rasterised (TextAtlas::insert_r8_glyph): there is no platform text system to ask.
namespace valdi_glass {

void TextAtlas::draw_text(GlassScene&, const std::string&, Rect, const TextStyle&, float, uint32_t) {}
void TextAtlas::draw_svg_icon(GlassScene&, const std::string&, Rect, Vec4, float, uint32_t) {}

} // namespace valdi_glass
