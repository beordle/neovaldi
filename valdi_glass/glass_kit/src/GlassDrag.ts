import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { DragEvent, TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { Track } from './GlassGeometry';
import { GlassMotion } from './GlassMotion';

/** The release velocity is measured over the last stretch of movement, between one and two of these long, in seconds. */
const VELOCITY_WINDOW = 0.08;
/** A finger that stayed still for this long before lifting releases with no velocity, in seconds. */
const REST_DURATION = 0.12;
/** How far ahead a flick carries a released element, in seconds of its velocity. */
const FLICK_PROJECTION = 0.12;

export interface DragState {
  /** Whether a finger is on the element. */
  dragging: boolean;
  /** The track the element measures itself against; unmeasured until the first layout pass. */
  track: Track;
}

/** Where the finger is during a drag. */
export interface DragSample {
  /** Position within the element carrying the drag handlers. */
  x: number;
  y: number;
  /** Travel since the drag started. */
  deltaX: number;
  deltaY: number;
}

/** Where the finger was when it lifted, and how fast it was moving, in points per second. */
export interface DragRelease extends DragSample {
  velocityX: number;
  velocityY: number;
  /**
   * How much further the release velocity carries the element, in points. Added to where the
   * element was let go, it gives the place a flick is aimed at, which is what a release that
   * snaps to one of several rest positions decides by.
   */
  flickX: number;
  flickY: number;
}

export type DragAxis = 'horizontal' | 'vertical';

export interface DragGestureConfig {
  /**
   * When the drag starts. `touch`, the default, starts it the moment the finger lands, for a
   * thumb or a fill that goes to the finger. `move` starts it once the finger has travelled the
   * system's drag distance, which leaves a touch that does not move to `onTap` on the same
   * element or on the elements inside it, and takes the touch from a scroll around it.
   */
  begins?: 'touch' | 'move';
  /**
   * The axis an element whose drag begins on `move` travels along. A finger setting off mostly
   * across it does not start the drag, so a scroll around the element takes that touch instead.
   * Leave out for an element dragged both ways.
   */
  axis?: DragAxis;
  /**
   * Whether a drag that begins on `touch` also keeps a scroll around the element from moving
   * once the finger travels. An element dragged along the direction its page scrolls in needs it.
   */
  claimsScroll?: boolean;
  /** The spring `onEnd` runs inside. Defaults to `GlassMotion.settle`. */
  settle?: SpringAnimationOptions;
  /**
   * A finger landed on the element or left it, whether or not it went on to drag. For the
   * feedback a press gives, which a tap shows too. Not animated.
   */
  onPress?: (pressed: boolean) => void;
  /** The drag started. Runs inside the press animation, so what it changes springs into place. */
  onBegin?: (sample: DragSample) => void;
  /** The finger moved. Not animated: a state change made here follows the finger exactly. */
  onMove: (sample: DragSample) => void;
  /**
   * The finger lifted or the touch was taken away. Runs inside the settle animation, so the
   * state set here is where the element springs to rest.
   */
  onEnd: (release: DragRelease) => void;
}

/** The handlers a dragged element is rendered with: `<view {...this.drag.handlers} />`. */
export interface DragHandlers {
  onTouch?: (event: TouchEvent) => void;
  onTouchStart?: (event: TouchEvent) => void;
  onTouchEnd?: (event: TouchEvent) => void;
  onDrag?: (event: DragEvent) => void;
  onDragPredicate?: (event: DragEvent) => boolean;
}

function ignoreDrag(): void {}

/**
 * One finger dragging one element: when the drag starts, how far the finger has travelled, how
 * fast it was going when it let go, and the springs the element reacts and settles with. Every
 * dragged element in the kit and in an app built on it goes through this, so they all start,
 * follow and release alike.
 *
 * A component keeps one as a field and spreads `handlers` onto the element. The drag ends
 * exactly once, whether the finger lifts or the touch is taken away by another gesture. With a
 * drag that begins on `touch`, positions and travel are relative to the element carrying the
 * handlers, so that element must stay still; with one that begins on `move`, travel is measured
 * on screen and the element itself may be the thing that moves.
 *
 * What the drag does with the travel is the component's: an element with ends to its travel
 * passes it through `rubberBandClamp`, and one with several rest positions picks among them
 * from where the release was heading, `DragRelease.flickX` or `flickY` past where it was.
 */
export class DragGesture {
  readonly handlers: DragHandlers;

  private active = false;
  // Where the finger landed: in the element for a drag that begins on touch, on screen otherwise.
  private downKnown = false;
  private downX = 0;
  private downY = 0;
  // Position within the element as of the newest event.
  private x = 0;
  private y = 0;
  // The newest travel sample and two older ones, each at least a velocity window behind the one
  // after it. Velocity is measured from the oldest, so the stretch measured never shrinks to a frame.
  private lastX = 0;
  private lastY = 0;
  private lastTime = 0;
  private recentX = 0;
  private recentY = 0;
  private recentTime = 0;
  private anchorX = 0;
  private anchorY = 0;
  private anchorTime = 0;

  constructor(private readonly owner: Component<any, any>, private readonly config: DragGestureConfig) {
    if (config.begins === 'move') {
      this.handlers = {
        onTouchStart: this.onTouchStart,
        onTouchEnd: this.onTouchEnd,
        onDrag: this.onDrag,
        onDragPredicate: config.axis !== undefined ? this.shouldBegin : undefined,
      };
    } else {
      this.handlers = { onTouch: this.onTouch, onDrag: config.claimsScroll ? ignoreDrag : undefined };
    }
  }

  /** Whether a finger is dragging the element right now. */
  get dragging(): boolean {
    return this.active;
  }

  // A drag that begins when the finger lands: one stream of touch events, measured in the element.
  private onTouch = (event: TouchEvent): void => {
    if (this.owner.isDestroyed()) {
      return;
    }
    const time = eventTime(event);
    if (event.state === TouchEventState.Started) {
      if (this.active) {
        // The previous touch never reported its end; close it before starting over.
        this.end(time);
        this.config.onPress?.(false);
      }
      this.downX = event.x;
      this.downY = event.y;
      this.config.onPress?.(true);
      this.begin(event.x, event.y, time);
      return;
    }
    if (!this.active) {
      // A touch whose start was not seen, or a second report of an end already handled.
      return;
    }
    this.x = event.x;
    this.y = event.y;
    if (event.state === TouchEventState.Changed) {
      this.move(event.x - this.downX, event.y - this.downY, time);
    } else {
      // Ended, or a failed touch, which arrives without a state.
      this.track(event.x - this.downX, event.y - this.downY, time, false);
      this.end(time);
      this.config.onPress?.(false);
    }
  };

  // A drag that begins once the finger has moved: the touch reports the finger landing and
  // leaving, the drag recogniser everything between, measured on screen from where it took over.
  private onTouchStart = (event: TouchEvent): void => {
    if (this.owner.isDestroyed()) {
      return;
    }
    if (this.active) {
      this.end(eventTime(event));
    }
    this.downKnown = true;
    this.downX = event.absoluteX;
    this.downY = event.absoluteY;
    this.config.onPress?.(true);
  };

  private onTouchEnd = (event: TouchEvent): void => {
    this.downKnown = false;
    if (this.owner.isDestroyed()) {
      return;
    }
    if (this.active) {
      // The drag's own end has not arrived, and after a touch taken away it never does.
      this.end(eventTime(event));
    }
    this.config.onPress?.(false);
  };

  /** Asked by the system, as the finger passes the drag distance, whether this element takes the drag. */
  private shouldBegin = (event: DragEvent): boolean => {
    if (!this.downKnown) {
      // Without the place the finger landed there is no telling which way it set off.
      return true;
    }
    const alongX = Math.abs(event.absoluteX - this.downX);
    const alongY = Math.abs(event.absoluteY - this.downY);
    return this.config.axis === 'horizontal' ? alongX >= alongY : alongY >= alongX;
  };

  private onDrag = (event: DragEvent): void => {
    if (this.owner.isDestroyed()) {
      return;
    }
    const time = eventTime(event);
    if (event.state === TouchEventState.Started) {
      if (this.active) {
        this.end(time);
      }
      this.begin(event.x, event.y, time);
      return;
    }
    if (!this.active) {
      return;
    }
    this.x = event.x;
    this.y = event.y;
    if (event.state === TouchEventState.Changed) {
      this.move(event.deltaX, event.deltaY, time);
    } else {
      this.track(event.deltaX, event.deltaY, time, false);
      this.end(time);
    }
  };

  private sample(): DragSample {
    return { x: this.x, y: this.y, deltaX: this.lastX, deltaY: this.lastY };
  }

  private begin(x: number, y: number, time: number): void {
    this.active = true;
    this.x = x;
    this.y = y;
    this.lastX = this.recentX = this.anchorX = 0;
    this.lastY = this.recentY = this.anchorY = 0;
    this.lastTime = this.recentTime = this.anchorTime = time;
    const { onBegin } = this.config;
    if (onBegin !== undefined) {
      this.owner.animate(GlassMotion.press, () => onBegin(this.sample()));
    }
  }

  /** Records the travel so far. The report of a lift is not a movement and leaves the clock alone. */
  private track(deltaX: number, deltaY: number, time: number, moved: boolean): void {
    if (moved) {
      if (this.lastTime - this.recentTime >= VELOCITY_WINDOW) {
        this.anchorX = this.recentX;
        this.anchorY = this.recentY;
        this.anchorTime = this.recentTime;
        this.recentX = this.lastX;
        this.recentY = this.lastY;
        this.recentTime = this.lastTime;
      }
      this.lastTime = time;
    }
    this.lastX = deltaX;
    this.lastY = deltaY;
  }

  private move(deltaX: number, deltaY: number, time: number): void {
    this.track(deltaX, deltaY, time, true);
    this.config.onMove(this.sample());
  }

  private end(time: number): void {
    this.active = false;
    const elapsed = this.lastTime - this.anchorTime;
    const moving = elapsed > 0 && time - this.lastTime < REST_DURATION;
    const velocityX = moving ? (this.lastX - this.anchorX) / elapsed : 0;
    const velocityY = moving ? (this.lastY - this.anchorY) / elapsed : 0;
    const release: DragRelease = {
      ...this.sample(),
      velocityX,
      velocityY,
      flickX: velocityX * FLICK_PROJECTION,
      flickY: velocityY * FLICK_PROJECTION,
    };
    this.owner.animate(this.config.settle ?? GlassMotion.settle, () => this.config.onEnd(release));
  }
}

function eventTime(event: TouchEvent): number {
  return event.eventTime ?? Date.now() / 1000;
}

/**
 * Base for elements a single finger drags along a track.
 *
 * A subclass renders its element with `onTouch={this.onDragTouch}` and
 * `onLayout={this.onTrackLayout}`, and styles it from `state.dragging`. The drag starts the
 * moment the finger lands, with no movement threshold, and ends exactly once, whether the
 * finger lifts or the touch is taken away by another gesture. Put the handler on an element
 * that stays still during the drag: positions are relative to it. A component that cannot
 * extend this one, or whose drag starts only once the finger moves, keeps a `DragGesture` itself.
 */
export abstract class DraggableComponent<ViewModel, State extends DragState> extends StatefulComponent<
  ViewModel,
  State
> {
  /** A subclass starts with `dragging: false` and an unmeasured `Track`. */
  abstract state: State;

  private readonly drag = new DragGesture(this, {
    onBegin: sample => {
      this.setState({ ...this.onDragBegin(sample), dragging: true });
    },
    onMove: sample => this.onDragMove(sample),
    onEnd: release => {
      const resting = this.onDragEnd(release);
      // What the owner does with the release may remove this element.
      if (!this.isDestroyed()) {
        this.setState({ ...resting, dragging: false });
      }
    },
  });

  /**
   * The finger landed. Runs inside the press animation, so what it changes springs into place.
   * Returns the state the drag starts with.
   */
  protected abstract onDragBegin(sample: DragSample): Partial<State>;

  /** The finger moved. Not animated: a state change made here follows the finger exactly. */
  protected abstract onDragMove(sample: DragSample): void;

  /**
   * The finger lifted or the touch was cancelled. Runs inside the settle animation. Returns the
   * state the element comes to rest in.
   */
  protected abstract onDragEnd(release: DragRelease): Partial<State>;

  protected onTrackLayout = (frame: ElementFrame): void => {
    const { track } = this.state;
    if (frame.width !== track.length) {
      this.setState({ track: new Track(frame.width, track.inset) } as Partial<State>);
    }
  };

  protected onDragTouch = (event: TouchEvent): void => {
    this.drag.handlers.onTouch?.(event);
  };
}
