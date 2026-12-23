import { Component } from 'valdi_core/src/Component';
import { SurfaceViewAttributes } from './GlassAttributes';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GLASS_METRICS, pillRadius, touchExtension } from './GlassMetrics';
import { GlassPressable } from './GlassPressable';
import { GlassRole, glassRoleColors } from './GlassRole';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const ICON_SIZE = 13;

export interface GlassPillButtonViewModel extends SurfaceViewAttributes {
  label: string;
  onTap: () => void;
  /** Drawn before the label. */
  icon?: GlassIconName;
  /** Drawn after the label. */
  trailingIcon?: GlassIconName;
  /**
   * Fills the pill with the role's colour: `accent` for the main action of its surface or a
   * toggle that is on. Defaults to `normal`, a neutral fill.
   */
  role?: GlassRole;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Replaces the fill and the colour of the label, for a pill on a coloured surface. */
  fillColor?: string;
  contentColor?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
}

/**
 * A small flat pill button for a secondary action on a glass surface: "done", "undo", "reset".
 * It is as wide as its label unless given a width or told to grow; it takes the attributes of a
 * view for that. It dims while pressed. Its touch area is the smallest touch target high, which
 * is taller than the pill.
 */
export class GlassPillButton extends Component<GlassPillButtonViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { label, onTap, icon, trailingIcon, role, fillColor, contentColor, theme: themeOverride, ...attributes } =
      this.viewModel;
    const theme = this.themeSource.resolve(themeOverride);
    const { height, spacing, type } = GLASS_METRICS;
    const colors = glassRoleColors(theme, role);
    const color = contentColor ?? colors.onFill;
    <GlassPressable
      height={height.pill}
      borderRadius={pillRadius(height.pill)}
      paddingLeft={spacing.tilePadding}
      paddingRight={spacing.tilePadding}
      flexDirection="row"
      justifyContent="center"
      alignItems="center"
      touchAreaExtensionTop={touchExtension(height.pill)}
      touchAreaExtensionBottom={touchExtension(height.pill)}
      accessibilityLabel={label}
      {...attributes}
      backgroundColor={fillColor ?? colors.fill}
      // A fill the owner chose has no hovered fill solved for it, and takes the wash.
      hoverFill={fillColor === undefined ? colors.fillHover : undefined}
      onTap={onTap}
    >
      {icon !== undefined ? <GlassIcon name={icon} size={ICON_SIZE} color={color} marginRight={2} /> : undefined}
      <label {...type.labelStrong} value={label} color={color} />
      {trailingIcon !== undefined ? <GlassIcon name={trailingIcon} size={ICON_SIZE} color={color} marginLeft={2} /> : undefined}
    </GlassPressable>;
  }
}
