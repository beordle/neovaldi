import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { triggerHaptic } from './haptics';
import { Icon, IconName } from './Icon';
import { radii, themeColors } from './tokens';

const KNOB_WIDTH = 37;

type Props = {
  id: string;
  label: string;
  value: number;
  min?: number;
  max?: number;
  step?: number;
  disabled?: boolean;
  dark?: boolean;
  minIcon?: IconName;
  maxIcon?: IconName;
  onChange(value: number): void;
};

type State = { trackWidth: number; displayedValue: number; pressing: boolean };

/** Cross-platform iOS-style slider with optional endpoint glyphs and press-scale feedback. */
export class Slider extends StatefulComponent<Props, State> {
  state: State = { trackWidth: 0, displayedValue: 0, pressing: false };

  onCreate(): void {
    this.setState({ displayedValue: this.viewModel.value });
  }

  onViewModelUpdate(previousViewModel?: Readonly<Props>): void {
    if (!previousViewModel || (previousViewModel.value !== this.viewModel.value && this.viewModel.value !== this.state.displayedValue)) {
      this.setState({ displayedValue: this.viewModel.value });
    }
  }

  private resolveValue(x: number): number | undefined {
    const { min = 0, max = 100, step = 1 } = this.viewModel;
    const usable = this.state.trackWidth - KNOB_WIDTH;
    if (usable <= 0 || max <= min) return undefined;
    const ratio = Math.max(0, Math.min(1, (x - KNOB_WIDTH / 2) / usable));
    const raw = min + ratio * (max - min);
    const snapped = Math.round((raw - min) / step) * step + min;
    return Math.max(min, Math.min(max, Number(snapped.toFixed(4))));
  }

  private updateFromX(x: number, animated: boolean): void {
    const next = this.resolveValue(x);
    if (next === undefined) return;
    const { min = 0, max = 100 } = this.viewModel;
    const prev = this.state.displayedValue;
    if ((next === min || next === max) && next !== prev) {
      triggerHaptic('light');
    } else if (animated && next !== prev) {
      triggerHaptic('selection');
    }
    if (animated && next !== prev) {
      this.animate({ duration: 0.16, curve: AnimationCurve.EaseOut }, () => {
        this.setState({ displayedValue: next });
      });
    } else {
      this.setState({ displayedValue: next });
    }
    this.viewModel.onChange(next);
  }

  private setPressing(pressing: boolean): void {
    if (this.state.pressing === pressing) return;
    this.animate({ duration: 0.14, curve: AnimationCurve.EaseOut }, () => {
      this.setState({ pressing });
    });
  }

  onRender(): void {
    const { id, label, min = 0, max = 100, disabled, dark, minIcon, maxIcon } = this.viewModel;
    const c = themeColors(dark);
    const ratio = max > min ? Math.max(0, Math.min(1, (this.state.displayedValue - min) / (max - min))) : 0;
    const usable = Math.max(0, this.state.trackWidth - KNOB_WIDTH);
    const knobLeft = Math.round(ratio * usable);
    const pressing = this.state.pressing && !disabled;
    <view width="100%" flexDirection="row" alignItems="center" gap={10} opacity={disabled ? 0.45 : 1}>
      {minIcon && <Icon name={minIcon} size={18} color={c.muted} />}
      <view accessibilityId={id} accessibilityLabel={label} accessibilityStateDisabled={disabled}
        flexGrow={1} flexBasis={0} minWidth={0} height={44} justifyContent="center"
        onLayout={frame => {
          if (frame.width > 0 && frame.width !== this.state.trackWidth) this.setState({ trackWidth: frame.width });
        }}
        onTouchStart={disabled ? undefined : () => this.setPressing(true)}
        onTouchEnd={disabled ? undefined : () => this.setPressing(false)}
        onTap={disabled ? undefined : event => this.updateFromX(event.x, true)}
        onDrag={disabled ? undefined : event => {
          this.setPressing(event.state !== 2);
          this.updateFromX(event.x, false);
        }}>
        <view width="100%" height={4} borderRadius={radii.pill} backgroundColor={c.trackSoft} slowClipping={true}>
          <view width={`${Math.round(ratio * 1000) / 10}%`} height="100%"
            backgroundColor={disabled ? c.disabled : c.accent} />
        </view>
        <view position="absolute" left={knobLeft} width={KNOB_WIDTH} height={24} borderRadius={radii.pill}
          backgroundColor={c.surface} scaleX={pressing ? 1.12 : 1} scaleY={pressing ? 1.15 : 1}
          boxShadow="complex 0 2 6 rgba(20, 20, 30, 0.16)"
          accessibilityNavigation="ignored" />
      </view>
      {maxIcon && <Icon name={maxIcon} size={20} color={c.muted} />}
    </view>;
  }
}
