import { Component } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { HoverEvent, TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { GlassAnchor, anchorOfTap } from './GlassAnchor';
import { GlassHoverScope, GlassPointerPlace } from './GlassHoverScope';
import { GlassTask } from './GlassLifetime';
import { providedTo, watchPartAway } from './GlassStore';
import { GlassTooltipContent, GlassTooltipProvider, GlassTooltipStore } from './GlassTooltipStore';

/** How long a tooltip stays when the pointer leaves one part of a control for another, in milliseconds. */
const LEAVE_MS = 60;
/** How long a tooltip a finger brought stays after the finger lifts, in milliseconds: until then the finger was on it. */
const READ_MS = 1500;

/**
 * A control's side of its tooltip: when it shows and when it goes. A pointer that rests on the
 * control brings it, and so does a finger held on it, whose lifting is then no tap. Pressing the
 * control takes it away, as does the control going, or the part of the app it is in.
 *
 * `GlassTooltip` has one and is what an app uses. A control that shows its own, and has one
 * element where a wrapper would be in the way, keeps one as a field, puts a
 * `GlassHoverScopeProvider` with it around its pressable, and gives that pressable `touch`.
 */
export class GlassTooltipTrigger implements GlassHoverScope {
  private readonly waiting: GlassTask;
  private size = { width: 0, height: 0 };
  /** What the pointer is over: one thing, the last it came over. */
  private over?: object;
  /** The store, once a tooltip was asked for. A control nobody rests on follows nothing. */
  private store?: GlassTooltipStore;

  /** `content` is asked for as the tooltip is about to show; undefined shows none. */
  constructor(private readonly owner: Component<any, any>, private readonly content: () => GlassTooltipContent | undefined) {
    this.waiting = new GlassTask(owner);
  }

  pointerCame(element: object, place: GlassPointerPlace, size: { width: number; height: number }): void {
    this.over = element;
    const store = this.found();
    if (store === undefined) {
      return;
    }
    if (store.isOpenFor(this)) {
      // From one part of the control to another.
      this.waiting.cancel();
      return;
    }
    const anchor = anchorOfTap(place, size);
    this.waiting.after(store.delay, () => this.show(anchor));
  }

  pointerLeft(element: object): void {
    if (this.over === element) {
      this.over = undefined;
      this.waiting.after(LEAVE_MS, this.close);
    }
  }

  pressed(): void {
    this.waiting.cancel();
    // Also one a finger left standing beside another control.
    this.found()?.dismiss();
  }

  readonly close = (): void => {
    this.waiting.cancel();
    this.store?.dismiss(this);
  };

  /** Called from the control's `onViewModelUpdate`. */
  changed(): void {
    const content = this.content();
    if (content === undefined) {
      this.close();
    } else {
      this.store?.update(this, content);
    }
  }

  /** For an element around the control: the pointer over it where the control itself does not listen, as a disabled one. */
  readonly onHoverChange = (event: HoverEvent): void => {
    if (event.hovered) {
      this.pointerCame(this, event, this.size);
    } else {
      this.pointerLeft(this);
    }
  };

  /** For the element a finger is held on. */
  readonly touch = {
    onLayout: (frame: ElementFrame): void => {
      this.size = { width: frame.width, height: frame.height };
    },
    // A mouse button held down is not a finger: its tooltip has come by itself, and its click is a click.
    onLongPressPredicate: (): boolean => this.over === undefined && this.content() !== undefined && this.found() !== undefined,
    onLongPress: (event: TouchEvent): void => {
      if (this.owner.isDestroyed()) {
        return;
      }
      if (event.state === TouchEventState.Started) {
        this.waiting.cancel();
        this.show(anchorOfTap(event, this.size));
      } else if (event.state !== TouchEventState.Changed) {
        this.waiting.after(READ_MS, this.close);
      }
    },
  };

  private found(): GlassTooltipStore | undefined {
    if (this.store === undefined && !this.owner.isDestroyed()) {
      // Looked up and not followed: what the app's tooltip says is nothing the control renders.
      this.store = providedTo<GlassTooltipStore>(this.owner, GlassTooltipProvider);
      if (this.store !== undefined) {
        watchPartAway(this.owner, this.close);
        this.owner.registerDisposable(this.close);
      }
    }
    return this.store;
  }

  private show(anchor: GlassAnchor): void {
    const content = this.content();
    if (content !== undefined) {
      this.store?.present(this, content, anchor);
    }
  }
}
