import { Component } from 'valdi_core/src/Component';
import { GlassMaterials } from './GlassMaterials';
import { GlassRole, glassRoleColors } from './GlassRole';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const DEFAULT_HEIGHT = GLASS_METRICS.height.control;

export interface GlassButtonViewModel {
  label: string;
  onTap: () => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** Tints the glass with the role's colour: `accent` for the main action, `destructive` for one that deletes. Defaults to `normal`. */
  role?: GlassRole;
  /** What a screen reader says. Defaults to the label. */
  accessibilityLabel?: string;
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
    const colors = glassRoleColors(theme, this.viewModel.role);
    const height = this.viewModel.height ?? DEFAULT_HEIGHT;

    <LiquidGlass
      {...GlassMaterials.control}
      height={height}
      borderRadius={pillRadius(height)}
      glassTint={colors.tint}
      justifyContent="center"
      accessibilityCategory="button"
      accessibilityLabel={this.viewModel.accessibilityLabel ?? label}
      onTap={this.viewModel.onTap}
    >
      <label
        {...GLASS_METRICS.type.title}
        value={label}
        textAlign="center"
        color={colors.onTint}
      />
    </LiquidGlass>;
  }
}
