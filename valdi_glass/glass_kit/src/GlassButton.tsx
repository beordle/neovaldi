import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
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

/**
 * A capsule glass button.
 *
 * Fills the width of its parent.
 */
export class GlassButton extends Component<GlassButtonViewModel> {
  onRender(): void {
    const { label, theme } = this.viewModel;
    const role = this.viewModel.role ?? 'normal';
    const height = this.viewModel.height ?? DEFAULT_HEIGHT;

    <LiquidGlass
      height={height}
      borderRadius={height / 2}
      glassBlurRadius={1.0}
      glassTint={role === 'prominent' ? 'rgba(10,132,255,0.62)' : role === 'destructive' ? 'rgba(255,69,58,0.58)' : theme.controlFill}
      bevelWidth={14}
      refractStrength={12}
      edrSpecularGain={1.4}
      justifyContent="center"
      accessibilityCategory="button"
      accessibilityLabel={label}
      onTap={this.viewModel.onTap}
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
}
