import { CancelablePromise } from 'valdi_core/src/CancelablePromise';
import { setTimeoutInterruptible } from 'valdi_core/src/SetTimeout';

/**
 * What work that goes on after a call returns needs of the component it belongs to: a place to
 * leave what undoes it, and whether the component is still there. Every Valdi `Component` is
 * one; the work is undone through the component's own `registerDisposable`.
 */
export interface GlassOwner {
  registerDisposable(disposable: () => void): boolean;
  isDestroyed(): boolean;
}

/** The timers a task waits on. The default is the runtime's own. */
export interface GlassTimers {
  set(callback: () => void, delayMs: number): number;
  clear(timer: number): void;
}

const RUNTIME_TIMERS: GlassTimers = {
  // The runtime's timer for work that belongs to a tree: it does not run once the tree's
  // context is gone. It is the timer of `Component.setTimeoutDisposable`.
  set: (callback, delayMs) => setTimeoutInterruptible(callback, delayMs),
  clear: timer => clearTimeout(timer),
};

/**
 * Something that happens once, later: handed `done`, it calls it when it has happened and
 * returns the function that calls the wait off. `glassInteraction.whenIdle` is one.
 */
export type GlassWait = (done: () => void) => () => void;

/**
 * One piece of work a component has waiting: a timer, a turn in a queue, a promise.
 *
 * At most one is pending: starting another calls the one before off, so a timer that is
 * started again starts over. It is called off when the component is destroyed, and its work
 * never runs after that. The component keeps one task for each thing it waits for, as a field,
 * and starts it from `onCreate` or later, when the component is in the tree:
 *
 *     private readonly hiding = new GlassTask(this);
 *     ...
 *     this.hiding.after(2600, () => this.setState({ open: false }));
 *
 * Nothing is left to undo in `onDestroy`, and the work needs no check that the component is
 * still there.
 */
export class GlassTask {
  /** Names the wait that is pending. A wait that ends, or is called off, is no longer the one named. */
  private current?: object;
  private callOff?: () => void;
  private bound = false;

  constructor(private readonly owner: GlassOwner, private readonly timers: GlassTimers = RUNTIME_TIMERS) {}

  /** Whether work waits. */
  get pending(): boolean {
    return this.current !== undefined;
  }

  /** Runs `work` in `delayMs` milliseconds, in place of whatever waited. */
  after(delayMs: number, work: () => void): void {
    this.wait(done => {
      const timer = this.timers.set(done, delayMs);
      return () => this.timers.clear(timer);
    }, work);
  }

  /** Runs `work` when `wait` has happened, in place of whatever waited. */
  wait(wait: GlassWait, work: () => void): void {
    this.cancel();
    if (this.owner.isDestroyed()) {
      return;
    }
    if (!this.bound) {
      // Once, however often the task is started: a component keeps what is registered with it
      // until it is destroyed.
      this.bound = this.owner.registerDisposable(this.cancel);
    }
    const token = {};
    this.current = token;
    const callOff = wait(() => {
      if (this.current !== token) {
        // Called off, by the component's end or by the wait started after this one.
        return;
      }
      this.current = undefined;
      this.callOff = undefined;
      if (!this.owner.isDestroyed()) {
        work();
      }
    });
    // A wait that was over at once, or whose work started the next one, has nothing to call off.
    if (this.current === token) {
      this.callOff = callOff;
    }
  }

  /**
   * Hands what `promise` comes to to `onValue`, or to `onError`, in place of whatever waited.
   * Calling the task off cancels the promise, if it can be cancelled, and neither is then called.
   */
  settle<T>(
    promise: CancelablePromise<T>,
    onValue: (value: T) => void,
    onError: (error: unknown) => void,
  ): void {
    let outcome: (() => void) | undefined;
    this.wait(
      done => {
        promise.then(
          value => {
            outcome = () => onValue(value);
            done();
          },
          error => {
            outcome = () => onError(error);
            done();
          },
        );
        return () => promise.cancel?.();
      },
      () => outcome?.(),
    );
  }

  /** Calls off the work that waits. Harmless when none does. */
  cancel = (): void => {
    const callOff = this.callOff;
    this.current = undefined;
    this.callOff = undefined;
    callOff?.();
  };
}
