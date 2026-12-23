import { StatefulComponent } from 'valdi_core/src/Component';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { GlassMotion } from './GlassMotion';

/** The handlers of a tappable element, as the element's owner supplied them. */
export interface TappableViewModel {
  onTap?: (event: TouchEvent) => void;
  onTouchStart?: (event: TouchEvent) => void;
  onTouchEnd?: (event: TouchEvent) => void;
}

/** How much an element with a fill of its own dims while a finger is on it. */
export const PRESSED_DIM = 0.58;

export interface PressState {
  pressed: boolean;
}

/**
 * The element showing the finger that is down. A touch reaches every tappable element under it,
 * an ancestor before the elements inside it, so the one told last is the innermost and takes
 * the pressed state from the one that held it.
 */
let pressHolder: PressableComponent<any> | undefined;

/**
 * Base for elements that show a pressed state while a finger is on them.
 *
 * A subclass renders its element with the press handlers when the owner supplied `onTap`, and
 * styles it from `state.pressed`. Of nested pressables only the innermost one under the finger
 * shows as pressed. The owner's tap handler runs inside an animation transaction, so whatever
 * it changes animates along with the release.
 */
export abstract class PressableComponent<ViewModel extends TappableViewModel> extends StatefulComponent<
  ViewModel,
  PressState
> {
  state: PressState = { pressed: false };

  /** Whether the element is tappable and therefore shows press feedback. */
  protected get tappable(): boolean {
    return this.viewModel.onTap !== undefined;
  }

  private setPressed(pressed: boolean): void {
    if (this.state.pressed !== pressed) {
      this.animate(pressed ? GlassMotion.press : GlassMotion.release, () => {
        this.setState({ pressed });
      });
    }
  }

  /** Gives the pressed state up to an element inside this one, at once: the press was never this element's. */
  private yieldPress(): void {
    if (this.state.pressed && !this.isDestroyed()) {
      this.setState({ pressed: false });
    }
  }

  protected onPressStart = (event: TouchEvent): void => {
    if (pressHolder !== this) {
      pressHolder?.yieldPress();
      pressHolder = this;
    }
    this.setPressed(true);
    this.viewModel.onTouchStart?.(event);
  };

  protected onPressEnd = (event: TouchEvent): void => {
    if (pressHolder === this) {
      pressHolder = undefined;
    }
    this.setPressed(false);
    this.viewModel.onTouchEnd?.(event);
  };

  protected onPressTap = (event: TouchEvent): void => {
    this.animate(GlassMotion.select, () => {
      this.setState({ pressed: false });
      this.viewModel.onTap?.(event);
    });
  };
}
