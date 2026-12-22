import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { triggerHaptic } from './haptics.js';
import { motion, radii, themeColors, type } from './tokens.js';
/** Cross-platform iOS-style capsule stepper with decrement and increment actions. */
export class Stepper extends StatefulComponent {
    state = { pressing: null };
    setPressing(pressing) {
        if (this.state.pressing === pressing)
            return;
        this.animate({ ...motion.press, curve: AnimationCurve.EaseOut }, () => {
            this.setState({ pressing });
        });
    }
    onRender() {
        const { id, label, value, min = 0, max = 100, step = 1, disabled, dark, onChange } = this.viewModel;
        const c = themeColors(dark);
        const canDecrement = !disabled && value - step >= min;
        const canIncrement = !disabled && value + step <= max;
        const decPressing = canDecrement && this.state.pressing === 'dec';
        const incPressing = canIncrement && this.state.pressing === 'inc';
        __v("view", { accessibilityId: id, accessibilityLabel: label, minHeight: 44, justifyContent: "center" }, () => {
            __v("view", { width: 96, height: 34, borderRadius: radii.pill, backgroundColor: c.trackSubtle, flexDirection: "row", alignItems: "center", opacity: disabled ? 0.45 : 1 }, () => {
                __v("view", { class: "oc-pill-button", accessibilityId: `${id}-decrement`, accessibilityLabel: `减少${label}`, accessibilityCategory: "button", accessibilityStateDisabled: !canDecrement, touchAreaExtensionTop: 6, touchAreaExtensionBottom: 6, touchAreaExtensionLeft: 6, touchAreaExtensionRight: 2, onTouchStart: canDecrement ? () => this.setPressing('dec') : undefined, onTouchEnd: canDecrement ? () => this.setPressing(null) : undefined, onTap: canDecrement ? () => { triggerHaptic('light'); onChange(Math.max(min, value - step)); } : undefined, flexGrow: 1, flexBasis: 0, height: "100%", borderRadius: radii.pill, backgroundColor: decPressing ? c.trackSoft : undefined, scaleX: decPressing ? 0.94 : 1, scaleY: decPressing ? 0.94 : 1, justifyContent: "center", alignItems: "center" }, () => {
                    __v("label", { value: "\u2212", font: type.button, color: canDecrement ? c.ink : c.disabled });
                });
                __v("view", { width: 0.5, height: 18, backgroundColor: c.divider });
                __v("view", { class: "oc-pill-button", accessibilityId: `${id}-increment`, accessibilityLabel: `增加${label}`, accessibilityCategory: "button", accessibilityStateDisabled: !canIncrement, touchAreaExtensionTop: 6, touchAreaExtensionBottom: 6, touchAreaExtensionLeft: 2, touchAreaExtensionRight: 6, onTouchStart: canIncrement ? () => this.setPressing('inc') : undefined, onTouchEnd: canIncrement ? () => this.setPressing(null) : undefined, onTap: canIncrement ? () => { triggerHaptic('light'); onChange(Math.min(max, value + step)); } : undefined, flexGrow: 1, flexBasis: 0, height: "100%", borderRadius: radii.pill, backgroundColor: incPressing ? c.trackSoft : undefined, scaleX: incPressing ? 0.94 : 1, scaleY: incPressing ? 0.94 : 1, justifyContent: "center", alignItems: "center" }, () => {
                    __v("label", { value: "+", font: type.button, color: canIncrement ? c.ink : c.disabled });
                });
            });
        });
    }
}
