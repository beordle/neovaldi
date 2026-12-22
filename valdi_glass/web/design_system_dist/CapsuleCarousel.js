import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { systemFont, systemSemiboldFont } from '../valdi_core_shim.mjs';
import { triggerHaptic } from './haptics.js';
import { themeColors } from './tokens.js';
const isWeb = typeof globalThis.document !== 'undefined';
/**
 * Compact horizontal capsule carousel with spring-interpolated slide transitions,
 * interactive swipe gestures, and trailing pill CTA.
 */
export class CapsuleCarousel extends StatefulComponent {
    state = {
        displayedIndex: 0,
        trackWidth: 0,
        dragOffset: 0,
        pressing: false,
    };
    dragStartX = 0;
    swipedAt = 0;
    onCreate() {
        this.setState({ displayedIndex: this.clampIndex(this.viewModel.currentIndex) });
    }
    onViewModelUpdate(prev) {
        const next = this.clampIndex(this.viewModel.currentIndex);
        if (!prev || prev.slides.length !== this.viewModel.slides.length) {
            if (next !== this.state.displayedIndex) {
                this.setState({ displayedIndex: next, dragOffset: 0 });
            }
            return;
        }
        if (prev.currentIndex !== this.viewModel.currentIndex && next !== this.state.displayedIndex) {
            this.animate({ stiffness: 310, damping: 28 }, () => {
                this.setState({ displayedIndex: next, dragOffset: 0 });
            });
        }
    }
    clampIndex(index) {
        const max = Math.max(0, this.viewModel.slides.length - 1);
        return Math.max(0, Math.min(max, index));
    }
    setPressing(pressing) {
        if (this.state.pressing === pressing)
            return;
        this.animate({ duration: 0.1, curve: AnimationCurve.EaseOut }, () => {
            this.setState({ pressing });
        });
    }
    commitSlide(next) {
        const clamped = this.clampIndex(next);
        const changed = clamped !== this.state.displayedIndex;
        if (changed) {
            triggerHaptic('selection');
        }
        this.animate({ stiffness: 310, damping: 28 }, () => {
            this.setState({ displayedIndex: clamped, dragOffset: 0 });
        });
        if (changed) {
            this.viewModel.onIndexChange?.(clamped);
        }
    }
    onRender() {
        const { id, label, slides, disabled, dark, onAction } = this.viewModel;
        const c = themeColors(dark);
        const count = slides.length;
        const activeIdx = this.clampIndex(this.state.displayedIndex);
        const activeSlide = slides[activeIdx];
        const width = this.state.trackWidth;
        const pressing = this.state.pressing && !disabled;
        const baseSurface = dark
            ? c.surface
            : (activeSlide?.tintBackground ?? '#FFFFFF');
        const accent = activeSlide?.accentColor ?? '#7063FE';
        __v("view", { accessibilityId: id, accessibilityLabel: label, width: "100%", height: 44, borderRadius: 22, backgroundColor: baseSurface, borderWidth: 0.5, borderColor: dark ? c.border : 'rgba(17, 17, 24, 0.06)', boxShadow: "complex 0 2 10 rgba(17, 17, 24, 0.035)", scaleX: pressing ? 0.985 : 1, scaleY: pressing ? 0.985 : 1, opacity: disabled ? 0.52 : pressing ? 0.78 : 1, slowClipping: true, onLayout: frame => {
                if (frame.width > 0 && frame.width !== this.state.trackWidth) {
                    this.setState({ trackWidth: frame.width });
                }
            }, onTouchStart: disabled ? undefined : () => this.setPressing(true), onTouchEnd: disabled ? undefined : () => this.setPressing(false), onDrag: !isWeb && !disabled && count > 1 ? event => {
                if (event.state === 0) {
                    this.dragStartX = event.x;
                    return;
                }
                const dx = event.x - this.dragStartX;
                if (event.state === 2) {
                    this.setPressing(false);
                    const threshold = Math.max(28, width * 0.16);
                    if (Math.abs(dx) >= threshold) {
                        this.swipedAt = Date.now();
                        this.commitSlide(activeIdx + (dx < 0 ? 1 : -1));
                    }
                    else if (this.state.dragOffset !== 0) {
                        this.animate({ stiffness: 320, damping: 28 }, () => {
                            this.setState({ dragOffset: 0 });
                        });
                    }
                    return;
                }
                const damped = (activeIdx === 0 && dx > 0) || (activeIdx === count - 1 && dx < 0)
                    ? dx * 0.28
                    : dx;
                this.setState({ dragOffset: damped });
            } : undefined, onTap: disabled || !activeSlide ? undefined : () => {
                if (Date.now() - this.swipedAt < 260)
                    return;
                triggerHaptic('light');
                onAction(activeSlide.id, activeIdx);
            } }, () => {
            width > 0 && count > 0 ? (__v("view", { flexDirection: "row", height: "100%", width: width * count, translationX: -(activeIdx * width) + this.state.dragOffset }, () => {
                slides.forEach((slide, idx) => {
                    const slideAccent = slide.accentColor ?? accent;
                    __v("view", { key: slide.id, width: width, height: "100%", paddingLeft: 14, paddingRight: 10, flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: 8, accessibilityId: `${id}-slide-${idx}`, accessibilityCategory: "button", accessibilityLabel: `${slide.title}，${slide.summary}，${slide.actionLabel}` }, () => {
                        __v("view", { flexDirection: "row", alignItems: "center", gap: 6, flexGrow: 1, flexShrink: 1, minWidth: 0 }, () => {
                            __v("view", { width: 6, height: 6, borderRadius: 3, backgroundColor: slide.highlighted ? slideAccent : (dark ? 'rgba(235, 235, 245, 0.35)' : '#C7C7CC') });
                            __v("label", { value: slide.title, font: systemSemiboldFont(13), color: c.ink, numberOfLines: 1 });
                            __v("label", { value: `· ${slide.summary}`, font: systemFont(12), color: c.muted, flexGrow: 1, flexShrink: 1, minWidth: 0, numberOfLines: 1 });
                        });
                        __v("view", { height: 24, paddingLeft: 9, paddingRight: 9, borderRadius: 12, justifyContent: "center", alignItems: "center", backgroundColor: slide.highlighted
                                ? (dark ? 'rgba(112, 99, 254, 0.24)' : 'rgba(112, 99, 254, 0.11)')
                                : (dark ? '#F5F5F7' : '#111111') }, () => {
                            __v("label", { value: slide.actionLabel, font: systemSemiboldFont(11), color: slide.highlighted ? (dark ? '#B9B1FF' : slideAccent) : (dark ? '#111111' : '#FFFFFF'), numberOfLines: 1 });
                        });
                    });
                });
            })) : activeSlide ? (__v("view", { width: "100%", height: "100%", paddingLeft: 14, paddingRight: 10, flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: 8 }, () => {
                __v("view", { flexDirection: "row", alignItems: "center", gap: 6, flexGrow: 1, flexShrink: 1, minWidth: 0 }, () => {
                    __v("view", { width: 6, height: 6, borderRadius: 3, backgroundColor: activeSlide.highlighted ? accent : '#C7C7CC' });
                    __v("label", { value: activeSlide.title, font: systemSemiboldFont(13), color: c.ink, numberOfLines: 1 });
                    __v("label", { value: `· ${activeSlide.summary}`, font: systemFont(12), color: c.muted, flexGrow: 1, flexShrink: 1, minWidth: 0, numberOfLines: 1 });
                });
                __v("view", { height: 24, paddingLeft: 9, paddingRight: 9, borderRadius: 12, justifyContent: "center", alignItems: "center", backgroundColor: activeSlide.highlighted ? 'rgba(112, 99, 254, 0.11)' : '#111111' }, () => {
                    __v("label", { value: activeSlide.actionLabel, font: systemSemiboldFont(11), color: activeSlide.highlighted ? accent : '#FFFFFF', numberOfLines: 1 });
                });
            })) : null;
        });
    }
}
