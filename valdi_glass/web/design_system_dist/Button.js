import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { triggerHaptic } from './haptics.js';
import { motion, radii, themeColors, type } from './tokens.js';
/** Cross-platform iOS-style pill button with native press feedback. */
export class Button extends StatefulComponent {
    state = { pressing: false };
    setPressing(pressing) {
        if (this.state.pressing === pressing)
            return;
        this.animate({ ...motion.press, curve: AnimationCurve.EaseOut }, () => {
            this.setState({ pressing });
        });
    }
    onViewModelUpdate() {
        if (this.viewModel.disabled || this.viewModel.busy)
            this.setPressing(false);
    }
    onRender() {
        const { id, title, variant = 'primary', emphasis, disabled, busy, dark, onPress } = this.viewModel;
        const c = themeColors(dark);
        const unavailable = Boolean(disabled || busy);
        const pressing = this.state.pressing && !unavailable;
        const primaryInk = variant === 'primary' && emphasis === 'ink';
        const background = primaryInk ? c.ink : variant === 'primary' ? c.accent : variant === 'danger' ? c.dangerSurface : c.recessed;
        const foreground = primaryInk ? c.surfaceStrong : variant === 'primary' ? c.onAccent : variant === 'danger' ? c.danger : c.ink;
        __v("view", { class: "oc-pill-button", accessibilityId: id, accessibilityLabel: title, accessibilityCategory: "button", accessibilityStateDisabled: unavailable, touchAreaExtension: 6, onTouchStart: unavailable ? undefined : () => this.setPressing(true), onTouchEnd: () => this.setPressing(false), onTap: unavailable ? undefined : () => { this.setPressing(false); triggerHaptic('light'); onPress(); }, minHeight: 48, paddingLeft: 16, paddingRight: 16, paddingTop: 9, paddingBottom: 9, justifyContent: "center", alignItems: "center", borderRadius: radii.pill, squircleN: c.squircleN, borderWidth: c.borderWidth, borderColor: variant === 'primary' ? c.badgeRim : c.border, opacity: unavailable ? 0.52 : pressing ? 0.6 : 1, backgroundColor: background }, () => {
            __v("label", { value: title, color: foreground, font: type.button, textAlign: "center", numberOfLines: 0 });
        });
    }
}
