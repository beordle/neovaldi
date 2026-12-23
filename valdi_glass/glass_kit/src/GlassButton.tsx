import { Component } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { GlassMaterials } from './GlassMaterials';
import { withAlpha } from './GlassColor';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const DEFAULT_HEIGHT = 44;

export type GlassButtonRole = 'normal' | 'prominent' | 'destructive';

export interface GlassButtonViewModel {
  label: string;
  onTap: () => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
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
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { label } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const role = this.viewModel.role ?? 'normal';
    const height = this.viewModel.height ?? DEFAULT_HEIGHT;

    <LiquidGlass
      {...GlassMaterials.control}
      height={height}
      borderRadius={height / 2}
      glassTint={role === 'prominent' ? theme.accentTint : role === 'destructive' ? withAlpha(theme.destructive, 0.58) : theme.controlFill}
      justifyContent="center"
      accessibilityCategory="button"
      accessibilityLabel={label}
      onTap={this.viewModel.onTap}
    >
      <label
        value={label}
        font={systemBoldFont(14)}
        textAlign="center"
        color={role === 'normal' ? theme.primaryText : role === 'prominent' ? theme.onAccent : theme.onStatus}
        height={18}
      />
    </LiquidGlass>;
  }
}
