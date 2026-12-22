import { StatefulComponent } from 'valdi_core/src/Component';
import { SurfaceViewAttributes } from './GlassAttributes';
import { GlassMotion } from './GlassMotion';

/** Opacity of a pressable while a finger is on it. */
const PRESSED_OPACITY = 0.58;

export interface GlassPressableViewModel extends Omit<SurfaceViewAttributes, 'onTap' | 'onTouchStart' | 'onTouchEnd' | 'opacity'> {
  onTap: () => void;
  children?: unknown;
}

interface GlassPressableState {
  pressed: boolean;
}

/**
 * A tappable `<view>` that dims while a finger is on it. Takes the same layout and appearance
 * attributes as a view, so it replaces one in place.
 */
export class GlassPressable extends StatefulComponent<GlassPressableViewModel, GlassPressableState> {
  state: GlassPressableState = { pressed: false };

  onRender(): void {
    const { children, onTap, ...attributes } = this.viewModel;
    <view
      accessibilityCategory="button"
      {...attributes}
      opacity={this.state.pressed ? PRESSED_OPACITY : 1}
      onTouchStart={this.onTouchStart}
      onTouchEnd={this.onTouchEnd}
      onTap={this.onTap}
    >
      <slot />
    </view>;
  }

  private setPressed(pressed: boolean): void {
    if (this.state.pressed !== pressed) {
      this.animate(pressed ? GlassMotion.press : GlassMotion.release, () => {
        this.setState({ pressed });
      });
    }
  }

  private onTouchStart = (): void => {
    this.setPressed(true);
  };

  private onTouchEnd = (): void => {
    this.setPressed(false);
  };

  private onTap = (): void => {
    this.animate(GlassMotion.select, () => {
      this.setState({ pressed: false });
      this.viewModel.onTap();
    });
  };
}
