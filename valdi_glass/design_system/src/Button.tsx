import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { triggerHaptic } from './haptics';
import { radii, themeColors, type } from './tokens';

type Props = {
  id: string;
  title: string;
  variant?: 'primary' | 'quiet' | 'danger';
  emphasis?: 'ink';
  disabled?: boolean;
  busy?: boolean;
  dark?: boolean;
  onPress(): void;
};

type State = { pressing: boolean };

/** Cross-platform iOS-style pill button with native press feedback. */
export class Button extends StatefulComponent<Props, State> {
  state: State = { pressing: false };

  private setPressing(pressing: boolean): void {
    if (this.state.pressing === pressing) return;
    this.animate({ duration: 0.1, curve: AnimationCurve.EaseOut }, () => {
      this.setState({ pressing });
    });
  }

  onViewModelUpdate(): void {
    if (this.viewModel.disabled || this.viewModel.busy) this.setPressing(false);
  }

  onRender(): void {
    const { id, title, variant = 'primary', emphasis, disabled, busy, dark, onPress } = this.viewModel;
    const c = themeColors(dark);
    const unavailable = Boolean(disabled || busy);
    const pressing = this.state.pressing && !unavailable;
    const primaryInk = variant === 'primary' && emphasis === 'ink';
    const background = primaryInk ? c.ink : variant === 'primary' ? c.accent : variant === 'danger' ? c.dangerSurface : c.recessed;
    const foreground = primaryInk ? c.surface : variant === 'primary' ? '#FFFFFF' : variant === 'danger' ? c.danger : c.ink;
    <view class="oc-pill-button" accessibilityId={id} accessibilityLabel={title} accessibilityCategory="button" accessibilityStateDisabled={unavailable}
      touchAreaExtension={6}
      onTouchStart={unavailable ? undefined : () => this.setPressing(true)}
      onTouchEnd={() => this.setPressing(false)}
      onTap={unavailable ? undefined : () => { this.setPressing(false); triggerHaptic('light'); onPress(); }}
      minHeight={48} paddingLeft={16} paddingRight={16} paddingTop={9} paddingBottom={9}
      justifyContent="center" alignItems="center" borderRadius={radii.pill}
      opacity={unavailable ? 0.52 : pressing ? 0.6 : 1} backgroundColor={background}>
      <label value={title} color={foreground} font={type.button} textAlign="center" numberOfLines={0} />
    </view>;
  }
}
