import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { triggerHaptic } from './haptics';
import { radii, themeColors } from './tokens';

type Props = {
  id: string;
  label: string;
  value: boolean;
  disabled?: boolean;
  dark?: boolean;
  onChange(value: boolean): void;
};

type State = { checked: boolean; pressing: boolean };

/** Cross-platform iOS-style pill toggle switch with animated thumb. */
export class Toggle extends StatefulComponent<Props, State> {
  state: State = { checked: false, pressing: false };

  onCreate(): void {
    this.setState({ checked: this.viewModel.value });
  }

  onViewModelUpdate(previousViewModel?: Readonly<Props>): void {
    if (!previousViewModel || (previousViewModel.value !== this.viewModel.value && this.viewModel.value !== this.state.checked)) {
      this.setState({ checked: this.viewModel.value });
    }
  }

  private toggle(): void {
    const next = !this.viewModel.value;
    triggerHaptic('light');
    this.animate({ duration: 0.2, curve: AnimationCurve.EaseInOut }, () => {
      this.setState({ checked: next });
    });
    this.viewModel.onChange(next);
  }

  private setPressing(pressing: boolean): void {
    if (this.state.pressing === pressing) return;
    this.animate({ duration: 0.14, curve: AnimationCurve.EaseOut }, () => {
      this.setState({ pressing });
    });
  }

  onRender(): void {
    const { id, label, value, disabled, dark } = this.viewModel;
    const c = themeColors(dark);
    const checked = this.state.checked;
    const pressing = this.state.pressing && !disabled;
    const thumbWidth = pressing ? 42 : 38;
    const thumbLeft = checked ? (64 - 2 - thumbWidth) : 2;
    <view accessibilityId={id} accessibilityLabel={label} accessibilityCategory="checkbox"
      accessibilityStateSelected={value} accessibilityStateDisabled={disabled}
      touchAreaExtension={6}
      onTouchStart={disabled ? undefined : () => this.setPressing(true)}
      onTouchEnd={disabled ? undefined : () => this.setPressing(false)}
      onTap={disabled ? undefined : () => this.toggle()}
      minWidth={64} minHeight={44} justifyContent="center" alignItems="center">
      <view class="oc-toggle-track" width={64} height={28} borderRadius={radii.pill}
        backgroundColor={checked ? c.success : c.trackOff} opacity={disabled ? 0.45 : 1}>
        <view class="oc-toggle-knob" position="absolute" top={2} left={thumbLeft} width={thumbWidth} height={24}
          borderRadius={radii.pill} backgroundColor="#FFFFFF"
          boxShadow="complex 0 2 6 rgba(20, 20, 30, 0.16)" />
      </view>
    </view>;
  }
}
