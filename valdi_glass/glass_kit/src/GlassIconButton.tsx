import { Component } from 'valdi_core/src/Component';
import { GlassMaterial } from './GlassAttributes';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassRole, glassRoleColors } from './GlassRole';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const DEFAULT_SIZE = GLASS_METRICS.height.control;

export interface GlassIconButtonViewModel {
  /** The icon drawn at the center of the button. */
  icon: GlassIconName;
  onTap: () => void;
  /** What a screen reader says: the button has no text of its own. */
  accessibilityLabel: string;
  /** Tints the glass with the role's colour. Defaults to `normal`, the tint of floating chrome. */
  role?: GlassRole;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** Diameter in points. Defaults to 44. */
  size?: number;
  /** Glass surfaces sharing a merge group fuse into one liquid shape when close. */
  mergeGroup?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
}

/** A round floating glass button holding one icon. While pressed the glass thickens and brightens. */
export class GlassIconButton extends Component<GlassIconButtonViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { icon, accessibilityLabel, mergeGroup, glassMaterial, role } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const size = this.viewModel.size ?? DEFAULT_SIZE;
    // A button without a role is chrome, which has a tint of its own.
    const colors = role === undefined || role === 'normal' ? undefined : glassRoleColors(theme, role);
    <LiquidGlass
      {...GlassMaterials.chrome}
      width={size}
      height={size}
      borderRadius={pillRadius(size)}
      glassTint={colors?.tint ?? theme.chromeTint}
      mergeGroup={mergeGroup}
      glassMaterial={glassMaterial}
      justifyContent="center"
      alignItems="center"
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      onTap={this.viewModel.onTap}
    >
      <GlassIcon name={icon} size={size * 0.46} color={colors?.onTint ?? theme.primaryText} />
    </LiquidGlass>;
  }
}
