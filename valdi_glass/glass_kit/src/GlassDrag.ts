import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { TouchEvent, TouchEventState } from 'valdi_tsx/src/GestureEvents';
import { Track } from './GlassGeometry';
import { GlassMotion } from './GlassMotion';

/** The release velocity is measured over the last stretch of movement, between one and two of these long, in seconds. */
const VELOCITY_WINDOW = 0.08;
/** A finger that stayed still for this long before lifting releases with no velocity, in seconds. */
const REST_DURATION = 0.12;

export interface DragState {
  /** Whether a finger is on the element. */
  dragging: boolean;
  /** The track the element measures itself against; unmeasured until the first layout pass. */
  track: Track;
}

/** Where the finger is during a drag. */
export interface DragSample {
  /** Position within the element carrying the drag handler. */
  x: number;
  y: number;
  /** Travel since the finger landed. */
  deltaX: number;
  deltaY: number;
}

/** Where the finger was when it lifted, and how fast it was moving, in points per second. */
export interface DragRelease extends DragSample {
  velocityX: number;
  velocityY: number;
}

/**
 * Base for elements a single finger drags along a track.
 *
 * A subclass renders its element with `onTouch={this.onDragTouch}` and
 * `onLayout={this.onTrackLayout}`, and styles it from `state.dragging`. The drag starts the
 * moment the finger lands, with no movement threshold, and ends exactly once, whether the
 * finger lifts or the touch is taken away by another gesture. Put the handler on an element
 * that stays still during the drag: positions are relative to it.
 */
export abstract class DraggableComponent<ViewModel, State extends DragState> extends StatefulComponent<
  ViewModel,
  State
> {
  /** A subclass starts with `dragging: false` and an unmeasured `Track`. */
  abstract state: State;

  private dragActive = false;
  private startX = 0;
  private startY = 0;
  // The newest sample and two older ones, each at least a velocity window behind the one after
  // it. Velocity is measured from the oldest, so the stretch measured never shrinks to a frame.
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
    if (this.isDestroyed()) {
      return;
    }
    const time = event.eventTime ?? Date.now() / 1000;
    if (event.state === TouchEventState.Started) {
      if (this.dragActive) {
        // The previous touch never reported its end; close it before starting over.
        this.endDrag(this.lastX, this.lastY, time);
      }
      this.beginDrag(event.x, event.y, time);
      return;
    }
    if (!this.dragActive) {
      // A touch whose start was not seen, or a second report of an end already handled.
      return;
    }
    if (event.state === TouchEventState.Changed) {
      this.moveDrag(event.x, event.y, time);
    } else {
      // Ended, or a failed touch, which arrives without a state.
      this.endDrag(event.x, event.y, time);
    }
  };

  private sample(x: number, y: number): DragSample {
    return { x, y, deltaX: x - this.startX, deltaY: y - this.startY };
  }

  private beginDrag(x: number, y: number, time: number): void {
    this.dragActive = true;
    this.startX = this.lastX = this.recentX = this.anchorX = x;
    this.startY = this.lastY = this.recentY = this.anchorY = y;
    this.lastTime = this.recentTime = this.anchorTime = time;
    this.animate(GlassMotion.press, () => {
      this.setState({ ...this.onDragBegin(this.sample(x, y)), dragging: true });
    });
  }

  private moveDrag(x: number, y: number, time: number): void {
    if (this.lastTime - this.recentTime >= VELOCITY_WINDOW) {
      this.anchorX = this.recentX;
      this.anchorY = this.recentY;
      this.anchorTime = this.recentTime;
      this.recentX = this.lastX;
      this.recentY = this.lastY;
      this.recentTime = this.lastTime;
    }
    this.lastX = x;
    this.lastY = y;
    this.lastTime = time;
    this.onDragMove(this.sample(x, y));
  }

  private endDrag(x: number, y: number, time: number): void {
    this.dragActive = false;
    const elapsed = this.lastTime - this.anchorTime;
    const moving = elapsed > 0 && time - this.lastTime < REST_DURATION;
    const release: DragRelease = {
      ...this.sample(x, y),
      velocityX: moving ? (this.lastX - this.anchorX) / elapsed : 0,
      velocityY: moving ? (this.lastY - this.anchorY) / elapsed : 0,
    };
    this.animate(GlassMotion.settle, () => {
      const resting = this.onDragEnd(release);
      // What the owner does with the release may remove this element.
      if (!this.isDestroyed()) {
        this.setState({ ...resting, dragging: false });
      }
    });
  }
}
