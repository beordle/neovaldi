import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { triggerHaptic } from './haptics';
import { radii, themeColors, type } from './tokens';

type Props = {
  id: string;
  label: string;
  value: number;
  min?: number;
  max?: number;
  step?: number;
  disabled?: boolean;
  dark?: boolean;
  onChange(value: number): void;
};

type State = { pressing: 'dec' | 'inc' | null };

/** Cross-platform iOS-style capsule stepper with decrement and increment actions. */
export class Stepper extends StatefulComponent<Props, State> {
  state: State = { pressing: null };

  private setPressing(pressing: State['pressing']): void {
    if (this.state.pressing === pressing) return;
    this.animate({ duration: 0.1, curve: AnimationCurve.EaseOut }, () => {
      this.setState({ pressing });
    });
  }

  onRender(): void {
    const { id, label, value, min = 0, max = 100, step = 1, disabled, dark, onChange } = this.viewModel;
    const c = themeColors(dark);
    const canDecrement = !disabled && value - step >= min;
    const canIncrement = !disabled && value + step <= max;
    const decPressing = canDecrement && this.state.pressing === 'dec';
    const incPressing = canIncrement && this.state.pressing === 'inc';
    <view accessibilityId={id} accessibilityLabel={label} minHeight={44} justifyContent="center">
      <view width={96} height={34} borderRadius={radii.pill} backgroundColor={c.trackSubtle}
        flexDirection="row" alignItems="center" opacity={disabled ? 0.45 : 1}>
        <view class="oc-pill-button" accessibilityId={`${id}-decrement`} accessibilityLabel={`减少${label}`}
          accessibilityCategory="button" accessibilityStateDisabled={!canDecrement}
          touchAreaExtensionTop={6} touchAreaExtensionBottom={6} touchAreaExtensionLeft={6} touchAreaExtensionRight={2}
          onTouchStart={canDecrement ? () => this.setPressing('dec') : undefined}
          onTouchEnd={canDecrement ? () => this.setPressing(null) : undefined}
          onTap={canDecrement ? () => { triggerHaptic('light'); onChange(Math.max(min, value - step)); } : undefined}
          flexGrow={1} flexBasis={0} height="100%" borderRadius={radii.pill}
          backgroundColor={decPressing ? c.trackSoft : undefined}
          scaleX={decPressing ? 0.94 : 1} scaleY={decPressing ? 0.94 : 1}
          justifyContent="center" alignItems="center">
          <label value="−" font={type.button} color={canDecrement ? c.ink : c.disabled} />
        </view>
        <view width={0.5} height={18} backgroundColor={c.border} />
        <view class="oc-pill-button" accessibilityId={`${id}-increment`} accessibilityLabel={`增加${label}`}
          accessibilityCategory="button" accessibilityStateDisabled={!canIncrement}
          touchAreaExtensionTop={6} touchAreaExtensionBottom={6} touchAreaExtensionLeft={2} touchAreaExtensionRight={6}
          onTouchStart={canIncrement ? () => this.setPressing('inc') : undefined}
          onTouchEnd={canIncrement ? () => this.setPressing(null) : undefined}
          onTap={canIncrement ? () => { triggerHaptic('light'); onChange(Math.min(max, value + step)); } : undefined}
          flexGrow={1} flexBasis={0} height="100%" borderRadius={radii.pill}
          backgroundColor={incPressing ? c.trackSoft : undefined}
          scaleX={incPressing ? 0.94 : 1} scaleY={incPressing ? 0.94 : 1}
          justifyContent="center" alignItems="center">
          <label value="+" font={type.button} color={canIncrement ? c.ink : c.disabled} />
        </view>
      </view>
    </view>;
  }
}
