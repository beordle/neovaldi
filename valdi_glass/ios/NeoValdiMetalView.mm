#import "NeoValdiMetalView.h"

#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

#include "valdi_core/cpp/Interfaces/IMainThreadDispatcher.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass_host/EngineSession.hpp"
#include "valdi_glass_host/GalleryRoot.hpp"
#include "valdi_glass_host/IHostPlatform.hpp"

#include <algorithm>
#include <cmath>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

using valdi_glass::host::EngineSession;
using valdi_glass::host::IHostPlatform;
using valdi_glass::host::PointerAction;
using valdi_glass::host::RootSpec;
using valdi_glass::host::SurfaceMetrics;
using valdi_glass::host::TextInputKind;
using valdi_glass::host::TextRange;

@interface NeoValdiMetalView () <UITextFieldDelegate, UITextViewDelegate>
- (void)hostRequestFrame;
- (void)hostBeginTextInput:(NSString *)text selection:(TextRange)selection kind:(TextInputKind)kind;
- (void)hostEndTextInput;
- (void)hostSetTextInputSelection:(TextRange)selection;
- (void)hostSetTextInputText:(NSString *)text selection:(TextRange)selection;
@end

namespace {

class IosMainThreadDispatcher final : public Valdi::IMainThreadDispatcher {
public:
    explicit IosMainThreadDispatcher(__weak NeoValdiMetalView* view) : _view(view) {}

    void dispatch(Valdi::DispatchFunction* function, bool sync) override {
        if (!function) return;
        if (sync && [NSThread isMainThread]) {
            (*function)();
            delete function;
            return;
        }
        {
            std::lock_guard<std::mutex> lock(_mu);
            if (_shutdown) {
                delete function;
                return;
            }
            _queue.push_back(function);
        }
        __weak NeoValdiMetalView* weakView = _view;
        dispatch_async(dispatch_get_main_queue(), ^{
            NeoValdiMetalView* strongView = weakView;
            if (strongView) {
                [strongView hostRequestFrame];
            }
        });
    }

    size_t drain() {
        std::deque<Valdi::DispatchFunction*> batch;
        {
            std::lock_guard<std::mutex> lock(_mu);
            batch.swap(_queue);
        }
        size_t ran = 0;
        for (Valdi::DispatchFunction* fn : batch) {
            if (fn) {
                (*fn)();
                delete fn;
                ++ran;
            }
        }
        return ran;
    }

    void shutdown() {
        std::deque<Valdi::DispatchFunction*> dropped;
        {
            std::lock_guard<std::mutex> lock(_mu);
            _shutdown = true;
            dropped.swap(_queue);
        }
        for (Valdi::DispatchFunction* fn : dropped) {
            delete fn;
        }
    }

private:
    __weak NeoValdiMetalView* _view;
    std::mutex _mu;
    std::deque<Valdi::DispatchFunction*> _queue;
    bool _shutdown = false;
};

class IosHostPlatform final : public IHostPlatform {
public:
    explicit IosHostPlatform(__weak NeoValdiMetalView* view)
        : _view(view), _dispatcher(Valdi::makeShared<IosMainThreadDispatcher>(view)) {}

    Valdi::Ref<Valdi::IMainThreadDispatcher> mainThreadDispatcher() override {
        return _dispatcher;
    }

    size_t drain() override {
        return _dispatcher->drain();
    }

    void shutdownDispatcher() override {
        _dispatcher->shutdown();
    }

    snap::valdi_core::JavaScriptEngineType javaScriptEngine() const override {
        return snap::valdi_core::JavaScriptEngineType::QuickJS;
    }

    Valdi::PlatformType platformType() const override {
        return Valdi::PlatformTypeIOS;
    }

    void log(Valdi::LogType type, const std::string& message) override {
        if (type == Valdi::LogTypeError || type == Valdi::LogTypeWarn) {
            NSLog(@"[NeoValdi] %s", message.c_str());
        }
    }

    void beginTextInput(const Valdi::StringBox& text, TextRange selection, TextInputKind kind) override {
        NeoValdiMetalView* strongView = _view;
        if (!strongView) return;
        NSString* nsText = [NSString stringWithUTF8String:text.getCStr()] ?: @"";
        [strongView hostBeginTextInput:nsText selection:selection kind:kind];
    }

    void endTextInput() override {
        NeoValdiMetalView* strongView = _view;
        if (strongView) {
            [strongView hostEndTextInput];
        }
    }

    void setTextInputSelection(TextRange selection) override {
        NeoValdiMetalView* strongView = _view;
        if (strongView) {
            [strongView hostSetTextInputSelection:selection];
        }
    }

    void setTextInputText(const Valdi::StringBox& text, TextRange selection) override {
        NeoValdiMetalView* strongView = _view;
        if (!strongView) return;
        NSString* nsText = [NSString stringWithUTF8String:text.getCStr()] ?: @"";
        [strongView hostSetTextInputText:nsText selection:selection];
    }

    bool rasterizeEmoji(std::string_view utf8Cluster, float pixelSize, valdi_glass::EmojiBitmap& out) override {
        if (utf8Cluster.empty() || pixelSize < 4.0f) return false;
        @autoreleasepool {
            NSString* str = [[NSString alloc] initWithBytes:utf8Cluster.data()
                                                     length:utf8Cluster.size()
                                                   encoding:NSUTF8StringEncoding];
            if (!str || str.length == 0) return false;

            CTFontRef emojiFont = CTFontCreateWithName(CFSTR("AppleColorEmoji"), pixelSize, nullptr);
            if (!emojiFont) return false;

            NSDictionary* attrs = @{(__bridge NSString*)kCTFontAttributeName: (__bridge id)emojiFont};
            NSAttributedString* attrStr = [[NSAttributedString alloc] initWithString:str attributes:attrs];
            CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attrStr);
            if (!line) {
                CFRelease(emojiFont);
                return false;
            }

            CGFloat ascent = 0, descent = 0, leading = 0;
            double advance = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
            CGRect bounds = CTLineGetImageBounds(line, nullptr);
            if (bounds.size.width < 1.0 || bounds.size.height < 1.0) {
                CFRelease(line);
                CFRelease(emojiFont);
                return false;
            }

            const int minX = static_cast<int>(std::floor(bounds.origin.x)) - 1;
            const int minY = static_cast<int>(std::floor(bounds.origin.y)) - 1;
            const int maxX = static_cast<int>(std::ceil(bounds.origin.x + bounds.size.width)) + 1;
            const int maxY = static_cast<int>(std::ceil(bounds.origin.y + bounds.size.height)) + 1;
            const uint32_t w = static_cast<uint32_t>(std::max(1, maxX - minX));
            const uint32_t h = static_cast<uint32_t>(std::max(1, maxY - minY));

            std::vector<uint8_t> rgba(size_t(w) * h * 4, 0);
            CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CGContextRef ctx = CGBitmapContextCreate(
                rgba.data(), w, h, 8, w * 4, srgb,
                static_cast<uint32_t>(kCGImageAlphaPremultipliedLast) | static_cast<uint32_t>(kCGBitmapByteOrder32Big));
            CGColorSpaceRelease(srgb);
            if (!ctx) {
                CFRelease(line);
                CFRelease(emojiFont);
                return false;
            }

            CGContextSetTextPosition(ctx, -minX, -minY);
            CTLineDraw(line, ctx);
            CGContextRelease(ctx);
            CFRelease(line);
            CFRelease(emojiFont);

            // Convert premultiplied RGBA8 to straight-alpha RGBA8 as required by EmojiBitmap.
            for (size_t i = 0; i < rgba.size(); i += 4) {
                uint8_t a = rgba[i + 3];
                if (a > 0 && a < 255) {
                    rgba[i + 0] = static_cast<uint8_t>(std::min(255u, (uint32_t(rgba[i + 0]) * 255u + a / 2u) / a));
                    rgba[i + 1] = static_cast<uint8_t>(std::min(255u, (uint32_t(rgba[i + 1]) * 255u + a / 2u) / a));
                    rgba[i + 2] = static_cast<uint8_t>(std::min(255u, (uint32_t(rgba[i + 2]) * 255u + a / 2u) / a));
                }
            }

            out.width = static_cast<int>(w);
            out.height = static_cast<int>(h);
            out.left = static_cast<float>(minX);
            out.top = static_cast<float>(maxY);
            out.advance = static_cast<float>(advance);
            out.rgba = std::move(rgba);
            return true;
        }
    }

    void requestFrame() override {
        NeoValdiMetalView* strongView = _view;
        if (strongView) {
            [strongView hostRequestFrame];
        }
    }

private:
    __weak NeoValdiMetalView* _view;
    Valdi::Ref<IosMainThreadDispatcher> _dispatcher;
};

static TextRange rangeFromTextInput(id<UITextInput> field, UITextRange* range) {
    if (!field || !range) return {0, 0};
    NSInteger start = [field offsetFromPosition:field.beginningOfDocument toPosition:range.start];
    NSInteger end = [field offsetFromPosition:field.beginningOfDocument toPosition:range.end];
    return {
        static_cast<int32_t>(std::max<NSInteger>(0, start)),
        static_cast<int32_t>(std::max<NSInteger>(0, end)),
    };
}

static void applySelectionToField(id<UITextInput> field, TextRange sel) {
    if (!field) return;
    NSInteger len = [field offsetFromPosition:field.beginningOfDocument toPosition:field.endOfDocument];
    NSInteger s = std::clamp<NSInteger>(sel.start, 0, len);
    NSInteger e = std::clamp<NSInteger>(sel.end, s, len);
    UITextPosition* p0 = [field positionFromPosition:field.beginningOfDocument offset:s];
    UITextPosition* p1 = [field positionFromPosition:field.beginningOfDocument offset:e];
    if (p0 && p1) {
        field.selectedTextRange = [field textRangeFromPosition:p0 toPosition:p1];
    }
}

} // namespace

@implementation NeoValdiMetalView {
    std::shared_ptr<IosHostPlatform> _platform;
    std::unique_ptr<EngineSession> _session;
    std::unique_ptr<valdi_glass::IGlassRenderer> _renderer;
    CADisplayLink* _displayLink;
    // The control the input method types into for the field being edited: _imeField, or
    // _imeTextView when the field holds several lines, as a UITextField drops newlines.
    UITextField* _imeField;
    UITextView* _imeTextView;
    BOOL _imeIsMultiline;
    BOOL _syncingIme;
    BOOL _needsStep;
    BOOL _hasActiveTouch;
    UITouch* _activeTouch;
    NSString* _metallibPath;
    NSString* _rootComponentPath;
    NSString* _title;
}

+ (Class)layerClass {
    return [CAMetalLayer class];
}

- (instancetype)initWithFrame:(CGRect)frame
                 metallibPath:(nullable NSString *)metallibPath
                        title:(nullable NSString *)title {
    NSString* defaultRoot = [NSString stringWithUTF8String:valdi_glass::host::kGalleryRootComponent.data()];
    return [self initWithFrame:frame metallibPath:metallibPath rootComponentPath:defaultRoot title:title];
}

- (instancetype)initWithFrame:(CGRect)frame
                 metallibPath:(nullable NSString *)metallibPath
            rootComponentPath:(NSString *)rootComponentPath
                        title:(nullable NSString *)title {
    if ((self = [super initWithFrame:frame])) {
        if (metallibPath.length > 0) {
            _metallibPath = [metallibPath copy];
        } else {
            NSBundle* fwBundle = [NSBundle bundleForClass:[NeoValdiMetalView class]];
            _metallibPath = [[fwBundle pathForResource:@"valdi_glass_ios" ofType:@"metallib"] copy]
                ?: [[[NSBundle mainBundle] pathForResource:@"valdi_glass_ios" ofType:@"metallib"] copy];
        }
        _rootComponentPath = [rootComponentPath copy];
        _title = [title copy] ?: @"NeoValdi";
        _needsStep = YES;

        self.multipleTouchEnabled = NO;
        self.opaque = YES;
        self.backgroundColor = [UIColor clearColor];
        self.contentScaleFactor = [UIScreen mainScreen].scale;

        CAMetalLayer* ml = (CAMetalLayer*)self.layer;
        ml.device = MTLCreateSystemDefaultDevice();
        ml.contentsScale = self.contentScaleFactor;

        // Hidden OS IME proxies owned by the unified host, one of them in use at a time.
        _imeField = [[UITextField alloc] initWithFrame:CGRectMake(0, -100, 1, 1)];
        _imeField.alpha = 0.01;
        _imeField.autocorrectionType = UITextAutocorrectionTypeDefault;
        _imeField.returnKeyType = UIReturnKeyDone;
        _imeField.delegate = self;
        [_imeField addTarget:self action:@selector(onImeEditingChanged:) forControlEvents:UIControlEventEditingChanged];
        [self addSubview:_imeField];

        _imeTextView = [[UITextView alloc] initWithFrame:CGRectMake(0, -100, 1, 1)];
        _imeTextView.alpha = 0.01;
        _imeTextView.autocorrectionType = UITextAutocorrectionTypeDefault;
        _imeTextView.delegate = self;
        [self addSubview:_imeTextView];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onKeyboardWillChangeFrame:)
                                                     name:UIKeyboardWillChangeFrameNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onKeyboardWillHide:)
                                                     name:UIKeyboardWillHideNotification
                                                   object:nil];

        [self bootEngineIfNeeded];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_displayLink invalidate];
    _displayLink = nil;
    _session.reset();
    _renderer.reset();
    _platform.reset();
}

- (SurfaceMetrics)currentMetrics {
    SurfaceMetrics m{};
    m.widthPts = std::max<float>(1.0f, static_cast<float>(self.bounds.size.width));
    m.heightPts = std::max<float>(1.0f, static_cast<float>(self.bounds.size.height));
    CGFloat scale = self.window ? self.window.screen.scale : [UIScreen mainScreen].scale;
    m.density = std::max<float>(1.0f, static_cast<float>(scale));
    UIEdgeInsets sa = self.safeAreaInsets;
    m.safeArea = {
        static_cast<float>(sa.top),
        static_cast<float>(sa.right),
        static_cast<float>(sa.bottom),
        static_cast<float>(sa.left),
    };
    if (_session) {
        m.keyboardInset = _session->metrics().keyboardInset;
        m.editingFieldBottom = _session->metrics().editingFieldBottom;
    }
    return m;
}

- (void)bootEngineIfNeeded {
    if (_session) return;
    CAMetalLayer* ml = (CAMetalLayer*)self.layer;
    if (_metallibPath.length > 0) {
        _renderer = valdi_glass::create_metal_renderer((__bridge void*)ml, std::string([_metallibPath UTF8String]));
    }
    _platform = std::make_shared<IosHostPlatform>(self);

    std::string rootStr([_rootComponentPath UTF8String]);
    std::string titleStr([_title UTF8String]);
    RootSpec spec;
    if (rootStr == valdi_glass::host::kGalleryRootComponent) {
        spec = valdi_glass::host::galleryRootSpec(std::move(titleStr));
    } else {
        spec = RootSpec{
            Valdi::StringCache::getGlobal().makeString(rootStr),
            [titleStr](const SurfaceMetrics& metrics) {
                return valdi_glass::host::makeGalleryRootViewModel({
                    .title = titleStr,
                    .compact = valdi_glass::host::isCompactWidth(metrics.widthPts),
                    .safeArea = metrics.safeArea,
                    .keyboardInset = metrics.keyboardInset,
                    .editingFieldBottom = metrics.editingFieldBottom,
                });
            },
        };
    }

    _session = EngineSession::create(_platform, std::move(spec), [self currentMetrics]);
    _needsStep = YES;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [self updateSurfaceMetrics];
        if (!_displayLink) {
            _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(onDisplayLinkTick:)];
            if (@available(iOS 15.0, *)) {
                _displayLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
            }
            [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
    } else {
        [_displayLink invalidate];
        _displayLink = nil;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateSurfaceMetrics];
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self updateSurfaceMetrics];
}

- (void)updateSurfaceMetrics {
    CAMetalLayer* ml = (CAMetalLayer*)self.layer;
    CGFloat scale = self.window ? self.window.screen.scale : [UIScreen mainScreen].scale;
    ml.contentsScale = scale;
    ml.drawableSize = CGSizeMake(std::max<CGFloat>(1.0, self.bounds.size.width * scale),
                                 std::max<CGFloat>(1.0, self.bounds.size.height * scale));
    if (_session) {
        _session->apply([self currentMetrics]);
        _needsStep = YES;
    }
}

- (void)hostRequestFrame {
    _needsStep = YES;
}

- (void)onDisplayLinkTick:(CADisplayLink*)link {
    if (!_session || !_renderer) return;
    if (self.bounds.size.width < 2.0 || self.bounds.size.height < 2.0) return;

    auto frame = _session->stepAndBuild();
    if (frame.changed && frame.scene && frame.atlas) {
        _renderer->render_to_surface(*frame.scene, *frame.atlas, link.targetTimestamp);
    }
    _needsStep = NO;
}

#pragma mark - Unified Touch Routing

- (void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    UITouch* touch = [touches anyObject];
    if (!touch || !_session) return;
    _activeTouch = touch;
    _hasActiveTouch = YES;
    CGPoint pt = [touch locationInView:self];
    _session->pointer(PointerAction::Down, static_cast<float>(pt.x), static_cast<float>(pt.y), touch.timestamp * 1000.0);
    _needsStep = YES;
}

- (void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    if (!_hasActiveTouch || ![touches containsObject:_activeTouch] || !_session) return;
    CGPoint pt = [_activeTouch locationInView:self];
    _session->pointer(PointerAction::Move, static_cast<float>(pt.x), static_cast<float>(pt.y), _activeTouch.timestamp * 1000.0);
    _needsStep = YES;
}

- (void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    if (!_hasActiveTouch || ![touches containsObject:_activeTouch] || !_session) return;
    CGPoint pt = [_activeTouch locationInView:self];
    _session->pointer(PointerAction::Up, static_cast<float>(pt.x), static_cast<float>(pt.y), _activeTouch.timestamp * 1000.0);
    _hasActiveTouch = NO;
    _activeTouch = nil;
    _needsStep = YES;
}

- (void)touchesCancelled:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    if (!_hasActiveTouch || !_session) return;
    CGPoint pt = [_activeTouch locationInView:self];
    _session->pointer(PointerAction::Cancel, static_cast<float>(pt.x), static_cast<float>(pt.y), _activeTouch.timestamp * 1000.0);
    _hasActiveTouch = NO;
    _activeTouch = nil;
    _needsStep = YES;
}

#pragma mark - Unified OS IME & Keyboard Avoidance

- (void)dismissKeyboard {
    if (_session) {
        _session->textInputCancel();
    }
    [self hostEndTextInput];
}

- (UIView<UITextInput>*)activeImeControl {
    return _imeIsMultiline ? _imeTextView : _imeField;
}

- (NSString*)activeImeText {
    return (_imeIsMultiline ? _imeTextView.text : _imeField.text) ?: @"";
}

- (void)setActiveImeText:(NSString*)text {
    if (_imeIsMultiline) {
        _imeTextView.text = text ?: @"";
    } else {
        _imeField.text = text ?: @"";
    }
}

- (void)hostBeginTextInput:(NSString*)text selection:(TextRange)selection kind:(TextInputKind)kind {
    _syncingIme = YES;
    _imeIsMultiline = kind == TextInputKind::Multiline;
    _imeField.secureTextEntry = kind == TextInputKind::Password;
    [self setActiveImeText:text];
    UIView<UITextInput>* control = [self activeImeControl];
    if (![control isFirstResponder]) {
        [control becomeFirstResponder];
    }
    applySelectionToField(control, selection);
    _syncingIme = NO;
}

- (void)hostEndTextInput {
    _syncingIme = YES;
    UIView<UITextInput>* control = [self activeImeControl];
    if ([control isFirstResponder]) {
        [control resignFirstResponder];
    }
    _syncingIme = NO;
}

- (void)hostSetTextInputSelection:(TextRange)selection {
    if (_syncingIme) return;
    _syncingIme = YES;
    applySelectionToField([self activeImeControl], selection);
    _syncingIme = NO;
}

- (void)hostSetTextInputText:(NSString*)text selection:(TextRange)selection {
    if (_syncingIme) return;
    _syncingIme = YES;
    [self setActiveImeText:text];
    applySelectionToField([self activeImeControl], selection);
    _syncingIme = NO;
}

- (void)reportImeChange {
    if (_syncingIme || !_session) return;
    UIView<UITextInput>* control = [self activeImeControl];
    TextRange sel = rangeFromTextInput(control, control.selectedTextRange);
    TextRange composing =
        control.markedTextRange ? rangeFromTextInput(control, control.markedTextRange) : TextRange{0, 0};
    const char* utf8 = [[self activeImeText] UTF8String] ?: "";
    _session->textInputUpdate(utf8, sel, composing);
    _needsStep = YES;
}

- (void)onImeEditingChanged:(UITextField*)field {
    [self reportImeChange];
}

- (void)textViewDidChange:(UITextView*)textView {
    [self reportImeChange];
}

// The session answers whether the return key also types a newline.
- (BOOL)commitIme {
    if (!_session) return NO;
    const bool typesNewline = _session->textInputCommit();
    _needsStep = YES;
    return typesNewline ? YES : NO;
}

- (BOOL)textFieldShouldReturn:(UITextField*)textField {
    [self commitIme];
    return NO;
}

- (BOOL)textView:(UITextView*)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString*)text {
    if (![text isEqualToString:@"\n"]) return YES;
    return [self commitIme];
}

- (void)onKeyboardWillChangeFrame:(NSNotification*)note {
    if (!_session || !self.window) return;
    CGRect endScreen = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect endLocal = [self convertRect:endScreen fromView:nil];
    CGRect overlap = CGRectIntersection(self.bounds, endLocal);
    float inset = CGRectIsNull(overlap) ? 0.0f : static_cast<float>(std::max<CGFloat>(0.0, overlap.size.height));
    _session->setKeyboardInset(inset);
    _needsStep = YES;
}

- (void)onKeyboardWillHide:(NSNotification*)note {
    if (!_session) return;
    _session->setKeyboardInset(0.0f);
    _needsStep = YES;
}

@end
