import { GlassOwner, GlassTimers } from './GlassLifetime';

/**
 * How long after the last thing the person did building may go on, in milliseconds: long enough
 * for the answer to it, the press released or the scroll settled, to be drawn first.
 */
export const INTERACTION_QUIET_MS = 200;
/**
 * The longest a finger is taken to be down, in milliseconds. A touch whose end is never
 * reported, as happens when its element is destroyed under it, must not hold building back for
 * good.
 */
export const INTERACTION_HOLD_LIMIT_MS = 10000;
/** How long after one piece of building the next may run, in milliseconds: a frame apart. */
export const BUILD_STEP_MS = 16;

/** The clock and timers building is paced on. The default is the runtime's own. */
export interface GlassInteractionClock extends GlassTimers {
  now(): number;
}

const RUNTIME_CLOCK: GlassInteractionClock = {
  now: () => Date.now(),
  set: (callback, delayMs) => setTimeout(callback, delayMs),
  clear: timer => clearTimeout(timer),
};

/**
 * Whether the person is doing something, and the building that waits until they are not.
 *
 * Building what nobody has asked to see yet, a page ahead of its first visit or the rows of a
 * list below the fold, takes the thread for a moment. Done while a finger is down or a scroll
 * is moving, that moment is a frame the finger's answer is late by. So whatever takes a touch
 * tells this when the touch lands and lifts, a scroll tells it as it moves, and building is
 * handed to `whenIdle`, which runs it one piece at a time while nothing is going on.
 *
 * The kit's own controls report by themselves: everything pressable, every `DragGesture`, and
 * the scrolls of `GlassPager`. A scroll of the app's own reports through `GlassScrollActivity`.
 *
 * A component does not call `hold` and `release` itself: it keeps a `GlassHold`, which lets go
 * when the component is destroyed. Nor does it keep what `whenIdle` returns: it hands
 * `whenIdle` to a `GlassTask`, which takes the work back when the component is destroyed.
 */
export class GlassInteraction {
  /** What a finger is on, with when it landed. */
  private readonly holds = new Map<object, number>();
  private lastActivity = -Infinity;
  private lastBuild = -Infinity;
  private readonly queue: Array<() => void> = [];
  private timer?: number;

  constructor(private readonly clock: GlassInteractionClock = RUNTIME_CLOCK) {}

  /** A finger landed on `source`, or a drag of `source` began. */
  hold(source: object): void {
    this.holds.set(source, this.clock.now());
  }

  /** The finger on `source` lifted, or `source` came to rest. Harmless when `source` was not held. */
  release(source: object): void {
    if (this.holds.delete(source)) {
      this.lastActivity = this.clock.now();
      // The wait was for the hold's limit; it is now for the quiet after the release.
      this.rearm();
    }
  }

  /** Something moved under the person's hand: a scroll scrolled. */
  moved(): void {
    this.lastActivity = this.clock.now();
  }

  /** Whether a finger is down, a scroll is moving, or either was a moment ago. */
  get busy(): boolean {
    return this.busyFor(this.clock.now()) > 0;
  }

  /** How many pieces of building wait. */
  get waiting(): number {
    return this.queue.length;
  }

  /**
   * Runs `work` when the person is doing nothing: at once if that is now and nothing else
   * waits, otherwise in its turn, one piece a frame. Returns the function that takes `work`
   * back out, which does nothing once it has run. A `GlassWait`: a component hands it to a
   * task, `task.wait(glassInteraction.whenIdle, work)`.
   */
  whenIdle = (work: () => void): (() => void) => {
    this.queue.push(work);
    if (this.timer === undefined) {
      this.pump();
    }
    return () => {
      const index = this.queue.indexOf(work);
      if (index >= 0) {
        this.queue.splice(index, 1);
      }
    };
  };

  /** How long from `now` the person is taken to be busy if nothing more happens; 0 or less when idle. */
  private busyFor(now: number): number {
    let wait = this.lastActivity + INTERACTION_QUIET_MS - now;
    this.holds.forEach((since, source) => {
      const left = since + INTERACTION_HOLD_LIMIT_MS - now;
      if (left <= 0) {
        this.holds.delete(source);
      } else {
        wait = Math.max(wait, left);
      }
    });
    return wait;
  }

  private rearm(): void {
    if (this.timer !== undefined) {
      this.clock.clear(this.timer);
      this.timer = undefined;
      this.pump();
    }
  }

  private pump = (): void => {
    this.timer = undefined;
    if (this.queue.length === 0) {
      return;
    }
    const now = this.clock.now();
    const wait = Math.max(this.busyFor(now), this.lastBuild + BUILD_STEP_MS - now);
    if (wait > 0) {
      this.timer = this.clock.set(this.pump, wait);
      return;
    }
    const work = this.queue.shift()!;
    this.lastBuild = now;
    try {
      work();
    } finally {
      if (this.queue.length > 0 && this.timer === undefined) {
        this.timer = this.clock.set(this.pump, BUILD_STEP_MS);
      }
    }
  };
}

/** What the person is doing in this app: one, since there is one person. */
export const glassInteraction = new GlassInteraction();

/**
 * A component's say that a finger is on it, or that something of it is moving under the
 * person's hand. It lets go by itself when the component is destroyed: an element destroyed
 * under the finger is never told that the finger lifted. The component keeps one as a field.
 */
export class GlassHold {
  private bound = false;

  /** `onLost` is called when the component is destroyed, for what else the component took with the hold. */
  constructor(
    private readonly owner: GlassOwner,
    private readonly onLost?: () => void,
    private readonly interaction: GlassInteraction = glassInteraction,
  ) {}

  /** The finger landed, or landed again. */
  begin(): void {
    if (this.owner.isDestroyed()) {
      return;
    }
    if (!this.bound) {
      this.bound = this.owner.registerDisposable(this.lose);
    }
    this.interaction.hold(this);
  }

  /** The finger lifted, or what moved came to rest. Harmless when nothing was held. */
  end(): void {
    this.interaction.release(this);
  }

  private lose = (): void => {
    this.interaction.release(this);
    this.onLost?.();
  };
}

/**
 * What a scroll tells `GlassInteraction`. The owner of a `<scroll>` keeps one and calls it from
 * the scroll's handlers:
 *
 *     private readonly activity = new GlassScrollActivity(this);
 *     ...
 *     <scroll onDragStart={this.activity.onDragStart} onScroll={this.onScroll} onScrollEnd={this.onScrollEnd} />
 *
 * with `this.activity.onScroll()` in its `onScroll`, if it has one, and
 * `this.activity.onScrollEnd()` in its `onScrollEnd`. A drag holds building back until the
 * scroll has settled, the fling included; `onScroll` covers a scroll moved without a drag, by a
 * wheel or by the app. A scroll destroyed while it is dragged lets go with its owner.
 */
export class GlassScrollActivity {
  private readonly hold: GlassHold;

  constructor(owner: GlassOwner, private readonly interaction: GlassInteraction = glassInteraction) {
    this.hold = new GlassHold(owner, undefined, interaction);
  }

  /** The scroll's `onDragStart`. */
  onDragStart = (): void => this.hold.begin();
  /** Called from the scroll's `onScroll`. */
  onScroll = (): void => this.interaction.moved();
  /** The scroll's `onScrollEnd`, or called from it. */
  onScrollEnd = (): void => {
    this.interaction.moved();
    this.hold.end();
  };
}
