import { GlassOwner, GlassTask, GlassTimers, GlassWait } from 'glass_kit/src/GlassLifetime';
import 'jasmine/src/jasmine';
import { CancelablePromise } from 'valdi_core/src/CancelablePromise';

/** A component as far as its lifetime goes: what was registered with it is undone when it is destroyed. */
interface SpecOwner extends GlassOwner {
  destroy: () => void;
  /** How many things are registered to be undone. */
  registered: () => number;
}

function specOwner(): SpecOwner {
  let destroyed = false;
  let disposables: Array<() => void> = [];
  return {
    isDestroyed: () => destroyed,
    registerDisposable: disposable => {
      disposables.push(disposable);
      return true;
    },
    destroy: () => {
      // As the renderer does it: the component counts as destroyed first, then what it registered is undone.
      destroyed = true;
      const undo = disposables;
      disposables = [];
      undo.forEach(disposable => disposable());
    },
    registered: () => disposables.length,
  };
}

/** Timers run by hand: `waits` are the delays asked for and not yet over, `fire` ends the oldest. */
interface ManualTimers extends GlassTimers {
  waits: () => number[];
  fire: () => void;
}

function manualTimers(): ManualTimers {
  let pending: Array<{ id: number; callback: () => void; delayMs: number }> = [];
  let nextId = 1;
  return {
    set: (callback, delayMs) => {
      pending.push({ id: nextId, callback, delayMs });
      return nextId++;
    },
    clear: timer => {
      pending = pending.filter(wait => wait.id !== timer);
    },
    waits: () => pending.map(wait => wait.delayMs),
    fire: () => pending.shift()!.callback(),
  };
}

/** A wait ended by hand, as a turn in a queue is: `happen` ends every wait started and not called off. */
function manualWait(): { wait: GlassWait; happen: () => void; waiting: () => number; calledOff: () => number } {
  let waiting: Array<() => void> = [];
  let calledOff = 0;
  return {
    wait: done => {
      waiting.push(done);
      return () => {
        calledOff++;
        waiting = waiting.filter(entry => entry !== done);
      };
    },
    happen: () => {
      const due = waiting;
      waiting = [];
      due.forEach(done => done());
    },
    waiting: () => waiting.length,
    calledOff: () => calledOff,
  };
}

/** A promise settled by hand, which says whether it was cancelled. */
function manualPromise<T>(): { promise: CancelablePromise<T>; resolve: (value: T) => void; reject: (error: unknown) => void; cancelled: () => boolean } {
  let resolve!: (value: T) => void;
  let reject!: (error: unknown) => void;
  const inner = new Promise<T>((onValue, onError) => {
    resolve = onValue;
    reject = onError;
  });
  let cancelled = false;
  const promise: CancelablePromise<T> = {
    then: (onValue, onError) => inner.then(onValue, onError),
    cancel: () => {
      cancelled = true;
    },
  };
  return { promise, resolve, reject, cancelled: () => cancelled };
}

function setUp(): { owner: SpecOwner; timers: ManualTimers; task: GlassTask; ran: string[]; run: (name: string) => () => void } {
  const owner = specOwner();
  const timers = manualTimers();
  const ran: string[] = [];
  return { owner, timers, task: new GlassTask(owner, timers), ran, run: name => () => ran.push(name) };
}

describe('GlassTask', () => {
  it('runs its work once, when the time has passed', () => {
    const { timers, task, ran, run } = setUp();
    task.after(300, run('hide'));
    expect(timers.waits()).toEqual([300]);
    expect(task.pending).toBe(true);
    expect(ran).toEqual([]);
    timers.fire();
    expect(ran).toEqual(['hide']);
    expect(task.pending).toBe(false);
    expect(timers.waits()).toEqual([]);
  });

  it('starts over when it is started again: one wait is pending and only the last work runs', () => {
    const { timers, task, ran, run } = setUp();
    task.after(300, run('first'));
    task.after(500, run('second'));
    expect(timers.waits()).toEqual([500]);
    timers.fire();
    expect(ran).toEqual(['second']);
  });

  it('runs nothing once it is called off', () => {
    const { timers, task, ran, run } = setUp();
    task.after(300, run('hide'));
    task.cancel();
    expect(timers.waits()).toEqual([]);
    expect(task.pending).toBe(false);
    expect(ran).toEqual([]);
    // Called off again, or with nothing waiting, it does nothing.
    expect(() => task.cancel()).not.toThrow();
  });

  it('is called off when its component is destroyed, with nothing for the component to do', () => {
    const { owner, timers, task, ran, run } = setUp();
    task.after(300, run('hide'));
    owner.destroy();
    expect(timers.waits()).toEqual([]);
    expect(task.pending).toBe(false);
    expect(ran).toEqual([]);
  });

  it('does not run its work after its component is destroyed, even if what it waited on happens anyway', () => {
    const owner = specOwner();
    const ran: string[] = [];
    // A wait that cannot be called off: it happens whatever its cancel was told.
    let happen = (): void => {};
    const stubborn: GlassWait = done => {
      happen = done;
      return () => {};
    };
    const task = new GlassTask(owner);
    task.wait(stubborn, () => ran.push('late'));
    owner.destroy();
    happen();
    expect(ran).toEqual([]);
  });

  it('does not run the work of a wait that was replaced, even if that wait happens anyway', () => {
    const owner = specOwner();
    const ran: string[] = [];
    const happenings: Array<() => void> = [];
    const stubborn: GlassWait = done => {
      happenings.push(done);
      return () => {};
    };
    const task = new GlassTask(owner);
    task.wait(stubborn, () => ran.push('first'));
    task.wait(stubborn, () => ran.push('second'));
    happenings[0]();
    expect(ran).toEqual([]);
    expect(task.pending).toBe(true);
    happenings[1]();
    expect(ran).toEqual(['second']);
  });

  it('starts nothing for a component that is destroyed', () => {
    const { owner, timers, task, ran, run } = setUp();
    owner.destroy();
    task.after(300, run('hide'));
    expect(timers.waits()).toEqual([]);
    expect(task.pending).toBe(false);
    expect(owner.registered()).toBe(0);
    expect(ran).toEqual([]);
  });

  it('registers with its component once, however often it is started', () => {
    const { owner, timers, task, run } = setUp();
    for (let round = 0; round < 50; round++) {
      task.after(300, run('pulse'));
      timers.fire();
    }
    expect(owner.registered()).toBe(1);
  });

  it('runs work at once when what it waits on has happened already', () => {
    const { task, ran, run } = setUp();
    task.wait(done => {
      done();
      return () => fail('nothing is left to call off');
    }, run('build'));
    expect(ran).toEqual(['build']);
    expect(task.pending).toBe(false);
    task.cancel();
  });

  it('goes from one wait to the next in the same task: a time, then a turn', () => {
    const { owner, timers, task, ran, run } = setUp();
    const turn = manualWait();
    task.after(300, () => task.wait(turn.wait, run('build')));
    timers.fire();
    expect(task.pending).toBe(true);
    expect(turn.waiting()).toBe(1);
    turn.happen();
    expect(ran).toEqual(['build']);
    expect(task.pending).toBe(false);
    expect(owner.registered()).toBe(1);
  });

  it('gives a turn back when its component is destroyed while it waits for it', () => {
    const { owner, timers, task, ran, run } = setUp();
    const turn = manualWait();
    task.after(300, () => task.wait(turn.wait, run('build')));
    timers.fire();
    owner.destroy();
    expect(turn.calledOff()).toBe(1);
    expect(turn.waiting()).toBe(0);
    turn.happen();
    expect(ran).toEqual([]);
  });

  it('may start itself again from its own work', () => {
    const { timers, task, ran } = setUp();
    const tick = (): void => {
      ran.push('tick');
      if (ran.length < 3) {
        task.after(100, tick);
      }
    };
    task.after(100, tick);
    timers.fire();
    timers.fire();
    expect(task.pending).toBe(true);
    timers.fire();
    expect(ran).toEqual(['tick', 'tick', 'tick']);
    expect(task.pending).toBe(false);
  });
});

describe('a promise a GlassTask waits for', () => {
  it('hands its value to the component', async () => {
    const { task } = setUp();
    const { promise, resolve } = manualPromise<number>();
    const got: unknown[] = [];
    task.settle(promise, value => got.push(value), error => got.push(error));
    expect(task.pending).toBe(true);
    resolve(7);
    await promise;
    expect(got).toEqual([7]);
    expect(task.pending).toBe(false);
  });

  it('hands its failure to the component', async () => {
    const { task } = setUp();
    const { promise, reject } = manualPromise<number>();
    const got: unknown[] = [];
    task.settle(promise, value => got.push(value), error => got.push(error));
    reject('offline');
    await promise.then(undefined, () => undefined);
    expect(got).toEqual(['offline']);
  });

  it('is cancelled when the component is destroyed, and hands over nothing when it settles anyway', async () => {
    const { owner, task } = setUp();
    const { promise, resolve, cancelled } = manualPromise<number>();
    const got: unknown[] = [];
    task.settle(promise, value => got.push(value), error => got.push(error));
    owner.destroy();
    expect(cancelled()).toBe(true);
    resolve(7);
    await promise;
    expect(got).toEqual([]);
  });

  it('is cancelled when another is waited for in its place', async () => {
    const { task } = setUp();
    const first = manualPromise<string>();
    const second = manualPromise<string>();
    const got: string[] = [];
    task.settle(first.promise, value => got.push(value), () => got.push('failed'));
    task.settle(second.promise, value => got.push(value), () => got.push('failed'));
    expect(first.cancelled()).toBe(true);
    first.resolve('stale');
    second.resolve('fresh');
    await second.promise;
    expect(got).toEqual(['fresh']);
  });
});
