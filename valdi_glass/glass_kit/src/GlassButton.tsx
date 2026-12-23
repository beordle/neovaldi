import { StatefulComponent } from 'valdi_core/src/Component';
import { GlassMaterial, LiquidGlassOptics, SurfaceViewAttributes } from './GlassAttributes';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassRole, glassRoleColors } from './GlassRole';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const DEFAULT_HEIGHT = GLASS_METRICS.height.control;
/** How much shorter a button with `pressedOptics` is while the finger is on it. */
const PRESS_SQUASH = GLASS_METRICS.space(1);

/** The optics of a button's glass that an app may set; its tint is its role's. */
export type GlassButtonOptics = Omit<LiquidGlassOptics, 'glassTint' | 'glassMaterial'>;

export interface GlassButtonViewModel extends SurfaceViewAttributes {
  label: string;
  onTap: () => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** Tints the glass with the role's colour: `accent` for the main action, `destructive` for one that deletes. Defaults to `normal`. */
  role?: GlassRole;
  /** What a screen reader says. Defaults to the label. */
  accessibilityLabel?: string;
  /** False takes the control out of use: it steps back to the theme's `disabledOpacity`, ignores the finger and says so to a screen reader. Defaults to true. */
  enabled?: boolean;
  /** Height in points. Defaults to 44. */
  height?: number;
  /** Material tier of the glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
  /** Replaces optics of the button's glass, which are those of `GlassMaterials.control`. */
  optics?: GlassButtonOptics;
  /**
   * What the glass changes to while a finger is on the button, before the bend and the light
   * every pressed glass adds. A button given this also squashes by one unit under the finger and
   * springs back on release, so its parent has to have a height of its own and centre it.
   * Without it the button keeps its size and shows only the glass's own press.
   */
  pressedOptics?: GlassButtonOptics;
}

interface GlassButtonState {
  pressed: boolean;
}

/**
 * A capsule glass button.
 *
 * Fills the width of its parent in a column; it takes the attributes of a view to be placed
 * otherwise.
 */
export class GlassButton extends StatefulComponent<GlassButtonViewModel, GlassButtonState> {
  state: GlassButtonState = { pressed: false };

  private readonly themeSource = new GlassThemeSource(this);

  private onPressStart = (): void => {
    this.animate(GlassMotion.select, () => this.setState({ pressed: true }));
  };

  private onPressEnd = (): void => {
    this.animate(GlassMotion.bouncy, () => this.setState({ pressed: false }));
  };

  onRender(): void {
    const { label, onTap, theme: themeOverride, role, accessibilityLabel, enabled, height: heightOverride, glassMaterial, optics, pressedOptics, ...attributes } =
      this.viewModel;
    const theme = this.themeSource.resolve(themeOverride);
    const disabled = enabled === false;
    // A button that cannot be used is no one's main action: it loses its role's colour with its use.
    const colors = glassRoleColors(theme, disabled ? 'normal' : role);
    const height = heightOverride ?? DEFAULT_HEIGHT;
    const responds = pressedOptics !== undefined && !disabled;
    const pressed = responds && this.state.pressed;

    <LiquidGlass
      {...GlassMaterials.control}
      {...optics}
      {...(pressed ? pressedOptics : undefined)}
      {...attributes}
      height={pressed ? height - PRESS_SQUASH : height}
      borderRadius={pillRadius(height)}
      glassTint={colors.tint}
      hoveredGlassTint={colors.tintHover}
      glassMaterial={glassMaterial}
      justifyContent="center"
      accessibilityCategory="button"
      accessibilityLabel={accessibilityLabel ?? label}
      accessibilityStateDisabled={disabled ? true : undefined}
      onTouchStart={responds ? this.onPressStart : undefined}
      onTouchEnd={responds ? this.onPressEnd : undefined}
      onTap={disabled ? undefined : onTap}
    >
      <label
        {...GLASS_METRICS.type.title}
        value={label}
        textAlign="center"
        color={colors.onTint}
        opacity={disabled ? theme.disabledOpacity : undefined}
      />
    </LiquidGlass>;
  }
}
