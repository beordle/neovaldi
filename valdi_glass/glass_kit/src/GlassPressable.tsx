import { SurfaceViewAttributes } from './GlassAttributes';
import { PRESSED_DIM, PressableComponent } from './GlassPress';
import { GlassThemeSource } from './GlassThemeProvider';

export interface GlassPressableViewModel extends SurfaceViewAttributes {
  /**
   * False leaves the view in place and takes it out of use: it is drawn at the theme's
   * `disabledOpacity`, shows no press, reports no tap and says so to a screen reader.
   * Defaults to true.
   */
  enabled?: boolean;
  children?: unknown;
}

/**
 * A tappable `<view>` that dims while a finger is on it. Takes the same attributes as a view,
 * so it replaces one in place.
 */
export class GlassPressable extends PressableComponent<GlassPressableViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  protected get pressEnabled(): boolean {
    return this.viewModel.enabled !== false;
  }

  onRender(): void {
    const { children, enabled, onTap, onTouchStart, onTouchEnd, opacity, ...attributes } = this.viewModel;
    const disabled = enabled === false;
    // The theme is asked for only by a view that is disabled: an enabled one draws nothing from it.
    const dim = disabled ? this.themeSource.resolve().disabledOpacity : this.state.pressed ? PRESSED_DIM : 1;
    <view
      accessibilityCategory="button"
      accessibilityStateDisabled={disabled ? true : undefined}
      {...attributes}
      opacity={(opacity ?? 1) * dim}
      onTouchStart={disabled ? undefined : this.onPressStart}
      onTouchEnd={disabled ? undefined : this.onPressEnd}
      onTap={disabled ? undefined : this.onPressTap}
    >
      <slot />
    </view>;
  }
}
