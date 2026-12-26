import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { DragEvent, TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { Track } from './GlassGeometry';
import { GlassHold } from './GlassInteraction';
import { GlassMotion } from './GlassMotion';

/** The release velocity is measured over the last stretch of movement, between one and two of these long, in seconds. */
const VELOCITY_WINDOW = 0.08;
/** A finger that stayed still for this long before lifting releases with no velocity, in seconds. */
const REST_DURATION = 0.12;
/**
 * A finger that moves again after resting is taken to have set off this long before the report
 * of the move, one display frame, in seconds: the report says where it is now, not when it left.
 */
const RESUME_INTERVAL = 1 / 60;
/** How far ahead a flick carries a released element, in seconds of its velocity. */
const FLICK_PROJECTION = 0.12;
/**
 * The shortest stretch a release velocity is measured over, in seconds. Two reports closer than
 * this are a clock too coarse to tell them apart, not a finger that fast.
 */
const MIN_VELOCITY_ELAPSED = 0.004;
/** No release is reported faster than this, in points per second; a hard flick is about half of it. */
const MAX_RELEASE_VELOCITY = 8000;
/**
 * The travel at which a scroll takes a touch, in points: the engine's `dragTouchSlop`, less the
 * rounding of a position converted between coordinate spaces.
 */
const SCROLL_SLOP = 10 - 0.5;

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

/** Where a drag started. */
export interface DragStart extends DragSample {
  /**
   * Where the finger landed, in the element as `x` and `y` are. A drag that begins on `move` starts
   * a little further on, and a fast finger much further: what it has hold of is what was here.
   */
  downX: number;
  downY: number;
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

/**
 * The way a finger sets off. `left` and `right` are layout's, like the `left` attribute and
 * every `x` and `deltaX` an element is given: in a right-to-left layout `left` is toward the
 * right of the screen.
 */
export type DragDirection = 'up' | 'down' | 'left' | 'right';

/** A setting given as a value, or as a function for one that depends on the component's state. */
type Setting<T> = T | (() => T | undefined);

function resolve<T extends string>(setting: Setting<T> | undefined): T | undefined {
  return typeof setting === 'function' ? setting() : setting;
}

/**
 * Whether a finger that has travelled `deltaX`, `deltaY` from where it landed starts a drag held
 * to `axis`, to `direction`, or to both: it has to be going mostly along the axis, and mostly
 * and actually in the direction.
 */
export function dragBeginsAlong(
  axis: DragAxis | undefined,
  direction: DragDirection | undefined,
  deltaX: number,
  deltaY: number,
): boolean {
  const alongX = Math.abs(deltaX);
  const alongY = Math.abs(deltaY);
  if (axis !== undefined && (axis === 'horizontal' ? alongX < alongY : alongY < alongX)) {
    return false;
  }
  switch (direction) {
    case 'left':
      return deltaX < 0 && alongX >= alongY;
    case 'right':
      return deltaX > 0 && alongX >= alongY;
    case 'up':
      return deltaY < 0 && alongY >= alongX;
    case 'down':
      return deltaY > 0 && alongY >= alongX;
    default:
      return true;
  }
}

/**
 * Whether a touch that ended `deltaX`, `deltaY` from where it landed, on an element dragged along
 * `axis`, was taken by a scroll going the other way rather than lifted. This is the test the
 * engine's scroll starts on: the finger at least the scroll slop from where it landed, and
 * further across the element's axis than along it. A touch taken away ends where the scroll
 * started, so it ends there; a drag along the element ends further along it than across.
 */
export function dragTakenByScroll(axis: DragAxis, deltaX: number, deltaY: number): boolean {
  const along = Math.abs(axis === 'horizontal' ? deltaX : deltaY);
  const across = Math.abs(axis === 'horizontal' ? deltaY : deltaX);
  return across > along && Math.hypot(deltaX, deltaY) >= SCROLL_SLOP;
}

export interface DragGestureConfig {
  /**
   * When the drag starts. `touch`, the default, starts it the moment the finger lands, for a
   * thumb or a fill that goes to the finger. `move` starts it once the finger has travelled the
   * system's drag distance, which leaves a touch that does not move to `onTap` on the same
   * element or on the elements inside it, and takes the touch from a scroll around it.
   */
  begins?: 'touch' | 'move';
  /**
   * The axis the element travels along. Leave out for an element dragged both ways.
   *
   * With a drag that begins on `move`, a finger setting off mostly across the axis does not start
   * the drag, so a scroll around the element takes that touch instead.
   *
   * With a drag that begins on `touch` and does not claim the scroll, a touch the scroll around
   * the element takes away is told from a finger lifting, and ends in `onCancel` instead of `onEnd`.
   */
  axis?: Setting<DragAxis>;
  /**
   * The one way a finger has to set off to start a drag that begins on `move`, for an element
   * that does nothing when dragged the other way: a scroll around the element keeps the touches
   * the element has no use for. Implies the axis. Given as a function, it is asked each time a
   * drag is about to start, and undefined then means either way.
   */
  direction?: Setting<DragDirection>;
  /**
   * Whether a drag that begins on `move` may start right now; asked each time one is about to.
   * False leaves the touch to a scroll around the element. Defaults to always.
   */
  enabled?: () => boolean;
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
  onBegin?: (start: DragStart) => void;
  /** The finger moved. Not animated: a state change made here follows the finger exactly. */
  onMove: (sample: DragSample) => void;
  /**
   * The finger lifted or the touch was taken away. Runs inside the settle animation, so the
   * state set here is where the element springs to rest.
   */
  onEnd: (release: DragRelease) => void;
  /**
   * The touch of a drag that begins on `touch` was taken by a scroll around the element; see
   * `axis`. Runs inside the settle animation in place of `onEnd`: the element goes back to how
   * it was before the finger landed and reports nothing as chosen. Left out, `onEnd` runs.
   */
  onCancel?: (release: DragRelease) => void;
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
  // Where on screen the finger landed, for a drag that begins on touch.
  private downScreenX = 0;
  private downScreenY = 0;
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

  /**
   * Says that a finger is on the element, so that building waits for it to lift. It lets go
   * with the owner: an element destroyed under the finger is never told that the finger lifted.
   */
  private readonly hold: GlassHold;

  constructor(private readonly owner: Component<any, any>, private readonly config: DragGestureConfig) {
    this.hold = new GlassHold(owner);
    if (config.begins === 'move') {
      this.handlers = {
        onTouchStart: this.onTouchStart,
        onTouchEnd: this.onTouchEnd,
        onDrag: this.onDrag,
        onDragPredicate:
          config.axis !== undefined || config.direction !== undefined || config.enabled !== undefined
            ? this.shouldBegin
            : undefined,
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
        if (this.owner.isDestroyed()) {
          // What the owner did with that end removed the element.
          return;
        }
        this.config.onPress?.(false);
      }
      this.downX = event.x;
      this.downY = event.y;
      this.downScreenX = event.absoluteX;
      this.downScreenY = event.absoluteY;
      this.hold.begin();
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
      this.hold.end();
      this.end(time, this.takenByScroll(event));
      if (!this.owner.isDestroyed()) {
        this.config.onPress?.(false);
      }
    }
  };

  // A drag that begins once the finger has moved: the touch reports the finger landing and
  // leaving, the drag recogniser everything between, measured in the root from where it took over.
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
    this.hold.begin();
    this.config.onPress?.(true);
  };

  private onTouchEnd = (event: TouchEvent): void => {
    this.downKnown = false;
    this.hold.end();
    if (this.owner.isDestroyed()) {
      return;
    }
    if (this.active) {
      // The drag's own end has not arrived, and after a touch taken away it never does.
      this.end(eventTime(event));
      if (this.owner.isDestroyed()) {
        // What the owner did with that end removed the element.
        return;
      }
    }
    this.config.onPress?.(false);
  };

  /**
   * Whether the end of a touch is a scroll around the element taking it. The engine reports that
   * exactly as it reports a finger lifting, so it is told by where the touch ended. Measured in
   * the root: the element may be scaled while held. A drag that claims the scroll keeps it still,
   * so its touch is never taken.
   */
  private takenByScroll(event: TouchEvent): boolean {
    const axis = this.config.claimsScroll ? undefined : resolve(this.config.axis);
    return (
      axis !== undefined &&
      dragTakenByScroll(axis, event.absoluteX - this.downScreenX, event.absoluteY - this.downScreenY)
    );
  }

  /** Asked by the system, as the finger passes the drag distance, whether this element takes the drag. */
  private shouldBegin = (event: DragEvent): boolean => {
    if (this.config.enabled?.() === false) {
      return false;
    }
    if (!this.downKnown) {
      // Without the place the finger landed there is no telling which way it set off, and the
      // event does not say: its travel is counted from here. The finger landing is reported
      // before any move, so this is a touch whose start this element was not there for, such as
      // handlers attached under a finger already down. It is left to the scroll, which loses
      // nothing by it, where taking it could start a drag across the element's axis.
      return false;
    }
    return dragBeginsAlong(
      resolve(this.config.axis),
      resolve(this.config.direction),
      event.absoluteX - this.downX,
      event.absoluteY - this.downY,
    );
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
      const travelX = this.downKnown ? event.absoluteX - this.downX : 0;
      const travelY = this.downKnown ? event.absoluteY - this.downY : 0;
      this.begin(event.x, event.y, time, event.x - travelX, event.y - travelY);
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

  private begin(x: number, y: number, time: number, downX = x, downY = y): void {
    this.active = true;
    this.x = x;
    this.y = y;
    this.lastX = this.recentX = this.anchorX = 0;
    this.lastY = this.recentY = this.anchorY = 0;
    this.lastTime = this.recentTime = this.anchorTime = time;
    const { onBegin } = this.config;
    if (onBegin !== undefined) {
      this.owner.animate(GlassMotion.press, () => onBegin({ ...this.sample(), downX, downY }));
    }
  }

  /** Records the travel so far. The report of a lift is not a movement and leaves the clock alone. */
  private track(deltaX: number, deltaY: number, time: number, moved: boolean): void {
    if (moved) {
      if (time - this.lastTime >= REST_DURATION) {
        // The finger rested and set off again. What came before the rest is no part of how fast
        // it goes now, and neither is the rest: measure from where it rested, as of just now.
        this.recentX = this.anchorX = this.lastX;
        this.recentY = this.anchorY = this.lastY;
        this.recentTime = this.anchorTime = Math.max(this.lastTime, time - RESUME_INTERVAL);
      } else if (this.lastTime - this.recentTime >= VELOCITY_WINDOW) {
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

  private end(time: number, cancelled = false): void {
    this.active = false;
    // Reports closer together than the clock can tell apart would give any speed at all.
    const elapsed = Math.max(this.lastTime - this.anchorTime, MIN_VELOCITY_ELAPSED);
    const moving = !cancelled && time - this.lastTime < REST_DURATION;
    const velocityX = moving ? releaseVelocity(this.lastX - this.anchorX, elapsed) : 0;
    const velocityY = moving ? releaseVelocity(this.lastY - this.anchorY, elapsed) : 0;
    const release: DragRelease = {
      ...this.sample(),
      velocityX,
      velocityY,
      flickX: velocityX * FLICK_PROJECTION,
      flickY: velocityY * FLICK_PROJECTION,
    };
    const finish = cancelled ? this.config.onCancel ?? this.config.onEnd : this.config.onEnd;
    this.owner.animate(this.config.settle ?? GlassMotion.settle, () => finish(release));
  }
}

function releaseVelocity(travel: number, elapsed: number): number {
  return Math.max(-MAX_RELEASE_VELOCITY, Math.min(MAX_RELEASE_VELOCITY, travel / elapsed));
}

/**
 * When the event happened, in seconds.
 *
 * The engine reports it on the touch-event clock. A host that does not falls back to the time
 * the event reached the component, late by however long delivery took and the same for events
 * delivered together; the floor on the stretch a velocity is measured over and the cap on the
 * velocity keep a release sane there.
 */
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
    axis: () => this.dragAxis(),
    onBegin: sample => {
      this.setState({ ...this.onDragBegin(sample), dragging: true });
    },
    onMove: sample => this.onDragMove(sample),
    onEnd: release => this.rest(this.onDragEnd(release)),
    onCancel: release => this.rest(this.onDragCancel(release)),
  });

  private rest(resting: Partial<State>): void {
    // What the owner does with the release may remove this element.
    if (!this.isDestroyed()) {
      this.setState({ ...resting, dragging: false });
    }
  }

  /**
   * The axis the element is dragged along. An element that declares it has a touch taken by a
   * scroll going the other way end in `onDragCancel`; one that does not, the default, is given
   * every end of a touch as `onDragEnd`.
   */
  protected dragAxis(): DragAxis | undefined {
    return undefined;
  }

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

  /**
   * A scroll around the element took the touch; only for an element that declares `dragAxis`.
   * Runs inside the settle animation in place of `onDragEnd`. An element with a value puts back
   * the one it had when the finger landed, which it noted in `onDragBegin`, and does not report
   * a choice. Returns the state the element comes to rest in.
   */
  protected onDragCancel(release: DragRelease): Partial<State> {
    return this.onDragEnd(release);
  }

  protected onTrackLayout = (frame: ElementFrame): void => {
    const { track } = this.state;
    if (frame.width !== track.length) {
      this.setState({ track: new Track(frame.width, track.inset) } as Partial<State>);
    }
  };

  /**
   * Whether a finger can start dragging the element now. An element that can be disabled
   * overrides it; a drag already under way runs to its end whatever this says.
   */
  protected dragEnabled(): boolean {
    return true;
  }

  protected onDragTouch = (event: TouchEvent): void => {
    if (this.dragEnabled() || this.drag.dragging) {
      this.drag.handlers.onTouch?.(event);
    }
  };
}
