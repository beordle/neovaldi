import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { triggerHaptic } from './haptics.js';
import { Icon } from './Icon.js';
import { elevation, motion, radii, themeColors } from './tokens.js';
const KNOB_WIDTH = 37;
/** Cross-platform iOS-style slider with optional endpoint glyphs and press-scale feedback. */
export class Slider extends StatefulComponent {
    state = { trackWidth: 0, displayedValue: 0, pressing: false };
    onCreate() {
        this.setState({ displayedValue: this.viewModel.value });
    }
    onViewModelUpdate(previousViewModel) {
        if (!previousViewModel || (previousViewModel.value !== this.viewModel.value && this.viewModel.value !== this.state.displayedValue)) {
            this.setState({ displayedValue: this.viewModel.value });
        }
    }
    resolveValue(x, continuous = false) {
        const { min = 0, max = 100, step = 1 } = this.viewModel;
        const usable = this.state.trackWidth - KNOB_WIDTH;
        if (usable <= 0 || max <= min)
            return undefined;
        const ratio = Math.max(0, Math.min(1, (x - KNOB_WIDTH / 2) / usable));
        const raw = min + ratio * (max - min);
        if (continuous) {
            return Math.max(min, Math.min(max, Number(raw.toFixed(4))));
        }
        const snapped = Math.round((raw - min) / step) * step + min;
        return Math.max(min, Math.min(max, Number(snapped.toFixed(4))));
    }
    updateFromX(x, animated) {
        const next = this.resolveValue(x, !animated);
        if (next === undefined)
            return;
        const { min = 0, max = 100, step = 1 } = this.viewModel;
        const prev = this.state.displayedValue;
        if ((next === min || next === max) && next !== prev) {
            triggerHaptic('light');
        }
        else if (animated && next !== prev) {
            triggerHaptic('selection');
        }
        if (animated && next !== prev) {
            this.animate({ ...motion.sliderSnap, curve: AnimationCurve.EaseOut }, () => {
                this.setState({ displayedValue: next });
            });
        }
        else {
            this.setState({ displayedValue: next });
        }
        const committed = Math.max(min, Math.min(max, Number((Math.round((next - min) / step) * step + min).toFixed(4))));
        if (committed !== this._lastCommitted) {
            this._lastCommitted = committed;
            this.viewModel.onChange(committed);
        }
    }
    setPressing(pressing) {
        if (this.state.pressing === pressing)
            return;
        this.animate({ ...motion.pressSlow, curve: AnimationCurve.EaseOut }, () => {
            this.setState({ pressing });
        });
    }
    onRender() {
        const { id, label, min = 0, max = 100, disabled, dark, minIcon, maxIcon } = this.viewModel;
        const c = themeColors(dark);
        const ratio = max > min ? Math.max(0, Math.min(1, (this.state.displayedValue - min) / (max - min))) : 0;
        const usable = Math.max(0, this.state.trackWidth - KNOB_WIDTH);
        const knobLeft = ratio * usable;
        const pressing = this.state.pressing && !disabled;
        __v("view", { width: "100%", flexDirection: "row", alignItems: "center", gap: 10, opacity: disabled ? 0.45 : 1 }, () => {
            minIcon && __v(Icon, { name: minIcon, size: 18, color: c.muted });
            __v("view", { accessibilityId: id, accessibilityLabel: label, accessibilityStateDisabled: disabled, flexGrow: 1, flexBasis: 0, minWidth: 0, height: 44, justifyContent: "center", onLayout: frame => {
                    if (frame.width > 0 && frame.width !== this.state.trackWidth)
                        this.setState({ trackWidth: frame.width });
                }, onTouchStart: disabled ? undefined : () => this.setPressing(true), onTouchEnd: disabled ? undefined : () => this.setPressing(false), onTap: disabled ? undefined : event => this.updateFromX(event.x, true), onDrag: disabled ? undefined : event => {
                    this.setPressing(event.state !== 2);
                    this.updateFromX(event.x, false);
                } }, () => {
                __v("view", { width: "100%", height: 4, borderRadius: radii.pill, backgroundColor: c.trackSoft, slowClipping: true }, () => {
                    __v("view", { width: `${(ratio * 100).toFixed(3)}%`, height: "100%", backgroundColor: disabled ? c.disabled : c.accent });
                });
                __v("view", { position: "absolute", left: knobLeft, width: KNOB_WIDTH, height: 24, borderRadius: radii.pill, backgroundColor: c.knob, scaleX: pressing ? 1.12 : 1, scaleY: pressing ? 1.15 : 1, boxShadow: elevation.knob, accessibilityNavigation: "ignored" });
            });
            maxIcon && __v(Icon, { name: maxIcon, size: 20, color: c.muted });
        });
    }
}
