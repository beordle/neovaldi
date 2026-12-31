//
//  TextLayer.hpp
//  valdi-skia
//
//  Created by Simon Corsin on 6/28/20.
//

#pragma once

#include "snap_drawing/cpp/Layers/Layer.hpp"
#include "snap_drawing/cpp/Text/AttributedText.hpp"
#include "snap_drawing/cpp/Text/Font.hpp"
#include "snap_drawing/cpp/Text/TextCaretMap.hpp"
#include "snap_drawing/cpp/Text/TextLayout.hpp"

#include "valdi_core/cpp/Utils/PlatformResult.hpp"

#include <vector>

namespace snap::drawing {

class FontManager;
class ValdiAnimator;
class AttributedTextOnTapGestureRecognizer;

struct TextShadow {
    Color color;
    Scalar radius;
    float opacity;
    Scalar offsetX;
    Scalar offsetY;

    constexpr TextShadow() : color(Color()), radius(0), opacity(0), offsetX(0), offsetY(0) {};
    constexpr TextShadow(Color color, Scalar radius, float opacity, Scalar offsetX, Scalar offsetY)
        : color(color), radius(radius), opacity(opacity), offsetX(offsetX), offsetY(offsetY) {}

    bool operator==(const TextShadow& other) const {
        return this->color == other.color && this->radius == other.radius && this->opacity == other.opacity &&
               this->offsetX == other.offsetX && this->offsetY == other.offsetY;
    }
};

enum TextVerticalAlignment { TextVerticalAlignmentTop, TextVerticalAlignmentCenter, TextVerticalAlignmentBottom };

/** What laying out text that can be edited asks for, beyond how the text looks. */
struct TextEditingLayoutOptions {
    LineBreakStrategy lineBreakStrategy = LineBreakStrategy::ByWordOrCharacter;
    bool includeCaretMap = false;
};

class TextLayer : public Layer {
public:
    explicit TextLayer(const Ref<Resources>& resources);
    ~TextLayer() override;

    Size sizeThatFits(Size maxSize) override;

    void setText(const Valdi::StringBox& text);
    const Valdi::StringBox& getText() const;

    void setAttributedText(const Valdi::Ref<AttributedText>& attributedText);
    const Valdi::Ref<AttributedText>& getAttributedText() const;

    void setTextColor(Color textColor);
    Color getTextColor() const;

    void setTextAlign(TextAlign textAlign);
    TextAlign getTextAlign() const;

    void setTextVerticalAlignment(TextVerticalAlignment textVerticalAlignment);
    TextVerticalAlignment getTextVerticalAlignment() const;

    void setTextDecoration(TextDecoration textDecoration);
    TextDecoration getTextDecoration() const;

    void setCustomUnderlineStyle(std::optional<TextCustomUnderlineStyle> customUnderlineStyle);
    const std::optional<TextCustomUnderlineStyle>& getCustomUnderlineStyle() const;

    void setTextShadow(Color color, Scalar radius, float opacity, Scalar offsetX, Scalar offsetY);
    void resetTextShadow();
    TextShadow getTextShadow() const;

    void setAdjustsFontSizeToFitWidth(bool adjustsFontSizeToFitWidth);
    bool getAdjustsFontSizeToFitWidth() const;

    void setMinimumScaleFactor(double minimumScaleFactor);
    double getMinimumScaleFactor() const;

    void setLineHeight(Scalar lineHeight);
    Scalar getLineHeight() const;

    void setLineHeightAbsolute(Scalar lineHeightAbsolute);
    void resetLineHeightAbsolute();

    void setLetterSpacing(Scalar letterSpacing);
    Scalar getLetterSpacing() const;

    void setTextFont(const Valdi::Ref<Font>& font);
    const Valdi::Ref<Font>& getTextFont() const;

    void setNumberOfLines(int numberOfLines);
    int getNumberOfLines() const;

    void setTextOverflow(TextOverflow textOveflow);
    TextOverflow getTextOverflow() const;

    void setTextLinearGradient(std::vector<Scalar>&& locations,
                               std::vector<Color>&& colors,
                               LinearGradientOrientation orientation,
                               GradientInterpolation interpolation = GradientInterpolation::Encoded);
    void setTextRadialGradient(std::vector<Scalar>&& locations,
                               std::vector<Color>&& colors,
                               std::optional<GradientSweep> sweep = std::nullopt,
                               GradientInterpolation interpolation = GradientInterpolation::Encoded);
    void resetTextGradient();
    /**
     * The gradient the text is filled with in place of its color, over the bounds of its layout.
     */
    GradientWrapper& getTextGradient() {
        return _gradientWrapper;
    }

    static Size measureText(Size maxSize,
                            const String& text,
                            const Ref<AttributedText>& attributedText,
                            const Ref<Font>& font,
                            TextAlign textAlign,
                            TextDecoration textDecoration,
                            TextOverflow textOverflow,
                            int numberOfLines,
                            TextLayoutLineHeight lineHeight,
                            Scalar letterSpacing,
                            bool isRightToLeft,
                            bool adjustsFontSizeToFitWidth,
                            double minimumScaleFactor,
                            bool respectDynamicType,
                            Scalar displayScale,
                            Scalar dynamicTypeScale,
                            const Ref<FontManager>& fontManager,
                            std::optional<TextCustomUnderlineStyle> customUnderlineStyle,
                            const TextEditingLayoutOptions& editingOptions = TextEditingLayoutOptions());

    static Ref<TextLayout> makeTextLayout(Size maxSize,
                                          const String& text,
                                          const Ref<AttributedText>& attributedText,
                                          const Ref<Font>& font,
                                          TextAlign textAlign,
                                          TextDecoration textDecoration,
                                          TextOverflow textOverflow,
                                          int numberOfLines,
                                          TextLayoutLineHeight lineHeight,
                                          Scalar letterSpacing,
                                          bool isRightToLeft,
                                          bool adjustsFontSizeToFitWidth,
                                          double minimumScaleFactor,
                                          bool respectDynamicType,
                                          bool includeTextBlob,
                                          Scalar displayScale,
                                          Scalar dynamicTypeScale,
                                          const Ref<FontManager>& fontManager,
                                          std::optional<TextCustomUnderlineStyle> customUnderlineStyle,
                                          const TextEditingLayoutOptions& editingOptions = TextEditingLayoutOptions());

    static Ref<TextLayout> makeTextLayoutUnscaled(Size maxSize,
                                                  const String& text,
                                                  const Ref<AttributedText>& attributedText,
                                                  const Ref<Font>& font,
                                                  TextAlign textAlign,
                                                  TextDecoration textDecoration,
                                                  TextOverflow textOverflow,
                                                  int numberOfLines,
                                                  TextLayoutLineHeight lineHeight,
                                                  Scalar letterSpacing,
                                                  bool isRightToLeft,
                                                  double fontScale,
                                                  bool respectDynamicType,
                                                  bool includeTextBlob,
                                                  Scalar displayScale,
                                                  Scalar dynamicTypeScale,
                                                  const Ref<FontManager>& fontManager,
                                                  std::optional<TextCustomUnderlineStyle> customUnderlineStyle,
                                                  const TextEditingLayoutOptions& editingOptions =
                                                      TextEditingLayoutOptions());

    void layoutInlineChildrenInLayer(Layer& childrenLayer);

    /** How the text breaks into lines. Text that is edited can't leave any of it out. */
    void setLineBreakStrategy(LineBreakStrategy lineBreakStrategy);
    /** Whether the layer can answer where its offsets are, with the three functions below. */
    void setIncludesCaretMap(bool includesCaretMap);

    /** Whether all of the text has room in `size`. */
    bool textFitsIn(Size size);
    /**
     * What all of the text takes: on lines no wider than `maxWidth`, or on one line without it. Unlike sizeThatFits, a
     * number of lines and shrinking to fit don't count.
     */
    Size measureWholeText(std::optional<Scalar> maxWidth) const;

    /**
     * TextCaretMap's answers in points from the layer's top left corner. Without a font, or without
     * setIncludesCaretMap(true), nothing has a place: they are empty and 0.
     */
    Rect getCaretRect(int32_t offset);
    std::vector<Rect> getTextRangeRects(int32_t start, int32_t end);
    int32_t getTextOffsetAtPoint(Point point);
    int32_t getTextOffsetAfterMotion(int32_t offset, TextCaretMotion motion, Scalar x);

    /**
     * The layout the layer shows, in pixels, and where it starts in the layer, in points. The lines are
     * broken for the size layout has given the layer, not for each size an animation takes its frame
     * through: they hold still, no line is cut short on the way to a width it fits in, and the text is
     * laid out once. `outOrigin` keeps them aligned within the frame meanwhile.
     */
    TextLayout& resolveTextLayout(Point& outOrigin);

protected:
    void onDraw(DrawingContext& drawingContext) override;
    void onBoundsChanged() override;
    void onChildInserted(Layer* childLayer, size_t index) override;
    void onChildRemoved(Layer* childLayer) override;
    void onLayout() override;
    void onRightToLeftChanged() override;

private:
    Valdi::Ref<Font> _textFont;
    Paint _textPaint;
    Valdi::StringBox _text;
    Valdi::Ref<AttributedText> _attributedText;
    Ref<AttributedTextOnTapGestureRecognizer> _attributedTextOnTapGestureRecognizer;
    TextAlign _textAlign = TextAlignLeft;
    TextDecoration _textDecoration = TextDecorationNone;
    std::optional<TextCustomUnderlineStyle> _customUnderlineStyle;
    TextShadow _textShadow;
    TextOverflow _textOverflow = TextOverflowEllipsis;
    TextVerticalAlignment _textVerticalAlignment = TextVerticalAlignmentTop;
    int _numberOfLines = 1;
    bool _adjustsFontSizeToFitWidth = false;
    double _minimumScaleFactor = 0.0;
    bool _usesLineHeightAbsolute = false;
    Scalar _lineHeight = 1.0f;
    Scalar _lineHeightAbsolute = 0.0f;
    Scalar _letterSpacing = 0.0f;
    TextEditingLayoutOptions _editingOptions;

    Ref<TextLayout> _textLayout;
    GradientWrapper _gradientWrapper;

    TextLayout& getTextLayout(Size size, const Resources& resources);
    TextLayout& getTextLayout(Size size, bool respectDynamicType, Scalar displayScale, Scalar dynamicTypeScale);

    Scalar getTextVerticalOffset(const Size& layerSize, const TextLayout& layout, Scalar displayScale) const;
    TextLayoutLineHeight resolveLineHeight(Scalar displayScale) const;
    Rect toLayerCoordinates(const Rect& layoutRect, Point origin) const;

    void setNeedsTextLayout();

    void removeOnTapGestureRecognizer();
    void addOnTapGestureRecognizer();

    void drawTextVisualEntriesShadows(DrawingContext& drawingContext,
                                      const std::vector<TextLayoutVisualEntry>& visualEntries);

    void drawTextVisualEntries(DrawingContext& drawingContext,
                               const std::vector<TextLayoutVisualEntry>& visualEntries,
                               bool predraw);

    void applyGradientToTextPaint(Paint& paint);

    void drawText(DrawingContext& DrawingContext, const sk_sp<SkTextBlob>& textBlob, std::optional<Color> textColor);

    bool hasTextShadow() const;

    void drawTextShadows(DrawingContext& drawingContext, const sk_sp<SkTextBlob>& textBlob);
};

} // namespace snap::drawing
