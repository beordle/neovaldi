#include <gtest/gtest.h>

#include "TestFontUtils.hpp"
#include "snap_drawing/cpp/Layers/EditableTextLayer.hpp"
#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "snap_drawing/cpp/Text/FontManager.hpp"
#include "snap_drawing/cpp/Text/TextCaretMap.hpp"
#include "snap_drawing/cpp/Text/TextLayoutBuilder.hpp"
#include "snap_drawing/cpp/Text/TextLineBreaker.hpp"
#include "snap_drawing/cpp/Utils/UTFUtils.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"

#include <string>
#include <vector>

using namespace Valdi;

namespace snap::drawing {

namespace {

class SilentTextInputHost : public ITextInputHost {
public:
    void beginTextInput(const Ref<TextInputSession>& newSession) override {
        session = newSession;
    }

    void endTextInput(const Ref<TextInputSession>& /*session*/) override {
    }

    void setSelection(const Ref<TextInputSession>& /*session*/, TextInputRange /*selection*/) override {
    }

    void setText(const Ref<TextInputSession>& /*session*/,
                 const Valdi::StringBox& text,
                 TextInputRange /*selection*/) override {
        texts.emplace_back(text.slowToString());
    }

    Ref<TextInputSession> session;
    std::vector<std::string> texts;
};

} // namespace

/** Fields with a real font, where the places of the characters are what is tested. */
class EditableTextLayoutTests : public ::testing::Test {
protected:
    void SetUp() override {
        _fontManager = makeShared<FontManager>(ConsoleLogger::getLogger());
        _font = loadTestFont(_fontManager,
                             "Test Sans",
                             FontStyle(FontWidthNormal, FontWeightNormal, FontSlantUpright),
                             "NotoSans-Regular.ttf");
        _resources = makeShared<Resources>(_fontManager, 1.0f, ConsoleLogger::getLogger());
        _root = makeLayer<LayerRoot>(_resources);
        _content = makeLayer<Layer>(_resources);
        _root->setContentLayer(_content, ContentLayerSizingModeMatchSize);
        _host = makeShared<SilentTextInputHost>();
        _root->setTextInputHost(_host);
        _field = makeLayer<EditableTextLayer>(_resources);
        _field->getTextLayer().setTextFont(_font);
        _content->addChild(_field);
    }

    void TearDown() override {
        _field = nullptr;
        _content = nullptr;
        _root->destroy();
        _root = nullptr;
    }

    Ref<TextCaretMap> layOut(const std::string& text,
                             Scalar width,
                             TextAlign textAlign = TextAlignLeft,
                             LineBreakStrategy strategy = LineBreakStrategy::ByWordOrCharacter) {
        TextLayoutBuilder builder(
            textAlign, TextOverflowEllipsis, Size::make(width, 10000), 0, _fontManager, false, 1.0f);
        builder.setLineBreakStrategy(strategy);
        builder.setIncludeCaretMap(true);
        builder.append(text, _font, TextLayoutLineHeight::multiple(1.0f), 0, TextDecorationNone);
        return builder.build()->getCaretMap();
    }

    /** The text of each line, as the offsets of the caret map divide it. For ASCII text. */
    static std::vector<std::string> linesOf(const Ref<TextCaretMap>& map, const std::string& text) {
        std::vector<std::string> lines(map->getLines().size());
        for (const auto& cluster : map->getClusters()) {
            lines[cluster.line] +=
                text.substr(static_cast<size_t>(cluster.start), static_cast<size_t>(cluster.end - cluster.start));
        }
        return lines;
    }

    Scalar widthOf(const std::string& text) {
        return layOut(text, 100000)->getCaretRect(static_cast<int32_t>(text.size())).left;
    }

    void edit(const std::string& text, int32_t start, int32_t end) {
        _host->session->update(StringCache::getGlobal().makeString(text), TextInputRange{start, end}, TextInputRange{});
    }

    void makeTextView(Scalar width, Scalar height) {
        _field->setNumberOfLines(0);
        _field->setClosesWhenReturnKeyPressed(false);
        _field->getTextLayer().setTextVerticalAlignment(TextVerticalAlignmentTop);
        _field->setFrame(Rect::makeXYWH(0, 0, width, height));
    }

    Ref<FontManager> _fontManager;
    Ref<Font> _font;
    Ref<Resources> _resources;
    Ref<LayerRoot> _root;
    Ref<Layer> _content;
    Ref<SilentTextInputHost> _host;
    Ref<EditableTextLayer> _field;
};

TEST_F(EditableTextLayoutTests, caretMapFollowsWrapsNewlinesAndEmptyLines) {
    const std::string text = "aaa bbb\n\nccc\n";
    auto map = layOut(text, widthOf("aaa b"));

    ASSERT_EQ(std::vector<std::string>({"aaa ", "bbb\n", "\n", "ccc\n", ""}), linesOf(map, text));
    const auto lineHeight = map->getLines()[0].bottom;
    ASSERT_GT(lineHeight, 0);
    for (size_t i = 0; i < map->getLines().size(); i++) {
        ASSERT_NEAR(lineHeight * static_cast<Scalar>(i), map->getLines()[i].top, 0.01f);
    }

    // Before the space that the wrap swallowed, and after it
    ASSERT_EQ(widthOf("aaa"), map->getCaretRect(3).left);
    ASSERT_EQ(0, map->getCaretRect(3).top);
    ASSERT_EQ(0, map->getCaretRect(4).left);
    ASSERT_NEAR(lineHeight, map->getCaretRect(4).top, 0.01f);
    // The empty line in the middle, and the one at the end
    ASSERT_EQ(0, map->getCaretRect(8).left);
    ASSERT_NEAR(lineHeight * 2, map->getCaretRect(8).top, 0.01f);
    ASSERT_NEAR(lineHeight * 4, map->getCaretRect(13).top, 0.01f);
}

TEST_F(EditableTextLayoutTests, caretMapFindsOffsetsByLineThenByX) {
    const std::string text = "aaa bbb\n\nccc";
    auto map = layOut(text, widthOf("aaa b"));
    const auto lineHeight = map->getLines()[0].bottom;
    const auto at = [&](Scalar x, Scalar line) {
        return map->getOffsetAtPoint(Point::make(x, lineHeight * (line + 0.5f)));
    };

    ASSERT_EQ(0, at(-5, 0));
    ASSERT_EQ(1, at(widthOf("a") + 1, 0));
    ASSERT_EQ(3, at(1000, 0));
    ASSERT_EQ(4, at(0, 1));
    ASSERT_EQ(5, at(widthOf("b") + 1, 1));
    ASSERT_EQ(7, at(1000, 1));
    ASSERT_EQ(8, at(50, 2));
    ASSERT_EQ(10, at(widthOf("c"), 3));
    // Above the first line and below the last
    ASSERT_EQ(1, at(widthOf("a"), -4));
    ASSERT_EQ(12, at(1000, 40));
}

TEST_F(EditableTextLayoutTests, caretMapMovesByLine) {
    const std::string text = "aaa bbb\n\nccc";
    auto map = layOut(text, widthOf("aaa b"));
    const auto x = widthOf("aa") - 1;

    ASSERT_EQ(6, map->getOffsetAfterMotion(2, TextCaretMotion::NextLine, x));
    ASSERT_EQ(8, map->getOffsetAfterMotion(6, TextCaretMotion::NextLine, x));
    ASSERT_EQ(11, map->getOffsetAfterMotion(8, TextCaretMotion::NextLine, x));
    ASSERT_EQ(12, map->getOffsetAfterMotion(11, TextCaretMotion::NextLine, x));
    ASSERT_EQ(8, map->getOffsetAfterMotion(11, TextCaretMotion::PreviousLine, x));
    ASSERT_EQ(2, map->getOffsetAfterMotion(6, TextCaretMotion::PreviousLine, x));
    ASSERT_EQ(0, map->getOffsetAfterMotion(2, TextCaretMotion::PreviousLine, x));

    ASSERT_EQ(3, map->getOffsetAfterMotion(1, TextCaretMotion::LineEnd, 0));
    ASSERT_EQ(0, map->getOffsetAfterMotion(1, TextCaretMotion::LineStart, 0));
    ASSERT_EQ(7, map->getOffsetAfterMotion(4, TextCaretMotion::LineEnd, 0));
    ASSERT_EQ(4, map->getOffsetAfterMotion(7, TextCaretMotion::LineStart, 0));
    ASSERT_EQ(8, map->getOffsetAfterMotion(8, TextCaretMotion::LineEnd, 0));

    // A word cut in two: its first line ends before the character whose far side is the next line's start
    auto cut = layOut("aaaaaa", widthOf("aaa") + 1);
    ASSERT_EQ(2, cut->getOffsetAfterMotion(0, TextCaretMotion::LineEnd, 0));
    ASSERT_EQ(2, cut->getOffsetAfterMotion(6, TextCaretMotion::PreviousLine, widthOf("aaa")));

    auto trailing = layOut("a\n", 100);
    ASSERT_EQ(2, trailing->getOffsetAfterMotion(1, TextCaretMotion::NextLine, 0));
    ASSERT_EQ(2, trailing->getOffsetAfterMotion(2, TextCaretMotion::LineStart, 0));
    ASSERT_EQ(2, trailing->getOffsetAfterMotion(2, TextCaretMotion::LineEnd, 0));
}

TEST_F(EditableTextLayoutTests, movingByLineKeepsToItsColumn) {
    makeTextView(200, 60);
    _field->setFocused(true);
    edit("aaaa\na\naaaa", 4, 4);

    const auto move = [&](int32_t offset, TextCaretMotion motion) {
        const auto moved = _host->session->getOffsetAfterMotion(offset, motion);
        edit("aaaa\na\naaaa", moved, moved);
        return moved;
    };
    ASSERT_EQ(6, move(4, TextCaretMotion::NextLine));
    ASSERT_EQ(11, move(6, TextCaretMotion::NextLine));
    ASSERT_EQ(6, move(11, TextCaretMotion::PreviousLine));
    // Moved some other way in between, it starts from where the caret is
    edit("aaaa\na\naaaa", 5, 5);
    edit("aaaa\na\naaaa", 6, 6);
    ASSERT_EQ(8, move(6, TextCaretMotion::NextLine));
}

TEST_F(EditableTextLayoutTests, caretMapSelectsOneRectangleALine) {
    const std::string text = "aaa bbb\n\nccc";
    auto map = layOut(text, widthOf("aaa b"));

    const auto rects = map->getRangeRects(1, 11);

    ASSERT_EQ(4u, rects.size());
    ASSERT_EQ(widthOf("a"), rects[0].left);
    ASSERT_EQ(widthOf("aaa"), rects[0].right);
    ASSERT_EQ(0, rects[1].left);
    // The empty line shows as selected too
    ASSERT_GT(rects[2].width(), 0);
    ASSERT_EQ(widthOf("cc"), rects[3].right);
    for (size_t i = 1; i < rects.size(); i++) {
        ASSERT_NEAR(rects[i - 1].bottom, rects[i].top, 0.01f);
    }
    ASSERT_TRUE(map->getRangeRects(3, 3).empty());
}

TEST_F(EditableTextLayoutTests, caretMapAlignsEmptyLinesAsTheirText) {
    ASSERT_EQ(50, layOut("a\n", 100, TextAlignCenter)->getCaretRect(2).left);
    ASSERT_EQ(100, layOut("a\n", 100, TextAlignRight)->getCaretRect(2).left);
    ASSERT_EQ(100, layOut("a", 100, TextAlignRight)->getCaretRect(1).left);
}

/** The caret starts at the right of three right-to-left letters and moves left. */
static void expectCaretMovesLeft(const Ref<TextCaretMap>& map) {
    const auto start = map->getCaretRect(0).left;
    const auto end = map->getCaretRect(3).left;
    ASSERT_GT(start, map->getCaretRect(1).left);
    ASSERT_GT(map->getCaretRect(1).left, end);
    ASSERT_EQ(0, end);
    ASSERT_EQ(0, map->getOffsetAtPoint(Point::make(start, 5)));
    ASSERT_EQ(3, map->getOffsetAtPoint(Point::make(0, 5)));
}

TEST_F(EditableTextLayoutTests, caretMapReadsRightToLeftClusters) {
    std::vector<TextCaretCluster> clusters;
    for (int32_t i = 0; i < 3; i++) {
        auto& cluster = clusters.emplace_back();
        cluster.start = i;
        cluster.end = i + 1;
        cluster.line = 0;
        cluster.left = static_cast<Scalar>(20 - i * 10);
        cluster.right = cluster.left + 10;
        cluster.isRightToLeft = true;
        cluster.isPlaced = true;
    }
    expectCaretMovesLeft(makeShared<TextCaretMap>(std::vector<TextCaretLine>{TextCaretLine{0, 20, 0}}, std::move(clusters)));
}

#ifdef SNAP_DRAWING_BACKEND_GLASS
// Skia lays out no character that no font has, and the test font has no right-to-left script. The glass backend
// gives such a character room.
TEST_F(EditableTextLayoutTests, caretMapFollowsRightToLeftText) {
    expectCaretMovesLeft(layOut("\xD7\x90\xD7\x91\xD7\x92", 1000));
}
#endif

TEST_F(EditableTextLayoutTests, wordsLongerThanALineAreCutAndNothingIsLeftOut) {
    const std::string text = "ab aaaaaaaaaa";
    auto map = layOut(text, widthOf("aaaa"));

    ASSERT_EQ(std::vector<std::string>({"ab ", "aaaa", "aaaa", "aa"}), linesOf(map, text));
    // Even where no character has room
    ASSERT_EQ(3u, layOut("mmm", 1)->getLines().size());
}

TEST_F(EditableTextLayoutTests, whitespaceBeforeANewlineTakesNoLineOfItsOwn) {
    const std::string text = "aaaa   \nb";
    auto map = layOut(text, widthOf("aaaa") + 1);

    ASSERT_EQ(std::vector<std::string>({"aaaa   \n", "b"}), linesOf(map, text));
    ASSERT_NEAR(map->getLines()[0].bottom, map->getLines()[1].top, 0.01f);
}

TEST_F(EditableTextLayoutTests, textWithoutSpacesBreaksBetweenCharactersAndKeepsPunctuation) {
    // The test font has no ideographs, so the glyphs are made up: each is 10 wide
    const auto lineLengths = [](const std::string& text, Scalar width, LineBreakStrategy strategy) {
        std::vector<Character> characters;
        utf8ToUnicode(text, characters);
        std::vector<ShapedGlyph> glyphs(characters.size());
        for (size_t i = 0; i < characters.size(); i++) {
            glyphs[i].offsetX = 0;
            glyphs[i].offsetY = 0;
            glyphs[i].advanceX = 10;
            glyphs[i].glyphID = 1;
            // A capital stands for a letter that was set for the one before it
            glyphs[i].setCharacter(characters[i], characters[i] >= 'A' && characters[i] <= 'Z');
        }
        std::vector<size_t> lengths;
        const auto* it = glyphs.data();
        const auto* end = it + glyphs.size();
        while (it < end) {
            const auto line = breakLine(it, end, strategy, width, 0);
            if (line.next == it) {
                break;
            }
            lengths.emplace_back(line.end - it);
            it = line.next;
        }
        return lengths;
    };

    // The same whether a word may be cut or not
    for (const auto strategy : {LineBreakStrategy::ByWord, LineBreakStrategy::ByWordOrCharacter}) {
        ASSERT_EQ(std::vector<size_t>({3, 3, 1}), lineLengths("一二三四五六七", 35, strategy));
        // A full stop doesn't start a line, and an opening quote doesn't end one
        ASSERT_EQ(std::vector<size_t>({2, 3}), lineLengths("一二三。四", 30, strategy));
        ASSERT_EQ(std::vector<size_t>({2, 3}), lineLengths("一二「三四", 30, strategy));
        // A word among them stays whole
        ASSERT_EQ(std::vector<size_t>({2, 4, 1}), lineLengths("一二word三", 45, strategy));
    }
    // A word longer than its line is cut, where that is wanted
    ASSERT_EQ(std::vector<size_t>(), lineLengths("words", 30, LineBreakStrategy::ByWord));
    ASSERT_EQ(std::vector<size_t>({3, 2}), lineLengths("words", 30, LineBreakStrategy::ByWordOrCharacter));
    ASSERT_EQ(std::vector<size_t>({2, 3}), lineLengths("worDs", 30, LineBreakStrategy::ByWordOrCharacter)) << "3 fit, but not without the next";
    ASSERT_EQ(std::vector<size_t>({3, 2}), lineLengths("wORDs", 30, LineBreakStrategy::ByWordOrCharacter));
    ASSERT_EQ(std::vector<size_t>({1, 1}), lineLengths("wO", 5, LineBreakStrategy::ByWordOrCharacter));
    // Where there is nothing but closing punctuation, a line ends all the same
    ASSERT_EQ(std::vector<size_t>({3, 1}), lineLengths("。。。。", 30, LineBreakStrategy::ByWordOrCharacter));
}

TEST_F(EditableTextLayoutTests, textThatFitsStaysWhereItIsAtRest) {
    _field->setFrame(Rect::makeXYWH(10, 10, 300, 40));
    _field->setText(STRING_LITERAL("hello"));
    const auto atRest = _field->getTextLayer().getFrame();
    ASSERT_EQ(std::nullopt, _field->getCaretRect());

    _field->setFocused(true);

    ASSERT_EQ(Rect::makeXYWH(0, 0, 300, 40), atRest);
    ASSERT_EQ(atRest, _field->getTextLayer().getFrame());
    const auto caret = _field->getCaretRect();
    ASSERT_TRUE(caret.has_value());
    ASSERT_NEAR(widthOf("hello") + 0.5f, caret->left, 0.01f);
    ASSERT_NEAR(2, caret->width(), 0.01f);
}

/** A label on its way to the size layout gave it: its frame is short of the text, its lines are not. */
TEST_F(EditableTextLayoutTests, textIsLaidOutForTheSizeAnAnimationIsTakingItTo) {
    const auto text = STRING_LITERAL("Refreshed once");
    for (auto textAlign : {TextAlignLeft, TextAlignCenter, TextAlignRight}) {
        auto label = makeLayer<TextLayer>(_resources);
        label->setTextFont(_font);
        label->setText(text);
        label->setTextAlign(textAlign);
        label->setLayoutSize(Size::make(200, 40));

        label->setFrame(Rect::makeXYWH(0, 0, 200, 40));
        auto origin = Point::makeEmpty();
        auto* atRest = &label->resolveTextLayout(origin);
        EXPECT_FLOAT_EQ(0, origin.x);
        EXPECT_TRUE(atRest->fitsInMaxSize());

        label->setFrame(Rect::makeXYWH(0, 0, 30, 40));
        auto* moving = &label->resolveTextLayout(origin);
        EXPECT_EQ(atRest, moving) << "the text was laid out again for a frame on the way";
        const Scalar room = 30 - 200;
        EXPECT_FLOAT_EQ(textAlign == TextAlignLeft ? 0 : textAlign == TextAlignCenter ? room / 2 : room, origin.x);
    }

    // A layer that layout has not placed has its frame alone to go by.
    auto label = makeLayer<TextLayer>(_resources);
    label->setTextFont(_font);
    label->setText(text);
    label->setFrame(Rect::makeXYWH(0, 0, 30, 40));
    auto origin = Point::makeEmpty();
    EXPECT_FALSE(label->resolveTextLayout(origin).fitsInMaxSize());
}

TEST_F(EditableTextLayoutTests, singleLineScrollsSidewaysToTheCaretAndBackWhenEditingEnds) {
    _field->setFrame(Rect::makeXYWH(0, 0, 60, 30));
    _field->setFocused(true);
    const std::string text = "the quick brown fox jumps";
    const auto length = static_cast<int32_t>(text.size());

    edit(text, length, length);

    auto caret = _field->getCaretRect();
    ASSERT_TRUE(caret.has_value());
    ASSERT_NEAR(widthOf(text) + 3 - 60, -_field->getTextLayer().getFrame().left, 1);
    ASSERT_GT(caret->left, 50);
    ASSERT_LE(caret->right, 60);

    // Back to the start with the caret, and no further than it takes
    edit(text, 0, 0);
    ASSERT_EQ(0, _field->getTextLayer().getFrame().left);
    ASSERT_NEAR(0.5f, _field->getCaretRect()->left, 0.01f);
    edit(text, 1, 1);
    ASSERT_EQ(0, _field->getTextLayer().getFrame().left);

    _field->setSelection(TextInputRange{length, length});
    ASSERT_LT(_field->getTextLayer().getFrame().left, 0);

    _field->setFocused(false);
    ASSERT_EQ(Rect::makeXYWH(0, 0, 60, 30), _field->getTextLayer().getFrame());
}

TEST_F(EditableTextLayoutTests, selectingFollowsTheEndThatMoves) {
    _field->setFrame(Rect::makeXYWH(0, 0, 60, 30));
    _field->setFocused(true);
    const std::string text = "the quick brown fox jumps";
    const auto length = static_cast<int32_t>(text.size());
    edit(text, 10, 10);

    edit(text, 10, length);
    const auto atEnd = _field->getTextLayer().getFrame().left;
    edit(text, 0, length);

    ASSERT_LT(atEnd, -50);
    ASSERT_EQ(0, _field->getTextLayer().getFrame().left);
    const auto rects = _field->getSelectionRects();
    ASSERT_EQ(1u, rects.size());
    ASSERT_EQ(0, rects[0].left);
    ASSERT_EQ(60, rects[0].right);
    ASSERT_EQ(std::nullopt, _field->getCaretRect());
}

TEST_F(EditableTextLayoutTests, resizingKeepsTheCaretInSight) {
    _field->setFrame(Rect::makeXYWH(0, 0, 400, 30));
    _field->setText(STRING_LITERAL("the quick brown fox jumps"));
    _field->setFocused(true);
    ASSERT_EQ(0, _field->getTextLayer().getFrame().left);

    _field->setFrame(Rect::makeXYWH(0, 0, 60, 30));
    ASSERT_LT(_field->getTextLayer().getFrame().left, 0);
    ASSERT_LE(_field->getCaretRect()->right, 60);

    _field->setFrame(Rect::makeXYWH(0, 0, 400, 30));
    ASSERT_EQ(Rect::makeXYWH(0, 0, 400, 30), _field->getTextLayer().getFrame());
}

TEST_F(EditableTextLayoutTests, emptyFieldHasACaretWhereItsTextWillStart) {
    _field->setFrame(Rect::makeXYWH(0, 0, 100, 40));
    _field->getTextLayer().setTextVerticalAlignment(TextVerticalAlignmentCenter);
    _field->setFocused(true);
    const auto empty = _field->getCaretRect();
    ASSERT_TRUE(empty.has_value());

    edit("a", 0, 0);
    ASSERT_EQ(empty, _field->getCaretRect());
    edit("", 0, 0);
    ASSERT_EQ(empty, _field->getCaretRect());

    _field->setPlaceholder(STRING_LITERAL("Name"));
    ASSERT_EQ(empty, _field->getCaretRect());

    _field->setPlaceholder(Valdi::StringBox());
    _field->getTextLayer().setTextAlign(TextAlignRight);
    ASSERT_NEAR(97.5f, _field->getCaretRect()->left, 0.01f);
}

TEST_F(EditableTextLayoutTests, tallTextScrollsToTheCaretsLine) {
    makeTextView(200, 60);
    _field->setFocused(true);
    const auto lineHeight = layOut("a", 200)->getHeight();

    edit("1\n2\n3\n4\n5\n6", 11, 11);

    auto caret = _field->getCaretRect();
    ASSERT_TRUE(caret.has_value());
    ASSERT_NEAR(60, caret->bottom, 1);
    ASSERT_NEAR(lineHeight * 6, _field->getTextLayer().getFrame().height(), 1);

    edit("1\n2\n3\n4\n5\n6", 0, 0);
    ASSERT_EQ(0, _field->getTextLayer().getFrame().top);

    // A newline at the end has a line for the caret
    edit("1\n2\n3\n4\n5\n6\n", 12, 12);
    caret = _field->getCaretRect();
    ASSERT_NEAR(0.5f, caret->left, 0.01f);
    ASSERT_NEAR(60, caret->bottom, 1);

    _field->setFocused(false);
    ASSERT_EQ(Rect::makeXYWH(0, 0, 200, 60), _field->getTextLayer().getFrame());
}

TEST_F(EditableTextLayoutTests, aFieldAsHighAsItsLinesDoesNotScroll) {
    makeTextView(200, 22);
    _field->getTextLayer().setLineHeightAbsolute(22);
    _field->setFocused(true);
    std::string text = "1";
    for (int lines = 1; lines <= 12; lines++) {
        _field->setFrame(Rect::makeXYWH(0, 0, 200, 22.0f * static_cast<Scalar>(lines)));
        const auto end = static_cast<int32_t>(text.size());
        edit(text, end, end);
        ASSERT_EQ(0, _field->getTextLayer().getFrame().top) << lines;
        ASSERT_EQ(22.0f * static_cast<Scalar>(lines), _field->getTextLayer().getFrame().height()) << lines;
        text += "\n1";
    }
}

TEST_F(EditableTextLayoutTests, aBoxMadeForItsLinesShowsAllOfThem) {
    // Some line heights add up to a little more than their multiple
    for (int lineHeight = 14; lineHeight <= 40; lineHeight++) {
        for (int lines = 1; lines <= 9; lines++) {
            const auto build = [&](Scalar height) {
                TextLayoutBuilder builder(
                    TextAlignLeft, TextOverflowEllipsis, Size::make(400, height), 0, _fontManager, false, 1.0f);
                builder.setIncludeSegments(true);
                for (int i = 0; i < lines; i++) {
                    builder.append(i == 0 ? "line" : "\nline",
                                   _font,
                                   TextLayoutLineHeight::absolute(static_cast<Scalar>(lineHeight)),
                                   0,
                                   TextDecorationNone);
                }
                return builder.build();
            };
            const auto height = static_cast<Scalar>(lineHeight * lines);
            EXPECT_TRUE(build(height)->fitsInMaxSize()) << lines << " lines of " << lineHeight;
            if (lines > 1) {
                EXPECT_FALSE(build(height - 1)->fitsInMaxSize()) << lines << " lines of " << lineHeight;
            }
        }
    }
}

TEST_F(EditableTextLayoutTests, aWordWiderThanALineGoesOnInTheNext) {
    const auto build = [&](const std::string& text, Size maxSize, int maxLines) {
        TextLayoutBuilder builder(TextAlignLeft, TextOverflowEllipsis, maxSize, maxLines, _fontManager, false, 1.0f);
        builder.setIncludeSegments(true);
        builder.append(text, _font, TextLayoutLineHeight::absolute(20), 0, TextDecorationNone);
        return builder.build();
    };
    const auto width = build("wwwwww", Size::make(1000, 1000), 0)->getBounds().width();
    const auto half = Size::make(width / 2 + 1, 1000);
    const auto lines = [](const Ref<TextLayout>& layout) {
        std::vector<std::pair<std::string, Scalar>> lines;
        for (const auto& entry : layout->getEntries()) {
            for (const auto& segment : entry.segments) {
                lines.emplace_back(segment.characters, segment.bounds.top);
            }
        }
        return lines;
    };
    using Lines = std::vector<std::pair<std::string, Scalar>>;

    const auto whole = build("wwwwww", half, 0);
    EXPECT_TRUE(whole->fitsInMaxSize());
    EXPECT_EQ((Lines{{"www", 0}, {"www", 20}}), lines(whole));
    EXPECT_EQ((Lines{{"i", 0}, {"www", 20}, {"www", 40}}), lines(build("i wwwwww", half, 0)));
    // Only the last line that there may be ends with an ellipsis.
    const auto cut = lines(build("wwwwwwwww", half, 2));
    ASSERT_EQ(static_cast<size_t>(3), cut.size());
    EXPECT_EQ("www", cut[0].first);
    EXPECT_EQ("…", cut[2].first);
    EXPECT_FLOAT_EQ(20, cut[2].second);
    // Where nothing else fits, it stands in its line and not above it.
    const auto narrow = build("w", Size::make(build("…", Size::make(1000, 1000), 0)->getBounds().width(), 1000), 1);
    for (const auto& line : lines(narrow)) {
        EXPECT_FLOAT_EQ(0, line.second);
    }
    EXPECT_FLOAT_EQ(20, narrow->getBounds().height());
}

TEST_F(EditableTextLayoutTests, runsOfOneAbsoluteHeightMakeALineOfThatHeight) {
    const auto absolute = TextLayoutLineHeight::absolute(22);
    LineMetrics line(-18, 4);
    absolute.joinLineMetrics(line, LineMetrics(-17, 5));
    EXPECT_FLOAT_EQ(22, line.height());
    EXPECT_FLOAT_EQ(-18, line.ascent);
    absolute.joinLineMetrics(line, LineMetrics(-19, 3));
    EXPECT_FLOAT_EQ(22, line.height());
    EXPECT_FLOAT_EQ(-19, line.ascent);

    // Something taller, as an inline view, still makes the line taller
    absolute.joinLineMetrics(line, LineMetrics(-40, 0));
    EXPECT_FLOAT_EQ(43, line.height());

    LineMetrics multiple(-18, 4);
    TextLayoutLineHeight::multiple(1).joinLineMetrics(multiple, LineMetrics(-17, 5));
    EXPECT_FLOAT_EQ(23, multiple.height());
}

TEST_F(EditableTextLayoutTests, scrollingAwayFromTheCaretLastsUntilTheNextEdit) {
    makeTextView(200, 60);
    _field->setFocused(true);
    edit("1\n2\n3\n4\n5\n6", 11, 11);

    ASSERT_TRUE(_host->session->scrollBy(0, -1000));

    ASSERT_EQ(0, _field->getTextLayer().getFrame().top);
    ASSERT_EQ(std::nullopt, _field->getCaretRect());
    ASSERT_FALSE(_host->session->scrollBy(0, -10));
    _field->setNeedsLayout();
    _field->layoutIfNeeded();
    ASSERT_EQ(0, _field->getTextLayer().getFrame().top);

    edit("1\n2\n3\n4\n5\n67", 12, 12);
    ASSERT_TRUE(_field->getCaretRect().has_value());
}

TEST_F(EditableTextLayoutTests, pointsFindOffsetsInTheScrolledText) {
    makeTextView(200, 60);
    _field->setFocused(true);
    ASSERT_TRUE(_host->session->isMultiline());
    edit("1\n2\n3\n4\n5\n6", 11, 11);

    ASSERT_EQ(11, _host->session->getOffsetAtPoint(Point::make(100, 55)));
    // Past the top edge: a line just out of sight, not the first
    const auto above = _host->session->getOffsetAtPoint(Point::make(100, -500));
    ASSERT_GT(above, 1);
    ASSERT_LT(above, 9);
}

TEST_F(EditableTextLayoutTests, returnTypesANewlineOnlyWhereTheFieldTakesOne) {
    makeTextView(200, 60);
    _field->setFocused(true);
    ASSERT_TRUE(_host->session->commit());
    ASSERT_TRUE(_field->isFocused());

    _field->setAcceptsNewlines(false);
    ASSERT_FALSE(_host->session->commit());
    ASSERT_TRUE(_field->isFocused());
    edit("a\nb", 3, 3);
    ASSERT_EQ("a b", _field->getText().slowToString());
    ASSERT_EQ(std::vector<std::string>({"a b"}), _host->texts);

    _field->setAcceptsNewlines(true);
    _field->setClosesWhenReturnKeyPressed(true);
    ASSERT_FALSE(_host->session->commit());
    ASSERT_FALSE(_field->isFocused());
}

TEST_F(EditableTextLayoutTests, composingIsUnderlinedOnEachLineItIsOn) {
    makeTextView(widthOf("aaa b"), 200);
    _field->setFocused(true);
    _host->session->update(STRING_LITERAL("aaa bbb"), TextInputRange{7, 7}, TextInputRange{1, 7});

    const auto rects = _field->getComposingUnderlineRects();

    ASSERT_EQ(2u, rects.size());
    ASSERT_NEAR(1.5f, rects[0].height(), 0.01f);
    ASSERT_LT(rects[0].bottom, rects[1].top);
    ASSERT_EQ(0, rects[1].left);
}

} // namespace snap::drawing
