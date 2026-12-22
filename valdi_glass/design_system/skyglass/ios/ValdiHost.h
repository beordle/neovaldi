#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
UIView *_Nullable SkyglassLoadControls(void (^sceneChanged)(NSString *));
void SkyglassSetSafeArea(UIView *view, CGFloat top, CGFloat bottom, BOOL reduceMotion);
void SkyglassDestroyControls(UIView *view);
NS_ASSUME_NONNULL_END
