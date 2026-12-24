import { SurfaceViewAttributes } from './GlassAttributes';
import { GlassElementRef } from './GlassFocusKeys';
import { PRESSED_DIM, PressableComponent } from './GlassPress';
import { darkGlassTheme, lightGlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const CLEAR = 'rgba(0,0,0,0)';

export interface GlassPlatterViewModel extends SurfaceViewAttributes, GlassElementRef {
  /**
   * Whether the glass this platter sits on is light, which picks the fill that reads against it.
   * Defaults to the theme of the surrounding `GlassThemeProvider`.
   */
  light?: boolean;
  /** Replaces the neutral fill, for a platter that carries a colour (a selected or tinted state). */
  fillColor?: string;
  /**
   * Leaves the platter without a fill until a finger is on it, for rows that a hairline already
   * separates: a menu's. Defaults to false.
   */
  flat?: boolean;
  children?: unknown;
}

/**
 * A recessed area inside a glass surface: a tile, a key, a row.
 *
 * Glass does not sample other glass, so a second glass inside a glass shows the wallpaper again
 * rather than its parent, and reads as a patch. A platter is a faint fill drawn on the parent's
 * glass instead: it has no backdrop, bend or rim of its own. Given an `onTap`, it shows press
 * feedback: the neutral fill deepens, a fill of its own dims. Under a mouse the neutral fill
 * deepens a step (`platterHoverFill`), a flat platter shows its recess, and a fill of its own
 * takes the theme's `hoverWash` under what the platter shows.
 */
export class GlassPlatter extends PressableComponent<GlassPlatterViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { children, light: lightOverride, fillColor, flat, elementRef, onTap, onTouchStart, onTouchEnd, opacity, ...attributes } = this.viewModel;
    const theme = this.themeSource.resolve(
      lightOverride === undefined ? undefined : lightOverride ? lightGlassTheme() : darkGlassTheme(),
    );
    // Under a pointer a recess deepens, less far than under a finger; a flat one shows as a recess.
    const neutral = this.state.pressed
      ? theme.platterPressedFill
      : this.hovered
      ? flat
        ? theme.platterFill
        : theme.platterHoverFill
      : flat
      ? CLEAR
      : theme.platterFill;
    if (!this.tappable) {
      <view ref={elementRef} {...attributes} opacity={opacity} backgroundColor={fillColor ?? neutral}>
        <slot />
      </view>;
      return;
    }
    <view
      ref={elementRef}
      accessibilityCategory="button"
      {...attributes}
      backgroundColor={fillColor ?? neutral}
      opacity={(opacity ?? 1) * (fillColor !== undefined && this.state.pressed ? PRESSED_DIM : 1)}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
      onHoverChange={this.onPressHover}
    >
      {fillColor !== undefined && this.hovered ? (
        // A fill of the owner's has no deeper fill to change to. There only while hovered.
        <view
          key="hover"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          borderRadius={attributes.borderRadius}
          backgroundColor={theme.hoverWash}
          touchEnabled={false}
          accessibilityNavigation="ignored"
        />
      ) : undefined}
      <slot />
    </view>;
  }
}
