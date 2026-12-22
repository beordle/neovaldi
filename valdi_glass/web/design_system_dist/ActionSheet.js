import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { Button } from './Button.js';
import { Icon } from './Icon.js';
import { triggerHaptic } from './haptics.js';
import { elevation, motion, radii, themeColors, type } from './tokens.js';
/** Mount until the dismissal callback fires, so the panel can finish its exit. */
export class ActionSheet extends StatefulComponent {
    state = { entered: false, closing: false, pressingId: null };
    panelHeight = 0;
    enterTimer;
    dismissing = false;
    onCreate() {
        if (this.viewModel.reduceMotion)
            this.setState({ entered: true });
    }
    onViewModelUpdate(previous) {
        if (previous && previous.closeSignal !== this.viewModel.closeSignal)
            this.cancel();
    }
    onDestroy() {
        clearTimeout(this.enterTimer);
    }
    onPanelLayout(height) {
        if (height <= 0)
            return;
        this.panelHeight = height;
        if (this.state.entered || this.dismissing || this.enterTimer !== undefined)
            return;
        this.enterTimer = setTimeout(() => {
            this.enterTimer = undefined;
            if (this.dismissing || this.isDestroyed())
                return;
            this.animate(motion.springSheet, () => this.setState({ entered: true }));
        }, 16);
    }
    dismiss(onDismiss) {
        if (this.dismissing)
            return;
        this.dismissing = true;
        if (this.viewModel.reduceMotion || !this.state.entered) {
            onDismiss();
            return;
        }
        this.animate({
            ...motion.overlay,
            curve: AnimationCurve.EaseIn,
            completion: () => {
                if (!this.isDestroyed())
                    onDismiss();
            },
        }, () => this.setState({ entered: false, closing: true, pressingId: null }));
    }
    cancel() {
        this.dismiss(() => this.viewModel.onCancel());
    }
    onRender() {
        const { id, title, message, actions, primaryAction, cancelTitle = '关闭', bottomInset = 0, dark, } = this.viewModel;
        const { entered, closing, pressingId } = this.state;
        const c = themeColors(dark);
        const bottom = Math.max(bottomInset, 12);
        __v("view", { position: "absolute", top: 0, left: 0, right: 0, bottom: 0, zIndex: 10, justifyContent: "flex-end", alignItems: "center", padding: 12, paddingBottom: bottom }, () => {
            __v("view", { position: "absolute", top: 0, left: 0, right: 0, bottom: 0, backgroundColor: c.overlay, opacity: entered ? 1 : 0, onTap: () => this.cancel(), accessibilityNavigation: "ignored" });
            __v("view", { accessibilityId: id, width: "100%", maxWidth: 460, maxHeight: "88%", onLayout: frame => this.onPanelLayout(frame.height), onTap: () => { }, translationY: entered ? 0 : (this.panelHeight || 700) + bottom, backgroundColor: c.surfaceStrong, borderRadius: radii.alert, borderWidth: 0.75, borderColor: c.border, flexShrink: 1, boxShadow: elevation.sheet, slowClipping: true }, () => {
                __v("view", { flexDirection: "row", alignItems: "center", paddingLeft: 20, paddingRight: 10, paddingTop: 8 }, () => {
                    __v("view", { flexGrow: 1, flexShrink: 1, minWidth: 0 }, () => {
                        title && __v("label", { value: title, font: type.section, color: c.ink, numberOfLines: 0, accessibilityCategory: "header" });
                    });
                    __v("view", { accessibilityId: `${id}-cancel`, accessibilityLabel: cancelTitle, accessibilityCategory: "button", accessibilityStateDisabled: closing, width: 44, height: 44, alignItems: "center", justifyContent: "center", opacity: pressingId === 'close' ? 0.6 : 1, onTouchStart: () => this.setState({ pressingId: 'close' }), onTouchEnd: () => this.setState({ pressingId: null }), onTap: () => { triggerHaptic('light'); this.cancel(); } }, () => {
                        __v("view", { width: 34, height: 34, borderRadius: radii.pill, backgroundColor: c.trackSoft, alignItems: "center", justifyContent: "center" }, () => {
                            __v(Icon, { name: "close", size: 17, color: c.ink });
                        });
                    });
                });
                __v("scroll", { flexShrink: 1, paddingLeft: 20, paddingRight: 20, paddingBottom: 18, gap: 10 }, () => {
                    message && __v("label", { value: message, font: type.body, color: c.muted, numberOfLines: 0 });
                    actions.forEach(action => {
                        const disabled = closing || Boolean(action.disabled);
                        __v("view", { key: action.id }, () => {
                            __v("view", { height: 0.5, backgroundColor: c.divider });
                            __v("view", { accessibilityId: `${id}-${action.id}`, accessibilityLabel: action.title, accessibilityCategory: "button", accessibilityStateDisabled: disabled, minHeight: 48, justifyContent: "center", opacity: disabled ? 0.52 : pressingId === action.id ? 0.6 : 1, onTouchStart: disabled ? undefined : () => this.setState({ pressingId: action.id }), onTouchEnd: () => this.setState({ pressingId: null }), onTap: disabled ? undefined : () => {
                                    triggerHaptic('light');
                                    this.dismiss(action.onPress);
                                } }, () => {
                                __v("label", { value: action.title, font: type.body, color: action.destructive ? c.danger : c.ink, numberOfLines: 0 });
                            });
                        });
                    });
                    primaryAction && __v(Button, { id: `${id}-${primaryAction.id}`, title: primaryAction.title, variant: primaryAction.destructive ? 'danger' : 'primary', emphasis: "ink", dark: dark, disabled: closing || primaryAction.disabled, onPress: () => this.dismiss(primaryAction.onPress) });
                });
            });
        });
    }
}
