#import "StyleLabSurfaceView.h"

#import <StyleLabValdi/SCValdiConfiguration.h>
#import <StyleLabValdi/SCValdiContextProtocol.h>
#import <StyleLabValdi/SCValdiFunctionWithBlock.h>
#import <StyleLabValdi/SCValdiMarshaller.h>
#import <StyleLabValdi/SCValdiRuntime.h>
#import <StyleLabValdi/SCValdiRuntimeManager.h>
#import <StyleLabValdi/UIView+ValdiObjects.h>

static SCValdiRuntime *StyleLabRuntime(void) {
    static SCValdiRuntimeManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        manager = [SCValdiRuntimeManager new];
        [manager updateConfiguration:^(SCValdiConfiguration *configuration) {
            configuration.enableDebuggerService = NO;
            configuration.disableHotReloader = YES;
        }];
    });
    return manager.mainRuntime;
}

static void TriggerHaptic(NSString *style) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([style isEqualToString:@"light"]) {
            UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
            [gen impactOccurred];
        } else if ([style isEqualToString:@"medium"]) {
            UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
            [gen impactOccurred];
        } else {
            UISelectionFeedbackGenerator *gen = [UISelectionFeedbackGenerator new];
            [gen selectionChanged];
        }
    });
}

@implementation StyleLabSurfaceView {
    UIView *_content;
    CGFloat _safeTop;
    CGFloat _safeBottom;
    CGFloat _keyboardHeight;
}

- (NSDictionary<NSString *, id> *)buildViewModel {
    __weak typeof(self) weakSelf = self;
    return @{
        @"safeAreaTop": @(_safeTop),
        @"safeAreaBottom": @(_safeBottom),
        @"keyboardHeight": @(_keyboardHeight),
        @"onHaptic": [SCValdiFunctionWithBlock functionWithBlock:^BOOL(SCValdiMarshaller *marshaller) {
            NSString *style = [SCValdiMarshallerGetString(marshaller, 0) copy] ?: @"selection";
            TriggerHaptic(style);
            return YES;
        }],
        @"onThemeChange": [SCValdiFunctionWithBlock functionWithBlock:^BOOL(SCValdiMarshaller *marshaller) {
            BOOL isDark = SCValdiMarshallerGetBool(marshaller, 0);
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                strongSelf.backgroundColor = isDark
                    ? [UIColor blackColor]
                    : [UIColor colorWithRed:0.949 green:0.949 blue:0.969 alpha:1.0];
                if (strongSelf.onThemeChange) {
                    strongSelf.onThemeChange(isDark);
                }
            });
            return YES;
        }],
    };
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor colorWithRed:0.949 green:0.949 blue:0.969 alpha:1.0];
        NSError *error = nil;
        _content = [StyleLabRuntime() loadViewWithComponentPath:@"Gallery@opencraft_design_gallery/src/Gallery"
                                                          owner:nil
                                                      viewModel:[self buildViewModel]
                                               componentContext:nil
                                                          error:&error];
        if (_content) {
            _content.frame = self.bounds;
            _content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [self addSubview:_content];
        } else {
            UILabel *fallback = [[UILabel alloc] initWithFrame:self.bounds];
            fallback.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            fallback.textAlignment = NSTextAlignmentCenter;
            fallback.numberOfLines = 0;
            fallback.text = [NSString stringWithFormat:@"Style Lab load error: %@", error.localizedDescription ?: @(error.code)];
            [self addSubview:fallback];
        }
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleKeyboardNotification:)
                                                     name:UIKeyboardWillChangeFrameNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleKeyboardNotification:)
                                                     name:UIKeyboardWillHideNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)handleKeyboardNotification:(NSNotification *)note {
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat nextHeight = 0;
    if (![note.name isEqualToString:UIKeyboardWillHideNotification] && self.window) {
        CGRect localFrame = [self convertRect:endFrame fromView:nil];
        CGRect overlap = CGRectIntersection(self.bounds, localFrame);
        if (!CGRectIsNull(overlap) && overlap.size.height > 0) {
            nextHeight = overlap.size.height;
        }
    }
    if (fabs(_keyboardHeight - nextHeight) < 0.5) return;
    _keyboardHeight = nextHeight;
    if (_content) {
        _content.valdiContext.viewModel = [self buildViewModel];
    }
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    UIEdgeInsets insets = self.safeAreaInsets;
    if (insets.top > 0 || insets.bottom > 0) {
        [self updateSafeAreaTop:insets.top bottom:insets.bottom];
    }
}

- (void)updateSafeAreaTop:(CGFloat)top bottom:(CGFloat)bottom {
    if (_safeTop == top && _safeBottom == bottom) return;
    _safeTop = top;
    _safeBottom = bottom;
    if (_content) {
        _content.valdiContext.viewModel = [self buildViewModel];
    }
}

@end
