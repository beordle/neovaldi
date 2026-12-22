import { __v } from '../valdi_core_shim.mjs';
import { AnimationCurve } from '../valdi_core_shim.mjs';
import { StatefulComponent } from '../valdi_core_shim.mjs';
import { triggerHaptic } from './haptics.js';
import { elevation, motion, radii, themeColors, type } from './tokens.js';
const isWeb = typeof globalThis.document !== 'undefined';
export class SegmentedControl extends StatefulComponent {
    state = { displayedIndex: 0, pressingIndex: -1, trackWidth: 0 };
    dragCommittedAt = 0;
    resolveIndex() {
        return this.viewModel.options.findIndex(option => option.id === this.viewModel.value);
    }
    onCreate() {
        this.setState({ displayedIndex: this.resolveIndex() });
    }
    onViewModelUpdate(previousViewModel) {
        const nextIndex = this.resolveIndex();
        if (!previousViewModel || (previousViewModel.value !== this.viewModel.value && nextIndex !== this.state.displayedIndex)) {
            this.setState({ displayedIndex: nextIndex });
        }
    }
    setPressing(pressingIndex) {
        if (this.state.pressingIndex === pressingIndex)
            return;
        this.animate({ ...motion.press, curve: AnimationCurve.EaseOut }, () => {
            this.setState({ pressingIndex });
        });
    }
    selectOption(index, id) {
        if (index >= 0 && index !== this.state.displayedIndex) {
            triggerHaptic('selection');
            this.animate(motion.springSegment, () => {
                this.setState({ displayedIndex: index });
            });
        }
        this.viewModel.onChange(id);
    }
    onRender() {
        const { id, label, value, options, disabled, dark } = this.viewModel;
        const c = themeColors(dark);
        const displayedIndex = this.state.displayedIndex;
        const pressingThumb = !isWeb && this.state.pressingIndex >= 0 && this.state.pressingIndex === displayedIndex;
        const segmentWidth = options.length ? 100 / options.length : 0;
        __v("view", { class: "oc-segment-track", accessibilityId: id, accessibilityLabel: label, borderRadius: radii.pill, squircleN: c.squircleN, borderWidth: c.borderWidth, borderColor: c.border, backgroundColor: c.trackSoft, padding: 2, opacity: disabled ? 0.55 : 1 }, () => {
            __v("view", { class: "oc-segment-options", flexDirection: "row", onLayout: frame => {
                    if (frame.width > 0 && frame.width !== this.state.trackWidth) {
                        this.setState({ trackWidth: frame.width });
                    }
                }, onDrag: !isWeb && !disabled ? event => {
                    if (this.state.trackWidth <= 0 || options.length < 2)
                        return;
                    const index = Math.max(0, Math.min(options.length - 1, Math.floor((event.x / this.state.trackWidth) * options.length)));
                    const target = options[index];
                    if (event.state === 2) {
                        this.setPressing(-1);
                        if (target && !target.disabled) {
                            this.dragCommittedAt = Date.now();
                            this.selectOption(index, target.id);
                        }
                        return;
                    }
                    if (target && !target.disabled) {
                        this.setPressing(index);
                        if (index !== this.state.displayedIndex) {
                            triggerHaptic('selection');
                            this.animate(motion.springSegment, () => {
                                this.setState({ displayedIndex: index });
                            });
                        }
                    }
                } : undefined }, () => {
                displayedIndex >= 0 && __v("view", { class: "oc-segment-thumb", position: "absolute", left: `${displayedIndex * segmentWidth}%`, width: `${segmentWidth}%`, top: 0, bottom: 0, borderRadius: radii.pill, backgroundColor: dark ? c.recessed : c.surfaceStrong, scaleX: pressingThumb ? 1.03 : 1, scaleY: pressingThumb ? 1.06 : 1, boxShadow: elevation.thumb, accessibilityNavigation: "ignored" });
                options.forEach((option, index) => {
                    const selected = displayedIndex >= 0 ? index === displayedIndex : option.id === value;
                    const optionDisabled = disabled || option.disabled;
                    const pressing = !isWeb && !optionDisabled && index === this.state.pressingIndex;
                    __v("view", { key: option.id, class: "oc-pill-button oc-segment-option", accessibilityId: `${id}-${option.id}`, accessibilityLabel: option.title, accessibilityCategory: "button", accessibilityStateSelected: selected, accessibilityStateDisabled: optionDisabled, touchAreaExtension: 4, onTouchStart: optionDisabled ? undefined : () => this.setPressing(index), onTouchEnd: optionDisabled ? undefined : () => this.setPressing(-1), onTap: optionDisabled ? undefined : () => {
                            if (!isWeb && Date.now() - this.dragCommittedAt < 250)
                                return;
                            this.selectOption(index, option.id);
                        }, flexGrow: 1, flexBasis: 0, minWidth: 0, minHeight: 44, padding: 5, justifyContent: "center", alignItems: "center", scaleX: pressing && !selected ? 0.96 : 1, scaleY: pressing && !selected ? 0.96 : 1, opacity: pressing && !selected ? 0.72 : 1, borderRadius: radii.pill }, () => {
                        __v("label", { value: option.title, font: type.button, color: optionDisabled ? c.disabled : c.ink, textAlign: "center", numberOfLines: 0 });
                    });
                });
            });
        });
    }
}
