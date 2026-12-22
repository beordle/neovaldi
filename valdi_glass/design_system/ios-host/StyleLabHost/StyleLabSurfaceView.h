#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface StyleLabSurfaceView : UIView
@property (nonatomic, copy, nullable) void (^onThemeChange)(BOOL isDark);
- (void)updateSafeAreaTop:(CGFloat)top bottom:(CGFloat)bottom;
@end

NS_ASSUME_NONNULL_END
