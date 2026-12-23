import { Component } from 'valdi_core/src/Component';
import { SurfaceViewAttributes } from './GlassAttributes';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GLASS_METRICS, pillRadius, touchExtension } from './GlassMetrics';
import { GlassPressable } from './GlassPressable';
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
   * Whether the pill carries the accent: the main action of its surface, or a toggle that is on.
   * Defaults to false, a neutral fill.
   */
  prominent?: boolean;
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
    const { label, onTap, icon, trailingIcon, prominent, fillColor, contentColor, theme: themeOverride, ...attributes } =
      this.viewModel;
    const theme = this.themeSource.resolve(themeOverride);
    const { height, spacing, type } = GLASS_METRICS;
    const color = contentColor ?? (prominent ? theme.onAccent : theme.primaryText);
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
      backgroundColor={fillColor ?? (prominent ? theme.accent : theme.controlFill)}
      onTap={onTap}
    >
      {icon !== undefined ? <GlassIcon name={icon} size={ICON_SIZE} color={color} marginRight={2} /> : undefined}
      <label {...type.labelStrong} value={label} color={color} />
      {trailingIcon !== undefined ? <GlassIcon name={trailingIcon} size={ICON_SIZE} color={color} marginLeft={2} /> : undefined}
    </GlassPressable>;
  }
}
