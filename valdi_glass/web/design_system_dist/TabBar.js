import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { Device } from '../valdi_core_shim.mjs';
import { Icon } from './Icon.js';
import { GlassPanel } from './GlassPanel.js';
import { triggerHaptic } from './haptics.js';
import { elevation, motion, radii, themeColors, type } from './tokens.js';
const isWeb = typeof globalThis.document !== 'undefined';
/** Cross-platform iOS 27 floating capsule tab bar with animated selection pill. */
export class TabBar extends StatefulComponent {
    state = { displayedIndex: 0, pressingIndex: -1, trackWidth: 0 };
    touchHandledAt = 0;
    resolveIndex() {
        return Math.max(0, this.viewModel.items.findIndex(item => item.id === this.viewModel.value));
    }
    onCreate() {
        this.setState({ displayedIndex: this.resolveIndex() });
    }
    onViewModelUpdate(previousViewModel) {
        const nextIndex = this.resolveIndex();
        if (!previousViewModel || previousViewModel.items.length !== this.viewModel.items.length) {
            if (nextIndex !== this.state.displayedIndex) {
                this.setState({ displayedIndex: nextIndex });
            }
            return;
        }
        if (previousViewModel.value !== this.viewModel.value && nextIndex !== this.state.displayedIndex) {
            this.animate(motion.springTabBar, () => {
                this.setState({ displayedIndex: nextIndex });
            });
        }
    }
    setPressing(pressingIndex) {
        if (this.state.pressingIndex === pressingIndex)
            return;
        this.animate({ ...motion.pressFast, curve: AnimationCurve.EaseOut }, () => {
            this.setState({ pressingIndex });
        });
    }
    selectTab(index, id) {
        if (index !== this.state.displayedIndex) {
            triggerHaptic('selection');
            this.animate(motion.springTabBar, () => {
                this.setState({ displayedIndex: index });
            });
        }
        else {
            triggerHaptic('light');
        }
        this.viewModel.onChange(id);
    }
    get immediateNativeTouch() {
        return Boolean(this.viewModel.immediateOnTouch) && !isWeb;
    }
    onRender() {
        const { id, label, items, activeColor, dark } = this.viewModel;
        const c = themeColors(dark);
        const android = Device.isAndroid();
        const tabWidth = items.length ? 100 / items.length : 0;
        const immediate = this.immediateNativeTouch;
        __v(GlassPanel, { variant: "tabbar", dark: Boolean(dark), accessibilityId: id, accessibilityLabel: label, width: "100%", height: 62, padding: 4, borderRadius: radii.tabbar, backgroundColor: android ? c.surfaceStrong : undefined, borderWidth: android ? 0.5 : undefined, borderColor: android ? c.border : undefined, boxShadow: elevation.tabbar }, () => {
            __v("view", { width: "100%", height: "100%", flexDirection: "row", alignItems: "center", onLayout: frame => {
                    if (frame.width > 0 && frame.width !== this.state.trackWidth) {
                        this.setState({ trackWidth: frame.width });
                    }
                }, onDrag: event => {
                    if (event.state === 2) {
                        this.touchHandledAt = Date.now();
                        this.setPressing(-1);
                        return;
                    }
                    if (this.state.trackWidth <= 0 || !items.length)
                        return;
                    const target = Math.max(0, Math.min(items.length - 1, Math.floor((event.x / this.state.trackWidth) * items.length)));
                    this.touchHandledAt = Date.now();
                    this.setPressing(target);
                    if (target !== this.state.displayedIndex) {
                        this.selectTab(target, items[target].id);
                    }
                } }, () => {
                items.length > 0 && __v("view", { class: "oc-tab-indicator", position: "absolute", top: 0, bottom: 0, left: `${this.state.displayedIndex * tabWidth}%`, width: `${tabWidth}%`, borderRadius: radii.tabbar - 4, backgroundColor: c.tabIndicator, accessibilityNavigation: "ignored" });
                items.forEach((item, index) => {
                    const selected = index === this.state.displayedIndex;
                    const pressing = index === this.state.pressingIndex;
                    const tint = selected ? (activeColor ?? c.accent) : c.ink;
                    __v("view", { key: item.id, class: "oc-pill-button", accessibilityId: `${id}-${item.id}`, accessibilityLabel: item.title, accessibilityCategory: "button", accessibilityStateSelected: selected, touchAreaExtension: 6, onTouchStart: () => {
                            this.setPressing(index);
                            if (immediate) {
                                this.touchHandledAt = Date.now();
                                this.selectTab(index, item.id);
                            }
                        }, onTouchEnd: () => {
                            if (immediate)
                                this.touchHandledAt = Date.now();
                            this.setPressing(-1);
                        }, onTap: () => {
                            if (immediate && Date.now() - this.touchHandledAt < 350)
                                return;
                            this.selectTab(index, item.id);
                        }, flexGrow: 1, flexBasis: 0, minWidth: 0, height: "100%", borderRadius: 27, scaleX: pressing ? 0.95 : 1, scaleY: pressing ? 0.95 : 1, justifyContent: "center", alignItems: "center", gap: 2, opacity: selected ? 1 : pressing ? 0.92 : 0.72 }, () => {
                        __v("view", { width: 26, height: 24, justifyContent: "center", alignItems: "center" }, () => {
                            __v(Icon, { name: item.icon, size: 22, color: tint });
                            item.badge && __v("view", { position: "absolute", top: -1, right: -7, paddingLeft: 4, paddingRight: 4, minWidth: 15, height: 15, borderRadius: radii.sm, backgroundColor: c.danger, justifyContent: "center", alignItems: "center" }, () => {
                                __v("label", { value: item.badge, font: type.microBold, color: c.onAccent });
                            });
                        });
                        __v("label", { value: item.title, font: selected ? type.microBold : type.micro, color: tint, numberOfLines: 1 });
                    });
                });
            });
        });
    }
}
