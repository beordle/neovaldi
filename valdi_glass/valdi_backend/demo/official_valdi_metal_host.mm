// Official Snapchat Valdi C++ Runtime + Official C++ Yoga + ValdiGlassViewManager + Apple Metal Host!
// Pipeline:
//   Valdi::RuntimeManager + Valdi::Runtime (with QuickJS VM + official C++ Yoga YGConfig)
//     -> Valdi::RenderRequest -> Valdi::ViewNodeTree (Yoga Flexbox Layout!)
//     -> ValdiGlassViewManager (Valdi::IViewManager) + ValdiGlassViewTransaction
//     -> ValdiGlassTree::build_scene()
//     -> Apple Metal RhiGlassRenderer (SSOT shaders/valdi_glass.wgsl -> valdi_glass.metallib)

#import <AppKit/AppKit.h>
#import <QuartzCore/CAMetalLayer.h>

#include "valdi/jsbridge/JavaScriptBridge.hpp"
#include "valdi/runtime/Context/ViewManagerContext.hpp"
#include "valdi/runtime/Context/ViewNodeTree.hpp"
#include "valdi/runtime/Rendering/RenderRequest.hpp"
#include "valdi/runtime/Runtime.hpp"
#include "valdi/runtime/RuntimeManager.hpp"
#include "valdi/standalone_runtime/InMemoryDiskCache.hpp"
#include "valdi/standalone_runtime/InMemoryKeychain.hpp"
#include "valdi/standalone_runtime/StandaloneMainQueue.hpp"
#include "valdi/standalone_runtime/StandaloneResourceLoader.hpp"
#include "valdi_core/cpp/Utils/ConsoleLogger.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"

#include "valdi_glass/renderer.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"
#include "valdi_glass_backend/ValdiGlassViewManager.hpp"

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

using namespace valdi_glass;
using namespace valdi_glass::backend;

namespace {

// Helper to emit official Valdi RenderRequest entries (executed by official Valdi C++ Yoga + ViewNodeTree!).
class OfficialValdiTreeBuilder {
public:
    OfficialValdiTreeBuilder(Valdi::AttributeIds& attr_ids, Valdi::ContextId ctx_id)
        : attr_ids_(attr_ids) {
        req_ = Valdi::makeShared<Valdi::RenderRequest>();
        req_->setContextId(ctx_id);
    }

    Valdi::RawViewNodeId create(const char* view_class, Valdi::RawViewNodeId parent_id = 0, int index = -1) {
        Valdi::RawViewNodeId id = next_id_++;
        auto* c = req_->appendCreateElement();
        c->setElementId(id);
        c->setViewClassName(Valdi::StringCache::getGlobal().makeString(std::string_view(view_class)));
        if (parent_id == 0) {
            auto* r = req_->appendSetRootElement();
            r->setElementId(id);
        } else {
            int child_idx = (index >= 0) ? index : child_counts_[parent_id]++;
            auto* m = req_->appendMoveElementToParent();
            m->setElementId(id);
            m->setParentElementId(parent_id);
            m->setParentIndex(child_idx);
        }
        return id;
    }

    void attr_str(Valdi::RawViewNodeId id, const char* name, const char* val) {
        auto* a = req_->appendSetElementAttribute();
        a->setElementId(id);
        a->setAttributeId(attr_ids_.getIdForName(name));
        a->setAttributeValue(Valdi::Value(Valdi::StringCache::getGlobal().makeString(std::string_view(val))));
    }

    void attr_num(Valdi::RawViewNodeId id, const char* name, double val) {
        auto* a = req_->appendSetElementAttribute();
        a->setElementId(id);
        a->setAttributeId(attr_ids_.getIdForName(name));
        a->setAttributeValue(Valdi::Value(val));
    }

    void attr_int(Valdi::RawViewNodeId id, const char* name, int64_t val) {
        auto* a = req_->appendSetElementAttribute();
        a->setElementId(id);
        a->setAttributeId(attr_ids_.getIdForName(name));
        a->setAttributeValue(Valdi::Value(val));
    }

    void attr_bool(Valdi::RawViewNodeId id, const char* name, bool val) {
        auto* a = req_->appendSetElementAttribute();
        a->setElementId(id);
        a->setAttributeId(attr_ids_.getIdForName(name));
        a->setAttributeValue(Valdi::Value(val));
    }

    const Valdi::Ref<Valdi::RenderRequest>& build() const { return req_; }

private:
    Valdi::AttributeIds& attr_ids_;
    Valdi::Ref<Valdi::RenderRequest> req_;
    Valdi::RawViewNodeId next_id_ = 1;
    std::unordered_map<Valdi::RawViewNodeId, int> child_counts_;
};

// Build a Tahoe 26 Liquid Glass Showcase using 100% official Valdi Flexbox Yoga attributes!
Valdi::Ref<Valdi::RenderRequest> build_tahoe_showcase_request(Valdi::AttributeIds& attr_ids,
                                                              Valdi::ContextId ctx_id,
                                                              float viewport_w,
                                                              float viewport_h) {
    OfficialValdiTreeBuilder b(attr_ids, ctx_id);

    // 1. Root Flexbox container
    auto root = b.create("ValdiGlassView");
    b.attr_num(root, "width", viewport_w);
    b.attr_num(root, "height", viewport_h);
    b.attr_str(root, "flexDirection", "row");
    b.attr_num(root, "padding", 16.0);

    // 2. Full-bleed OKLab 3x3 Bicubic MeshGradient Backdrop (position: absolute)
    auto mesh = b.create("ValdiMeshGradientView", root);
    b.attr_str(mesh, "position", "absolute");
    b.attr_num(mesh, "left", 0.0);
    b.attr_num(mesh, "top", 0.0);
    b.attr_num(mesh, "width", viewport_w);
    b.attr_num(mesh, "height", viewport_h);
    b.attr_str(mesh, "meshPreset", "aurora");

    // 3. Vibrant warm refraction ribbon behind the glass cards (position: absolute)
    auto ribbon = b.create("ValdiGlassView", root);
    b.attr_str(ribbon, "position", "absolute");
    b.attr_num(ribbon, "left", 180.0);
    b.attr_num(ribbon, "top", 210.0);
    b.attr_num(ribbon, "width", viewport_w - 220.0);
    b.attr_num(ribbon, "height", 56.0);
    b.attr_num(ribbon, "borderRadius", 28.0);
    b.attr_str(ribbon, "backgroundColor", "#FFCC33");
    b.attr_str(ribbon, "backgroundColorEnd", "#FF5E62");
    b.attr_num(ribbon, "gradAngle", 0.0);

    // 4. Left Liquid Glass Sidebar (laid out by official C++ Yoga!)
    auto sidebar = b.create("LiquidGlassView", root);
    b.attr_num(sidebar, "width", 232.0);
    b.attr_num(sidebar, "height", viewport_h - 32.0);
    b.attr_num(sidebar, "borderRadius", 24.0);
    b.attr_num(sidebar, "glassBlurRadius", 1.55);
    b.attr_str(sidebar, "glassTint", "rgba(255,255,255,0.14)");
    b.attr_num(sidebar, "bevelWidth", 20.0);
    b.attr_num(sidebar, "refractStrength", 16.0);
    b.attr_num(sidebar, "rimIntensity", 0.92);
    b.attr_str(sidebar, "flexDirection", "column");
    b.attr_num(sidebar, "padding", 18.0);
    b.attr_num(sidebar, "marginRight", 18.0);
    b.attr_bool(sidebar, "clipToBounds", true);

    auto sb_title = b.create("ValdiLabel", sidebar);
    b.attr_str(sb_title, "value", "Valdi Official");
    b.attr_num(sb_title, "fontSize", 20.0);
    b.attr_int(sb_title, "fontWeight", 700);
    b.attr_str(sb_title, "color", "#FFFFFF");
    b.attr_num(sb_title, "height", 28.0);
    b.attr_num(sb_title, "marginBottom", 4.0);

    auto sb_sub = b.create("ValdiLabel", sidebar);
    b.attr_str(sb_sub, "value", "C++ Yoga · IViewManager");
    b.attr_num(sb_sub, "fontSize", 12.0);
    b.attr_int(sb_sub, "fontWeight", 500);
    b.attr_str(sb_sub, "color", "rgba(255,255,255,0.75)");
    b.attr_num(sb_sub, "height", 20.0);
    b.attr_num(sb_sub, "marginBottom", 18.0);

    const char* nav_items[] = {"Tahoe Showcase", "Liquid Glass", "Yoga Flexbox", "Metal WGSL SSOT"};
    for (int i = 0; i < 4; ++i) {
        auto item = b.create("ValdiGlassView", sidebar);
        b.attr_num(item, "height", 40.0);
        b.attr_num(item, "borderRadius", 14.0);
        b.attr_str(item, "backgroundColor", i == 0 ? "rgba(255,255,255,0.22)" : "rgba(255,255,255,0.06)");
        b.attr_str(item, "justifyContent", "center");
        b.attr_num(item, "paddingLeft", 14.0);
        b.attr_num(item, "marginBottom", 8.0);

        auto lbl = b.create("ValdiLabel", item);
        b.attr_str(lbl, "value", nav_items[i]);
        b.attr_num(lbl, "fontSize", 14.0);
        b.attr_int(lbl, "fontWeight", i == 0 ? 600 : 500);
        b.attr_str(lbl, "color", "#FFFFFF");
        b.attr_num(lbl, "height", 20.0);
    }

    // 5. Right Main Stage (Yoga flexGrow: 1, flexDirection: column)
    auto stage = b.create("ValdiGlassView", root);
    b.attr_num(stage, "flexGrow", 1.0);
    b.attr_str(stage, "flexDirection", "column");
    b.attr_num(stage, "padding", 8.0);

    auto h1 = b.create("ValdiLabel", stage);
    b.attr_str(h1, "value", "Official Snapchat Valdi + Liquid Glass");
    b.attr_num(h1, "fontSize", 26.0);
    b.attr_int(h1, "fontWeight", 700);
    b.attr_str(h1, "color", "#FFFFFF");
    b.attr_num(h1, "height", 34.0);
    b.attr_num(h1, "marginBottom", 4.0);

    auto h2 = b.create("ValdiLabel", stage);
    b.attr_str(h2, "value", "RuntimeManager -> ViewNodeTree (C++ Yoga) -> ValdiGlassViewManager -> Apple Metal");
    b.attr_num(h2, "fontSize", 13.0);
    b.attr_int(h2, "fontWeight", 500);
    b.attr_str(h2, "color", "rgba(255,255,255,0.82)");
    b.attr_num(h2, "height", 20.0);
    b.attr_num(h2, "marginBottom", 18.0);

    // 6. Middle Row: Two Tahoe 26 Liquid Glass Cards laid out side-by-side by Yoga
    auto row1 = b.create("ValdiGlassView", stage);
    b.attr_str(row1, "flexDirection", "row");
    b.attr_num(row1, "height", 310.0);
    b.attr_num(row1, "marginBottom", 22.0);

    // Card A: Control Center Liquid Glass Card
    auto card_cc = b.create("LiquidGlassView", row1);
    b.attr_num(card_cc, "flexGrow", 1.0);
    b.attr_num(card_cc, "height", 300.0);
    b.attr_num(card_cc, "marginRight", 18.0);
    b.attr_num(card_cc, "borderRadius", 28.0);
    b.attr_num(card_cc, "glassBlurRadius", 1.50);
    b.attr_str(card_cc, "glassTint", "rgba(255,255,255,0.14)");
    b.attr_num(card_cc, "bevelWidth", 22.0);
    b.attr_num(card_cc, "refractStrength", 18.0);
    b.attr_num(card_cc, "rimIntensity", 0.95);
    b.attr_str(card_cc, "flexDirection", "column");
    b.attr_num(card_cc, "padding", 20.0);

    auto cc_title = b.create("ValdiLabel", card_cc);
    b.attr_str(cc_title, "value", "Control Center");
    b.attr_num(cc_title, "fontSize", 19.0);
    b.attr_int(cc_title, "fontWeight", 700);
    b.attr_str(cc_title, "color", "#FFFFFF");
    b.attr_num(cc_title, "height", 26.0);
    b.attr_num(cc_title, "marginBottom", 14.0);

    auto tiles_row = b.create("ValdiGlassView", card_cc);
    b.attr_str(tiles_row, "flexDirection", "row");
    b.attr_num(tiles_row, "height", 96.0);
    b.attr_num(tiles_row, "marginBottom", 14.0);

    const char* tile_titles[] = {"Wi-Fi", "AirDrop"};
    const char* tile_subs[] = {"Tahoe-5G", "Contacts Only"};
    const char* tile_colors[] = {"#0A84FF", "#30D158"};
    for (int i = 0; i < 2; ++i) {
        auto tile = b.create("LiquidGlassView", tiles_row);
        b.attr_num(tile, "flexGrow", 1.0);
        b.attr_num(tile, "height", 96.0);
        if (i == 0) b.attr_num(tile, "marginRight", 12.0);
        b.attr_num(tile, "borderRadius", 20.0);
        b.attr_num(tile, "glassBlurRadius", 1.25);
        b.attr_str(tile, "glassTint", "rgba(255,255,255,0.12)");
        b.attr_num(tile, "bevelWidth", 14.0);
        b.attr_num(tile, "refractStrength", 12.0);
        b.attr_str(tile, "flexDirection", "column");
        b.attr_num(tile, "padding", 12.0);

        auto dot = b.create("ValdiGlassView", tile);
        b.attr_num(dot, "width", 28.0);
        b.attr_num(dot, "height", 28.0);
        b.attr_num(dot, "borderRadius", 10.0);
        b.attr_str(dot, "backgroundColor", tile_colors[i]);
        b.attr_num(dot, "marginBottom", 8.0);

        auto t1 = b.create("ValdiLabel", tile);
        b.attr_str(t1, "value", tile_titles[i]);
        b.attr_num(t1, "fontSize", 14.0);
        b.attr_int(t1, "fontWeight", 700);
        b.attr_str(t1, "color", "#FFFFFF");
        b.attr_num(t1, "height", 18.0);

        auto t2 = b.create("ValdiLabel", tile);
        b.attr_str(t2, "value", tile_subs[i]);
        b.attr_num(t2, "fontSize", 11.0);
        b.attr_str(t2, "color", "rgba(255,255,255,0.78)");
        b.attr_num(t2, "height", 15.0);
    }

    auto banner = b.create("ValdiGlassView", card_cc);
    b.attr_num(banner, "height", 58.0);
    b.attr_num(banner, "borderRadius", 18.0);
    b.attr_str(banner, "backgroundColor", "rgba(255,255,255,0.14)");
    b.attr_str(banner, "flexDirection", "row");
    b.attr_str(banner, "alignItems", "center");
    b.attr_num(banner, "padding", 12.0);
    b.attr_num(banner, "marginBottom", 14.0);

    auto sun_badge = b.create("ValdiGlassView", banner);
    b.attr_num(sun_badge, "width", 34.0);
    b.attr_num(sun_badge, "height", 34.0);
    b.attr_num(sun_badge, "borderRadius", 10.0);
    b.attr_str(sun_badge, "backgroundColor", "#FF7A59");
    b.attr_str(sun_badge, "backgroundColorEnd", "#FF4D6D");
    b.attr_num(sun_badge, "marginRight", 12.0);

    auto b_txt = b.create("ValdiLabel", banner);
    b.attr_str(b_txt, "value", "Tahoe Sunset · Official Yoga");
    b.attr_num(b_txt, "fontSize", 14.0);
    b.attr_int(b_txt, "fontWeight", 600);
    b.attr_str(b_txt, "color", "#FFFFFF");
    b.attr_num(b_txt, "height", 20.0);

    auto status_pill = b.create("ValdiGlassView", card_cc);
    b.attr_num(status_pill, "height", 36.0);
    b.attr_num(status_pill, "borderRadius", 18.0);
    b.attr_str(status_pill, "backgroundColor", "rgba(255,255,255,0.88)");
    b.attr_str(status_pill, "justifyContent", "center");
    b.attr_num(status_pill, "paddingLeft", 16.0);

    auto sp_lbl = b.create("ValdiLabel", status_pill);
    b.attr_str(sp_lbl, "value", "Apple Metal · 120 FPS · WGSL SSOT");
    b.attr_num(sp_lbl, "fontSize", 13.0);
    b.attr_int(sp_lbl, "fontWeight", 700);
    b.attr_str(sp_lbl, "color", "#141418");
    b.attr_num(sp_lbl, "height", 18.0);

    // Card B: Tahoe Glass Calculator Card
    auto card_calc = b.create("LiquidGlassView", row1);
    b.attr_num(card_calc, "width", 280.0);
    b.attr_num(card_calc, "height", 300.0);
    b.attr_num(card_calc, "borderRadius", 28.0);
    b.attr_num(card_calc, "glassBlurRadius", 1.55);
    b.attr_str(card_calc, "glassTint", "rgba(255,255,255,0.12)");
    b.attr_num(card_calc, "bevelWidth", 22.0);
    b.attr_num(card_calc, "refractStrength", 18.0);
    b.attr_num(card_calc, "rimIntensity", 0.95);
    b.attr_str(card_calc, "flexDirection", "column");
    b.attr_num(card_calc, "padding", 18.0);

    // Traffic lights row
    auto lights = b.create("ValdiGlassView", card_calc);
    b.attr_str(lights, "flexDirection", "row");
    b.attr_num(lights, "height", 14.0);
    b.attr_num(lights, "marginBottom", 8.0);
    const char* lcols[] = {"#FF5F56", "#FFBD2E", "#27C93F"};
    for (int i = 0; i < 3; ++i) {
        auto d = b.create("ValdiGlassView", lights);
        b.attr_num(d, "width", 12.0);
        b.attr_num(d, "height", 12.0);
        b.attr_num(d, "borderRadius", 6.0);
        b.attr_str(d, "backgroundColor", lcols[i]);
        b.attr_num(d, "marginRight", 7.0);
    }

    auto calc_val = b.create("ValdiLabel", card_calc);
    b.attr_str(calc_val, "value", "1,024");
    b.attr_num(calc_val, "fontSize", 42.0);
    b.attr_int(calc_val, "fontWeight", 400);
    b.attr_str(calc_val, "textAlign", "right");
    b.attr_str(calc_val, "color", "#FFFFFF");
    b.attr_num(calc_val, "height", 52.0);
    b.attr_num(calc_val, "marginBottom", 10.0);

    const char* keys[3][4] = {
        {"7", "8", "9", "x"},
        {"4", "5", "6", "-"},
        {"1", "2", "3", "+"},
    };
    for (int r = 0; r < 3; ++r) {
        auto krow = b.create("ValdiGlassView", card_calc);
        b.attr_str(krow, "flexDirection", "row");
        b.attr_num(krow, "height", 48.0);
        b.attr_num(krow, "marginBottom", 8.0);
        for (int c = 0; c < 4; ++c) {
            auto btn = b.create("ValdiGlassView", krow);
            b.attr_num(btn, "flexGrow", 1.0);
            b.attr_num(btn, "height", 48.0);
            if (c < 3) b.attr_num(btn, "marginRight", 8.0);
            b.attr_num(btn, "borderRadius", 24.0);
            b.attr_str(btn, "backgroundColor", c == 3 ? "#FF9F0A" : "rgba(40,42,56,0.68)");
            b.attr_str(btn, "justifyContent", "center");
            b.attr_str(btn, "alignItems", "center");

            auto klbl = b.create("ValdiLabel", btn);
            b.attr_str(klbl, "value", keys[r][c]);
            b.attr_num(klbl, "fontSize", 18.0);
            b.attr_int(klbl, "fontWeight", 600);
            b.attr_str(klbl, "textAlign", "center");
            b.attr_str(klbl, "color", "#FFFFFF");
            b.attr_num(klbl, "width", 40.0);
            b.attr_num(klbl, "height", 24.0);
        }
    }

    // 7. Bottom Row: Liquid Merged GlassGroup (smin_cubic) + JFA 4-Point Star Glass!
    auto row2 = b.create("ValdiGlassView", stage);
    b.attr_str(row2, "flexDirection", "row");
    b.attr_str(row2, "alignItems", "center");
    b.attr_num(row2, "height", 96.0);

    auto pill1 = b.create("LiquidGlassView", row2);
    b.attr_num(pill1, "width", 220.0);
    b.attr_num(pill1, "height", 58.0);
    b.attr_num(pill1, "borderRadius", 29.0);
    b.attr_num(pill1, "glassBlurRadius", 1.25);
    b.attr_str(pill1, "glassTint", "rgba(255,255,255,0.16)");
    b.attr_num(pill1, "bevelWidth", 18.0);
    b.attr_num(pill1, "refractStrength", 16.0);
    b.attr_int(pill1, "mergeGroup", 1);
    b.attr_str(pill1, "justifyContent", "center");
    b.attr_str(pill1, "alignItems", "center");
    b.attr_num(pill1, "marginRight", 10.0);

    auto p1_lbl = b.create("ValdiLabel", pill1);
    b.attr_str(p1_lbl, "value", "Liquid Merged · Yoga");
    b.attr_num(p1_lbl, "fontSize", 15.0);
    b.attr_int(p1_lbl, "fontWeight", 600);
    b.attr_str(p1_lbl, "textAlign", "center");
    b.attr_str(p1_lbl, "color", "#FFFFFF");
    b.attr_num(p1_lbl, "width", 190.0);
    b.attr_num(p1_lbl, "height", 22.0);

    auto pill2 = b.create("LiquidGlassView", row2);
    b.attr_num(pill2, "width", 58.0);
    b.attr_num(pill2, "height", 58.0);
    b.attr_num(pill2, "borderRadius", 29.0);
    b.attr_num(pill2, "glassBlurRadius", 1.25);
    b.attr_str(pill2, "glassTint", "rgba(255,255,255,0.16)");
    b.attr_num(pill2, "bevelWidth", 18.0);
    b.attr_num(pill2, "refractStrength", 16.0);
    b.attr_int(pill2, "mergeGroup", 1);
    b.attr_str(pill2, "justifyContent", "center");
    b.attr_str(pill2, "alignItems", "center");
    b.attr_num(pill2, "marginRight", 28.0);

    auto p2_lbl = b.create("ValdiLabel", pill2);
    b.attr_str(p2_lbl, "value", "+");
    b.attr_num(p2_lbl, "fontSize", 24.0);
    b.attr_int(p2_lbl, "fontWeight", 600);
    b.attr_str(p2_lbl, "textAlign", "center");
    b.attr_str(p2_lbl, "color", "#FFFFFF");
    b.attr_num(p2_lbl, "width", 30.0);
    b.attr_num(p2_lbl, "height", 28.0);

    // JFA 4-Point Star Arbitrary-Shape Liquid Glass
    auto star = b.create("JfaGlassView", row2);
    b.attr_num(star, "width", 84.0);
    b.attr_num(star, "height", 84.0);
    b.attr_int(star, "jfaShapeKind", 1);
    b.attr_num(star, "glassBlurRadius", 1.15);
    b.attr_num(star, "bevelWidth", 14.0);
    b.attr_num(star, "refractStrength", 14.0);
    b.attr_num(star, "rimIntensity", 1.15);

    return b.build();
}

} // namespace

int main(int argc, const char** argv) {
    @autoreleasepool {
        std::string headless_png;
        std::string module_dir;
        std::string component_path = "TahoeGlassApp@valdi_tsx_app/src/TahoeGlassApp";
        bool use_cpp_fallback = false;
        std::vector<std::pair<float, float>> test_taps;
        std::string shader_path = "valdi_glass/build/valdi_glass.metallib";
        if (const char* env_metallib = std::getenv("VALDI_GLASS_METALLIB")) {
            shader_path = env_metallib;
        } else if (const char* ws_dir = std::getenv("BUILD_WORKSPACE_DIRECTORY")) {
            shader_path = std::string(ws_dir) + "/valdi_glass/build/valdi_glass.metallib";
        }
        for (int i = 1; i < argc; ++i) {
            if (std::strcmp(argv[i], "--headless") == 0 && i + 1 < argc) {
                headless_png = argv[++i];
            } else if (std::strcmp(argv[i], "--shader") == 0 && i + 1 < argc) {
                shader_path = argv[++i];
            } else if (std::strcmp(argv[i], "--module_dir") == 0 && i + 1 < argc) {
                module_dir = argv[++i];
            } else if (std::strcmp(argv[i], "--component") == 0 && i + 1 < argc) {
                component_path = argv[++i];
            } else if (std::strcmp(argv[i], "--test-tap") == 0 && i + 1 < argc) {
                float tx = 0.0f, ty = 0.0f;
                if (std::sscanf(argv[++i], "%f,%f", &tx, &ty) == 2) {
                    test_taps.emplace_back(tx, ty);
                }
            } else if (std::strcmp(argv[i], "--cpp-fallback") == 0) {
                use_cpp_fallback = true;
            }
        }

        const float W = 980.0f;
        const float H = 560.0f;
        const float scale = 2.0f;

        // 1. Boot REAL Official Snapchat Valdi C++ Runtime + QuickJS VM + Official C++ Yoga!
        auto mainQueue = Valdi::makeShared<Valdi::StandaloneMainQueue>();
        auto diskCache = Valdi::makeShared<Valdi::InMemoryDiskCache>();
        auto resourceLoader = Valdi::makeShared<Valdi::StandaloneResourceLoader>();
        if (!module_dir.empty()) {
            resourceLoader->addModuleSearchDirectory(
                Valdi::StringCache::getGlobal().makeString(std::string_view(module_dir)));
        }
        Valdi::IJavaScriptBridge* jsBridge = use_cpp_fallback
            ? nullptr
            : Valdi::JavaScriptBridge::get(snap::valdi_core::JavaScriptEngineType::Hermes);

        std::atomic<bool> needs_repaint{false};
        auto viewManager = Valdi::makeShared<ValdiGlassViewManager>(
            Valdi::PlatformTypeIOS, scale, [&]() { needs_repaint.store(true); });

        auto runtimeManager = Valdi::makeShared<Valdi::RuntimeManager>(
            mainQueue->createMainThreadDispatcher(),
            jsBridge,
            diskCache,
            Valdi::makeShared<Valdi::InMemoryKeychain>(),
            nullptr,
            viewManager->getPlatformType(),
            Valdi::ThreadQoSClassMax,
            Valdi::strongSmallRef(&Valdi::ConsoleLogger::getLogger()),
            /* enableDebuggerService */ false,
            /* disableHotReloader */ true,
            /* isStandalone */ true,
            std::nullopt);
        runtimeManager->postInit();

        auto viewManagerContext = runtimeManager->createViewManagerContext(*viewManager, false);
        auto runtime = runtimeManager->createRuntime(resourceLoader, static_cast<double>(scale));
        if (runtime->getJavaScriptRuntime() != nullptr) {
            runtime->getJavaScriptRuntime()->setDefaultViewManagerContext(viewManagerContext);
        }
        runtimeManager->applicationDidResume();

        // 2. Create official Valdi Context + ViewNodeTree!
        auto viewNodeTree = runtime->createViewNodeTreeAndContext(
            viewManagerContext, Valdi::StringCache::getGlobal().makeString(std::string_view(component_path)));
        viewNodeTree->setRootViewWithDefaultViewClass();
        viewNodeTree->setViewport(Valdi::Frame(0.0f, 0.0f, W, H));
        viewNodeTree->setLayoutSpecs(Valdi::Size(W, H), Valdi::LayoutDirectionLTR);

        std::function<void(int)> poll_tsx;
        if (use_cpp_fallback) {
            auto req = build_tahoe_showcase_request(
                runtime->getAttributeIds(), viewNodeTree->getContext()->getContextId(), W, H);
            auto* on_layout = req->appendOnLayoutComplete();
            on_layout->setCallback(Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
                [&](const Valdi::ValueFunctionCallContext&) -> Valdi::Value {
                    mainQueue->enqueue([&]() {
                        viewNodeTree->setViewport(Valdi::Frame(0.0f, 0.0f, W, H));
                        viewNodeTree->setLayoutSpecs(Valdi::Size(W, H), Valdi::LayoutDirectionLTR);
                        mainQueue->exit(0);
                    });
                    return Valdi::Value::undefined();
                }));
            runtime->processRenderRequest(req);
        } else {
            // REAL TSX MODE: QuickJS executes TahoeGlassApp.tsx -> onRender() -> official Valdi RenderRequest
            // -> official C++ Yoga -> ValdiGlassViewManager!
            // Poll on mainQueue until TSX component has populated children & flushed layout,
            // then run any --test-tap interactions BEFORE exiting mainQueue (since exit() disposes TaskQueue!).
            size_t tap_idx = 0;
            bool taps_started = false;
            std::function<void(size_t)> run_next_tap;
            run_next_tap = [&](size_t idx) {
                if (idx >= test_taps.size()) {
                    mainQueue->enqueue([&]() {
                        viewNodeTree->setViewport(Valdi::Frame(0.0f, 0.0f, W, H));
                        viewNodeTree->setLayoutSpecs(Valdi::Size(W, H), Valdi::LayoutDirectionLTR);
                        mainQueue->exit(0);
                    }, std::chrono::milliseconds(150));
                    return;
                }
                const auto& tp = test_taps[idx];
                bool hit = viewManager->tree()->dispatch_tap(tp.first, tp.second);
                std::fprintf(stderr, "[official_valdi_metal_host] --test-tap (%.1f, %.1f) -> hit=%d\n",
                             tp.first, tp.second, hit ? 1 : 0);
                mainQueue->enqueue([&, idx]() { run_next_tap(idx + 1); }, std::chrono::milliseconds(150));
            };
            poll_tsx = [&](int attempts_left) {
                auto* rgn = viewManager->tree()->get_node(viewManager->tree()->root_id());
                if ((rgn && !rgn->children.empty()) || attempts_left <= 0) {
                    viewNodeTree->setViewport(Valdi::Frame(0.0f, 0.0f, W, H));
                    viewNodeTree->setLayoutSpecs(Valdi::Size(W, H), Valdi::LayoutDirectionLTR);
                    if (!test_taps.empty() && !taps_started) {
                        taps_started = true;
                        mainQueue->enqueue([&]() { run_next_tap(0); }, std::chrono::milliseconds(100));
                    } else {
                        mainQueue->exit(0);
                    }
                    return;
                }
                mainQueue->enqueue([&, attempts_left]() { poll_tsx(attempts_left - 1); },
                                   std::chrono::milliseconds(50));
            };
            mainQueue->enqueue([&]() { poll_tsx(60); }, std::chrono::milliseconds(50));
            mainQueue->runIndefinitely();
        }
        if (use_cpp_fallback) {
            mainQueue->runIndefinitely();
        }

        auto rootVn = viewNodeTree->getRootViewNode();
        if (rootVn != nullptr) {
            std::fprintf(stderr, "[official_valdi_metal_host] Yoga Root ViewNode frame=(%.1f,%.1f,%.1f,%.1f) children=%zu hasView=%d\n",
                         rootVn->getCalculatedFrame().x, rootVn->getCalculatedFrame().y,
                         rootVn->getCalculatedFrame().width, rootVn->getCalculatedFrame().height,
                         rootVn->getChildCount(), rootVn->hasView() ? 1 : 0);
            for (size_t i = 0; i < rootVn->getChildCount(); ++i) {
                auto* ch = rootVn->getChildAt(i);
                std::fprintf(stderr, "  child[%zu] class=%s frame=(%.1f,%.1f,%.1f,%.1f) hasView=%d children=%zu\n",
                             i, ch->getViewClassName().getCStr(),
                             ch->getCalculatedFrame().x, ch->getCalculatedFrame().y,
                             ch->getCalculatedFrame().width, ch->getCalculatedFrame().height,
                             ch->hasView() ? 1 : 0, ch->getChildCount());
            }
        } else {
            std::fprintf(stderr, "[official_valdi_metal_host] WARNING: viewNodeTree->getRootViewNode() is NULL!\n");
        }
        auto* rootGn = viewManager->tree()->get_node(viewManager->tree()->root_id());
        std::fprintf(stderr, "[official_valdi_metal_host] Official Snapchat Valdi C++ Runtime + Yoga flushed! root_id=%llu, root_children=%zu, repainted=%d\n",
                     static_cast<unsigned long long>(viewManager->tree()->root_id()),
                     rootGn ? rootGn->children.size() : 0,
                     needs_repaint.load() ? 1 : 0);
        if (rootGn) {
            for (uint64_t cid : rootGn->children) {
                auto* cn = viewManager->tree()->get_node(cid);
                if (cn) {
                    std::fprintf(stderr, "  GlassNode id=%llu kind=%d frame=(%.1f,%.1f,%.1f,%.1f) children=%zu text='%s'\n",
                                 static_cast<unsigned long long>(cn->id), static_cast<int>(cn->kind),
                                 cn->frame.x, cn->frame.y, cn->frame.w, cn->frame.h,
                                 cn->children.size(), cn->text.c_str());
                }
            }
        }

        // 4. Flatten ValdiGlassTree -> GlassScene and render 100% live via Apple Metal!
        TextAtlas atlas;
        GlassScene scene;
        viewManager->tree()->build_scene(scene, atlas, W, H, scale);
        if (const AtlasShortfall& shortfall = atlas.shortfall(); shortfall.count != 0) {
            std::fprintf(stderr,
                         "[official_valdi_metal_host] ERROR: the sprite atlas is full: %u glyphs or images are missing, the largest %ux%u px\n",
                         shortfall.count, shortfall.width, shortfall.height);
        }
        scene.pointer_x = W * 0.5f;
        scene.pointer_y = H * 0.5f;

        std::fprintf(stderr,
                     "[official_valdi_metal_host] Built GlassScene: quads=%zu glasses=%zu mesh=%zu jfa=%zu mono_sprites=%zu\n",
                     scene.quads.size(),
                     scene.glasses.size(),
                     scene.mesh_grads.size(),
                     scene.jfa_glasses.size(),
                     scene.mono_sprites.size());

        if (!headless_png.empty()) {
            auto renderer = create_metal_renderer(nullptr, shader_path);
            if (!renderer) {
                std::fprintf(stderr, "[official_valdi_metal_host] ERROR: create_metal_renderer failed (shader=%s)\n",
                             shader_path.c_str());
                runtimeManager->fullTeardown();
                return 1;
            }
            bool ok = renderer->render_to_png(scene, atlas, headless_png);
            std::fprintf(stderr, "[official_valdi_metal_host] render_to_png(%s) -> %s\n",
                         headless_png.c_str(), ok ? "OK" : "FAILED");
            runtimeManager->fullTeardown();
            return ok ? 0 : 1;
        }

        // Interactive macOS Metal Window mode
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSRect frame = NSMakeRect(140, 140, W, H);
        NSWindow* win = [[NSWindow alloc]
            initWithContentRect:frame
                      styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable)
                        backing:NSBackingStoreBuffered
                          defer:NO];
        [win setTitle:@"Official Snapchat Valdi + Yoga + Liquid Glass (Metal)"];
        NSView* content = [win contentView];
        [content setWantsLayer:YES];
        CAMetalLayer* metalLayer = [CAMetalLayer layer];
        metalLayer.contentsScale = scale;
        metalLayer.drawableSize = CGSizeMake(W * scale, H * scale);
        [content setLayer:metalLayer];

        auto renderer = create_metal_renderer((__bridge void*)metalLayer, shader_path);
        if (renderer) {
            renderer->render_to_surface(scene, atlas);
        }
        [win makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
        [NSApp run];
        runtimeManager->fullTeardown();
        return 0;
    }
}
