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

/** Initialize with the built-in TahoeGlassApp gallery root component (auto-locates bundled metallib when nil). */
- (instancetype)initWithFrame:(CGRect)frame
                 metallibPath:(nullable NSString *)metallibPath
                        title:(nullable NSString *)title;

/** Initialize with a custom Valdi root component path (e.g. "App@my_module/src/App"). */
- (instancetype)initWithFrame:(CGRect)frame
                 metallibPath:(nullable NSString *)metallibPath
            rootComponentPath:(NSString *)rootComponentPath
                        title:(nullable NSString *)title NS_DESIGNATED_INITIALIZER;

- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

/** Dismisses the active software keyboard and cancels the current text input session. */
- (void)dismissKeyboard;

@end

NS_ASSUME_NONNULL_END
