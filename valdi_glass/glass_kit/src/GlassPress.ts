import { StatefulComponent } from 'valdi_core/src/Component';
import { HoverEvent, TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { glassInteraction } from './GlassInteraction';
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
  /** Whether a pointer that can hover, a mouse or a pen, is over the element. Never set by a finger. */
  hovered?: boolean;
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
 * it changes animates along with the release. An element that is not tappable, or that a
 * subclass says is disabled (`pressEnabled`), ignores the finger.
 *
 * A subclass that also gives its element `onHoverChange={this.onPressHover}` can style it from
 * `this.hovered` while a mouse or a pen is over it. Only a host with such a pointer reports
 * hover, and never for a finger, so nothing stays hovered where a finger tapped.
 */
export abstract class PressableComponent<ViewModel extends TappableViewModel> extends StatefulComponent<
  ViewModel,
  PressState
> {
  state: PressState = { pressed: false };

  /** Whether the element has said that a finger is on it, and so has to say when it is not. */
  private held = false;
  private releasesHoldOnDestroy = false;

  /** Tells `GlassInteraction` that a finger is on the element, or has left it. */
  private setHeld(held: boolean): void {
    if (held === this.held) {
      return;
    }
    this.held = held;
    if (held) {
      glassInteraction.hold(this);
      if (!this.releasesHoldOnDestroy) {
        // An element destroyed under the finger is never told that the finger lifted.
        this.releasesHoldOnDestroy = this.registerDisposable(this.releaseHold);
      }
    } else {
      glassInteraction.release(this);
    }
  }

  private releaseHold = (): void => {
    this.held = false;
    glassInteraction.release(this);
  };

  /** Whether the element is tappable and therefore shows press feedback. */
  protected get tappable(): boolean {
    return this.viewModel.onTap !== undefined;
  }

  /**
   * Whether a touch presses the element now. A subclass that can be disabled while keeping its
   * `onTap` overrides it; a disabled element shows no press and reports no tap.
   */
  protected get pressEnabled(): boolean {
    return this.tappable;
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

  /** Whether a pointer hovers over the element and a press would act on it. */
  protected get hovered(): boolean {
    return this.state.hovered === true && this.pressEnabled;
  }

  /** The element's `onHoverChange`. */
  protected onPressHover = (event: HoverEvent): void => {
    // The exit of an element that is being removed can come after its component is destroyed.
    if (this.isDestroyed() || (this.state.hovered === true) === event.hovered) {
      return;
    }
    this.animate(event.hovered ? GlassMotion.press : GlassMotion.release, () => {
      this.setState({ hovered: event.hovered });
    });
  };

  protected onPressStart = (event: TouchEvent): void => {
    if (!this.pressEnabled) {
      // A handler may still be attached to an element that has stopped being tappable.
      return;
    }
    if (pressHolder !== this) {
      pressHolder?.yieldPress();
      pressHolder = this;
    }
    this.setHeld(true);
    this.setPressed(true);
    this.viewModel.onTouchStart?.(event);
  };

  protected onPressEnd = (event: TouchEvent): void => {
    if (pressHolder === this) {
      pressHolder = undefined;
    }
    this.setHeld(false);
    this.setPressed(false);
    this.viewModel.onTouchEnd?.(event);
  };

  protected onPressTap = (event: TouchEvent): void => {
    if (!this.pressEnabled) {
      return;
    }
    this.animate(GlassMotion.select, () => {
      this.setState({ pressed: false });
      this.viewModel.onTap?.(event);
    });
  };
}
