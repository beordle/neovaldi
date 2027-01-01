#include "TestFontUtils.hpp"
#include "TestGestureUtils.hpp"
#include "snap_drawing/cpp/Layers/ImageLayer.hpp"
#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Layers/ShapeLayer.hpp"
#include "snap_drawing/cpp/Layers/TextLayer.hpp"
#include "snap_drawing/cpp/Text/TextShaper.hpp"
#include "snap_drawing/cpp/Text/Typeface.hpp"
#include "snap_drawing/cpp/Touches/ScrollGestureRecognizer.hpp"
#include "snap_drawing/cpp/Utils/Image.hpp"
#include "snap_drawing/cpp/Text/TextLayoutBuilder.hpp"
#include "snap_drawing/cpp/Utils/UTFUtils.hpp"
#include "valdi/snap_drawing/Glass/SkipGlassLayers.hpp"
#include "valdi/snap_drawing/Glass/SkipGlassSceneBuilder.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <optional>
#include <vector>

// What the scene builder draws of a layer tree that has transforms in it, on real layers. What a
// transform does to one rectangle is LayerSpace's, held by //valdi_glass:scene_test; here it is
// that every kind of layer goes through it, and that it agrees with Layer::convertPointToWindow,
// which hit testing and every reported position are made of.
namespace snap::drawing {
namespace {

using valdi_glass::BatchKind;
using valdi_glass::GlassScene;
using valdi_glass::PlacedRect;

constexpr float kQuarterTurn = 1.5707963f;
constexpr float kDisplayScale = 2.0f;

template <typename Instance>
PlacedRect placeOf(const Instance& i) {
    return {{i.x, i.y, i.w, i.h}, i.rotation};
}

// The four corners an instance is drawn with, as its vertex stage turns them.
std::vector<Point> cornersOf(const PlacedRect& placed) {
    const auto& b = placed.box;
    const float c = std::cos(placed.rotation);
    const float s = std::sin(placed.rotation);
    std::vector<Point> corners;
    for (const auto [sx, sy] : {std::pair{-0.5f, -0.5f}, {0.5f, -0.5f}, {0.5f, 0.5f}, {-0.5f, 0.5f}}) {
        const float dx = b.w * sx;
        const float dy = b.h * sy;
        corners.push_back(Point::make(b.x + b.w * 0.5f + dx * c - dy * s, b.y + b.h * 0.5f + dx * s + dy * c));
    }
    return corners;
}

class SkipGlassSceneBuilderTests : public ::testing::Test {
protected:
    void SetUp() override {
        _fontManager = Valdi::makeShared<FontManager>(Valdi::ConsoleLogger::getLogger());
        _fontManager->load();
        _resources = Valdi::makeShared<Resources>(_fontManager, kDisplayScale, Valdi::ConsoleLogger::getLogger());
        _root = makeLayer<LayerRoot>(_resources);
        _content = makeLayer<Layer>(_resources);
        _content->setFrame(Rect::makeXYWH(0, 0, 400, 800));
        _root->setContentLayer(_content, ContentLayerSizingModeMatchSize);
        _root->setSize(Size::make(400, 800), kDisplayScale);
    }

    Ref<Layer> box(const Ref<Layer>& parent, float x, float y, float w, float h, Color color = Color::red()) {
        auto layer = makeLayer<Layer>(_resources);
        layer->setFrame(Rect::makeXYWH(x, y, w, h));
        layer->setBackgroundColor(color);
        parent->addChild(layer);
        return layer;
    }

    Ref<TextLayer> label(const Ref<Layer>& parent, float x, float y, float w, float h, const char* text) {
        auto layer = makeLayer<TextLayer>(_resources);
        layer->setTextFont(loadTestFont(
            _fontManager, "Montserrat", FontStyle(FontWidthNormal, FontWeightNormal, FontSlantUpright), "montserrat_regular.ttf"));
        layer->setNumberOfLines(0);
        layer->setText(Valdi::StringBox::fromCString(text));
        layer->setTextColor(Color::black());
        layer->setFrame(Rect::makeXYWH(x, y, w, h));
        parent->addChild(layer);
        return layer;
    }

    // The font that the page writes Latin text with.
    Ref<Font> inter(float size, double scale) {
        return loadTestFont(_fontManager,
                            "Inter",
                            FontStyle(FontWidthNormal, FontWeightNormal, FontSlantUpright),
                            "../../valdi_glass/web/fonts/Inter.ttf",
                            false,
                            size,
                            scale);
    }

    // How wide a word is in points at a size and a density.
    float widthOf(const char* word, float size, double scale) {
        const auto text = utf8ToUnicode(word);
        std::vector<ShapedGlyph> glyphs;
        const auto font = inter(size, scale);
        _fontManager->getTextShaper()->shape(
            text.data(), text.size(), *font, false, 0.0f, TextScript::common(), glyphs);
        float width = 0;
        for (const auto& glyph : glyphs) {
            width += glyph.advanceX;
        }
        return width / static_cast<float>(scale);
    }

    Ref<LiquidGlassLayer> glass(const Ref<Layer>& parent, float x, float y, float w, float h) {
        auto layer = makeLayer<LiquidGlassLayer>(_resources);
        layer->setFrame(Rect::makeXYWH(x, y, w, h));
        parent->addChild(layer);
        return layer;
    }

    // A picture of pixelWidth x pixelHeight pixels.
    Ref<ImageLayer> picture(const Ref<Layer>& parent, float x, float y, float w, float h, int pixelWidth, int pixelHeight) {
        std::vector<uint8_t> pixels(static_cast<size_t>(pixelWidth) * pixelHeight * 4, 0xFF);
        auto image = Image::makeFromPixelsData(
            Valdi::BitmapInfo(pixelWidth, pixelHeight, Valdi::ColorTypeRGBA8888, Valdi::AlphaTypeOpaque, pixelWidth * 4),
            Valdi::makeShared<Valdi::ByteBuffer>(pixels.data(), pixels.data() + pixels.size())->toBytesView(),
            true);
        EXPECT_TRUE(image.success()) << image.description();
        auto layer = makeLayer<ImageLayer>(_resources);
        layer->setFrame(Rect::makeXYWH(x, y, w, h));
        layer->setImage(image.value());
        parent->addChild(layer);
        return layer;
    }

    // An image for `effect` to read.
    Ref<EffectImageLayer> effectImage(const Ref<Layer>& effect, uint32_t slot, int pixelWidth, int pixelHeight) {
        const auto image = picture(effect, 0, 0, 1, 1, pixelWidth, pixelHeight);
        image->removeFromParent();
        auto layer = makeLayer<EffectImageLayer>(_resources);
        layer->setFrame(Rect::makeXYWH(0, 0, 100, 50));
        layer->setImage(image->getImage());
        layer->setSlot(slot);
        effect->addChild(layer);
        return layer;
    }

    // How wide the texture is that a scene's one picture is drawn from; 0 for the atlas.
    uint32_t textureWidth(const GlassScene& scene) const {
        for (const auto& batch : scene.batches) {
            for (const auto& texture : _atlas.image_textures().all()) {
                if (batch.kind == valdi_glass::BatchKind::PolySprite && batch.image_texture == texture.id) {
                    return texture.width;
                }
            }
        }
        return 0;
    }

    Ref<EffectLayer> effect(const Ref<Layer>& parent, float x, float y, float w, float h) {
        auto layer = makeLayer<EffectLayer>(_resources);
        layer->setFrame(Rect::makeXYWH(x, y, w, h));
        layer->optical().effect_id = 0xDEADBEEFu;
        layer->optical().effect_speed = 1.0f;
        parent->addChild(layer);
        return layer;
    }

    GlassScene build() {
        _atlas.begin_frame();
        GlassScene scene;
        scene.color_model = _colorModel;
        _builder.buildScene(*_root, scene, _atlas, 400, 800, kDisplayScale);
        return scene;
    }

    // An instance is where the layer says its corners are. `mirrored` corners come in another order.
    static void expectDrawnWhereTheLayerIs(const PlacedRect& placed, const Ref<Layer>& layer) {
        const auto w = layer->getFrame().width();
        const auto h = layer->getFrame().height();
        const auto drawn = cornersOf(placed);
        for (const auto& local : {Point::make(0, 0), Point::make(w, 0), Point::make(w, h), Point::make(0, h)}) {
            const auto expected = layer->convertPointToWindow(local);
            float nearest = 1e9f;
            for (const auto& corner : drawn) {
                nearest = std::min(nearest, std::hypot(corner.x - expected.x, corner.y - expected.y));
            }
            EXPECT_LT(nearest, 0.01f) << "no drawn corner at " << expected.x << ", " << expected.y;
        }
    }

    Ref<FontManager> _fontManager;
    Ref<Resources> _resources;
    Ref<LayerRoot> _root;
    Ref<Layer> _content;
    valdi_glass::TextAtlas _atlas;
    SkipGlassSceneBuilder _builder;
    valdi_glass::ColorModel _colorModel = valdi_glass::ColorModel::Light;
};

TEST_F(SkipGlassSceneBuilderTests, WithoutATransformBoxesAreTheFramesAddedUp) {
    auto card = box(_content, 10.1f, 20.3f, 200, 100);
    card->setBorderRadius(BorderRadius::makeOval(12, false));
    card->setTranslationY(5.7f);
    box(card, 7.7f, 8.9f, 50, 30);

    const auto scene = build();
    ASSERT_EQ(scene.quads.size(), 2u);
    // To the bit: a frame that did not change must hash the same.
    const float cardX = (10.1f + 200 * 0.5f) - 200 * 0.5f;
    const float cardY = (20.3f + 5.7f + 100 * 0.5f) - 100 * 0.5f;
    EXPECT_EQ(scene.quads[0].x, cardX);
    EXPECT_EQ(scene.quads[0].y, cardY);
    EXPECT_EQ(scene.quads[0].radius, 12.0f);
    EXPECT_EQ(scene.quads[1].x, (cardX + (7.7f + 50 * 0.5f)) - 50 * 0.5f);
    EXPECT_EQ(scene.quads[1].w, 50.0f);
    EXPECT_EQ(scene.quads[1].rotation, 0.0f);
}

// GlassSlider: the track grows 1.1 times across while it is held, and the fill in it with it.
TEST_F(SkipGlassSceneBuilderTests, TheFillOfAHeldSliderGrowsWithItsTrack) {
    auto track = box(_content, 20, 100, 300, 6);
    track->setBorderRadius(BorderRadius::makeOval(3, false));
    auto fill = box(track, 0, 0, 120, 6, Color::blue());
    fill->setBorderRadius(BorderRadius::makeOval(3, false));
    track->setScaleY(1.1f);

    const auto scene = build();
    ASSERT_EQ(scene.quads.size(), 2u);
    for (const auto& q : scene.quads) {
        EXPECT_FLOAT_EQ(q.x, 20.0f);
        EXPECT_NEAR(q.y, 99.7f, 1e-4f);
        EXPECT_FLOAT_EQ(q.h, 6.6f);
        // Still a capsule.
        EXPECT_FLOAT_EQ(q.radius, 3.3f);
    }
    EXPECT_FLOAT_EQ(scene.quads[0].w, 300.0f);
    EXPECT_FLOAT_EQ(scene.quads[1].w, 120.0f);
}

TEST_F(SkipGlassSceneBuilderTests, DescendantsAreDrawnWhereTheirPointsConvertTo) {
    auto outer = box(_content, 60, 100, 240, 300);
    auto middle = box(outer, 30, 40, 160, 120);
    auto inner = box(middle, 20, 10, 60, 40);
    const std::vector<Ref<Layer>> layers = {outer, middle, inner};
    const auto expectAll = [&](const char* what) {
        SCOPED_TRACE(what);
        const auto scene = build();
        ASSERT_EQ(scene.quads.size(), layers.size());
        for (size_t i = 0; i < layers.size(); ++i) {
            expectDrawnWhereTheLayerIs(placeOf(scene.quads[i]), layers[i]);
        }
    };

    outer->setScaleX(1.4f);
    outer->setScaleY(0.6f);
    middle->setTranslationX(12);
    expectAll("scaled differently along x and y");

    outer->setScaleY(1.4f);
    outer->setRotation(0.5f);
    middle->setRotation(-0.2f);
    middle->setScaleX(0.8f);
    inner->setScaleY(1.7f);
    expectAll("turned inside turned, with a uniform scale around it");

    outer->setScaleX(-1.4f);
    expectAll("mirrored");

    outer->setScaleX(2.0f);
    outer->setScaleY(0.5f);
    middle->setRotation(kQuarterTurn);
    middle->setScaleX(1.0f);
    expectAll("a quarter turn inside a stretch");
}

// The one combination a box and an angle cannot hold. The shear goes; the centre stays.
TEST_F(SkipGlassSceneBuilderTests, ATurnInsideAStretchKeepsItsCentre) {
    auto outer = box(_content, 60, 100, 240, 300);
    auto inner = box(outer, 30, 40, 160, 120);
    outer->setScaleX(1.5f);
    inner->setRotation(0.6f);

    const auto q = build().quads.at(1);
    const auto center = inner->convertPointToWindow(Point::make(80, 60));
    EXPECT_NEAR(q.x + q.w * 0.5f, center.x, 0.01f);
    EXPECT_NEAR(q.y + q.h * 0.5f, center.y, 0.01f);
    // The direction and the length of the layer's x axis are kept.
    const auto left = inner->convertPointToWindow(Point::make(0, 60));
    const auto right = inner->convertPointToWindow(Point::make(160, 60));
    EXPECT_NEAR(q.w, std::hypot(right.x - left.x, right.y - left.y), 0.01f);
    EXPECT_NEAR(q.rotation, std::atan2(right.y - left.y, right.x - left.x), 1e-4f);
}

// One rule for a layer and for what is in it.
TEST_F(SkipGlassSceneBuilderTests, RadiusBorderAndShadowScaleOnTheLayerAndOnItsChild) {
    auto outer = box(_content, 100, 100, 100, 100);
    auto inner = box(outer, 10, 10, 50, 50);
    for (const auto& layer : {outer, inner}) {
        layer->setBorderRadius(BorderRadius::makeOval(8, false));
        layer->setBorderWidth(2);
        layer->setBorderColor(Color::black());
        layer->setBoxShadow(3, 4, 5, Color::black());
    }
    outer->setScaleX(2);
    outer->setScaleY(2);

    auto scene = build();
    ASSERT_EQ(scene.quads.size(), 2u);
    ASSERT_EQ(scene.shadows.size(), 2u);
    for (size_t i = 0; i < 2; ++i) {
        EXPECT_FLOAT_EQ(scene.quads[i].radius, 16.0f);
        EXPECT_FLOAT_EQ(scene.quads[i].edge_width, 4.0f);
        EXPECT_FLOAT_EQ(scene.shadows[i].radius, 16.0f);
        EXPECT_FLOAT_EQ(scene.shadows[i].blur, 20.0f);
        EXPECT_FLOAT_EQ(scene.shadows[i].offset_x, 6.0f);
        EXPECT_FLOAT_EQ(scene.shadows[i].offset_y, 8.0f);
    }

    // A shadow belongs to its layer and falls where the layer's own down is.
    outer->setRotation(kQuarterTurn);
    scene = build();
    for (const auto& s : scene.shadows) {
        EXPECT_NEAR(s.offset_x, -8.0f, 1e-3f);
        EXPECT_NEAR(s.offset_y, 6.0f, 1e-3f);
        EXPECT_NEAR(s.rotation, kQuarterTurn, 1e-5f);
    }
}

TEST_F(SkipGlassSceneBuilderTests, TextKeepsItsLinesAndItsGlyphsAreScaled) {
    auto holder = box(_content, 50, 100, 120, 100, Color::transparent());
    auto text = label(holder, 0, 0, 120, 100, "Several words that wrap over a few lines");
    const auto before = build();
    ASSERT_GT(before.mono_sprites.size(), 20u);

    const auto expectScaled = [&](float scale) {
        const auto after = build();
        ASSERT_EQ(after.mono_sprites.size(), before.mono_sprites.size());
        for (size_t i = 0; i < before.mono_sprites.size(); ++i) {
            const auto& b = before.mono_sprites[i];
            const auto& a = after.mono_sprites[i];
            // Rasterised again at the size it is shown at, whose picture ends on whole pixels of
            // its own: up to one on every side.
            const float pixel = scale / kDisplayScale;
            EXPECT_NEAR(a.w, b.w * scale, 2 * pixel);
            EXPECT_NEAR(a.h, b.h * scale, 2 * pixel);
            // About the centre of the layer, up to the snapping to pixels of the untransformed one.
            EXPECT_NEAR(a.x, 110 + (b.x - 110) * scale, 1.5f * pixel + 1e-3f);
            EXPECT_NEAR(a.y, 150 + (b.y - 150) * scale, 1.5f * pixel + 1e-3f);
        }
    };
    text->setScaleX(1.5f);
    text->setScaleY(1.5f);
    expectScaled(1.5f);

    text->setScaleX(1);
    text->setScaleY(1);
    holder->setScaleX(1.5f);
    holder->setScaleY(1.5f);
    expectScaled(1.5f);

    holder->setScaleX(1);
    holder->setScaleY(1);
    holder->setRotation(0.3f);
    for (const auto& sprite : build().mono_sprites) {
        EXPECT_FLOAT_EQ(sprite.rotation, 0.3f);
    }
}

TEST_F(SkipGlassSceneBuilderTests, AClipTurnsWithItsLayer) {
    auto card = box(_content, 100, 100, 200, 60);
    card->setClipsToBounds(true);
    box(card, 0, 0, 300, 60);
    card->setRotation(0.4f);

    const auto scene = build();
    ASSERT_EQ(scene.quads.size(), 2u);
    const auto& clip = scene.clips.at(scene.quads[1].clip_id);
    expectDrawnWhereTheLayerIs({{clip.x, clip.y, clip.w, clip.h}, clip.rotation}, card);
}

// What is just beyond the edge spreads over it; what is out of reach is not drawn.
TEST_F(SkipGlassSceneBuilderTests, WhatIsBlurredIsCutOnceItIs) {
    auto window = box(_content, 100, 100, 100, 100, Color::transparent());
    window->setClipsToBounds(true);
    auto soft = box(window, 0, 0, 400, 100, Color::transparent());
    soft->optical().content_blur = 10.0f;
    box(soft, 0, 0, 100, 100);
    box(soft, 110, 0, 50, 100);
    box(soft, 200, 0, 50, 100);

    const auto scene = build();
    ASSERT_EQ(2u, scene.quads.size());
    ASSERT_EQ(1u, scene.group_looks.size());
    const auto cut = scene.clip_bounds(scene.group_looks[0].clip_id);
    EXPECT_FLOAT_EQ(100.0f, cut.x);
    EXPECT_FLOAT_EQ(100.0f, cut.w);
    const auto drawn = scene.clip_bounds(scene.quads[1].clip_id);
    EXPECT_FLOAT_EQ(80.0f, drawn.x);
    EXPECT_FLOAT_EQ(140.0f, drawn.w);

    // Corners cannot be the cut of a picture: what is in it is cut by them as it is drawn.
    window->setBorderRadius(BorderRadius::makeOval(20, false));
    EXPECT_EQ(0u, build().group_looks.at(0).clip_id);
}

TEST_F(SkipGlassSceneBuilderTests, WhatATransformMovesIsCulledWhereItLands) {
    auto holder = box(_content, 0, 0, 400, 800, Color::transparent());
    box(holder, 0, 900, 50, 50);
    EXPECT_TRUE(build().quads.empty());
    holder->setScaleY(0.5f);
    EXPECT_EQ(build().quads.size(), 1u);
    holder->setScaleY(1.0f);
    holder->setRotation(kQuarterTurn * 2);
    EXPECT_TRUE(build().quads.empty());
    box(holder, 0, -200, 50, 50);
    holder->setRotation(0);
    EXPECT_TRUE(build().quads.empty());
}

TEST_F(SkipGlassSceneBuilderTests, GlassInAScaledLayerGrowsAndStaysTheSameMaterial) {
    auto holder = box(_content, 100, 100, 200, 200, Color::transparent());
    auto pane = glass(holder, 20, 20, 100, 80);
    pane->setBorderRadius(BorderRadius::makeOval(20, false));
    const auto before = build().glasses.at(0);

    holder->setScaleX(1.5f);
    holder->setScaleY(1.5f);
    const auto after = build().glasses.at(0);
    EXPECT_FLOAT_EQ(after.w, 150.0f);
    EXPECT_FLOAT_EQ(after.h, 120.0f);
    EXPECT_FLOAT_EQ(after.radius, 30.0f);
    EXPECT_FLOAT_EQ(after.bevel_width, before.bevel_width * 1.5f);
    EXPECT_FLOAT_EQ(after.refract_strength, before.refract_strength * 1.5f);
    EXPECT_FLOAT_EQ(after.blur_lod, before.blur_lod);
    // 80 points across is compact and 120 is not: scaling must not cross over.
    EXPECT_EQ(after.flags, before.flags);
}

// A glass instance has no rotation: it lies upright in a plane that is turned, with all that is its own
// and all that is in it. At a quarter turn it is on its side, without a plane.
TEST_F(SkipGlassSceneBuilderTests, TurnedGlassIsSeenTurnedWithItsBorderShadowAndContent) {
    auto pane = glass(_content, 100, 100, 200, 60);
    pane->setBorderWidth(1);
    pane->setBorderColor(Color::white());
    pane->setBoxShadow(0, 4, 5, Color::black());

    auto dot = box(pane, 20, 10, 30, 40);
    _content->setScaleX(0.9f);
    _content->setScaleY(0.9f);
    pane->setTranslationX(12);

    pane->setRotation(0.3f);
    auto scene = build();
    const auto& turned = scene.glasses.at(0);
    ASSERT_TRUE(scene.in_plane(turned.clip_id));
    // Where a box of the plane is seen.
    const auto seen = [&](const auto& i) -> PlacedRect {
        const auto tilt = valdi_glass::Tilt::of(scene.clips[scene.clips[i.clip_id].plane]);
        const auto middle = tilt.seen({i.x + i.w * 0.5f, i.y + i.h * 0.5f});
        return {{middle.x - i.w * 0.5f, middle.y - i.h * 0.5f, i.w, i.h}, tilt.turn};
    };
    expectDrawnWhereTheLayerIs(seen(turned), pane);
    expectDrawnWhereTheLayerIs(seen(scene.shadows.at(0)), pane);
    expectDrawnWhereTheLayerIs(seen(scene.quads.at(0)), dot);
    expectDrawnWhereTheLayerIs(seen(scene.quads.at(1)), pane);
    dot->removeFromParent();

    pane->setRotation(kQuarterTurn);
    scene = build();
    EXPECT_FALSE(scene.in_plane(scene.glasses.at(0).clip_id));
    const auto& g = scene.glasses.at(0);
    expectDrawnWhereTheLayerIs({{g.x, g.y, g.w, g.h}, 0.0f}, pane);
    expectDrawnWhereTheLayerIs(placeOf(scene.quads.at(0)), pane);
    expectDrawnWhereTheLayerIs(placeOf(scene.shadows.at(0)), pane);
}

TEST_F(SkipGlassSceneBuilderTests, AFillMayBeginWithNothing) {
    auto shade = makeLayer<Layer>(_resources);
    shade->setFrame(Rect::makeXYWH(20, 20, 100, 40));
    shade->optical().bg_color_end = {0.0f, 0.0f, 0.0f, 0.8f};
    shade->optical().has_bg_end = true;
    _content->addChild(shade);
    const auto scene = build();
    ASSERT_EQ(scene.quads.size(), 1u);
    EXPECT_EQ(scene.quads[0].fill_a, 0.0f);
    EXPECT_NEAR(scene.quads[0].fill2_a, 0.8f, 1e-4f);
}

// Glass stretches with the speed it crosses the screen at, unless it is rigid.
TEST_F(SkipGlassSceneBuilderTests, RigidGlassKeepsItsShapeAsItMoves) {
    auto drop = glass(_content, 0, 100, 100, 60);
    auto coat = glass(_content, 0, 300, 100, 60);
    coat->optical().rigid = true;
    for (int frame = 0; frame < 6; ++frame) {
        drop->setTranslationX(frame * 5.0f);
        coat->setTranslationX(frame * 5.0f);
        _root->stepFrameDirect(TimePoint(1.0 + frame / 60.0));
    }
    const auto scene = build();
    EXPECT_GT(scene.glasses.at(0).vel_x, 50.0f);
    EXPECT_EQ(scene.glasses.at(1).vel_x, 0.0f);
}

TEST_F(SkipGlassSceneBuilderTests, FusedGlassAndItsContentTakeTheTransform) {
    auto holder = box(_content, 100, 100, 200, 200, Color::transparent());
    std::vector<Ref<Layer>> contents;
    for (float x : {0.0f, 90.0f}) {
        auto drop = glass(holder, x, 0, 80, 80);
        drop->optical().merge_group = 3;
        contents.push_back(box(drop, 10, 10, 20, 20));
    }
    holder->setScaleX(0.5f);
    holder->setScaleY(0.5f);

    const auto scene = build();
    ASSERT_EQ(scene.glasses.size(), 2u);
    EXPECT_FLOAT_EQ(scene.glasses[0].w, 40.0f);
    ASSERT_EQ(scene.quads.size(), 2u);
    for (size_t i = 0; i < 2; ++i) {
        expectDrawnWhereTheLayerIs(placeOf(scene.quads[i]), contents[i]);
    }
}

TEST_F(SkipGlassSceneBuilderTests, APictureTurnsAndIsMirroredWithItsLayer) {
    auto holder = box(_content, 100, 100, 200, 200, Color::transparent());
    auto layer = picture(holder, 30, 40, 60, 60, 4, 4);
    const auto before = build().poly_sprites.at(0);

    holder->setRotation(0.7f);
    holder->setScaleX(-1);
    const auto after = build().poly_sprites.at(0);
    expectDrawnWhereTheLayerIs(placeOf(after), layer);
    EXPECT_NE(after.u0 > after.u1, before.u0 > before.u1);
    EXPECT_EQ(after.v0 > after.v1, before.v0 > before.v1);
}

TEST_F(SkipGlassSceneBuilderTests, ALargePictureHasTheDetailItIsShownWith) {
    auto holder = box(_content, 0, 0, 400, 400, Color::transparent());
    auto layer = picture(holder, 0, 0, 100, 100, 1600, 1600);
    EXPECT_EQ(textureWidth(build()), 0u); // A thumbnail.

    layer->setFrame(Rect::makeXYWH(0, 0, 350, 350));
    auto scene = build();
    EXPECT_EQ(textureWidth(scene), kDisplayScale * 350 > 800 ? 1600u : 800u);
    ASSERT_EQ(scene.poly_sprites.size(), 1u);
    EXPECT_EQ(scene.poly_sprites[0].u1 - scene.poly_sprites[0].u0, 1.0f);

    // A transform that enlarges it asks for as much as a larger frame would.
    layer->setFrame(Rect::makeXYWH(0, 0, 100, 100));
    EXPECT_EQ(textureWidth(build()), 0u);
    holder->setScaleX(3.5f);
    holder->setScaleY(3.5f);
    EXPECT_EQ(textureWidth(build()), kDisplayScale * 350 > 800 ? 1600u : 800u);

    // One the atlas holds all of has nothing to gain.
    layer->removeFromParent();
    picture(holder, 0, 0, 100, 100, 512, 512);
    EXPECT_EQ(textureWidth(build()), 0u);
}

TEST_F(SkipGlassSceneBuilderTests, EveryCornerKeepsItsOwnRadius) {
    auto card = box(_content, 10, 10, 100, 60);
    card->setBorderRadius(BorderRadius(20, 10, 0, 5, false, false, false, false));
    card->setClipsToBounds(true);
    box(card, 0, 0, 100, 60);

    const auto check = [this](const std::array<float, 4>& expected) {
        const auto scene = build();
        ASSERT_EQ(2u, scene.quads.size());
        const auto& clip = scene.clips.at(scene.quads[1].clip_id);
        for (int i = 0; i < 4; ++i) {
            valdi_glass::Corners drawn;
            drawn.radius = scene.quads[0].radius;
            drawn.shrink = scene.quads[0].corners;
            EXPECT_NEAR(expected[i], drawn.at(i), 0.1f) << i;
            drawn.radius = clip.radius;
            drawn.shrink = clip.corners;
            EXPECT_NEAR(expected[i], drawn.at(i), 0.1f) << i;
        }
    };
    check({20, 10, 0, 5});
    // Mirrored, left and right change places; the box stays upright.
    card->setScaleX(-1);
    check({10, 20, 5, 0});
}

TEST_F(SkipGlassSceneBuilderTests, AnEffectIsDrawnWhereItsLayerIsWithWhatItWasGiven) {
    auto turned = box(_content, 50, 60, 200, 200);
    turned->setRotation(kQuarterTurn / 3.0f);
    auto layer = effect(turned, 10, 20, 100, 50);
    layer->setOpacity(0.5f);
    layer->optical().effect_time = 3.0f;
    layer->optical().effect_params[5] = {1.0f, 2.0f, 3.0f, 4.0f};
    const auto scene = build();
    ASSERT_EQ(1u, scene.effects.size());
    const auto& e = scene.effects[0];
    expectDrawnWhereTheLayerIs(placeOf(e), layer);
    EXPECT_EQ(0xDEADBEEFu, e.effect);
    EXPECT_FLOAT_EQ(3.0f, e.time_sec);
    EXPECT_FLOAT_EQ(0.5f, e.opacity);
    EXPECT_FLOAT_EQ(2.0f, e.params[5][1]);
    EXPECT_FLOAT_EQ(4.0f, e.params[5][3]);
}

TEST_F(SkipGlassSceneBuilderTests, AnEffectReadsItsImagesAndTheyAreNotDrawnBesides) {
    auto layer = effect(_content, 0, 20, 400, 200);
    // One is a square in the atlas, of which a band covers the effect; the other has a texture of its
    // own, and what covers the effect is the middle of it.
    effectImage(layer, 1, 64, 64);
    effectImage(layer, 0, 1600, 400);
    const auto scene = build();
    ASSERT_EQ(1u, scene.batches.size());
    ASSERT_EQ(1u, scene.effects.size());
    EXPECT_TRUE(scene.poly_sprites.empty());
    const auto& e = scene.effects[0];
    const auto& batch = scene.batches[0];
    EXPECT_NE(0u, e.image_serial);
    EXPECT_NE(0u, e.image2_serial);
    EXPECT_NE(e.image_serial, e.image2_serial);

    EXPECT_NE(0u, batch.image_texture);
    EXPECT_FLOAT_EQ(0.25f, e.image_places[0][0]);
    EXPECT_FLOAT_EQ(0.0f, e.image_places[0][1]);
    EXPECT_FLOAT_EQ(0.75f, e.image_places[0][2]);
    EXPECT_FLOAT_EQ(1.0f, e.image_places[0][3]);

    EXPECT_EQ(0u, batch.image2_texture);
    const float atlas = static_cast<float>(valdi_glass::TextAtlas::kColorAtlasSize);
    EXPECT_NEAR(64.0f / atlas, e.image_places[1][2] - e.image_places[1][0], 1e-5f);
    EXPECT_NEAR(32.0f / atlas, e.image_places[1][3] - e.image_places[1][1], 1e-5f);
}

TEST_F(SkipGlassSceneBuilderTests, AnEffectWithoutItsImageIsStillDrawn) {
    auto layer = effect(_content, 10, 20, 100, 50);
    auto empty = makeLayer<EffectImageLayer>(_resources);
    empty->setFrame(Rect::makeXYWH(0, 0, 100, 50));
    layer->addChild(empty);
    const auto scene = build();
    ASSERT_EQ(1u, scene.effects.size());
    EXPECT_EQ(0u, scene.effects[0].image_serial);
}

TEST_F(SkipGlassSceneBuilderTests, AGlassOnAnEffectIsNotNestedInTheGlassTheEffectIsOn) {
    auto card = glass(_content, 0, 0, 300, 300);
    auto picture = effect(card, 20, 20, 200, 200);
    glass(picture, 40, 40, 50, 50);
    glass(card, 240, 240, 40, 40);
    const auto scene = build();
    // The frosted glass beside the effect, on the card alone, is a platter: glass only at its edge.
    ASSERT_EQ(3u, scene.glasses.size());
    EXPECT_FLOAT_EQ(50.0f, scene.glasses[1].w);
    EXPECT_EQ(0u, scene.glasses[1].flags & valdi_glass::kGlassNestedBit);
}

TEST_F(SkipGlassSceneBuilderTests, AFrostedGlassOnAnotherIsItsTintAndAnEdge) {
    auto card = glass(_content, 0, 0, 300, 300);
    auto button = glass(card, 20, 20, 80, 40);
    const auto edges = [&] {
        size_t count = 0;
        const auto scene = build();
        for (const auto& batch : scene.batches) {
            for (uint32_t i = batch.offset; i < batch.offset + batch.count; ++i) {
                if (batch.kind == valdi_glass::BatchKind::GlassFg &&
                    valdi_glass::glass_surface_mode(scene.glasses[i]) == valdi_glass::GlassSurfaceMode::Platter) {
                    ++count;
                }
                // Never a body, which would show what lies behind the card.
                EXPECT_FALSE(batch.kind == valdi_glass::BatchKind::GlassBg && scene.glasses[i].w == 80.0f);
            }
        }
        EXPECT_EQ(1u, scene.quads.size());
        return count;
    };
    EXPECT_EQ(1u, edges());
    // One without a rim is only its tint.
    button->optical().rim_intensity = 0.0f;
    EXPECT_EQ(0u, edges());
}

// A flat pane that lets nothing through, as a sheet that fills the window is, is a rectangle of its colour: nothing
// behind it is blurred for it. What is on it stays as it is on glass.
TEST_F(SkipGlassSceneBuilderTests, AFlatPaneThatLetsNothingThroughIsAFill) {
    auto sheet = glass(_content, 0, 0, 300, 300);
    glass(sheet, 20, 20, 80, 40);
    auto& pane = sheet->optical();
    pane.rim_intensity = pane.inner_shadow_strength = pane.edr_specular_gain = 0.0f;
    const auto bodies = [&] {
        const auto scene = build();
        return std::count_if(scene.batches.begin(), scene.batches.end(), [](const auto& batch) { return batch.kind == valdi_glass::BatchKind::GlassBg; });
    };
    pane.glass_tint = {0.2f, 0.2f, 0.2f, 0.99f};
    EXPECT_EQ(1, bodies());
    pane.glass_tint.a = 1.0f;
    EXPECT_EQ(0, bodies());
    // A lit edge is still that of a glass.
    pane.rim_intensity = 1.0f;
    EXPECT_EQ(1, bodies());
}

// What scrolls turns transparent at the edges that ask for it, but not at the start of the content.
TEST_F(SkipGlassSceneBuilderTests, WhatScrollsFadesTowardsTheEdgeThatAsksForIt) {
    auto scroll = makeLayer<ScrollLayer>(_resources);
    scroll->setFrame(Rect::makeXYWH(10, 100, 300, 400));
    scroll->setContentSize(Size::make(300, 2000));
    _content->addChild(scroll);
    box(scroll->getContentLayer(), 0, 0, 300, 2000);
    scroll->setFadingEdgeLength(20);
    scroll->setFadingEdgeEnd(false);
    const auto clip = [&](float offset) {
        scroll->setContentOffset(Point::make(0, offset), Vector::make(0, 0), false);
        const auto scene = build();
        return scene.clips[scene.quads.at(0).clip_id];
    };
    const auto start = clip(0);
    EXPECT_FLOAT_EQ(100.0f, start.y);
    EXPECT_FLOAT_EQ(0.0f, start.fade_top);
    EXPECT_FLOAT_EQ(10.0f, clip(10).fade_top);
    const auto on = clip(500);
    EXPECT_FLOAT_EQ(100.0f, on.y);
    EXPECT_FLOAT_EQ(400.0f, on.h);
    EXPECT_FLOAT_EQ(20.0f, on.fade_top);
    EXPECT_FLOAT_EQ(0.0f, on.fade_bottom);
}

// A mask is a group in the group of the layer that it is a child of, and says where there is nothing too: with
// nothing in it, or invisible, it leaves nothing.
TEST_F(SkipGlassSceneBuilderTests, AMaskIsAPictureInTheOneItTakesFrom) {
    auto masked = box(_content, 0, 0, 100, 100);
    masked->optical().isolated = true;
    box(masked, 0, 0, 100, 100);
    auto mask = box(masked, 0, 0, 100, 100);
    mask->optical().blend_mode = valdi_glass::BlendMode::DestinationIn;
    auto hole = box(mask, 20, 20, 30, 30);
    const auto inMask = [&] {
        const auto scene = build();
        size_t quads = 0;
        for (const auto& batch : scene.batches) {
            const auto look = scene.group_look(batch.group);
            if (look.blend != static_cast<uint32_t>(valdi_glass::BlendMode::DestinationIn)) continue;
            EXPECT_EQ(1u, look.level);
            for (uint32_t i = batch.offset; i < batch.offset + batch.count; ++i) quads += scene.quads[i].fill_a > 0.0f ? 1 : 0;
            if (quads == 0) quads = 100; // It is there.
        }
        return quads;
    };
    EXPECT_LT(0u, inMask());
    mask->setOpacity(0.0f);
    EXPECT_EQ(100u, inMask());
    mask->setOpacity(1.0f);
    hole->removeFromParent();
    mask->setBackgroundColor(Color::transparent());
    EXPECT_EQ(100u, inMask());
    // One that has nothing to take from is not drawn.
    masked->optical().isolated = false;
    EXPECT_EQ(0u, inMask());
}

// What is drawn as one picture has nothing in it that shows the backdrop and would part it.
TEST_F(SkipGlassSceneBuilderTests, AGlassInOnePictureIsItsTint) {
    auto card = box(_content, 0, 0, 300, 300);
    glass(card, 20, 20, 80, 40);
    const auto glasses = [&] {
        size_t count = 0;
        for (const auto& batch : build().batches) {
            count += batch.kind == valdi_glass::BatchKind::GlassBg || batch.kind == valdi_glass::BatchKind::GlassFg ? 1 : 0;
        }
        return count;
    };
    EXPECT_EQ(2u, glasses());
    card->optical().recolors = true;
    EXPECT_EQ(0u, glasses());
}

TEST_F(SkipGlassSceneBuilderTests, AnEffectMovesOnAndAsksForFramesOnlyWhileItCanBeSeen) {
    auto window = box(_content, 0, 0, 100, 100);
    window->setClipsToBounds(true);
    auto layer = effect(window, 0, 0, 50, 50);
    auto& opt = layer->optical();
    opt.effect_speed = 2.0f;
    const auto step = [this](double seconds) { return _root->stepFrameDirect(TimePoint(100.0 + seconds)); };
    step(0.0);
    EXPECT_TRUE(step(0.01));
    EXPECT_FLOAT_EQ(0.02f, opt.effect_time);
    // Nothing drew for a while: it goes on from about where it was.
    EXPECT_TRUE(step(10.0));
    EXPECT_NEAR(0.22f, opt.effect_time, 1e-4f);

    // Scrolled out of the box it is cut to, though still over the surface.
    layer->setFrame(Rect::makeXYWH(120, 0, 50, 50));
    step(10.02);
    EXPECT_FALSE(step(10.04));
    EXPECT_NEAR(0.22f, opt.effect_time, 1e-4f);

    layer->setFrame(Rect::makeXYWH(0, 0, 50, 50));
    EXPECT_TRUE(step(10.06));
    EXPECT_NEAR(0.22f, opt.effect_time, 1e-4f);
    EXPECT_TRUE(step(10.07));
    EXPECT_NEAR(0.24f, opt.effect_time, 1e-4f);

    opt.effect_speed = 0.0f;
    step(10.08);
    EXPECT_FALSE(step(10.09));
    EXPECT_NEAR(0.24f, opt.effect_time, 1e-4f);
}

TEST_F(SkipGlassSceneBuilderTests, AnEffectFollowsTheFingerAndTheDeviceAsFarAsItGoesByThem) {
    auto layer = effect(_content, 100, 100, 200, 100);
    auto deaf = effect(_content, 100, 100, 200, 100);
    auto& opt = layer->optical();
    opt.effect_speed = deaf->optical().effect_speed = 0.0f;
    opt.effect_senses = valdi_glass::kEffectSensesTouch | valdi_glass::kEffectSensesTilt;
    double at = 200.0;
    const auto step = [&] { return _root->stepFrameDirect(TimePoint(at += 1.0 / 60)); };
    const auto rest = [&] {
        for (int i = 0; i < 120; ++i) {
            if (!step()) return true;
        }
        return false;
    };
    step();
    ASSERT_TRUE(rest());
    EXPECT_FALSE(_root->needsProcessFrame());
    EXPECT_TRUE(_root->sensesDeviceTilt());

    _root->dispatchHoverEvent(Point::make(150, 175));
    EXPECT_TRUE(_root->needsProcessFrame());
    step();
    EXPECT_FLOAT_EQ(0.25f, opt.effect_touch.x);
    EXPECT_FLOAT_EQ(0.75f, opt.effect_touch.y);
    EXPECT_GT(opt.effect_touch_on, 0.0f);
    EXPECT_LT(opt.effect_touch_on, 1.0f);
    ASSERT_TRUE(rest());
    EXPECT_FLOAT_EQ(1.0f, opt.effect_touch_on);
    EXPECT_TRUE(_root->isTouchedForDeviceTilt());

    // Gone, it is let go of where it was last.
    _root->dispatchHoverEvent(std::nullopt);
    ASSERT_TRUE(rest());
    EXPECT_FLOAT_EQ(0.0f, opt.effect_touch_on);
    EXPECT_FLOAT_EQ(0.25f, opt.effect_touch.x);

    _root->setDeviceTilt({0.5f, -1.0f});
    ASSERT_TRUE(rest());
    EXPECT_FLOAT_EQ(-1.0f, build().effects[0].tilt_y);
    EXPECT_FLOAT_EQ(0.0f, deaf->optical().effect_tilt.x);
    EXPECT_FLOAT_EQ(0.0f, deaf->optical().effect_touch_on);
}

TEST_F(SkipGlassSceneBuilderTests, AnEffectOnATiltedWallMovesOnWhereTheWallIsSeen) {
    // The wall is far wider than the surface. Tilted, its end is drawn towards the middle, into sight.
    auto wall = box(_content, -1000, 0, 2400, 800);
    auto layer = effect(wall, 1450, 300, 100, 100);
    const auto step = [this](double seconds) { return _root->stepFrameDirect(TimePoint(100.0 + seconds)); };
    step(0.0);
    step(0.01);
    EXPECT_FALSE(step(0.02));
    EXPECT_FLOAT_EQ(0.0f, layer->optical().effect_time);
    wall->optical().tilt_y = 60.0f;
    step(0.03);
    EXPECT_TRUE(step(0.04));
    EXPECT_NEAR(0.01f, layer->optical().effect_time, 1e-4f);
    const auto scene = build();
    ASSERT_EQ(1u, scene.effects.size());
    EXPECT_TRUE(scene.in_plane(scene.effects[0].clip_id));
}

TEST_F(SkipGlassSceneBuilderTests, AGradientRunsWhereItIsToldToAndKeepsEveryStop) {
    auto card = box(_content, 10, 10, 100, 60);
    card->setBackgroundLinearGradient(
        {0.0f, 0.3f, 1.0f}, {Color::red(), Color::white(), Color::black()}, LinearGradientOrientationLeftRight);
    const auto scene = build();
    ASSERT_EQ(1u, scene.gradients.size());
    EXPECT_TRUE(scene.quads.empty());
    const auto& g = scene.gradients[0];
    EXPECT_EQ(3u, g.flags & valdi_glass::kGradientStopsMask);
    EXPECT_FLOAT_EQ(0.3f, g.positions[0][1]);
    EXPECT_FLOAT_EQ(0.0f, g.line_x0);
    EXPECT_FLOAT_EQ(30.0f, g.line_y0);
    EXPECT_FLOAT_EQ(100.0f, g.line_x1);
    EXPECT_FLOAT_EQ(30.0f, g.line_y1);
    EXPECT_FLOAT_EQ(1.0f, g.stops[0][0]);
    EXPECT_FLOAT_EQ(0.0f, g.stops[0][1]);
}

TEST_F(SkipGlassSceneBuilderTests, AGradientGoesAroundTheMiddleFromItsStart) {
    auto card = box(_content, 10, 20, 200, 60);
    // From the bottom, a quarter turn from the right.
    card->setBackgroundRadialGradient({0.0f, 1.0f}, {Color::red(), Color::black()}, GradientSweep{static_cast<Scalar>(M_PI_2)});
    const auto scene = build();
    ASSERT_EQ(1u, scene.gradients.size());
    const auto& g = scene.gradients[0];
    EXPECT_NE(0u, g.flags & valdi_glass::kGradientConicBit);
    EXPECT_EQ(0u, g.flags & valdi_glass::kGradientRadialBit);
    EXPECT_NEAR(100.0f, g.line_x0, 1e-3f);
    EXPECT_NEAR(30.0f, g.line_y0, 1e-3f);
    // The shader starts at the left.
    EXPECT_NEAR(0.25f, g.line_x1, 1e-4f);
}

// `x`, `y` from the center of `g`, as the shader takes its angle: in turns from its start.
static float turnsAt(const valdi_glass::GradientInstance& g, float x, float y) {
    const float t = std::atan2(y * g.line_y1, x) / (2.0f * static_cast<float>(M_PI)) + 0.5f + g.line_x1;
    return t - std::floor(t);
}

TEST_F(SkipGlassSceneBuilderTests, TheAnglesOfAGradientAreThoseOfTheScreenOrOfAnEllipse) {
    auto card = box(_content, 10, 20, 200, 60);
    const auto sweep = [&](bool isElliptical) {
        card->setBackgroundRadialGradient(
            {0.0f, 1.0f}, {Color::red(), Color::black()}, GradientSweep{static_cast<Scalar>(M_PI_4), isElliptical});
        return build().gradients.at(0);
    };
    const auto round = sweep(false);
    EXPECT_NEAR(1.0f / 8, turnsAt(round, 0, 10), 1e-4f);
    EXPECT_NEAR(1.0f / 8, turnsAt(round, 0, 50), 1e-4f);
    EXPECT_NEAR(1.0f / 4, turnsAt(round, -10, 10), 1e-4f);
    // It starts at the corner, and the other corners are a quarter turn apart.
    const auto stretched = sweep(true);
    EXPECT_NEAR(0.0f, turnsAt(stretched, 100, 30.001f), 1e-4f);
    EXPECT_NEAR(1.0f / 8, turnsAt(stretched, 0, 30), 1e-4f);
    EXPECT_NEAR(1.0f / 4, turnsAt(stretched, -100, 30), 1e-4f);
    EXPECT_NEAR(3.0f / 4, turnsAt(stretched, 100, -30), 1e-4f);
}

TEST_F(SkipGlassSceneBuilderTests, AColorOfAGradientCountsByItsOpacity) {
    auto card = box(_content, 10, 10, 100, 60);
    card->setBackgroundLinearGradient(
        {0.0f, 1.0f}, {Color::white().withAlphaRatio(0.2f), Color::red()}, LinearGradientOrientationLeftRight);
    const auto g = build().gradients.at(0);
    EXPECT_EQ(static_cast<uint32_t>(valdi_glass::GradientMixing::Encoded),
              (g.flags >> valdi_glass::kGradientMixingShift) & valdi_glass::kGradientMixingMask);
    EXPECT_NEAR(0.2f, g.stops[0][1], 1e-3f);
    EXPECT_NEAR(0.2f, g.stops[0][3], 1e-3f);
    EXPECT_FLOAT_EQ(1.0f, g.stops[1][0]);
}

TEST_F(SkipGlassSceneBuilderTests, EveryKindOfGradientMixesInWhatItIsToldTo) {
    const auto mixingOf = [](const valdi_glass::GradientInstance& g) {
        return static_cast<valdi_glass::GradientMixing>((g.flags >> valdi_glass::kGradientMixingShift) & valdi_glass::kGradientMixingMask);
    };
    const std::vector<Color> colors = {Color::white(), Color::black()};
    auto card = box(_content, 10, 10, 100, 60);
    auto text = label(_content, 10, 100, 300, 40, "g");
    auto shape = makeLayer<ShapeLayer>(_resources);
    shape->setFrame(Rect::makeXYWH(10, 200, 100, 100));
    Path path;
    path.addOval(Rect::makeXYWH(0, 0, 100, 60), true);
    shape->setPath(std::move(path));
    _content->addChild(shape);
    for (const auto interpolation : {GradientInterpolation::Oklab, GradientInterpolation::Linear}) {
        const auto expected = interpolation == GradientInterpolation::Oklab ? valdi_glass::GradientMixing::Oklab : valdi_glass::GradientMixing::Light;
        const auto check = [&]() {
            const auto scene = build();
            ASSERT_EQ(3u, scene.gradients.size());
            for (const auto& g : scene.gradients) {
                EXPECT_EQ(expected, mixingOf(g));
                // White and black have no color in either.
                EXPECT_NEAR(1.0f, g.stops[0][0], 1e-3f);
                EXPECT_NEAR(interpolation == GradientInterpolation::Oklab ? 0.0f : 1.0f, g.stops[0][1], 1e-3f);
                EXPECT_NEAR(0.0f, g.stops[1][0], 1e-3f);
            }
        };
        const auto down = LinearGradientOrientationTopBottom;
        card->setBackgroundLinearGradient({}, std::vector<Color>(colors), down, interpolation);
        text->setTextLinearGradient({}, std::vector<Color>(colors), down, interpolation);
        shape->setFillLinearGradient({}, std::vector<Color>(colors), down, interpolation);
        check();
        card->setBackgroundRadialGradient({}, std::vector<Color>(colors), std::nullopt, interpolation);
        text->setTextRadialGradient({}, std::vector<Color>(colors), GradientSweep{}, interpolation);
        shape->setFillRadialGradient({}, std::vector<Color>(colors), GradientSweep{}, interpolation);
        check();
    }
}

TEST_F(SkipGlassSceneBuilderTests, MoreStopsThanAnInstanceHoldsAreMixedAsTheOthersAre) {
    auto card = box(_content, 10, 10, 100, 60);
    std::vector<Color> colors;
    std::vector<Scalar> locations;
    for (int i = 0; i < 15; ++i) {
        colors.push_back(i % 2 == 0 ? Color::red() : Color::blue().withAlphaRatio(0.5f));
        locations.push_back(static_cast<Scalar>(i) / 14.0f);
    }
    card->setBackgroundLinearGradient(
        std::move(locations), std::move(colors), LinearGradientOrientationLeftRight, GradientInterpolation::Oklab);
    const auto g = build().gradients.at(0);
    ASSERT_EQ(8u, g.flags & valdi_glass::kGradientStopsMask);
    const auto red = valdi_glass::gradient_stop(valdi_glass::GradientMixing::Oklab, valdi_glass::ColorModel::Light, {1, 0, 0, 1});
    for (size_t i = 0; i < 8; ++i) {
        // Every other one of them.
        EXPECT_NEAR(red.r, g.stops[i][0], 1e-3f);
        EXPECT_NEAR(red.g, g.stops[i][1], 1e-3f);
        EXPECT_NEAR(1.0f, g.stops[i][3], 1e-3f);
    }
}

TEST_F(SkipGlassSceneBuilderTests, TheColorsOfAGradientAreThoseOfTheScene) {
    auto card = box(_content, 10, 10, 100, 60);
    card->setBackgroundLinearGradient(
        {}, {Color::red(), Color::black()}, LinearGradientOrientationLeftRight, GradientInterpolation::Oklab);
    const auto inSRGB = build().gradients.at(0);
    _colorModel = valdi_glass::ColorModel::Display;
    const auto inP3 = build().gradients.at(0);
    EXPECT_NEAR(0.62796f, inSRGB.stops[0][0], 1e-3f);
    EXPECT_NEAR(0.22486f, inSRGB.stops[0][1], 1e-3f);
    // The red of Display P3 has more color than any of sRGB.
    EXPECT_NEAR(0.64858f, inP3.stops[0][0], 2e-3f);
    EXPECT_GT(inP3.stops[0][1], 0.255f);
}

TEST_F(SkipGlassSceneBuilderTests, OneGradientRunsThroughAllOfAText) {
    auto text = label(_content, 10, 10, 300, 40, "gradient");
    text->setTextLinearGradient({0.0f, 1.0f}, {Color::red(), Color::black()}, LinearGradientOrientationLeftRight);
    const auto scene = build();
    EXPECT_TRUE(scene.mono_sprites.empty());
    ASSERT_EQ(8u, scene.gradients.size());
    const auto& first = scene.gradients[0];
    for (const auto& g : scene.gradients) {
        EXPECT_NE(0u, g.flags & valdi_glass::kGradientMaskedBit);
        EXPECT_NE(0u, g.atlas_serial);
        // Each glyph counts from its own corner; on the surface it is one line.
        EXPECT_NEAR(first.x + first.line_x0, g.x + g.line_x0, 0.01f);
        EXPECT_NEAR(first.x + first.line_x1, g.x + g.line_x1, 0.01f);
    }
}

TEST_F(SkipGlassSceneBuilderTests, TheShadowOfATextIsItsGlyphsBlurredUnderAllOfIt) {
    auto text = label(_content, 10, 10, 300, 40, "ab");
    text->setTextShadow(Color::red(), 4, 0.5f, 6, 8);
    const auto scene = build();
    ASSERT_EQ(4u, scene.mono_sprites.size());
    for (size_t i = 0; i < 2; ++i) {
        const auto& shadow = scene.mono_sprites[i];
        const auto& glyph = scene.mono_sprites[i + 2];
        EXPECT_FLOAT_EQ(0.5f, shadow.color_a);
        EXPECT_FLOAT_EQ(1.0f, glyph.color_a);
        // 12 pixels of blur on every side, moved by 6 and 8 pixels.
        EXPECT_NEAR(glyph.w + 24 / kDisplayScale, shadow.w, 0.01f);
        EXPECT_NEAR(glyph.h + 24 / kDisplayScale, shadow.h, 0.01f);
        EXPECT_NEAR(glyph.x + glyph.w * 0.5f + 6 / kDisplayScale, shadow.x + shadow.w * 0.5f, 0.51f);
        EXPECT_NEAR(glyph.y + glyph.h * 0.5f + 8 / kDisplayScale, shadow.y + shadow.h * 0.5f, 0.51f);
    }
}

TEST_F(SkipGlassSceneBuilderTests, TextLiesOnThePixelsAlsoWhereItIsClipped) {
    auto holder = box(_content, 20.3f, 30.2f, 200, 100, Color::transparent());
    label(holder, 0.1f, 0.1f, 180, 40, "minimum");
    for (bool clips : {false, true}) {
        holder->setClipsToBounds(clips);
        const auto scene = build();
        ASSERT_EQ(7u, scene.mono_sprites.size());
        for (const auto& glyph : scene.mono_sprites) {
            for (float edge : {glyph.x, glyph.y, glyph.w, glyph.h}) {
                EXPECT_NEAR(std::round(edge * kDisplayScale), edge * kDisplayScale, 1e-3f) << clips;
            }
        }
    }
}

TEST_F(SkipGlassSceneBuilderTests, AGlyphBeginsAtTheQuarterOfAPixelItIsAt) {
    auto text = label(_content, 10, 10, 100, 40, "a");
    const auto glyphAt = [&](float pixels) {
        text->setFrame(Rect::makeXYWH(10 + pixels / kDisplayScale, 10, 100, 40));
        return build().mono_sprites.at(0);
    };
    const auto first = glyphAt(0);
    EXPECT_NE(first.atlas_serial, glyphAt(0.25f).atlas_serial);
    EXPECT_NE(first.atlas_serial, glyphAt(0.5f).atlas_serial);
    const auto next = glyphAt(1);
    EXPECT_EQ(first.atlas_serial, next.atlas_serial);
    EXPECT_NEAR(first.x + 1 / kDisplayScale, next.x, 1e-3f);
    // Between two quarters it is at the nearer one.
    EXPECT_EQ(first.atlas_serial, glyphAt(0.1f).atlas_serial);
}

TEST_F(SkipGlassSceneBuilderTests, ALargeGlyphBeginsAtTheHalfOfAPixel) {
    auto text = label(_content, 10, 10, 200, 100, "a");
    const auto serialAt = [&](float pixels) {
        text->setFrame(Rect::makeXYWH(10 + pixels / kDisplayScale, 10, 200, 100));
        return build().mono_sprites.at(0).atlas_serial;
    };
    text->setTextFont(inter(40, 1));
    EXPECT_EQ(serialAt(0), serialAt(0.2f));
    EXPECT_NE(serialAt(0), serialAt(0.5f));
}

// The lines of runs in two sizes, which are shaped apart.
TEST_F(SkipGlassSceneBuilderTests, ASpaceIsThatOfTheTextWhateverStandsBeforeIt) {
    // The font of the text has no Greek: that comes from this one, whose space is wider.
    loadTestFont(_fontManager,
                 "Inter",
                 FontStyle(FontWidthNormal, FontWeightNormal, FontSlantUpright),
                 "../../valdi_glass/web/fonts/Inter.ttf",
                 true);
    const auto font = loadTestFont(_fontManager,
                                   "Montserrat",
                                   FontStyle(FontWidthNormal, FontWeightNormal, FontSlantUpright),
                                   "montserrat_regular.ttf",
                                   false,
                                   100,
                                   1);
    const auto widthOf = [&](const char* text) {
        TextLayoutBuilder builder(
            TextAlignLeft, TextOverflowEllipsis, Size::make(10000, 1000), 0, _fontManager, false, 1.0f);
        builder.append(text, font, TextLayoutLineHeight::multiple(1.0f), 0.0f, TextDecorationNone);
        return builder.build()->getBounds().width();
    };
    const auto space = widthOf("x x") - widthOf("x") - widthOf("x");
    EXPECT_NEAR(space, widthOf("\u03B2 x") - widthOf("\u03B2") - widthOf("x"), 0.5f);
    EXPECT_NEAR(space, widthOf("\u03B2 \u03B2") - widthOf("\u03B2") - widthOf("\u03B2"), 0.5f);
}

// Letter spacing is in points, on any display, and a space has it as a letter does.
TEST_F(SkipGlassSceneBuilderTests, TextIsWiderByItsSpacingForEachCharacter) {
    const std::pair<const char*, const char*> fonts[] = {
        {"Inter", "../../valdi_glass/web/fonts/Inter.ttf"},
        {"Roboto Mono", "../../valdi_glass/web/fonts/RobotoMono.ttf"},
        {"Montserrat", "montserrat_regular.ttf"},
    };
    for (const auto& [family, file] : fonts) {
        const auto font = loadTestFont(_fontManager, family, FontStyle(FontWidthNormal, FontWeightNormal, FontSlantUpright), file, false, 11, 1);
        for (const Scalar displayScale : {1.0f, 2.0f, 3.0f}) {
            const auto width = [&](const char* text, Scalar letterSpacing) {
                const auto size = TextLayer::measureText(Size::make(4000, 1000),
                                                         Valdi::StringBox::fromCString(text),
                                                         nullptr,
                                                         font,
                                                         TextAlignLeft,
                                                         TextDecorationNone,
                                                         TextOverflowEllipsis,
                                                         1,
                                                         TextLayoutLineHeight::multiple(1.0f),
                                                         letterSpacing,
                                                         false,
                                                         false,
                                                         0,
                                                         false,
                                                         displayScale,
                                                         1.0f,
                                                         _fontManager,
                                                         std::nullopt);
                return size.width / displayScale;
            };
            // Without the pairs that the font sets closer: the spacing is on top of all that.
            EXPECT_NEAR(width("LIQUID GLASS", 0) + 12 * 2, width("LIQUID GLASS", 2), 0.51f) << family << displayScale;
            EXPECT_NEAR(width("LIQUID GLASS", 0) - 12 * 0.5f, width("LIQUID GLASS", -0.5f), 0.51f) << family << displayScale;
        }
    }
}

TEST_F(SkipGlassSceneBuilderTests, ALineBreaksWhereItMayAndNotWhereItsRunsMeet) {
    const auto lines = [&](std::vector<std::pair<const char*, float>> runs, float width, int maxLines = 0) {
        TextLayoutBuilder builder(
            TextAlignLeft, TextOverflowEllipsis, Size::make(width, 10000), maxLines, _fontManager, false, 1.0f);
        builder.setIncludeSegments(true);
        for (const auto& [text, size] : runs) {
            builder.append(text, inter(size, 1), TextLayoutLineHeight::multiple(1.0f), 0.0f, TextDecorationNone);
        }
        const auto layout = builder.build();
        std::vector<TextLayoutEntrySegment> segments;
        for (const auto& entry : layout->getEntries()) {
            segments.insert(segments.end(), entry.segments.begin(), entry.segments.end());
        }
        std::vector<std::string> out;
        float top = -100;
        for (const auto& segment : segments) {
            // Runs of a line differ in height by a point or two.
            if (segment.bounds.top > top + 10) {
                out.emplace_back();
                top = segment.bounds.top;
            }
            out.back() += segment.characters;
        }
        return out;
    };
    using Lines = std::vector<std::string>;
    const float word = widthOf("one two", 20, 1);
    // Neither a comma nor the rest of a word begins a line.
    EXPECT_EQ((Lines{"one", "two, six"}), lines({{"one two", 20}, {", six", 21}}, word + 2));
    EXPECT_EQ((Lines{"one", "twofold"}), lines({{"one two", 20}, {"fold", 21}}, word + 2));
    // Several runs that belong together go together.
    EXPECT_EQ((Lines{"one", "two!?"}), lines({{"one two", 20}, {"!", 21}, {"?", 22}}, word + 5));
    // Between words it breaks as within a run.
    EXPECT_EQ((Lines{"one two", "six"}), lines({{"one two", 20}, {" six", 21}}, word + 2));
    // With no place to break the runs are parted after all.
    EXPECT_EQ((Lines{"onetwo", "fold"}), lines({{"onetwo", 20}, {"fold", 21}}, widthOf("onetwo", 20, 1) + 2));
    // The last line that there may be is cut instead.
    EXPECT_EQ(1u, lines({{"one two", 20}, {"fold", 21}}, word + 2, 1).size());
}

TEST_F(SkipGlassSceneBuilderTests, TextThatComesToRestIsLaidOnThePixelsAgain) {
    auto text = label(_content, 10, 10, 200, 40, "minimum");
    const auto places = [&] {
        std::vector<std::pair<float, uint32_t>> out;
        for (const auto& glyph : build().mono_sprites) out.emplace_back(glyph.x, glyph.atlas_serial);
        return out;
    };
    const auto atRest = places();
    text->setScaleX(0.9f);
    text->setScaleY(0.9f);
    const auto pressed = places();
    text->setScaleX(1);
    text->setScaleY(1);
    EXPECT_EQ(atRest, places());
    text->setScaleX(0.9f);
    text->setScaleY(0.9f);
    EXPECT_EQ(pressed, places());
}

TEST_F(SkipGlassSceneBuilderTests, AShadowWithoutBlurLeavesTheTextWhereItIs) {
    auto text = label(_content, 10, 10, 200, 40, "minimum");
    const auto plain = build().mono_sprites;
    text->setTextShadow(Color::black(), 0, 1.0f, 0, 2);
    const auto shadowed = build().mono_sprites;
    ASSERT_EQ(plain.size() * 2, shadowed.size());
    for (size_t i = 0; i < plain.size(); ++i) {
        EXPECT_EQ(plain[i].atlas_serial, shadowed[plain.size() + i].atlas_serial);
        EXPECT_EQ(plain[i].x, shadowed[plain.size() + i].x);
    }
}

TEST_F(SkipGlassSceneBuilderTests, WithoutRoomForItsPictureAGlyphIsDrawnFromAnotherOfIts) {
    auto text = label(_content, 10, 10, 100, 40, "a");
    const auto held = build().mono_sprites.at(0);
    text->setFrame(Rect::makeXYWH(10.25f, 10, 100, 40));

    _atlas.begin_frame();
    _atlas.use_glyph_at((held.u0 + held.u1) / 2, (held.v0 + held.v1) / 2);
    const std::vector<uint8_t> ink(1000 * 8, 0xFF);
    for (auto [width, height] : {std::pair{1000, 8}, {100, 8}, {4, 4}, {1, 1}}) {
        for (uint64_t i = 0; _atlas.insert_r8_glyph(valdi_glass::TextAtlas::hashed_key((uint64_t(width) << 32) | i),
                                                    width, height, 0, 0, 0, ink.data()) != nullptr; ++i) {
        }
    }
    GlassScene scene;
    _builder.buildScene(*_root, scene, _atlas, 400, 800, kDisplayScale);
    ASSERT_EQ(1u, scene.mono_sprites.size());
    EXPECT_EQ(held.atlas_serial, scene.mono_sprites[0].atlas_serial);
    EXPECT_NEAR(held.x, scene.mono_sprites[0].x, 0.51f);

    // With room it gets its own.
    EXPECT_NE(held.atlas_serial, build().mono_sprites.at(0).atlas_serial);
}

TEST_F(SkipGlassSceneBuilderTests, ALineOfTextStandsOnAPixelOfTheScreen) {
    _resources->setPixelsPerScreenPixel(2);
    auto text = label(_content, 10, 10, 100, 40, "HH");
    for (float y : {10.0f, 10.5f, 11.0f, 11.3f, 11.7f}) {
        text->setFrame(Rect::makeXYWH(10, y, 100, 40));
        const auto glyph = build().mono_sprites.at(0);
        // The foot of an H, which has no overshoot. A pixel of the screen is a point here.
        EXPECT_NEAR(std::round(glyph.y + glyph.h), glyph.y + glyph.h, 1e-3f) << y;
    }
}

TEST_F(SkipGlassSceneBuilderTests, AFontIsDrawnForTheSizeInPointsAtEachDensity) {
    const auto small = inter(12, 1)->typeface();
    EXPECT_EQ(small, small->atOpticalSize(10));
    EXPECT_NE(small, small->atOpticalSize(20));
    EXPECT_EQ(small->atOpticalSize(20), small->atOpticalSize(20.1f));
    EXPECT_NE(small->atOpticalSize(20), small->atOpticalSize(28));
    EXPECT_EQ(small->atOpticalSize(32), small->atOpticalSize(40));
    // As many pixels, and not the same glyphs.
    EXPECT_NE(inter(16, 2)->getFontId(), inter(32, 1)->getFontId());
    for (float size : {11.0f, 17.0f, 28.0f}) {
        EXPECT_NEAR(widthOf("Language", size, 2), widthOf("Language", size, 3), 0.1f) << size;
    }
}

TEST_F(SkipGlassSceneBuilderTests, LettersAreSetCloserInTheMiddleSizes) {
    // From the first ink to the last it measures 73.2 points on a phone, and 76.3 with the letters as
    // far apart as they are at 12.
    auto text = label(_content, 10, 10, 200, 40, "Language");
    text->setTextFont(inter(17, kDisplayScale));
    const auto scene = build();
    ASSERT_EQ(8u, scene.mono_sprites.size());
    const auto& last = scene.mono_sprites.back();
    EXPECT_NEAR(73.2f, last.x + last.w - scene.mono_sprites.front().x, 1.1f);
    // For their size they take the most room when small, and a space as much as a letter gains.
    EXPECT_GT(widthOf("Language", 10, 3) / 10, widthOf("Language", 17, 3) / 17);
    const auto space = [&](float size) { return widthOf("n n", size, 3) - 2 * widthOf("n", size, 3); };
    EXPECT_NEAR(space(12) * 17 / 12 - 0.43f, space(17), 0.1f);
}

TEST_F(SkipGlassSceneBuilderTests, ATapDuringASlowFrameIsNoLongPress) {
    const auto pressed = addLongPressGesture(box(_content, 0, 0, 100, 100));
    const auto start = _root->resolveTouchTime(Valdi::TimePoint::fromSeconds(10));
    const auto touch = [&](TouchEventType type, double after) {
        const auto at = Point::make(50, 50);
        _root->dispatchTouchEvent(TouchEvent(type, at, at, Vector::makeEmpty(), 1, 0, {},
                                             start + Duration::fromSeconds(after), Duration(), nullptr));
    };
    const auto frame = [&](double after) { _root->stepFrameDirect(Valdi::TimePoint::fromSeconds(10 + after)); };

    // The finger lifted after 0.06 seconds, which is heard only after the frame that follows the slow one.
    touch(TouchEventTypeDown, 0);
    frame(0.01);
    frame(0.9);
    touch(TouchEventTypeUp, 0.06);
    frame(0.92);
    EXPECT_EQ(0, pressed->counter);

    // One that stays down presses long, a few frames after the slow one.
    touch(TouchEventTypeDown, 2);
    frame(2.9);
    EXPECT_EQ(0, pressed->counter);
    for (int i = 1; i <= 10; ++i) {
        frame(2.9 + i * 0.016);
    }
    EXPECT_LT(0, pressed->counter);
}

// A frame between two moves can be later than the second of them.
TEST_F(SkipGlassSceneBuilderTests, FramesBetweenMovesSayNothingOfTheSpeedOfAFinger) {
    float speed = 0;
    const auto listen = [&](const auto& gesture, float top) {
        gesture->setListener([&](const auto&, auto, const DragEvent& event) { speed = std::fabs(event.velocity.dy); });
        box(_content, 0, top, 400, 400)->addGestureRecognizer(gesture);
    };
    listen(Valdi::makeShared<DragGestureRecognizer>(_resources->getGesturesConfiguration()), 0);
    listen(Valdi::makeShared<ScrollGestureRecognizer>(_resources->getGesturesConfiguration()), 400);

    double clock = 10;
    // How much later than the next move the frame is; without one, nothing is.
    for (std::optional<double> late : {std::optional<double>(), std::optional(0.002), std::optional(0.011), std::optional(0.02)}) {
        for (float bottom : {300.0f, 700.0f}) {
            clock += 5;
            const auto start = _root->resolveTouchTime(Valdi::TimePoint::fromSeconds(clock));
            const auto touch = [&](TouchEventType type, int step, double after) {
                const auto at = Point::make(50, bottom - static_cast<float>(step) * 16);
                _root->dispatchTouchEvent(TouchEvent(type, at, at, Vector::makeEmpty(), 1, 0, {},
                                                     start + Duration::fromSeconds(after), Duration(), nullptr));
            };
            touch(TouchEventTypeDown, 0, 0);
            for (int i = 1; i <= 8; ++i) {
                touch(TouchEventTypeMoved, i, i * 0.016);
                if (i > 2) {
                    EXPECT_NEAR(1000, speed, 20) << "from " << bottom << ", step " << i << ", late by " << late.value_or(0);
                }
                if (late) {
                    _root->stepFrameDirect(Valdi::TimePoint::fromSeconds(clock + (i + 1) * 0.016 + *late));
                }
            }
            // It lifts where it was last. A scroll goes on with the speed that it had.
            touch(TouchEventTypeUp, 8, 8 * 0.016 + 0.004);
            if (bottom > 400) {
                EXPECT_GT(speed, 500) << "late by " << late.value_or(0);
            }
        }
    }
}

TEST_F(SkipGlassSceneBuilderTests, EnlargedTextIsRasterisedAtTheSizeItIsShownAt) {
    auto text = label(_content, 10, 10, 100, 40, "a");
    const auto texels = [](const valdi_glass::MonoSpriteInstance& sprite) {
        return (sprite.u1 - sprite.u0) * static_cast<float>(valdi_glass::TextAtlas::kAtlasSize);
    };
    const auto plain = build();
    ASSERT_EQ(1u, plain.mono_sprites.size());
    text->setScaleX(3);
    text->setScaleY(3);
    const auto scaled = build();
    ASSERT_EQ(1u, scaled.mono_sprites.size());
    const auto& glyph = scaled.mono_sprites[0];
    EXPECT_NEAR(plain.mono_sprites[0].w * 3, glyph.w, 1.5f);
    // Never less than 0.95 texels for a pixel.
    EXPECT_GT(texels(glyph), glyph.w * kDisplayScale * 0.95f);
    EXPECT_LT(texels(glyph), glyph.w * kDisplayScale * 1.3f);

    // What is pressed a little smaller keeps its picture.
    text->setScaleX(0.96f);
    text->setScaleY(0.96f);
    const auto pressed = build();
    EXPECT_EQ(plain.mono_sprites[0].atlas_serial, pressed.mono_sprites.at(0).atlas_serial);
}

TEST_F(SkipGlassSceneBuilderTests, AShapeIsFilledWithItsGradient) {
    auto shape = makeLayer<ShapeLayer>(_resources);
    shape->setFrame(Rect::makeXYWH(20, 20, 40, 40));
    Path path;
    path.moveTo(0, 0);
    path.lineTo(40, 0);
    path.lineTo(20, 40);
    path.close();
    shape->setPath(std::move(path));
    shape->setFillLinearGradient({0.0f, 1.0f}, {Color::red(), Color::black()}, LinearGradientOrientationTopBottom);
    _content->addChild(shape);
    const auto scene = build();
    ASSERT_GE(scene.gradients.size(), 1u);
    const auto& g = scene.gradients[0];
    EXPECT_NE(0u, g.flags & valdi_glass::kGradientMaskedBit);
    // The mask has room around the path; the gradient does not start until the path does.
    EXPECT_NEAR(20.0f, g.y + g.line_y0, 0.01f);
    EXPECT_NEAR(60.0f, g.y + g.line_y1, 0.01f);
}

// Where its layer stands on whole pixels, a pixel of the picture is one of the screen: it is neither squeezed nor drawn between two of them.
TEST_F(SkipGlassSceneBuilderTests, aPathIsDrawnOnThePixelsOfTheScreen) {
    auto shape = makeLayer<ShapeLayer>(_resources);
    shape->setFrame(Rect::makeXYWH(20.5f, 32, 40, 40));
    Path path;
    path.moveTo(0.3f, 0.9f);
    path.lineTo(33.3f, 0.9f);
    path.lineTo(20, 27.7f);
    path.close();
    shape->setPath(std::move(path));
    shape->setFillColor(Color::red());
    _content->addChild(shape);
    const auto scene = build();
    ASSERT_EQ(1u, scene.mono_sprites.size());
    const auto& sprite = scene.mono_sprites[0];
    for (const float edge : {sprite.x, sprite.y, sprite.w, sprite.h}) {
        EXPECT_NEAR(std::round(edge * kDisplayScale), edge * kDisplayScale, 1e-3f);
    }
    EXPECT_LE(sprite.x, 20.5f + 0.3f - 1);
    EXPECT_LE(sprite.y, 32 + 0.9f - 1);
    EXPECT_GE(sprite.x + sprite.w, 20.5f + 33.3f + 1);
    EXPECT_GE(sprite.y + sprite.h, 32 + 27.7f + 1);
}

// Two boxes, both clockwise, one in the other: all of it by the winding rule, a frame by the even-odd one.
TEST_F(SkipGlassSceneBuilderTests, AShapeFilledEvenOddHasAHole) {
    auto shape = makeLayer<ShapeLayer>(_resources);
    shape->setFrame(Rect::makeXYWH(20, 20, 40, 40));
    Path path;
    path.addRect(Rect::makeXYWH(0, 0, 40, 40), true);
    path.addRect(Rect::makeXYWH(10, 10, 20, 20), true);
    shape->setPath(std::move(path));
    shape->setFillColor(Color::red());
    _content->addChild(shape);

    // How much of the shape's middle, and of a place in the frame, is covered.
    const auto covered = [&] {
        const auto scene = build();
        EXPECT_EQ(1u, scene.mono_sprites.size());
        const auto& sprite = scene.mono_sprites.at(0);
        const auto at = [&](float x, float y) {
            const float u = sprite.u0 + (sprite.u1 - sprite.u0) * (x - sprite.x) / sprite.w;
            const float v = sprite.v0 + (sprite.v1 - sprite.v0) * (y - sprite.y) / sprite.h;
            const auto size = valdi_glass::TextAtlas::kAtlasSize;
            return static_cast<int>(_atlas.pixels()[static_cast<size_t>(v * size) * size + static_cast<size_t>(u * size)]);
        };
        return std::make_pair(at(40, 40), at(25, 40));
    };
    EXPECT_EQ(std::make_pair(255, 255), covered());
    shape->setFillsEvenOdd(true);
    EXPECT_EQ(std::make_pair(0, 255), covered());
}

// The box of a scene has corners that are parts of circles: an ellipse is none, a circle and a capsule are.
TEST_F(SkipGlassSceneBuilderTests, AnEllipseIsNoBoxWithRoundCorners) {
    auto shape = makeLayer<ShapeLayer>(_resources);
    shape->setFrame(Rect::makeXYWH(20, 20, 80, 40));
    shape->setFillColor(Color::red());
    _content->addChild(shape);
    // How much of a place in the frame is covered, or -1 when it is drawn as a box.
    const auto covered = [&](float x, float y, float width, float rx, float ry) {
        Path path;
        path.addRoundRect(Rect::makeXYWH(0, 0, width, 40), rx, ry, true);
        shape->setPath(std::move(path));
        const auto scene = build();
        if (scene.mono_sprites.empty()) return -1;
        const auto& sprite = scene.mono_sprites.at(0);
        const float u = sprite.u0 + (sprite.u1 - sprite.u0) * (20 + x - sprite.x) / sprite.w;
        const float v = sprite.v0 + (sprite.v1 - sprite.v0) * (20 + y - sprite.y) / sprite.h;
        const auto size = valdi_glass::TextAtlas::kAtlasSize;
        return static_cast<int>(_atlas.pixels()[static_cast<size_t>(v * size) * size + static_cast<size_t>(u * size)]);
    };
    EXPECT_EQ(-1, covered(0, 0, 40, 20, 20));
    EXPECT_EQ(-1, covered(0, 0, 80, 20, 20));
    EXPECT_EQ(255, covered(40, 3, 80, 40, 20));
    // In a capsule this is well inside.
    EXPECT_EQ(0, covered(8, 6, 80, 40, 20));
}

// A curve is cut into as many straight parts as its size needs: with a fixed number, a large one has visible corners.
TEST_F(SkipGlassSceneBuilderTests, ACurveIsRoundInEverySize) {
    auto shape = makeLayer<ShapeLayer>(_resources);
    shape->setFillColor(Color::red());
    _content->addChild(shape);
    for (const float height : {12.0f, 60.0f, 240.0f, 480.0f}) {
        const float width = height * 0.75f;
        shape->setFrame(Rect::makeXYWH(4, 4, width, height));
        Path path;
        path.addRoundRect(Rect::makeXYWH(0, 0, width, height), width / 2, height / 2, true);
        shape->setPath(std::move(path));
        const auto scene = build();
        ASSERT_EQ(1u, scene.mono_sprites.size());
        const auto& sprite = scene.mono_sprites[0];
        const auto size = valdi_glass::TextAtlas::kAtlasSize;
        const auto left = static_cast<size_t>(std::lround(sprite.u0 * size)), right = static_cast<size_t>(std::lround(sprite.u1 * size));
        const auto top = static_cast<size_t>(std::lround(sprite.v0 * size)), bottom = static_cast<size_t>(std::lround(sprite.v1 * size));
        const float scale = static_cast<float>(bottom - top) / sprite.h;
        // How much of each row is covered is as long as the ellipse is there. Its ends are nearly flat, and left out.
        for (auto row = top; row < bottom; row++) {
            const float y = (static_cast<float>(row - top) + 0.5f) / scale + sprite.y - 4;
            const float away = 2 * y / height - 1;
            if (std::fabs(away) > 0.8f) continue;
            float covered = 0;
            for (auto x = left; x < right; x++) covered += static_cast<float>(_atlas.pixels()[row * size + x]) / 255.0f;
            EXPECT_NEAR(width * std::sqrt(1 - away * away) * scale, covered, 0.5f) << height << " at " << y;
        }
    }
}

// The spring of a blur swings past its end; the frame must not pay for a deeper capture then.
TEST_F(SkipGlassSceneBuilderTests, AGlassIsBlurredNoFurtherThanItWasAskedToBe) {
    auto glass = makeLayer<LiquidGlassLayer>(_resources);
    glass->setFrame(Rect::makeXYWH(20, 20, 40, 40));
    _content->addChild(glass);
    glass->optical().most_blur_lod = 3.0f;
    glass->optical().blur_lod = 3.03f;
    ASSERT_EQ(1u, build().glasses.size());
    EXPECT_FLOAT_EQ(3.0f, build().glasses[0].blur_lod);
    glass->optical().blur_lod = 1.2f;
    EXPECT_FLOAT_EQ(1.2f, build().glasses[0].blur_lod);
}

} // namespace
} // namespace snap::drawing
