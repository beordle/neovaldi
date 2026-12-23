import { SurfaceViewAttributes } from './GlassAttributes';
import { PRESSED_DIM, PressableComponent } from './GlassPress';
import { DARK_GLASS_THEME, LIGHT_GLASS_THEME } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

export interface GlassPlatterViewModel extends SurfaceViewAttributes {
  /**
   * Whether the glass this platter sits on is light, which picks the fill that reads against it.
   * Defaults to the theme of the surrounding `GlassThemeProvider`.
   */
  light?: boolean;
  /** Replaces the neutral fill, for a platter that carries a colour (a selected or tinted state). */
  fillColor?: string;
  children?: unknown;
}

/**
 * A recessed area inside a glass surface: a tile, a key, a row.
 *
 * Glass does not sample other glass, so a second glass inside a glass shows the wallpaper again
 * rather than its parent, and reads as a patch. A platter is a faint fill drawn on the parent's
 * glass instead: it has no backdrop, bend or rim of its own. Given an `onTap`, it shows press
 * feedback: the neutral fill deepens, a fill of its own dims.
 */
export class GlassPlatter extends PressableComponent<GlassPlatterViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { children, light: lightOverride, fillColor, onTap, onTouchStart, onTouchEnd, opacity, ...attributes } = this.viewModel;
    const theme = this.themeSource.resolve(
      lightOverride === undefined ? undefined : lightOverride ? LIGHT_GLASS_THEME : DARK_GLASS_THEME,
    );
    const neutral = this.state.pressed ? theme.platterPressedFill : theme.platterFill;
    if (!this.tappable) {
      <view {...attributes} opacity={opacity} backgroundColor={fillColor ?? neutral}>
        <slot />
      </view>;
      return;
    }
    <view
      accessibilityCategory="button"
      {...attributes}
      backgroundColor={fillColor ?? neutral}
      opacity={(opacity ?? 1) * (fillColor !== undefined && this.state.pressed ? PRESSED_DIM : 1)}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
    >
      <slot />
    </view>;
  }
}
