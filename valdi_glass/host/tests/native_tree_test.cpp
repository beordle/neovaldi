#include "valdi_glass_host/NativeTree.hpp"

#include "valdi/runtime/Attributes/AttributeIds.hpp"
#include "valdi/runtime/Rendering/RenderRequest.hpp"
#include "valdi_core/cpp/Utils/ValueArray.hpp"
#include "valdi_core/cpp/Utils/ValueFunction.hpp"

#include <gtest/gtest.h>

#include <cstring>
#include <random>
#include <string>
#include <vector>

using namespace valdi_glass::host;

namespace {

/// Writes a batch as an app does.
class Batch {
public:
    std::vector<uint8_t> bytes;

    template<typename T>
    Batch& add(T value) {
        const auto* at = reinterpret_cast<const uint8_t*>(&value);
        bytes.insert(bytes.end(), at, at + sizeof(T));
        return *this;
    }
    Batch& add(NativeEdit edit) {
        return add(static_cast<uint8_t>(edit));
    }
    Batch& add(NativeValue value) {
        return add(static_cast<uint8_t>(value));
    }
    Batch& text(const std::string& value) {
        add(static_cast<uint32_t>(value.size()));
        bytes.insert(bytes.end(), value.begin(), value.end());
        return *this;
    }
};

struct Call {
    uint32_t element;
    std::string name;
    std::string arguments;
};

class NativeTreeTest : public ::testing::Test {
protected:
    Valdi::AttributeIds ids;
    std::vector<Call> calls;

    Valdi::Result<Valdi::Ref<Valdi::RenderRequest>> decode(const std::vector<uint8_t>& bytes, bool android = false) {
        return decodeNativeEdits(
            bytes.data(), bytes.size(), ids, android, [this](uint32_t element, std::string_view name, std::string_view arguments) {
                calls.push_back({element, std::string(name), std::string(arguments)});
            });
    }
};

Batch everything() {
    Batch batch;
    batch.add(NativeEdit::Create).add<uint32_t>(1).text("view");
    batch.add(NativeEdit::Create).add<uint32_t>(2).text("LiquidGlassView");
    batch.add(NativeEdit::SetRoot).add<uint32_t>(1);
    batch.add(NativeEdit::Move).add<uint32_t>(2).add<uint32_t>(1).add<uint32_t>(0);
    batch.add(NativeEdit::BeginAnimation).add<double>(0.35).add<uint8_t>(2).add<double>(0).add<double>(0).add<uint8_t>(1).add<uint32_t>(9);
    batch.add(NativeEdit::Attribute).add<uint32_t>(1).text("width").add(NativeValue::Number).add<double>(12.5);
    batch.add(NativeEdit::EndAnimation);
    batch.add(NativeEdit::Attribute).add<uint32_t>(1).text("onTap").add(NativeValue::Event);
    batch.add(NativeEdit::Attribute).add<uint32_t>(1).text("list").add(NativeValue::Array).add<uint32_t>(2).add(NativeValue::True).add(NativeValue::String).text("凯");
    batch.add(NativeEdit::Attribute).add<uint32_t>(1).text("map").add(NativeValue::Map).add<uint32_t>(1).text("k").add(NativeValue::Null);
    batch.add(NativeEdit::Attribute).add<uint32_t>(1).text("path").add(NativeValue::Bytes).add<uint32_t>(8).add<double>(1);
    batch.add(NativeEdit::CancelAnimation).add<uint32_t>(9);
    batch.add(NativeEdit::Destroy).add<uint32_t>(2);
    return batch;
}

/// Keeps what a request holds, one line for each entry.
struct Lines {
    const Valdi::AttributeIds& ids;
    std::vector<std::string> lines;
    std::vector<Valdi::Value> values;

    void visit(Valdi::RenderRequestEntries::CreateElement& entry) {
        lines.push_back("create " + std::to_string(entry.getElementId()) + " " + std::string(entry.getViewClassName().toStringView()));
    }
    void visit(Valdi::RenderRequestEntries::DestroyElement& entry) {
        lines.push_back("destroy " + std::to_string(entry.getElementId()));
    }
    void visit(Valdi::RenderRequestEntries::MoveElementToParent& entry) {
        lines.push_back("move " + std::to_string(entry.getElementId()) + " " + std::to_string(entry.getParentElementId()) + " " +
                        std::to_string(entry.getParentIndex()));
    }
    void visit(Valdi::RenderRequestEntries::SetRootElement& entry) {
        lines.push_back("root " + std::to_string(entry.getElementId()));
    }
    void visit(Valdi::RenderRequestEntries::SetElementAttribute& entry) {
        lines.push_back("set " + std::to_string(entry.getElementId()));
        values.push_back(entry.getAttributeValue());
    }
    void visit(Valdi::RenderRequestEntries::StartAnimations& entry) {
        lines.push_back("animate " + std::to_string(entry.getAnimationOptions().duration));
    }
    void visit(Valdi::RenderRequestEntries::EndAnimations&) {
        lines.push_back("end");
    }
    void visit(Valdi::RenderRequestEntries::CancelAnimation& entry) {
        lines.push_back("cancel " + std::to_string(entry.getToken()));
    }
    void visit(Valdi::RenderRequestEntries::OnLayoutComplete&) {}
    void visit(Valdi::RenderRequestEntries::OnNextDraw&) {}
};

} // namespace

TEST_F(NativeTreeTest, ReadsEveryEdit) {
    auto request = decode(everything().bytes);
    ASSERT_TRUE(request.success());
    Lines lines{ids, {}, {}};
    request.value()->visitEntries(lines);
    EXPECT_EQ(lines.lines,
              (std::vector<std::string>{"create 1 SCValdiView", "create 2 LiquidGlassView", "root 1", "move 2 1 0", "animate 0.350000",
                                        "set 1", "end", "set 1", "set 1", "set 1", "set 1", "cancel 9", "destroy 2"}));
    ASSERT_EQ(lines.values.size(), 5u);
    EXPECT_EQ(lines.values[0].toDouble(), 12.5);
    EXPECT_EQ(lines.values[2].getArray()->size(), 2u);
}

TEST_F(NativeTreeTest, ACallbackReachesTheApp) {
    auto request = decode(everything().bytes);
    ASSERT_TRUE(request.success());
    Lines lines{ids, {}, {}};
    request.value()->visitEntries(lines);
    ASSERT_TRUE(lines.values[1].isFunction());
    const Valdi::Value argument(3.0);
    (*lines.values[1].getFunction())(&argument, 1);
    ASSERT_EQ(calls.size(), 1u);
    EXPECT_EQ(calls[0].element, 1u);
    EXPECT_EQ(calls[0].name, "onTap");
    EXPECT_EQ(calls[0].arguments.front(), '[');
}

TEST_F(NativeTreeTest, ClassNamesAreThePlatforms) {
    auto request = decode(Batch().add(NativeEdit::Create).add<uint32_t>(1).text("view").bytes, true);
    ASSERT_TRUE(request.success());
    Lines lines{ids, {}, {}};
    request.value()->visitEntries(lines);
    EXPECT_EQ(lines.lines, std::vector<std::string>{"create 1 com.snap.valdi.views.ValdiView"});
}

// A batch cut short anywhere but between two edits is refused, and never read past its end.
TEST_F(NativeTreeTest, RefusesWhatIsCutShort) {
    const auto whole = everything().bytes;
    size_t accepted = 0;
    for (size_t size = 0; size < whole.size(); size++) {
        // A copy of exactly that size, for the address sanitizer to see a read past it.
        accepted += decode(std::vector<uint8_t>(whole.begin(), whole.begin() + static_cast<long>(size))).success() ? 1 : 0;
    }
    // Nothing, and after each edit that leaves no animation open.
    EXPECT_EQ(accepted, 11u);
}

TEST_F(NativeTreeTest, RefusesWhatIsWrong) {
    EXPECT_FALSE(decode({0}).success());
    EXPECT_FALSE(decode({200}).success());
    EXPECT_FALSE(decode(Batch().add(NativeEdit::EndAnimation).bytes).success());
    // A count and a length that are larger than the batch.
    EXPECT_FALSE(decode(Batch().add(NativeEdit::Attribute).add<uint32_t>(1).text("a").add(NativeValue::Array).add<uint32_t>(0xFFFFFFFF).bytes).success());
    EXPECT_FALSE(decode(Batch().add(NativeEdit::Create).add<uint32_t>(1).add<uint32_t>(0xFFFFFFFF).bytes).success());
    // Arrays in arrays, deeper than any app nests them.
    Batch deep;
    deep.add(NativeEdit::Attribute).add<uint32_t>(1).text("a");
    for (int i = 0; i < 100000; i++) {
        deep.add(NativeValue::Array).add<uint32_t>(1);
    }
    deep.add(NativeValue::Null);
    EXPECT_FALSE(decode(deep.bytes).success());
}

TEST_F(NativeTreeTest, SurvivesAnyBytes) {
    std::mt19937 random(7);
    const auto whole = everything().bytes;
    for (int round = 0; round < 20000; round++) {
        auto bytes = whole;
        for (int i = 0; i < 3; i++) {
            bytes[random() % bytes.size()] = static_cast<uint8_t>(random());
        }
        decode(bytes);
    }
}
