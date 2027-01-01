import { SurfaceViewAttributes } from './GlassAttributes';
import { GlassElementRef } from './GlassFocusKeys';
import { PRESSED_DIM, PressableComponent } from './GlassPress';
import { GlassThemeSource } from './GlassThemeProvider';

export interface GlassPressableViewModel extends SurfaceViewAttributes, GlassElementRef {
  /**
   * False leaves the view in place and takes it out of use: it is drawn at the theme's
   * `disabledOpacity`, shows no press, reports no tap and says so to a screen reader.
   * Defaults to true.
   */
  enabled?: boolean;
  /**
   * The view's `backgroundColor` while a mouse is over it, for a view whose fill is one of the
   * theme's and has a hovered fill solved for it (`accentHover` and the other roles'). Given
   * it, the view changes its fill and takes no wash.
   */
  hoverFill?: string;
  children?: unknown;
}

/**
 * A tappable `<view>` that dims while a finger is on it, and takes the theme's `hoverWash`
 * under its content while a mouse is over it, or the `hoverFill` it was given. Takes the same
 * attributes as a view, so it replaces one in place.
 */
export class GlassPressable extends PressableComponent<GlassPressableViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  protected get pressEnabled(): boolean {
    return this.viewModel.enabled !== false;
  }

  onRender(): void {
    const { children, enabled, hoverFill, elementRef, onTap, onTouchStart, onTouchEnd, opacity, ...attributes } = this.viewModel;
    const disabled = enabled === false;
    const hovered = this.hovered;
    const filled = hovered && hoverFill !== undefined;
    // The theme is asked for only by a view that is disabled or hovered: at rest it draws nothing from it.
    const dim = disabled ? this.themeSource.resolve().disabledOpacity : this.state.pressed ? PRESSED_DIM : 1;
    <view
      ref={elementRef}
      accessibilityCategory="button"
      accessibilityStateDisabled={disabled ? true : undefined}
      {...attributes}
      backgroundColor={filled ? hoverFill : attributes.backgroundColor}
      opacity={(opacity ?? 1) * dim}
      onTouchStart={disabled ? undefined : this.onPressStart}
      onTouchEnd={disabled ? undefined : this.onPressEnd}
      onTap={disabled ? undefined : this.onPressTap}
      onHoverChange={disabled ? attributes.onHoverChange : this.onPressHover}
    >
      {hovered && !filled ? (
        // Under the content and in the view's own shape. There only while hovered.
        <view
          key="hover"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          borderRadius={attributes.borderRadius}
          backgroundColor={this.themeSource.resolve().hoverWash}
          touchEnabled={false}
          accessibilityNavigation="ignored"
        />
      ) : undefined}
      <slot />
    </view>;
  }
}
