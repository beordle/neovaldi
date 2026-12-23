import { SurfaceViewAttributes } from './GlassAttributes';
import { PRESSED_DIM, PressableComponent } from './GlassPress';

export interface GlassPressableViewModel extends SurfaceViewAttributes {
  children?: unknown;
}

/**
 * A tappable `<view>` that dims while a finger is on it. Takes the same attributes as a view,
 * so it replaces one in place.
 */
export class GlassPressable extends PressableComponent<GlassPressableViewModel> {
  onRender(): void {
    const { children, onTap, onTouchStart, onTouchEnd, opacity, ...attributes } = this.viewModel;
    <view
      accessibilityCategory="button"
      {...attributes}
      opacity={(opacity ?? 1) * (this.state.pressed ? PRESSED_DIM : 1)}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
    >
      <slot />
    </view>;
  }
}
