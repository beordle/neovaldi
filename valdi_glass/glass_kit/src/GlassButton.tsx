import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { GlassMotion } from './GlassMotion';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';

const DEFAULT_HEIGHT = 44;

export type GlassButtonRole = 'normal' | 'prominent' | 'destructive';

export interface GlassButtonViewModel {
  label: string;
  onTap: () => void;
  theme: GlassTheme;
  /** `prominent` is tinted with the accent color, `destructive` with red. Defaults to `normal`. */
  role?: GlassButtonRole;
  /** Height in points. Defaults to 44. */
  height?: number;
}

interface GlassButtonState {
  pressed: boolean;
}

/**
 * A capsule glass button. While pressed the glass thickens and brightens.
 *
 * Fills the width of its parent.
 */
export class GlassButton extends StatefulComponent<GlassButtonViewModel, GlassButtonState> {
  state: GlassButtonState = { pressed: false };

  onRender(): void {
    const { label, theme } = this.viewModel;
    const { pressed } = this.state;
    const role = this.viewModel.role ?? 'normal';
    const height = this.viewModel.height ?? DEFAULT_HEIGHT;

    <LiquidGlass
      height={height}
      borderRadius={height / 2}
      glassBlurRadius={1.0}
      glassTint={role === 'prominent' ? 'rgba(10,132,255,0.62)' : role === 'destructive' ? 'rgba(255,69,58,0.58)' : theme.controlFill}
      bevelWidth={14}
      refractStrength={pressed ? 22 : 12}
      edrSpecularGain={pressed ? 2.2 : 1.4}
      justifyContent="center"
      accessibilityCategory="button"
      accessibilityLabel={label}
      onTouchStart={this.onTouchStart}
      onTouchEnd={this.onTouchEnd}
      onTap={this.onTap}
    >
      <label
        value={label}
        font={systemBoldFont(14)}
        textAlign="center"
        color={role === 'normal' ? theme.primaryText : '#FFFFFF'}
        height={18}
      />
    </LiquidGlass>;
  }

  private setPressed(pressed: boolean): void {
    if (this.state.pressed !== pressed) {
      this.animate(pressed ? GlassMotion.press : GlassMotion.release, () => {
        this.setState({ pressed });
      });
    }
  }

  private onTouchStart = (): void => {
    this.setPressed(true);
  };

  private onTouchEnd = (): void => {
    this.setPressed(false);
  };

  private onTap = (): void => {
    this.animate(GlassMotion.select, () => {
      this.setState({ pressed: false });
      this.viewModel.onTap();
    });
  };
}
