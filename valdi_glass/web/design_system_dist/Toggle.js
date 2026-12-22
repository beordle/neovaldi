import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { triggerHaptic } from './haptics.js';
import { elevation, motion, radii, themeColors } from './tokens.js';
/** Cross-platform iOS-style pill toggle switch with animated thumb. */
export class Toggle extends StatefulComponent {
    state = { checked: false, pressing: false };
    onCreate() {
        this.setState({ checked: this.viewModel.value });
    }
    onViewModelUpdate(previousViewModel) {
        if (!previousViewModel || (previousViewModel.value !== this.viewModel.value && this.viewModel.value !== this.state.checked)) {
            this.setState({ checked: this.viewModel.value });
        }
    }
    toggle() {
        const next = !this.viewModel.value;
        triggerHaptic('light');
        this.animate({ ...motion.toggle, curve: AnimationCurve.EaseInOut }, () => {
            this.setState({ checked: next });
        });
        this.viewModel.onChange(next);
    }
    setPressing(pressing) {
        if (this.state.pressing === pressing)
            return;
        this.animate({ ...motion.pressSlow, curve: AnimationCurve.EaseOut }, () => {
            this.setState({ pressing });
        });
    }
    onRender() {
        const { id, label, value, disabled, dark } = this.viewModel;
        const c = themeColors(dark);
        const checked = this.state.checked;
        const pressing = this.state.pressing && !disabled;
        const thumbWidth = pressing ? 42 : 38;
        const thumbLeft = checked ? (64 - 2 - thumbWidth) : 2;
        __v("view", { accessibilityId: id, accessibilityLabel: label, accessibilityCategory: "checkbox", accessibilityStateSelected: value, accessibilityStateDisabled: disabled, touchAreaExtension: 6, onTouchStart: disabled ? undefined : () => this.setPressing(true), onTouchEnd: disabled ? undefined : () => this.setPressing(false), onTap: disabled ? undefined : () => this.toggle(), minWidth: 64, minHeight: 44, justifyContent: "center", alignItems: "center" }, () => {
            __v("view", { class: "oc-toggle-track", width: 64, height: 28, borderRadius: radii.pill, backgroundColor: checked ? c.success : c.trackOff, opacity: disabled ? 0.45 : 1 }, () => {
                __v("view", { class: "oc-toggle-knob", position: "absolute", top: 2, left: thumbLeft, width: thumbWidth, height: 24, borderRadius: radii.pill, backgroundColor: c.knob, boxShadow: elevation.knob });
            });
        });
    }
}
