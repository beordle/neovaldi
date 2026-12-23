import {
  BUILD_STEP_MS,
  GlassHold,
  GlassInteraction,
  GlassInteractionClock,
  GlassScrollActivity,
  INTERACTION_HOLD_LIMIT_MS,
  INTERACTION_QUIET_MS,
} from 'glass_kit/src/GlassInteraction';
import { GlassOwner } from 'glass_kit/src/GlassLifetime';
import 'jasmine/src/jasmine';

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

/** A clock moved by hand: `advance` runs the timers that come due on the way, in order. */
interface ManualClock extends GlassInteractionClock {
  advance: (ms: number) => void;
  pending: () => number;
}

function manualClock(): ManualClock {
  let now = 1000;
  let timers: Array<{ id: number; at: number; callback: () => void }> = [];
  let nextId = 1;
  return {
    now: () => now,
    set: (callback, delayMs) => {
      timers.push({ id: nextId, at: now + delayMs, callback });
      return nextId++;
    },
    clear: timer => {
      timers = timers.filter(entry => entry.id !== timer);
    },
    advance: ms => {
      const end = now + ms;
      for (;;) {
        const due = timers.filter(entry => entry.at <= end).sort((a, b) => a.at - b.at)[0];
        if (due === undefined) {
          break;
        }
        timers = timers.filter(entry => entry !== due);
        now = Math.max(now, due.at);
        due.callback();
      }
      now = end;
    },
    pending: () => timers.length,
  };
}

function setUp(): { clock: ManualClock; interaction: GlassInteraction; built: string[]; build: (name: string) => () => void } {
  const clock = manualClock();
  const built: string[] = [];
  return { clock, interaction: new GlassInteraction(clock), built, build: name => () => built.push(name) };
}

const FINGER = {};

describe('GlassInteraction', () => {
  it('builds at once when the person is doing nothing', () => {
    const { clock, interaction, built, build } = setUp();
    expect(interaction.busy).toBe(false);
    interaction.whenIdle(build('row'));
    expect(built).toEqual(['row']);
    expect(clock.pending()).toBe(0);
  });

  it('builds nothing while a finger is down, and builds once it has lifted and its answer is drawn', () => {
    const { clock, interaction, built, build } = setUp();
    interaction.hold(FINGER);
    interaction.whenIdle(build('row'));
    clock.advance(3000);
    expect(interaction.busy).toBe(true);
    expect(built).toEqual([]);
    interaction.release(FINGER);
    clock.advance(INTERACTION_QUIET_MS - 1);
    expect(built).toEqual([]);
    clock.advance(1);
    expect(built).toEqual(['row']);
  });

  it('builds nothing while a scroll moves', () => {
    const { clock, interaction, built, build } = setUp();
    interaction.moved();
    interaction.whenIdle(build('row'));
    // A scroll that goes on moving, a frame at a time, for a second.
    for (let frame = 0; frame < 60; frame++) {
      clock.advance(16);
      interaction.moved();
    }
    expect(built).toEqual([]);
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['row']);
  });

  it('waits for every finger', () => {
    const { clock, interaction, built, build } = setUp();
    const other = {};
    interaction.hold(FINGER);
    interaction.hold(other);
    interaction.whenIdle(build('row'));
    interaction.release(FINGER);
    clock.advance(1000);
    expect(built).toEqual([]);
    interaction.release(other);
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['row']);
  });

  it('builds what waited one piece a frame, in the order it was asked', () => {
    const { clock, interaction, built, build } = setUp();
    interaction.hold(FINGER);
    ['a', 'b', 'c'].forEach(name => interaction.whenIdle(build(name)));
    interaction.release(FINGER);
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['a']);
    clock.advance(BUILD_STEP_MS);
    expect(built).toEqual(['a', 'b']);
    clock.advance(BUILD_STEP_MS);
    expect(built).toEqual(['a', 'b', 'c']);
    expect(clock.pending()).toBe(0);
  });

  it('stops building when a finger lands, and goes on when it lifts', () => {
    const { clock, interaction, built, build } = setUp();
    ['a', 'b', 'c'].forEach(name => interaction.whenIdle(build(name)));
    expect(built).toEqual(['a']);
    interaction.hold(FINGER);
    clock.advance(2000);
    expect(built).toEqual(['a']);
    interaction.release(FINGER);
    clock.advance(INTERACTION_QUIET_MS + BUILD_STEP_MS);
    expect(built).toEqual(['a', 'b', 'c']);
  });

  it('keeps pieces asked for a step apart a step apart, and builds each as it is asked', () => {
    const { clock, interaction, built, build } = setUp();
    // The rows of a list, each due 20 ms after the one before.
    interaction.whenIdle(build('row1'));
    clock.advance(20);
    interaction.whenIdle(build('row2'));
    clock.advance(20);
    interaction.whenIdle(build('row3'));
    expect(built).toEqual(['row1', 'row2', 'row3']);
  });

  it('does not build a piece that was taken back', () => {
    const { clock, interaction, built, build } = setUp();
    interaction.hold(FINGER);
    const takeBack = interaction.whenIdle(build('row'));
    interaction.whenIdle(build('other'));
    takeBack();
    expect(interaction.waiting).toBe(1);
    interaction.release(FINGER);
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['other']);
    clock.advance(1000);
    expect(clock.pending()).toBe(0);
  });

  it('goes on building after a piece that throws', () => {
    const { clock, interaction, built, build } = setUp();
    interaction.hold(FINGER);
    interaction.whenIdle(() => {
      throw new Error('a row that cannot be built');
    });
    interaction.whenIdle(build('next'));
    interaction.release(FINGER);
    expect(() => clock.advance(INTERACTION_QUIET_MS)).toThrow();
    clock.advance(BUILD_STEP_MS);
    expect(built).toEqual(['next']);
  });

  it('does not wait for good on a finger whose lift is never reported', () => {
    const { clock, interaction, built, build } = setUp();
    interaction.hold(FINGER);
    interaction.whenIdle(build('row'));
    clock.advance(INTERACTION_HOLD_LIMIT_MS - 1);
    expect(built).toEqual([]);
    clock.advance(1);
    expect(built).toEqual(['row']);
    expect(interaction.busy).toBe(false);
  });

  it('leaves no timer running when nothing waits', () => {
    const { clock, interaction } = setUp();
    interaction.hold(FINGER);
    interaction.moved();
    interaction.release(FINGER);
    expect(clock.pending()).toBe(0);
  });
});

describe('GlassScrollActivity', () => {
  it('holds building back from the start of a drag until the scroll has settled, the fling included', () => {
    const { clock, interaction, built, build } = setUp();
    const scroll = new GlassScrollActivity(specOwner(), interaction);
    scroll.onDragStart();
    interaction.whenIdle(build('row'));
    // The finger drags, lifts, and the scroll coasts: nothing says so but the scroll moving.
    clock.advance(400);
    scroll.onScroll();
    clock.advance(1500);
    expect(built).toEqual([]);
    scroll.onScrollEnd();
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['row']);
  });

  it('holds building back for a scroll moved without a drag, by a wheel', () => {
    const { clock, interaction, built, build } = setUp();
    const scroll = new GlassScrollActivity(specOwner(), interaction);
    scroll.onScroll();
    interaction.whenIdle(build('row'));
    clock.advance(INTERACTION_QUIET_MS - 1);
    scroll.onScroll();
    clock.advance(INTERACTION_QUIET_MS - 1);
    expect(built).toEqual([]);
    scroll.onScrollEnd();
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['row']);
  });

  it('lets go when the component its scroll is in is destroyed mid-drag, with nothing for the component to do', () => {
    const { clock, interaction, built, build } = setUp();
    const owner = specOwner();
    const scroll = new GlassScrollActivity(owner, interaction);
    scroll.onDragStart();
    interaction.whenIdle(build('row'));
    owner.destroy();
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['row']);
  });
});

describe('GlassHold', () => {
  it('holds building back while a finger is on its component', () => {
    const { clock, interaction, built, build } = setUp();
    const hold = new GlassHold(specOwner(), undefined, interaction);
    hold.begin();
    interaction.whenIdle(build('page'));
    clock.advance(1000);
    expect(built).toEqual([]);
    hold.end();
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['page']);
  });

  it('lets go when its component is destroyed under the finger', () => {
    const { clock, interaction, built, build } = setUp();
    const owner = specOwner();
    let lost = 0;
    const hold = new GlassHold(owner, () => lost++, interaction);
    hold.begin();
    interaction.whenIdle(build('page'));
    owner.destroy();
    expect(lost).toBe(1);
    clock.advance(INTERACTION_QUIET_MS);
    expect(built).toEqual(['page']);
  });

  it('registers with its component once, however many times a finger lands', () => {
    const { interaction } = setUp();
    const owner = specOwner();
    const hold = new GlassHold(owner, undefined, interaction);
    hold.begin();
    hold.end();
    hold.begin();
    hold.begin();
    expect(owner.registered()).toBe(1);
  });

  it('holds nothing for a component that is destroyed', () => {
    const { interaction } = setUp();
    const owner = specOwner();
    const hold = new GlassHold(owner, undefined, interaction);
    owner.destroy();
    hold.begin();
    expect(interaction.busy).toBe(false);
  });
});
