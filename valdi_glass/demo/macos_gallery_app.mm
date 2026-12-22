// Native macOS Metal 120Hz ProMotion XDR Host running ALL 21 Unmodified Valdi TSX Controls
// via Apple JavaScriptCore.framework + CoreText + Valdi-Glass MetalRhiDevice!
// Zero-Browser, Zero-WebView, Zero-Skia.

#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#import <JavaScriptCore/JavaScriptCore.h>
#import <QuartzCore/CADisplayLink.h>
#import <QuartzCore/CAMetalLayer.h>

#include "valdi_glass/renderer.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <memory>
#include <sstream>
#include <string>

using namespace valdi_glass;

namespace {

static std::string read_text_file(const std::string& path) {
    std::ifstream f(path);
    if (!f) return {};
    std::ostringstream ss;
    ss << f.rdbuf();
    return ss.str();
}

static float measure_coretext_width(NSString* str, float size, int weight) {
    if (!str || str.length == 0) return 0.0f;
    NSFontWeight ns_w = (weight >= 700) ? NSFontWeightBold : (weight >= 600) ? NSFontWeightSemibold : NSFontWeightRegular;
    NSFont* font = [NSFont systemFontOfSize:size weight:ns_w];
    NSDictionary* attrs = @{ NSFontAttributeName: font };
    NSAttributedString* astr = [[NSAttributedString alloc] initWithString:str attributes:attrs];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)astr);
    double w = CTLineGetTypographicBounds(line, nullptr, nullptr, nullptr);
    CFRelease(line);
    return static_cast<float>(w);
}

class NativeJsGalleryHost {
public:
    NativeJsGalleryHost(const std::string& bundle_path) {
        ctx_ = [[JSContext alloc] init];
        ctx_.exceptionHandler = ^(JSContext*, JSValue* exc) {
            std::fprintf(stderr, "[valdi_glass_gallery] JS Exception: %s\n", exc.toString.UTF8String);
        };
        install_bindings();
        std::string src = read_text_file(bundle_path);
        if (src.empty()) {
            std::fprintf(stderr, "[valdi_glass_gallery] Failed to read JSCore bundle: %s\n", bundle_path.c_str());
            return;
        }
        [ctx_ evaluateScript:[NSString stringWithUTF8String:src.c_str()]];
        app_ = ctx_[@"__valdiGlassApp"];
        valid_ = (app_ != nil && !app_.isUndefined);
    }

    bool is_valid() const { return valid_; }

    void set_page(const std::string& page, bool dark) {
        if (!valid_) return;
        [app_ invokeMethod:@"setPage" withArguments:@[
            [NSString stringWithUTF8String:page.c_str()],
            @(dark)
        ]];
    }

    bool step_and_build(GlassScene& scene, TextAtlas& atlas, float w, float h, float scale, float time_sec, float dt_sec, float ptr_x, float ptr_y, bool force_emit = false) {
        if (!valid_) return false;
        atlas.begin_frame();
        cur_scene_ = &scene;
        cur_atlas_ = &atlas;
        cur_scale_ = scale;
        cur_time_sec_ = time_sec;
        clip_stack_.clear();
        clip_stack_.push_back(0);
        scene.reset(w, h, scale, {0.89f, 0.89f, 0.92f, 1.0f});
        scene.pointer_x = ptr_x;
        scene.pointer_y = ptr_y;

        JSValue* res = [app_ invokeMethod:@"stepAndEmit" withArguments:@[
            @(w), @(h), @(scale), @(time_sec), @(dt_sec), @(force_emit ? 1 : 0)
        ]];
        cur_scene_ = nullptr;
        cur_atlas_ = nullptr;
        return res.toInt32 != 0;
    }

    void pointer_down(float x, float y) { if (valid_) [app_ invokeMethod:@"pointerDown" withArguments:@[@(x), @(y)]]; }
    void pointer_move(float x, float y) { if (valid_) [app_ invokeMethod:@"pointerMove" withArguments:@[@(x), @(y)]]; }
    void pointer_up(float x, float y)   { if (valid_) [app_ invokeMethod:@"pointerUp"   withArguments:@[@(x), @(y)]]; }
    void wheel(float x, float y, float dy) { if (valid_) [app_ invokeMethod:@"wheel" withArguments:@[@(x), @(y), @(dy)]]; }
    void on_marked_text(NSString* text) { if (valid_) [app_ invokeMethod:@"onMarkedText" withArguments:@[text ?: @""]]; }
    void on_commit_text(NSString* text) { if (valid_) [app_ invokeMethod:@"onCommitText" withArguments:@[text ?: @""]]; }
    void on_edit_command(NSString* cmd, NSString* payload = @"") {
        if (valid_) [app_ invokeMethod:@"onEditCommand" withArguments:@[cmd ?: @"", payload ?: @""]];
    }
    NSRect get_caret_rect() {
        if (!valid_) return NSMakeRect(100, 100, 2, 20);
        JSValue* arr = [app_ invokeMethod:@"getCaretRect" withArguments:@[]];
        return NSMakeRect(arr[0].toDouble, arr[1].toDouble, arr[2].toDouble, arr[3].toDouble);
    }
    NSString* get_selected_text() {
        if (!valid_) return @"";
        JSValue* v = [app_ invokeMethod:@"getSelectedText" withArguments:@[]];
        return v ? v.toString : @"";
    }

private:
    void install_bindings() {
        ctx_[@"__vg_measureText"] = ^float(NSString* text, float size, int weight) {
            return measure_coretext_width(text, size, weight);
        };

        ctx_[@"__vg_pushClip"] = ^(float x, float y, float w, float h, float radius) {
            if (!cur_scene_) return;
            uint32_t cid = cur_scene_->push_clip({x, y, w, h}, radius, 4.0f);
            clip_stack_.push_back(cid);
        };

        ctx_[@"__vg_popClip"] = ^() {
            if (clip_stack_.size() > 1) clip_stack_.pop_back();
        };

        ctx_[@"__vg_pushRect"] = ^(float x, float y, float w, float h, float r,
                                   float r0, float g0, float b0, float a0,
                                   float br, float bg, float bb, float ba, float bw, float n,
                                   float r2, float g2, float b2, float a2, float grad_angle, float rot) {
            if (!cur_scene_) return;
            QuadInstance q{};
            q.x = x; q.y = y; q.w = w; q.h = h;
            float cr = std::min(r, std::min(w, h) * 0.5f);
            if (std::fabs(rot) > 1e-4f) {
                q.r0 = cr; q.r1 = rot; q.r2 = 0.0f; q.r3 = 0.0f;
            } else {
                q.r0 = q.r1 = q.r2 = q.r3 = cr;
            }
            q.fill_r = r0; q.fill_g = g0; q.fill_b = b0; q.fill_a = a0;
            q.fill2_r = r2; q.fill2_g = g2; q.fill2_b = b2; q.fill2_a = a2;
            q.grad_angle = grad_angle;
            q.border_r = br; q.border_g = bg; q.border_b = bb; q.border_a = ba;
            q.border_width = bw;
            q.squircle_n = n;
            q.clip_id = clip_stack_.empty() ? 0 : clip_stack_.back();
            cur_scene_->push_quad(q);
        };

        ctx_[@"__vg_pushShadow"] = ^(float x, float y, float w, float h, float r, float blur, float oy,
                                     float r0, float g0, float b0, float a0, float n) {
            if (!cur_scene_) return;
            ShadowInstance s{};
            s.x = x; s.y = y; s.w = w; s.h = h;
            s.radius = std::min(r, std::min(w, h) * 0.5f);
            s.blur = blur;
            s.offset_y = oy;
            s.color_r = r0; s.color_g = g0; s.color_b = b0; s.color_a = a0;
            s.squircle_n = n;
            s.clip_id = clip_stack_.empty() ? 0 : clip_stack_.back();
            cur_scene_->push_shadow(s);
        };

        ctx_[@"__vg_pushText"] = ^(float x, float y, float w, float h, NSString* text,
                                   float size, int weight, int num_lines, int align,
                                   float r0, float g0, float b0, float a0, int vibrancy) {
            if (!cur_scene_ || !cur_atlas_ || !text) return;
            TextStyle st{};
            st.font_family = ".AppleSystemUIFont";
            st.font_size = size;
            st.font_weight = weight;
            st.color = {r0, g0, b0, a0};
            st.align = align;
            st.number_of_lines = num_lines;
            uint32_t cid = clip_stack_.empty() ? 0 : clip_stack_.back();
            size_t before = cur_scene_->mono_sprites.size();
            cur_atlas_->draw_text(*cur_scene_, text.UTF8String, {x, y, w, h}, st, cur_scale_, cid);
            uint32_t vib = vibrancy ? 1u : 0u;
            for (size_t i = before; i < cur_scene_->mono_sprites.size(); ++i) {
                cur_scene_->mono_sprites[i].vibrancy = vib;
            }
        };

        ctx_[@"__vg_pushSvgIcon"] = ^(float x, float y, float w, float h, NSString* src,
                                      float r0, float g0, float b0, float a0, int vibrancy) {
            if (!cur_scene_ || !cur_atlas_ || !src) return;
            uint32_t cid = clip_stack_.empty() ? 0 : clip_stack_.back();
            size_t before = cur_scene_->mono_sprites.size();
            cur_atlas_->draw_svg_icon(*cur_scene_, src.UTF8String, {x, y, w, h}, {r0, g0, b0, a0}, cur_scale_, cid);
            uint32_t vib = vibrancy ? 1u : 0u;
            for (size_t i = before; i < cur_scene_->mono_sprites.size(); ++i) {
                cur_scene_->mono_sprites[i].vibrancy = vib;
            }
        };

        ctx_[@"__vg_pushGlassBg"] = ^int(float x, float y, float w, float h, float r, float bevel, float refract, float blur_lod,
                                         float tr, float tg, float tb, float ta,
                                         float rim, float sat, float lift, float edr,
                                         float inner_bevel, float inner_shadow, float outer_stroke, int flags,
                                         float vel_x, float vel_y, float sq_n, int merge_group) {
            if (!cur_scene_) return -1;
            GlassInstance g{};
            g.x = x; g.y = y; g.w = w; g.h = h;
            g.radius = std::min(r, std::min(w, h) * 0.5f);
            g.bevel_width = bevel;
            g.refract_strength = refract;
            g.blur_lod = blur_lod;
            g.tint_r = tr; g.tint_g = tg; g.tint_b = tb; g.tint_a = ta;
            g.rim_intensity = rim;
            g.saturation = sat;
            g.squircle_n = (sq_n > 0.0f) ? sq_n : 4.0f;
            g.inner_bevel_width = inner_bevel;
            g.vibrancy_lift = lift;
            g.edr_specular_gain = edr;
            g.inner_shadow_strength = inner_shadow;
            g.outer_stroke_alpha = outer_stroke;
            g.is_nested = static_cast<uint32_t>(flags);
            g.vel_x = vel_x;
            g.vel_y = vel_y;
            g.merge_group = static_cast<uint32_t>(std::max(0, merge_group));
            return static_cast<int>(cur_scene_->push_glass_bg(g));
        };

        ctx_[@"__vg_setMeshGradient"] = ^(JSValue* palette, JSValue* points) {
            if (!cur_scene_ || !palette || !points) return;
            MeshGradientInstance mg{};
            mg.x = 0.0f; mg.y = 0.0f;
            mg.w = cur_scene_->viewport_w;
            mg.h = cur_scene_->viewport_h;
            mg.radius = 0.0f;
            mg.squircle_n = 4.0f;
            mg.time_sec = cur_time_sec_;
            mg.clip_id = 0;
            auto srgb_to_lin = [](float c) -> float {
                return c <= 0.04045f ? c / 12.92f : std::pow((c + 0.055f) / 1.055f, 2.4f);
            };
            for (int i = 0; i < 9; ++i) {
                uint32_t hex = palette[i].toUInt32;
                mg.colors[i][0] = srgb_to_lin(static_cast<float>((hex >> 16) & 255u) / 255.0f);
                mg.colors[i][1] = srgb_to_lin(static_cast<float>((hex >> 8) & 255u) / 255.0f);
                mg.colors[i][2] = srgb_to_lin(static_cast<float>(hex & 255u) / 255.0f);
                mg.colors[i][3] = 1.0f;
                JSValue* pt = points[i];
                mg.points[i][0] = static_cast<float>(pt[0].toDouble);
                mg.points[i][1] = static_cast<float>(pt[1].toDouble);
            }
            cur_scene_->push_mesh_gradient(mg);
        };

        ctx_[@"__vg_pushGlassFg"] = ^(int idx, int count) {
            if (!cur_scene_ || idx < 0) return;
            cur_scene_->push_glass_fg(static_cast<uint32_t>(idx), static_cast<uint32_t>(std::max(1, count)));
        };

        ctx_[@"__vg_setScrollOffset"] = ^(double scrollY) {
            if (!cur_scene_) return;
            cur_scene_->blur_scroll_y = static_cast<float>(scrollY);
        };
    }

    JSContext* ctx_ = nil;
    JSValue* app_ = nil;
    bool valid_ = false;
    GlassScene* cur_scene_ = nullptr;
    TextAtlas* cur_atlas_ = nullptr;
    float cur_scale_ = 2.0f;
    float cur_time_sec_ = 0.0f;
    std::vector<uint32_t> clip_stack_;
};

} // namespace

@interface ValdiGalleryMetalView : NSView <NSTextInputClient>
@property (nonatomic, strong) CADisplayLink* displayLink;
@end

@implementation ValdiGalleryMetalView {
    std::unique_ptr<IGlassRenderer> renderer_;
    std::unique_ptr<NativeJsGalleryHost> host_;
    TextAtlas atlas_;
    GlassScene scene_;
    CFTimeInterval last_ts_;
    CFTimeInterval fps_last_;
    int fps_frames_;
    int last_blink_phase_;
    float time_sec_;
    float ptr_x_;
    float ptr_y_;
    bool needs_redraw_;
    NSString* marked_text_;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
        CAMetalLayer* metalLayer = [CAMetalLayer layer];
        self.layer = metalLayer;
        renderer_ = create_metal_renderer((__bridge void*)metalLayer, VALDI_GLASS_SHADER_PATH);
        host_ = std::make_unique<NativeJsGalleryHost>(VALDI_GALLERY_JSCORE_BUNDLE);
        ptr_x_ = 0.5f; ptr_y_ = 0.5f;
        last_ts_ = 0.0; fps_last_ = 0.0; fps_frames_ = 0; last_blink_phase_ = -1; time_sec_ = 0.0f;
        needs_redraw_ = true;
        marked_text_ = @"";
        NSTrackingArea* area = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                            options:(NSTrackingMouseMoved | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect)
                                                              owner:self
                                                           userInfo:nil];
        [self addTrackingArea:area];
    }
    return self;
}

- (void)updatePointerFromEvent:(NSEvent*)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    float w = std::max(static_cast<float>(self.bounds.size.width), 1.0f);
    float h = std::max(static_cast<float>(self.bounds.size.height), 1.0f);
    ptr_x_ = std::clamp(static_cast<float>(p.x) / w, 0.0f, 1.0f);
    ptr_y_ = std::clamp(static_cast<float>(p.y) / h, 0.0f, 1.0f);
}

- (void)mouseMoved:(NSEvent*)e {
    [self updatePointerFromEvent:e];
    needs_redraw_ = true;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }

- (void)syncBackingScale {
    CGFloat scale = (self.window && self.window.backingScaleFactor > 0) ? self.window.backingScaleFactor : 2.0;
    if (self.layer) {
        self.layer.contentsScale = scale;
    }
    needs_redraw_ = true;
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self syncBackingScale];
    if (self.displayLink) { [self.displayLink invalidate]; self.displayLink = nil; }
    if (self.window) {
        if (@available(macOS 14.0, *)) {
            CADisplayLink* link = [self displayLinkWithTarget:self selector:@selector(onDisplayLink:)];
            link.preferredFrameRateRange = CAFrameRateRangeMake(80.0f, 120.0f, 120.0f);
            [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
            self.displayLink = link;
        }
    }
}

- (void)viewDidChangeBackingProperties {
    [super viewDidChangeBackingProperties];
    [self syncBackingScale];
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self syncBackingScale];
    // Render immediately during live window resize for zero-stretch, zero-lag resizing!
    if (renderer_ && host_ && newSize.width > 1 && newSize.height > 1) {
        float w = static_cast<float>(newSize.width);
        float h = static_cast<float>(newSize.height);
        float scale = static_cast<float>((self.window && self.window.backingScaleFactor > 0) ? self.window.backingScaleFactor : 2.0);
        if (host_->step_and_build(scene_, atlas_, w, h, scale, time_sec_, 1.0f / 120.0f, ptr_x_, ptr_y_)) {
            renderer_->render_to_surface(scene_, atlas_, 0.0);
        }
    }
}

- (void)mouseDown:(NSEvent*)e {
    [self.window makeFirstResponder:self];
    [self updatePointerFromEvent:e];
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    host_->pointer_down(p.x, p.y);
    needs_redraw_ = true;
}
- (void)mouseDragged:(NSEvent*)e {
    [self updatePointerFromEvent:e];
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    host_->pointer_move(p.x, p.y);
    needs_redraw_ = true;
}
- (void)mouseUp:(NSEvent*)e {
    [self updatePointerFromEvent:e];
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    host_->pointer_up(p.x, p.y);
    needs_redraw_ = true;
}
- (void)scrollWheel:(NSEvent*)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    host_->wheel(p.x, p.y, -static_cast<float>(e.scrollingDeltaY));
    needs_redraw_ = true;
}

- (void)keyDown:(NSEvent*)e {
    NSEventModifierFlags mods = e.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    NSString* ch = e.charactersIgnoringModifiers.lowercaseString;
    if (mods & NSEventModifierFlagCommand) {
        if ([ch isEqualToString:@"a"]) { host_->on_edit_command(@"SelectAll"); return; }
        if ([ch isEqualToString:@"c"]) {
            NSString* sel = host_->get_selected_text();
            if (sel.length > 0) {
                NSPasteboard* pb = [NSPasteboard generalPasteboard];
                [pb clearContents];
                [pb setString:sel forType:NSPasteboardTypeString];
            }
            return;
        }
        if ([ch isEqualToString:@"x"]) {
            NSString* sel = host_->get_selected_text();
            if (sel.length > 0) {
                NSPasteboard* pb = [NSPasteboard generalPasteboard];
                [pb clearContents];
                [pb setString:sel forType:NSPasteboardTypeString];
                host_->on_edit_command(@"Cut");
            }
            return;
        }
        if ([ch isEqualToString:@"v"]) {
            NSString* pasted = [[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString];
            if (pasted.length > 0) { marked_text_ = @""; host_->on_edit_command(@"Paste", pasted); }
            return;
        }
        if ([ch isEqualToString:@"z"]) {
            host_->on_edit_command((mods & NSEventModifierFlagShift) ? @"Redo" : @"Undo");
            return;
        }
    }
    [self interpretKeyEvents:@[e]];
}

// ---- Native macOS NSTextInputClient -> Unified IPlatformHost IME Contract ----
- (void)insertText:(id)string replacementRange:(NSRange)replacementRange {
    NSString* str = [string isKindOfClass:[NSAttributedString class]] ? ((NSAttributedString*)string).string : (NSString*)string;
    marked_text_ = @"";
    host_->on_commit_text(str);
}

- (void)setMarkedText:(id)string selectedRange:(NSRange)selectedRange replacementRange:(NSRange)replacementRange {
    NSString* str = [string isKindOfClass:[NSAttributedString class]] ? ((NSAttributedString*)string).string : (NSString*)string;
    marked_text_ = str ?: @"";
    host_->on_marked_text(marked_text_);
}

- (void)unmarkText {
    marked_text_ = @"";
    host_->on_marked_text(@"");
}

- (BOOL)hasMarkedText { return marked_text_.length > 0; }
- (NSRange)markedRange { return marked_text_.length > 0 ? NSMakeRange(0, marked_text_.length) : NSMakeRange(NSNotFound, 0); }
- (NSRange)selectedRange { return NSMakeRange(0, 0); }
- (NSArray<NSAttributedStringKey>*)validAttributesForMarkedText { return @[]; }
- (NSAttributedString*)attributedSubstringForProposedRange:(NSRange)range actualRange:(NSRangePointer)actualRange { return nil; }
- (NSUInteger)characterIndexForPoint:(NSPoint)point { return 0; }

- (NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actualRange {
    NSRect caretView = host_->get_caret_rect();
    NSRect caretWin = [self convertRect:caretView toView:nil];
    return [self.window convertRectToScreen:caretWin];
}

- (void)doCommandBySelector:(SEL)selector {
    if (selector == @selector(deleteBackward:)) host_->on_edit_command(@"Backspace");
    else if (selector == @selector(deleteForward:)) host_->on_edit_command(@"Delete");
    else if (selector == @selector(moveLeft:) || selector == @selector(moveBackward:)) host_->on_edit_command(@"Left");
    else if (selector == @selector(moveRight:) || selector == @selector(moveForward:)) host_->on_edit_command(@"Right");
    else if (selector == @selector(moveLeftAndModifySelection:)) host_->on_edit_command(@"ShiftLeft");
    else if (selector == @selector(moveRightAndModifySelection:)) host_->on_edit_command(@"ShiftRight");
    else if (selector == @selector(moveToBeginningOfLine:) || selector == @selector(moveToLeftEndOfLine:)) host_->on_edit_command(@"Home");
    else if (selector == @selector(moveToEndOfLine:) || selector == @selector(moveToRightEndOfLine:)) host_->on_edit_command(@"End");
    else if (selector == @selector(moveToBeginningOfLineAndModifySelection:) || selector == @selector(moveToLeftEndOfLineAndModifySelection:)) host_->on_edit_command(@"ShiftHome");
    else if (selector == @selector(moveToEndOfLineAndModifySelection:) || selector == @selector(moveToRightEndOfLineAndModifySelection:)) host_->on_edit_command(@"ShiftEnd");
    else if (selector == @selector(insertNewline:) || selector == @selector(insertLineBreak:)) host_->on_edit_command(@"Enter");
    else if (selector == @selector(cancelOperation:)) { marked_text_ = @""; host_->on_edit_command(@"Escape"); }
}

- (void)onDisplayLink:(CADisplayLink*)link {
    CFTimeInterval target_ts = link.targetTimestamp;
    float dt = (last_ts_ > 0.0) ? std::clamp(static_cast<float>(target_ts - last_ts_), 0.001f, 0.05f) : (1.0f / 120.0f);
    last_ts_ = target_ts;
    time_sec_ += dt;

    fps_frames_++;
    if (fps_last_ == 0.0) fps_last_ = target_ts;
    else if (target_ts - fps_last_ >= 0.5) {
        int hz = static_cast<int>(std::round(fps_frames_ / (target_ts - fps_last_)));
        self.window.title = [NSString stringWithFormat:@"Valdi-Glass Style Lab • Native Metal + JSCore (%d Hz)", hz];
        fps_frames_ = 0; fps_last_ = target_ts;
    }

    float w = static_cast<float>(self.bounds.size.width);
    float h = static_cast<float>(self.bounds.size.height);
    float scale = static_cast<float>(self.window.backingScaleFactor > 0 ? self.window.backingScaleFactor : 2.0);
    bool force_draw = needs_redraw_;
    needs_redraw_ = false;
    if (host_->step_and_build(scene_, atlas_, w, h, scale, time_sec_, dt, ptr_x_, ptr_y_, force_draw)) {
        if (renderer_) {
            renderer_->render_to_surface(scene_, atlas_, target_ts);
        }
    }
}
@end

int main(int argc, char** argv) {
    @autoreleasepool {
        if (argc >= 3 && std::strcmp(argv[1], "--headless") == 0) {
            std::string out_png = argv[2];
            bool dark = false;
            std::string page = "foundation";
            for (int i = 3; i < argc; ++i) {
                if (std::strcmp(argv[i], "--dark") == 0) dark = true;
                else if (std::strcmp(argv[i], "--page") == 0 && i + 1 < argc) page = argv[++i];
            }
            NativeJsGalleryHost host(VALDI_GALLERY_JSCORE_BUNDLE);
            if (!host.is_valid()) return 1;
            host.set_page(page, dark);
            auto renderer = create_metal_renderer(nullptr, VALDI_GLASS_SHADER_PATH);
            if (!renderer) return 2;
            TextAtlas atlas;
            GlassScene scene;
            host.step_and_build(scene, atlas, 1120.0f, 760.0f, 2.0f, 0.0f, 1.0f / 120.0f, 0.5f, 0.5f);
            if (!renderer->render_to_png(scene, atlas, out_png)) return 3;
            std::printf("[valdi_glass_gallery] Native Metal + JSCore rendered 21-Control Style Lab -> %s (quads=%zu, shadows=%zu, sprites=%zu, glass=%zu)\n",
                        out_png.c_str(), scene.quads.size(), scene.shadows.size(), scene.mono_sprites.size(), scene.glasses.size());
            return 0;
        }

        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSRect rect = NSMakeRect(120, 120, 1120, 760);
        NSWindow* win = [[NSWindow alloc] initWithContentRect:rect
                                                    styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable)
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
        win.title = @"Valdi-Glass Style Lab • Native Metal + JSCore (120 Hz)";
        win.contentView = [[ValdiGalleryMetalView alloc] initWithFrame:rect];
        [win makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
        [NSApp run];
    }
    return 0;
}
