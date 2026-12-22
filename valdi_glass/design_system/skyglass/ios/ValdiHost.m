#import "ValdiHost.h"

#import <VelaValdi/SCValdiConfiguration.h>
#import <VelaValdi/SCValdiContextProtocol.h>
#import <VelaValdi/SCValdiFunctionWithBlock.h>
#import <VelaValdi/SCValdiMarshaller.h>
#import <VelaValdi/SCValdiRuntime.h>
#import <VelaValdi/SCValdiRuntimeManager.h>
#import <VelaValdi/UIView+ValdiObjects.h>
#import <objc/runtime.h>

static char CallbackKey;

static SCValdiRuntime *SkyglassRuntime(void) {
    static SCValdiRuntimeManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        manager = [SCValdiRuntimeManager new];
        [manager updateConfiguration:^(SCValdiConfiguration *config) {
            config.enableDebuggerService = NO;
            config.disableHotReloader = YES;
        }];
    });
    return manager.mainRuntime;
}

static NSDictionary *SkyglassModel(id callback, CGFloat top, CGFloat bottom, BOOL reduceMotion) {
    return @{@"onSceneChange": callback, @"safeAreaTop": @(top), @"safeAreaBottom": @(bottom),
             @"reduceMotion": @(reduceMotion)};
}

UIView *SkyglassLoadControls(void (^sceneChanged)(NSString *)) {
    id callback = [SCValdiFunctionWithBlock functionWithBlock:^BOOL(SCValdiMarshaller *marshaller) {
        NSString *json = [SCValdiMarshallerGetString(marshaller, 0) copy];
        if (json) dispatch_async(dispatch_get_main_queue(), ^{ sceneChanged(json); });
        return YES;
    }];
    NSError *error = nil;
    UIView *view = [SkyglassRuntime() loadViewWithComponentPath:@"Skyglass@skyglass_preview/src/Skyglass"
                                                       owner:nil
                                                   viewModel:SkyglassModel(callback, 0, 0, UIAccessibilityIsReduceMotionEnabled())
                                            componentContext:nil
                                                       error:&error];
    if (view) {
        view.backgroundColor = UIColor.clearColor;
        objc_setAssociatedObject(view, &CallbackKey, callback, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        NSLog(@"Skyglass Valdi load failed: %@", error);
    }
    return view;
}

void SkyglassSetSafeArea(UIView *view, CGFloat top, CGFloat bottom, BOOL reduceMotion) {
    id callback = objc_getAssociatedObject(view, &CallbackKey);
    if (callback) view.valdiContext.viewModel = SkyglassModel(callback, top, bottom, reduceMotion);
}

void SkyglassDestroyControls(UIView *view) {
    [view.valdiContext destroy];
    objc_setAssociatedObject(view, &CallbackKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
