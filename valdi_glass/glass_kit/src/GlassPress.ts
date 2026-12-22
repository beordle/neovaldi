import { StatefulComponent } from 'valdi_core/src/Component';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { GlassMotion } from './GlassMotion';

/** The handlers of a tappable element, as the element's owner supplied them. */
export interface TappableViewModel {
  onTap?: (event: TouchEvent) => void;
  onTouchStart?: (event: TouchEvent) => void;
  onTouchEnd?: (event: TouchEvent) => void;
}

export interface PressState {
  pressed: boolean;
}

/**
 * Base for elements that show a pressed state while a finger is on them.
 *
 * A subclass renders its element with the press handlers when the owner supplied `onTap`, and
 * styles it from `state.pressed`. The owner's tap handler runs inside an animation transaction,
 * so whatever it changes animates along with the release.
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

  protected onPressStart = (event: TouchEvent): void => {
    this.setPressed(true);
    this.viewModel.onTouchStart?.(event);
  };

  protected onPressEnd = (event: TouchEvent): void => {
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
