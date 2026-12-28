#import "NeoValdiMetalView.h"

#import <CoreGraphics/CoreGraphics.h>
#import <CoreMotion/CoreMotion.h>
#import <CoreText/CoreText.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

#include "NeoValdiPlatformServices.h"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueFunctionWithCallable.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"
#include "valdi_core/cpp/Utils/ValueUtils.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass_host/EngineSession.hpp"
#include "valdi_glass_host/EngineThreadQueue.hpp"
#include "valdi_glass_host/GalleryRoot.hpp"
#include "valdi_glass_host/IHostPlatform.hpp"
#include "valdi_glass_host/TiltLight.hpp"

#include <algorithm>
#include <cmath>
#include <memory>
#include <optional>
#include <string>
#include <vector>

using valdi_glass::host::EngineSession;
using valdi_glass::host::EngineThreadQueue;
using valdi_glass::host::IHostPlatform;
using valdi_glass::host::PointerAction;
using valdi_glass::host::RootSpec;
using valdi_glass::host::SurfaceMetrics;
using valdi_glass::host::TextInputField;
using valdi_glass::host::TextInputKind;
using valdi_glass::host::TextRange;

@interface NeoValdiMetalView () <UITextFieldDelegate, UITextViewDelegate, UIEditMenuInteractionDelegate>
- (void)hostRequestFrame;
- (void)hostBeginTextInput:(NSString *)text selection:(TextRange)selection kind:(TextInputKind)kind;
- (void)hostEndTextInput;
- (void)hostSetTextInputSelection:(TextRange)selection;
- (void)hostSetTextInputText:(NSString *)text selection:(TextRange)selection;
@end

namespace {

class IosHostPlatform final : public IHostPlatform {
public:
    explicit IosHostPlatform(__weak NeoValdiMetalView* view)
        : _view(view), _dispatcher(Valdi::makeShared<EngineThreadQueue>([view] {
              dispatch_async(dispatch_get_main_queue(), ^{
                  [view hostRequestFrame];
              });
          })) {}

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

    void beginTextInput(const Valdi::StringBox& text, TextRange selection, const TextInputField& field) override {
        NeoValdiMetalView* strongView = _view;
        if (!strongView) return;
        NSString* nsText = [NSString stringWithUTF8String:text.getCStr()] ?: @"";
        [strongView hostBeginTextInput:nsText selection:selection kind:field.kind];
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

    void decodeImage(const Valdi::BytesView& bytes,
                     uint32_t maxSide,
                     Valdi::Function<void(Valdi::Result<DecodedImage>)> completion) override {
        completion(valdi_glass::ios::decodeImage(bytes, maxSide));
    }

    std::shared_ptr<snap::valdi_core::HTTPRequestManager> httpRequestManager() override {
        return valdi_glass::ios::makeHttpRequestManager();
    }

    void requestFrame() override {
        NeoValdiMetalView* strongView = _view;
        if (strongView) {
            [strongView hostRequestFrame];
        }
    }

private:
    __weak NeoValdiMetalView* _view;
    Valdi::Ref<EngineThreadQueue> _dispatcher;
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
    id _editMenuInteraction API_AVAILABLE(ios(16.0));
    UILongPressGestureRecognizer* _textLongPress;
    // 0 = none, 1 = dragging start handle, 2 = dragging end handle
    int _draggingHandle;
    int32_t _dragFixedOffset;
    int32_t _lastDragTargetOffset;
    UISelectionFeedbackGenerator* _selectionHaptic;
    UIImpactFeedbackGenerator* _lightHaptic;
    UIImpactFeedbackGenerator* _mediumHaptic;
    UINotificationFeedbackGenerator* _notifyHaptic;
    NSString* _metallibPath;
    NSString* _rootComponentPath;
    NSString* _title;
    std::shared_ptr<std::string> _rootJson;
    std::shared_ptr<std::string> _directDictationJson;
    CMMotionManager* _motionManager;
    std::optional<valdi_glass::host::TiltLight> _tiltLight;
    NSTimeInterval _lastMotionTime;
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
        _rootJson = std::make_shared<std::string>();
        _directDictationJson = std::make_shared<std::string>();
        _tiltLight.emplace(0.28f, 0.22f);
        [self hostRequestFrame];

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

        if (@available(iOS 16.0, *)) {
            UIEditMenuInteraction* interaction = [[UIEditMenuInteraction alloc] initWithDelegate:self];
            _editMenuInteraction = interaction;
            [self addInteraction:interaction];
        }
        _textLongPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onTextLongPress:)];
        _textLongPress.minimumPressDuration = 0.40;
        _textLongPress.cancelsTouchesInView = NO;
        _textLongPress.delaysTouchesBegan = NO;
        _textLongPress.delaysTouchesEnded = NO;
        [self addGestureRecognizer:_textLongPress];
        _selectionHaptic = [[UISelectionFeedbackGenerator alloc] init];
        _lightHaptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        _mediumHaptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        _notifyHaptic = [[UINotificationFeedbackGenerator alloc] init];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onKeyboardWillChangeFrame:)
                                                     name:UIKeyboardWillChangeFrameNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onKeyboardWillHide:)
                                                     name:UIKeyboardWillHideNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(reportReducedMotion)
                                                     name:UIAccessibilityReduceMotionStatusDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onAppDidBecomeActive)
                                                     name:UIApplicationDidBecomeActiveNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onAppWillResignActive)
                                                     name:UIApplicationWillResignActiveNotification
                                                   object:nil];

        [self bootEngineIfNeeded];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopGyroLighting];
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
        auto rootJsonPtr = _rootJson;
        auto directDictationPtr = _directDictationJson;
        __weak NeoValdiMetalView* weakSelf = self;
        auto onEventFn = Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
            [weakSelf](const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
                auto toPlainString = [](const Valdi::Value& v) -> std::string {
                    if (v.isString()) return v.toStringBox().slowToString();
                    if (v.isNullOrUndefined()) return "";
                    return v.toString();
                };
                std::string type = callContext.getParametersSize() > 0 ? toPlainString(callContext.getParameter(0)) : "";
                std::string val = callContext.getParametersSize() > 1 ? toPlainString(callContext.getParameter(1)) : "";
                NSString* nsType = [NSString stringWithUTF8String:type.c_str()] ?: @"";
                NSString* nsVal = [NSString stringWithUTF8String:val.c_str()] ?: @"";
                dispatch_async(dispatch_get_main_queue(), ^{
                    NeoValdiMetalView* strongSelf = weakSelf;
                    if (!strongSelf) return;
                    if ([nsType isEqualToString:@"dismissKeyboard"]) {
                        [strongSelf dismissKeyboard];
                    }
                    if (strongSelf.onWorkbenchEvent) {
                        strongSelf.onWorkbenchEvent(nsType, nsVal);
                    }
                });
                return Valdi::Value::undefined();
            });
        auto onHapticFn = Valdi::makeShared<Valdi::ValueFunctionWithCallable>(
            [weakSelf](const Valdi::ValueFunctionCallContext& callContext) -> Valdi::Value {
                std::string style = "light";
                if (callContext.getParametersSize() > 0 && callContext.getParameter(0).isString()) {
                    style = callContext.getParameter(0).toStringBox().slowToString();
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    NeoValdiMetalView* strongSelf = weakSelf;
                    if (!strongSelf) return;
                    if (style == "selection") {
                        [strongSelf->_selectionHaptic selectionChanged];
                    } else if (style == "medium" || style == "heavy") {
                        [strongSelf->_mediumHaptic impactOccurred];
                    } else if (style == "warning") {
                        [strongSelf->_notifyHaptic notificationOccurred:UINotificationFeedbackTypeWarning];
                    } else {
                        [strongSelf->_lightHaptic impactOccurred];
                    }
                });
                return Valdi::Value::undefined();
            });
        struct CachedIosRootVm {
            std::string lastJson;
            std::string lastDictJson;
            bool hasLastJson = false;
            Valdi::Ref<Valdi::ValueMap> parsedMap;
            Valdi::Value parsedDict;
            valdi_glass::host::SafeArea lastSafeArea{};
            float lastKeyboardInset = -1.0f;
            float lastEditingFieldBottom = -1.0f;
            Valdi::Shared<Valdi::ValueConvertible> cachedVm;
        };
        auto vmCache = std::make_shared<CachedIosRootVm>();
        const SurfaceMetrics initMetrics = [self currentMetrics];
        const double initialWidthPts = static_cast<double>(initMetrics.widthPts);
        const double initialHeightPts = static_cast<double>(initMetrics.heightPts);
        spec = RootSpec{
            Valdi::StringCache::getGlobal().makeString(rootStr),
            [rootJsonPtr, directDictationPtr, vmCache, initialWidthPts, initialHeightPts, onEventFn, onHapticFn](const SurfaceMetrics& metrics) -> Valdi::Shared<Valdi::ValueConvertible> {
                struct VM : public Valdi::ValueConvertible {
                    Valdi::Value value;
                    explicit VM(Valdi::Value v) : value(std::move(v)) {}
                    Valdi::Value toValue() override { return value; }
                };
                const std::string curJson = rootJsonPtr ? *rootJsonPtr : std::string();
                const std::string curDict = directDictationPtr ? *directDictationPtr : std::string();
                const bool jsonChanged = !vmCache->hasLastJson || curJson != vmCache->lastJson || curDict != vmCache->lastDictJson;
                const bool insetsChanged =
                    metrics.safeArea.top != vmCache->lastSafeArea.top ||
                    metrics.safeArea.right != vmCache->lastSafeArea.right ||
                    metrics.safeArea.bottom != vmCache->lastSafeArea.bottom ||
                    metrics.safeArea.left != vmCache->lastSafeArea.left ||
                    metrics.keyboardInset != vmCache->lastKeyboardInset ||
                    metrics.editingFieldBottom != vmCache->lastEditingFieldBottom;
                if (!jsonChanged && !insetsChanged && vmCache->cachedVm != nullptr) {
                    return vmCache->cachedVm;
                }
                if (jsonChanged) {
                    vmCache->lastJson = curJson;
                    vmCache->lastDictJson = curDict;
                    vmCache->hasLastJson = true;
                    vmCache->parsedMap = nullptr;
                    if (!curJson.empty()) {
                        auto parsed = Valdi::jsonToValue(std::string_view(curJson));
                        if (parsed && parsed.value().isMap()) {
                            vmCache->parsedMap = parsed.value().getMapRef();
                        }
                    }
                    vmCache->parsedDict = Valdi::Value::undefined();
                    if (!curDict.empty()) {
                        auto parsedDict = Valdi::jsonToValue(std::string_view(curDict));
                        if (parsedDict && parsedDict.value().isMap()) {
                            vmCache->parsedDict = parsedDict.value();
                        }
                    }
                }
                auto map = Valdi::makeShared<Valdi::ValueMap>();
                if (vmCache->parsedMap != nullptr) {
                    for (const auto& entry : *vmCache->parsedMap) {
                        (*map)[entry.first] = entry.second;
                    }
                }
                if (map->find(STRING_LITERAL("platform")) == map->end()) {
                    (*map)[STRING_LITERAL("platform")] = Valdi::Value(STRING_LITERAL("ios"));
                }
                if (map->find(STRING_LITERAL("initialViewportWidth")) == map->end()) {
                    (*map)[STRING_LITERAL("initialViewportWidth")] = Valdi::Value(initialWidthPts);
                }
                if (map->find(STRING_LITERAL("viewportHeight")) == map->end()) {
                    (*map)[STRING_LITERAL("viewportHeight")] = Valdi::Value(initialHeightPts);
                }
                if (metrics.safeArea.top > 0.0f) (*map)[STRING_LITERAL("safeAreaTop")] = Valdi::Value(static_cast<double>(metrics.safeArea.top));
                if (metrics.safeArea.right > 0.0f) (*map)[STRING_LITERAL("safeAreaRight")] = Valdi::Value(static_cast<double>(metrics.safeArea.right));
                if (metrics.safeArea.bottom > 0.0f) (*map)[STRING_LITERAL("safeAreaBottom")] = Valdi::Value(static_cast<double>(metrics.safeArea.bottom));
                if (metrics.safeArea.left > 0.0f) (*map)[STRING_LITERAL("safeAreaLeft")] = Valdi::Value(static_cast<double>(metrics.safeArea.left));
                if (metrics.keyboardInset > 0.0f) {
                    (*map)[STRING_LITERAL("keyboardInset")] = Valdi::Value(static_cast<double>(metrics.keyboardInset));
                    (*map)[STRING_LITERAL("keyboardVisible")] = Valdi::Value(true);
                }
                (*map)[STRING_LITERAL("editingFieldBottom")] = Valdi::Value(static_cast<double>(metrics.editingFieldBottom));
                if (!vmCache->parsedDict.isNullOrUndefined()) {
                    (*map)[STRING_LITERAL("dictation")] = vmCache->parsedDict;
                }
                (*map)[STRING_LITERAL("onEvent")] = Valdi::Value(onEventFn);
                (*map)[STRING_LITERAL("onHaptic")] = Valdi::Value(onHapticFn);
                vmCache->lastSafeArea = metrics.safeArea;
                vmCache->lastKeyboardInset = metrics.keyboardInset;
                vmCache->lastEditingFieldBottom = metrics.editingFieldBottom;
                vmCache->cachedVm = Valdi::makeShared<VM>(Valdi::Value(map));
                return vmCache->cachedVm;
            },
        };
    }

    _session = EngineSession::create(_platform, std::move(spec), [self currentMetrics]);
    [self hostRequestFrame];
    [self reportReducedMotion];
    [self reportDarkMode];
}

- (void)startGyroLightingIfNeeded {
    if (!self.window || UIAccessibilityIsReduceMotionEnabled()) return;
    if (!_motionManager) {
        _motionManager = [[CMMotionManager alloc] init];
    }
    if (!_motionManager.deviceMotionAvailable || _motionManager.deviceMotionActive) return;
    // What goes by it is eased from frame to frame, so it need not come with each.
    _motionManager.deviceMotionUpdateInterval = 1.0 / 30.0;
    _lastMotionTime = 0;
    __weak NeoValdiMetalView* weakSelf = self;
    [_motionManager startDeviceMotionUpdatesToQueue:[NSOperationQueue mainQueue]
                                        withHandler:^(CMDeviceMotion* motion, NSError* error) {
                                            if (motion) [weakSelf onDeviceMotion:motion];
                                        }];
}

// Asks for no frame itself: the session does, when the light or an effect moved.
- (void)onDeviceMotion:(CMDeviceMotion*)motion {
    if (!_session || !_motionManager.deviceMotionActive) return;
    const CMAcceleration g = motion.gravity;
    [self reportGravity:g];
    // Portrait handheld neutral pose sits around gravity (0, -0.65, -0.76).
    // Map gentle wrist roll/pitch to normalized Metal specular light (u, v).
    const float tiltX = std::clamp(static_cast<float>(g.x) * 1.45f, -1.0f, 1.0f);
    const float tiltY = std::clamp(static_cast<float>(g.y + 0.65) * 1.35f, -1.0f, 1.0f);
    const float u = std::clamp(0.50f + tiltX * 0.42f, 0.08f, 0.92f);
    const float v = std::clamp(0.30f - tiltY * 0.28f, 0.06f, 0.86f);
    const float dt = _lastMotionTime > 0 ? static_cast<float>(motion.timestamp - _lastMotionTime) : 1.0f / 30.0f;
    _lastMotionTime = motion.timestamp;
    if (_tiltLight->follow(u, v, dt)) {
        _session->hover(_tiltLight->u(), _tiltLight->v());
    }
}

- (void)stopGyroLighting {
    if (_motionManager.deviceMotionActive) {
        [_motionManager stopDeviceMotionUpdates];
        if (_session) _session->gravityStopped();
    }
}

// For the effects that go by how the device is held. Core Motion gives the pull of gravity in the axes
// of the device, x right, y up, z out of the screen; the engine takes it in those of the screen as it
// is turned, x right, y down, z into it.
- (void)reportGravity:(CMAcceleration)g {
    if (_session->wantsGravity() == EngineSession::GravityWanted::No) {
        _session->gravityStopped();
        return;
    }
    double right = g.x, down = -g.y;
    switch (self.window.windowScene.interfaceOrientation) {
        case UIInterfaceOrientationPortraitUpsideDown: right = -g.x; down = g.y; break;
        case UIInterfaceOrientationLandscapeRight: right = -g.y; down = -g.x; break;
        case UIInterfaceOrientationLandscapeLeft: right = g.y; down = g.x; break;
        default: break;
    }
    _session->gravity(static_cast<float>(right), static_cast<float>(down), static_cast<float>(-g.z));
}

- (void)onAppDidBecomeActive {
    [self startGyroLightingIfNeeded];
}

- (void)onAppWillResignActive {
    [self stopGyroLighting];
}

- (void)reportReducedMotion {
    if (_session) {
        _session->setReducedMotion(UIAccessibilityIsReduceMotionEnabled());
    }
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [self stopGyroLighting];
    } else {
        [self startGyroLightingIfNeeded];
    }
}

- (void)reportDarkMode {
    if (_session) {
        _session->setDarkMode(self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    }
}

- (void)traitCollectionDidChange:(UITraitCollection*)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (previousTraitCollection.userInterfaceStyle != self.traitCollection.userInterfaceStyle) {
        [self reportDarkMode];
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        // In the window the view has the style of what is around it, which can differ from the system's.
        [self reportDarkMode];
        [self updateSurfaceMetrics];
        if (!_displayLink) {
            _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(onDisplayLinkTick:)];
            if (@available(iOS 15.0, *)) {
                _displayLink.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
            }
            [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
        [self startGyroLightingIfNeeded];
    } else {
        [self stopGyroLighting];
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
        [self hostRequestFrame];
    }
}

// On the main thread, as all of the session is.
- (void)hostRequestFrame {
    _needsStep = YES;
    _displayLink.paused = NO;
}

- (void)onDisplayLinkTick:(CADisplayLink*)link {
    if (!_session || !_renderer || self.bounds.size.width < 2.0 || self.bounds.size.height < 2.0) {
        link.paused = YES; // What gives it a session or a size asks for a frame.
        return;
    }

    _needsStep = NO;
    auto frame = _session->stepAndBuild();
    if (frame.changed && frame.scene && frame.atlas) {
        _renderer->render_to_surface(*frame.scene, *frame.atlas, link.targetTimestamp);
    }
    // While nothing moves the link does not fire: neither the processor nor a 120 Hz display is
    // kept awake. hostRequestFrame starts it again.
    if (!_needsStep && !_session->needsFrame()) {
        link.paused = YES;
    }
}

- (void)dismissEditMenu {
    if (@available(iOS 16.0, *)) {
        [(UIEditMenuInteraction*)_editMenuInteraction dismissMenu];
    }
}

- (void)presentEditMenuForCurrentSelection {
    if (!_session) return;
    auto geom = _session->textInputSelectionGeometry();
    if (!geom.active) return;
    if (@available(iOS 16.0, *)) {
        CGPoint source = CGPointMake((geom.anchorRect.left + geom.anchorRect.right) * 0.5, geom.anchorRect.top);
        UIEditMenuConfiguration* config = [UIEditMenuConfiguration configurationWithIdentifier:nil sourcePoint:source];
        [(UIEditMenuInteraction*)_editMenuInteraction presentEditMenuWithConfiguration:config];
    }
}

- (void)applyHostText:(NSString*)text selection:(TextRange)selection {
    if (!_session) return;
    NSString* safeText = text ?: @"";
    int32_t maxLen = static_cast<int32_t>(safeText.length);
    TextRange clamped{
        std::clamp(selection.start, 0, maxLen),
        std::clamp(selection.end, 0, maxLen),
    };
    _syncingIme = YES;
    [self setActiveImeText:safeText];
    applySelectionToField([self activeImeControl], clamped);
    _syncingIme = NO;
    const char* utf8 = [safeText UTF8String] ?: "";
    _session->textInputUpdate(utf8, clamped, TextRange{0, 0});
    [self hostRequestFrame];
}

- (TextRange)wordRangeInText:(NSString*)text aroundOffset:(int32_t)offset {
    NSUInteger len = text.length;
    if (len == 0) return TextRange{0, 0};
    NSUInteger clamped = static_cast<NSUInteger>(std::clamp<int32_t>(offset, 0, static_cast<int32_t>(len)));
    __block NSRange found = NSMakeRange(NSNotFound, 0);
    [text enumerateSubstringsInRange:NSMakeRange(0, len)
                             options:NSStringEnumerationByWords | NSStringEnumerationSubstringNotRequired
                          usingBlock:^(NSString* _Nullable substring, NSRange substringRange, NSRange enclosingRange, BOOL* stop) {
                              if (clamped >= substringRange.location && clamped <= NSMaxRange(substringRange)) {
                                  found = substringRange;
                                  *stop = YES;
                              }
                          }];
    if (found.location != NSNotFound && found.length > 0) {
        return TextRange{static_cast<int32_t>(found.location), static_cast<int32_t>(NSMaxRange(found))};
    }
    // Fallback to a single character cluster if tapped on punctuation/whitespace.
    NSUInteger idx = clamped < len ? clamped : len - 1;
    NSRange charRange = [text rangeOfComposedCharacterSequenceAtIndex:idx];
    return TextRange{static_cast<int32_t>(charRange.location), static_cast<int32_t>(NSMaxRange(charRange))};
}

- (void)onTextLongPress:(UILongPressGestureRecognizer*)gr {
    if (gr.state != UIGestureRecognizerStateBegan || !_session || _draggingHandle != 0) return;
    auto geom = _session->textInputSelectionGeometry();
    if (!geom.active) return;
    CGPoint pt = [gr locationInView:self];
    CGRect fieldRect = CGRectMake(geom.fieldFrame.left, geom.fieldFrame.top,
                                  geom.fieldFrame.width(), geom.fieldFrame.height());
    if (!CGRectContainsPoint(CGRectInset(fieldRect, -12.0, -12.0), pt)) return;

    // Cancel any in-flight Valdi pointer so lifting the finger does not fire a tap.
    if (_hasActiveTouch) {
        _session->pointer(PointerAction::Cancel, static_cast<float>(pt.x), static_cast<float>(pt.y), CACurrentMediaTime() * 1000.0);
        _hasActiveTouch = NO;
        _activeTouch = nil;
    }

    UIImpactFeedbackGenerator* impact = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [impact impactOccurred];

    NSString* text = [self activeImeText];
    int32_t offset = _session->textInputOffsetAt(static_cast<float>(pt.x), static_cast<float>(pt.y));
    if (text.length > 0) {
        TextRange nextSel = geom.selection;
        if (!geom.hasSelection || offset < geom.selection.start || offset > geom.selection.end) {
            nextSel = [self wordRangeInText:text aroundOffset:offset];
        }
        [self applyHostText:text selection:nextSel];
    }
    [self presentEditMenuForCurrentSelection];
}

- (BOOL)isChineseLocale {
    NSString* lang = [NSLocale preferredLanguages].firstObject ?: @"";
    return [lang hasPrefix:@"zh"];
}

- (nullable UIMenu*)editMenuInteraction:(UIEditMenuInteraction*)interaction
                   menuForConfiguration:(UIEditMenuConfiguration*)configuration
                       suggestedActions:(NSArray<UIMenuElement*>*)suggestedActions API_AVAILABLE(ios(16.0)) {
    if (!_session) return nil;
    auto geom = _session->textInputSelectionGeometry();
    if (!geom.active) return nil;

    NSString* text = [self activeImeText];
    int32_t len = static_cast<int32_t>(text.length);
    int32_t selStart = std::clamp(geom.selection.start, 0, len);
    int32_t selEnd = std::clamp(geom.selection.end, 0, len);
    if (selStart > selEnd) std::swap(selStart, selEnd);
    BOOL hasSel = selEnd > selStart;
    BOOL zh = [self isChineseLocale];
    NSMutableArray<UIAction*>* actions = [NSMutableArray array];

    __weak NeoValdiMetalView* weakSelf = self;
    if (hasSel) {
        [actions addObject:[UIAction actionWithTitle:(zh ? @"剪切" : @"Cut") image:nil identifier:nil handler:^(__kindof UIAction* action) {
            NeoValdiMetalView* strongSelf = weakSelf;
            if (!strongSelf) return;
            NSString* cur = [strongSelf activeImeText];
            int32_t curLen = static_cast<int32_t>(cur.length);
            int32_t s = std::clamp(selStart, 0, curLen);
            int32_t e = std::clamp(selEnd, s, curLen);
            if (e > s) {
                [UIPasteboard generalPasteboard].string = [cur substringWithRange:NSMakeRange(s, e - s)];
                NSString* next = [cur stringByReplacingCharactersInRange:NSMakeRange(s, e - s) withString:@""];
                [strongSelf applyHostText:next selection:TextRange{s, s}];
            }
        }]];
        [actions addObject:[UIAction actionWithTitle:(zh ? @"拷贝" : @"Copy") image:nil identifier:nil handler:^(__kindof UIAction* action) {
            NeoValdiMetalView* strongSelf = weakSelf;
            if (!strongSelf) return;
            NSString* cur = [strongSelf activeImeText];
            int32_t curLen = static_cast<int32_t>(cur.length);
            int32_t s = std::clamp(selStart, 0, curLen);
            int32_t e = std::clamp(selEnd, s, curLen);
            if (e > s) {
                [UIPasteboard generalPasteboard].string = [cur substringWithRange:NSMakeRange(s, e - s)];
            }
        }]];
    }

    if ([UIPasteboard generalPasteboard].hasStrings) {
        [actions addObject:[UIAction actionWithTitle:(zh ? @"粘贴" : @"Paste") image:nil identifier:nil handler:^(__kindof UIAction* action) {
            NeoValdiMetalView* strongSelf = weakSelf;
            if (!strongSelf) return;
            NSString* paste = [UIPasteboard generalPasteboard].string;
            if (paste.length == 0) return;
            NSString* cur = [strongSelf activeImeText];
            int32_t curLen = static_cast<int32_t>(cur.length);
            int32_t s = std::clamp(selStart, 0, curLen);
            int32_t e = std::clamp(selEnd, s, curLen);
            NSString* next = [cur stringByReplacingCharactersInRange:NSMakeRange(s, e - s) withString:paste];
            int32_t caret = s + static_cast<int32_t>(paste.length);
            [strongSelf applyHostText:next selection:TextRange{caret, caret}];
        }]];
    }

    if (len > 0 && !(selStart == 0 && selEnd == len)) {
        [actions addObject:[UIAction actionWithTitle:(zh ? @"全选" : @"Select All") image:nil identifier:nil handler:^(__kindof UIAction* action) {
            NeoValdiMetalView* strongSelf = weakSelf;
            if (!strongSelf) return;
            NSString* cur = [strongSelf activeImeText];
            [strongSelf applyHostText:cur selection:TextRange{0, static_cast<int32_t>(cur.length)}];
            dispatch_async(dispatch_get_main_queue(), ^{
                [strongSelf presentEditMenuForCurrentSelection];
            });
        }]];
    }

    return actions.count > 0 ? [UIMenu menuWithChildren:actions] : nil;
}

- (CGRect)editMenuInteraction:(UIEditMenuInteraction*)interaction
     targetRectForConfiguration:(UIEditMenuConfiguration*)configuration API_AVAILABLE(ios(16.0)) {
    if (!_session) return CGRectNull;
    auto geom = _session->textInputSelectionGeometry();
    if (!geom.active) return CGRectNull;
    return CGRectInset(CGRectMake(geom.anchorRect.left, geom.anchorRect.top,
                                  std::max<float>(2.0f, geom.anchorRect.width()),
                                  std::max<float>(16.0f, geom.anchorRect.height())),
                       -4.0, -6.0);
}

#pragma mark - Unified Touch Routing

- (void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    UITouch* touch = [touches anyObject];
    if (!touch || !_session) return;
    CGPoint pt = [touch locationInView:self];

    auto geom = _session->textInputSelectionGeometry();
    if (geom.active && geom.hasSelection) {
        constexpr CGFloat kHitRadius = 24.0;
        CGFloat dStart = hypot(pt.x - geom.startHandle.x, pt.y - (geom.startHandle.y - 4.0));
        CGFloat dEnd = hypot(pt.x - geom.endHandle.x, pt.y - (geom.endHandle.y + 4.0));
        if (dStart <= kHitRadius || dEnd <= kHitRadius) {
            [self dismissEditMenu];
            _activeTouch = touch;
            _hasActiveTouch = YES;
            if (dStart <= dEnd) {
                _draggingHandle = 1;
                _dragFixedOffset = geom.selection.end;
                _lastDragTargetOffset = geom.selection.start;
            } else {
                _draggingHandle = 2;
                _dragFixedOffset = geom.selection.start;
                _lastDragTargetOffset = geom.selection.end;
            }
            [_selectionHaptic prepare];
            [_selectionHaptic selectionChanged];
            return;
        }
    }

    [self dismissEditMenu];
    _draggingHandle = 0;
    _activeTouch = touch;
    _hasActiveTouch = YES;
    _session->pointer(PointerAction::Down, static_cast<float>(pt.x), static_cast<float>(pt.y), touch.timestamp * 1000.0);
    [self hostRequestFrame];
}

- (void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    if (!_hasActiveTouch || ![touches containsObject:_activeTouch] || !_session) return;
    CGPoint pt = [_activeTouch locationInView:self];
    if (_draggingHandle != 0) {
        int32_t target = _session->textInputOffsetAt(static_cast<float>(pt.x), static_cast<float>(pt.y));
        if (target != _lastDragTargetOffset) {
            _lastDragTargetOffset = target;
            int32_t s = std::min(_dragFixedOffset, target);
            int32_t e = std::max(_dragFixedOffset, target);
            [self applyHostText:[self activeImeText] selection:TextRange{s, e}];
            [_selectionHaptic selectionChanged];
        }
        return;
    }
    _session->pointer(PointerAction::Move, static_cast<float>(pt.x), static_cast<float>(pt.y), _activeTouch.timestamp * 1000.0);
    [self hostRequestFrame];
}

- (void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    if (!_hasActiveTouch || ![touches containsObject:_activeTouch] || !_session) return;
    CGPoint pt = [_activeTouch locationInView:self];
    if (_draggingHandle != 0) {
        _draggingHandle = 0;
        _hasActiveTouch = NO;
        _activeTouch = nil;
        [self presentEditMenuForCurrentSelection];
        return;
    }
    _session->pointer(PointerAction::Up, static_cast<float>(pt.x), static_cast<float>(pt.y), _activeTouch.timestamp * 1000.0);
    _hasActiveTouch = NO;
    _activeTouch = nil;
    [self hostRequestFrame];
}

- (void)touchesCancelled:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    if (!_hasActiveTouch || !_session) return;
    CGPoint pt = [_activeTouch locationInView:self];
    if (_draggingHandle != 0) {
        _draggingHandle = 0;
        _hasActiveTouch = NO;
        _activeTouch = nil;
        return;
    }
    _session->pointer(PointerAction::Cancel, static_cast<float>(pt.x), static_cast<float>(pt.y), _activeTouch.timestamp * 1000.0);
    _hasActiveTouch = NO;
    _activeTouch = nil;
    [self hostRequestFrame];
}

#pragma mark - Unified OS IME & Keyboard Avoidance

- (void)setRootJson:(NSString *)rootJson {
    if (!_rootJson) {
        _rootJson = std::make_shared<std::string>();
    }
    *_rootJson = rootJson ? std::string([rootJson UTF8String]) : "";
    if (_session) {
        _session->apply([self currentMetrics]);
        [self hostRequestFrame];
    }
}

- (void)setDirectDictationJson:(nullable NSString *)dictationJson {
    if (!_directDictationJson) {
        _directDictationJson = std::make_shared<std::string>();
    }
    *_directDictationJson = (dictationJson && dictationJson.length > 0)
        ? std::string([dictationJson UTF8String])
        : "";
    if (_session) {
        _session->apply([self currentMetrics]);
        [self hostRequestFrame];
    }
}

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
    [self dismissEditMenu];
    _draggingHandle = 0;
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
    [self dismissEditMenu];
    UIView<UITextInput>* control = [self activeImeControl];
    TextRange sel = rangeFromTextInput(control, control.selectedTextRange);
    TextRange composing =
        control.markedTextRange ? rangeFromTextInput(control, control.markedTextRange) : TextRange{0, 0};
    const char* utf8 = [[self activeImeText] UTF8String] ?: "";
    _session->textInputUpdate(utf8, sel, composing);
    [self hostRequestFrame];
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
    [self hostRequestFrame];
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
    [self hostRequestFrame];
}

- (void)onKeyboardWillHide:(NSNotification*)note {
    if (!_session) return;
    _session->setKeyboardInset(0.0f);
    [self hostRequestFrame];
}

@end
