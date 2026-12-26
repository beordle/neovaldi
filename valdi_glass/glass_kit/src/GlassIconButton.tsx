import { Component } from 'valdi_core/src/Component';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { GlassMaterial } from './GlassAttributes';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassRole, glassRoleColors } from './GlassRole';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const DEFAULT_SIZE = GLASS_METRICS.height.control;

/** The size of the icon in a button of diameter `size`. */
export function iconButtonIconSize(size: number): number {
  return size * 0.46;
}

export interface GlassIconButtonViewModel {
  /** The icon drawn at the center of the button. */
  icon: GlassIconName;
  onTap: (event: TouchEvent) => void;
  /** What a screen reader says: the button has no text of its own. */
  accessibilityLabel: string;
  /** Tints the glass with the role's colour. Defaults to `normal`, the tint of floating chrome. */
  role?: GlassRole;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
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
    const disabled = this.viewModel.enabled === false;
    const colors = disabled || role === undefined || role === 'normal' ? undefined : glassRoleColors(theme, role);
    <LiquidGlass
      {...GlassMaterials.chrome}
      width={size}
      height={size}
      borderRadius={pillRadius(size)}
      glassTint={colors?.tint ?? theme.chromeTint}
      // On a card the glass is drawn as its tint, so the tint is what answers the pointer there.
      hoveredGlassTint={colors?.tintHover ?? theme.chromeTintHover}
      mergeGroup={mergeGroup}
      glassMaterial={glassMaterial}
      justifyContent="center"
      alignItems="center"
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel}
      accessibilityStateDisabled={disabled ? true : undefined}
      onTap={disabled ? undefined : this.viewModel.onTap}
    >
      <GlassIcon name={icon} size={iconButtonIconSize(size)} color={colors?.onTint ?? theme.primaryText} opacity={disabled ? theme.disabledOpacity : undefined} />
    </LiquidGlass>;
  }
}
