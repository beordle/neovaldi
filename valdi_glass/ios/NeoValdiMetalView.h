#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * Unified single-framebuffer iOS Metal host view for NeoValdi (`valdi_glass`).
 *
 * Mounts one `valdi_glass::host::EngineSession` directly onto a full-bleed `CAMetalLayer`
 * so the wallpaper, text, lists, and Liquid Glass surfaces render inside a single GPU pass
 * with true Snell refraction, chromatic dispersion, and unified IME / keyboard avoidance.
 */
__attribute__((visibility("default")))
@interface NeoValdiMetalView : UIView

/**
 * Mounts the root component of an app whose modules are linked into this framework: see
 * `neovaldi_xcframework` in `neovaldi_xcframework.bzl`.
 *
 * @param rootComponentPath The component, as in "App@my_module/src/App".
 * @param propertiesJson The component's properties, a JSON object. The host adds its own to them;
 *     `valdi_glass_host/AppRoot.hpp` lists those.
 * @param metallibPath The compiled shaders; nil for the ones in the framework.
 */
- (instancetype)initWithFrame:(CGRect)frame
            rootComponentPath:(NSString *)rootComponentPath
               propertiesJson:(nullable NSString *)propertiesJson
                 metallibPath:(nullable NSString *)metallibPath NS_DESIGNATED_INITIALIZER;

- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

/**
 * Called on the main thread when the root component calls its `onEvent(type, value)`. A value that
 * is not a string arrives as JSON, and none as an empty string.
 */
@property (nonatomic, copy, nullable) void (^onEvent)(NSString *type, NSString *value);

/** Replaces the root component's properties. Returns NO for a text that is not a JSON object, which changes nothing. */
- (BOOL)setPropertiesJson:(nullable NSString *)propertiesJson;

/** Dismisses the active software keyboard and cancels the current text input session. */
- (void)dismissKeyboard;

@end

NS_ASSUME_NONNULL_END
