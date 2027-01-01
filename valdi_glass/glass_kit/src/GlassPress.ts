import { StatefulComponent } from 'valdi_core/src/Component';
import { HoverEvent, TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { GlassHoverScope, GlassHoverScopeProvider } from './GlassHoverScope';
import { GlassHold } from './GlassInteraction';
import { GlassMotion } from './GlassMotion';
import { providedTo } from './GlassStore';

/** The handlers of a tappable element, as the element's owner supplied them. */
export interface TappableViewModel {
  onTap?: (event: TouchEvent) => void;
  onTouchStart?: (event: TouchEvent) => void;
  onTouchEnd?: (event: TouchEvent) => void;
  onHoverChange?: (event: HoverEvent) => void;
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
export abstract class PressableComponent<
  ViewModel extends TappableViewModel,
  State extends PressState = PressState,
> extends StatefulComponent<ViewModel, State> {
  state = { pressed: false } as State;

  /**
   * Says that a finger is on the element, so that building waits for it to lift. An element
   * destroyed under the finger is never told that the finger lifted: the hold lets go then, and
   * the element stops being the one that shows the press.
   */
  private readonly hold = new GlassHold(this, () => {
    if (pressHolder === this) {
      pressHolder = undefined;
    }
  });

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

  /**
   * What the element is given to be pressed with. The element is one and the same whether it is
   * tappable or not: rendered as another one, a button would lose the focus, and any animation
   * it is in, at being enabled. So everything here is always named, which is what takes it back.
   * A press that began is seen to its end even if the element stops being tappable meanwhile.
   */
  protected pressAttributes<Category extends string>(category: Category | undefined) {
    const { tappable } = this;
    const pressable = tappable || this.state.pressed;
    return {
      accessibilityCategory: category ?? (tappable ? ('button' as const) : undefined),
      onTouchStart: pressable ? this.onPressStart : this.viewModel.onTouchStart,
      onTouchEnd: pressable ? this.onPressEnd : this.viewModel.onTouchEnd,
      onTap: pressable ? this.onPressTap : undefined,
      onHoverChange: pressable ? this.onPressHover : this.viewModel.onHoverChange,
    };
  }

  private setPressed(pressed: boolean): void {
    if (this.state.pressed !== pressed) {
      this.animate(pressed ? GlassMotion.press : GlassMotion.release, () => {
        this.setState({ pressed } as Partial<State>);
      });
    }
  }

  /** Gives the pressed state up to an element inside this one, at once: the press was never this element's. */
  private yieldPress(): void {
    if (this.state.pressed) {
      this.setState({ pressed: false } as Partial<State>);
    }
  }

  /** Whether a pointer hovers over the element and a press would act on it. */
  protected get hovered(): boolean {
    return this.state.hovered === true && this.pressEnabled;
  }

  /** What is around the element that was told the pointer came over it, and is to be told that it left. */
  private hoverScope?: GlassHoverScope;

  /** Passes on to whatever is around the element what the engine reports to the innermost one alone. */
  private reportHover(event: HoverEvent): void {
    if (event.hovered && !this.isDestroyed()) {
      this.hoverScope = providedTo(this, GlassHoverScopeProvider);
      // The one element of the component: what it is given `onPressHover` on.
      const frame = this.renderer.getComponentRootElements(this, true)[0]?.frame;
      if (frame !== undefined) {
        this.hoverScope?.pointerCame(this, event, frame);
      }
    } else if (!event.hovered) {
      this.hoverScope?.pointerLeft(this);
      this.hoverScope = undefined;
    }
  }

  /** The element's `onHoverChange`. */
  protected onPressHover = (event: HoverEvent): void => {
    this.reportHover(event);
    this.viewModel.onHoverChange?.(event);
    // The exit of an element that is being removed can come after its component is destroyed.
    if (this.isDestroyed() || (this.state.hovered === true) === event.hovered) {
      return;
    }
    this.animate(event.hovered ? GlassMotion.press : GlassMotion.release, () => {
      this.setState({ hovered: event.hovered } as Partial<State>);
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
    this.hold.begin();
    providedTo<GlassHoverScope>(this, GlassHoverScopeProvider)?.pressed();
    this.setPressed(true);
    this.viewModel.onTouchStart?.(event);
  };

  protected onPressEnd = (event: TouchEvent): void => {
    if (pressHolder === this) {
      pressHolder = undefined;
    }
    this.hold.end();
    this.setPressed(false);
    this.viewModel.onTouchEnd?.(event);
  };

  protected onPressTap = (event: TouchEvent): void => {
    if (!this.pressEnabled) {
      return;
    }
    this.animate(GlassMotion.select, () => {
      this.setState({ pressed: false } as Partial<State>);
      this.viewModel.onTap?.(event);
    });
  };
}
