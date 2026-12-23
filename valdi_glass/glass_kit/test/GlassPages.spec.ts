import {
  GlassPagePrebuild,
  GlassPagePresence,
  PAGE_PREBUILD_INTERVAL_MS,
  nextPageToBuild,
  pagesBuiltWith,
} from 'glass_kit/src/GlassPages';
import { GlassOwner, GlassTimers } from 'glass_kit/src/GlassLifetime';
import { GlassPresenceProvider, GlassPresenceStore, GlassStore, GlassStoreReader } from 'glass_kit/src/GlassStore';
import 'jasmine/src/jasmine';
import { Component } from 'valdi_core/src/Component';

const PAGES: readonly string[] = ['a', 'b', 'c', 'd'];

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

/** What a pager keeps: the pages built, which one shows, and the pre-build over them. */
interface Pager {
  built: () => readonly string[];
  show: (page: string) => void;
  presence: GlassPagePresence;
  prebuild: GlassPagePrebuild;
  /** The pager component the pre-build belongs to. */
  owner: SpecOwner;
  timers: ManualTimers;
  settings: { intervalMs: number | undefined; order?: readonly string[] };
  /** The person at the screen: building waits while `busy`, and `rests` ends that. */
  person: { busy: boolean; rests: () => void };
  /** How many pages were built ahead, which leaves out the ones built by being shown. */
  builtAhead: () => number;
}

function pager(active: string, order?: readonly string[]): Pager {
  let built: readonly string[] = [active];
  const timers = manualTimers();
  const settings: Pager['settings'] = { intervalMs: PAGE_PREBUILD_INTERVAL_MS, order };
  const presence = new GlassPagePresence(active);
  let builtAhead = 0;
  let turnsWaiting: Array<() => void> = [];
  const person = {
    busy: false,
    rests: () => {
      person.busy = false;
      const turns = turnsWaiting;
      turnsWaiting = [];
      turns.forEach(turn => turn());
    },
  };
  const owner = specOwner();
  const prebuild = new GlassPagePrebuild({
    owner,
    next: () => nextPageToBuild(PAGES, built, settings.order),
    build: page => {
      built = pagesBuiltWith(built, page);
      builtAhead++;
    },
    intervalMs: () => settings.intervalMs,
    timers,
    whenIdle: work => {
      if (!person.busy) {
        work();
        return () => {};
      }
      turnsWaiting.push(work);
      return () => {
        turnsWaiting = turnsWaiting.filter(turn => turn !== work);
      };
    },
  });
  return {
    built: () => built,
    show: page => {
      presence.show(page);
      built = pagesBuiltWith(built, page);
      prebuild.schedule();
    },
    presence,
    prebuild,
    owner,
    timers,
    settings,
    person,
    builtAhead: () => builtAhead,
  };
}

/** How many times a control reading `store` inside a page with `presence` was asked to render again. */
function rendersOf(store: GlassStore<number>, presence: GlassPresenceStore): () => number {
  const valueKey = { keyName: 'Value' };
  const provided = new Map<unknown, unknown>([
    [valueKey, store],
    [GlassPresenceProvider.getProviderKey(), presence],
  ]);
  let renders = 0;
  const owner = {
    $getProviderSource: () => ({
      hasValue: (key: unknown) => provided.has(key),
      getValue: (key: unknown) => provided.get(key),
    }),
    registerDisposable: () => true,
    isDestroyed: () => false,
    scheduleRender: () => {
      renders++;
    },
  } as unknown as Component;
  new GlassStoreReader<number>(owner, { getProviderKey: () => valueKey }).read();
  return () => renders;
}

describe('pagesBuiltWith', () => {
  it('adds a page that is not built', () => {
    expect(pagesBuiltWith(['a'], 'c')).toEqual(['a', 'c']);
  });

  it('is the same array when the page is built, so nothing is rendered for it', () => {
    const built = ['a', 'c'];
    expect(pagesBuiltWith(built, 'c')).toBe(built);
  });
});

describe('nextPageToBuild', () => {
  it('is the first page not built, in the order of the pages', () => {
    expect(nextPageToBuild(PAGES, ['c'])).toBe('a');
    expect(nextPageToBuild(PAGES, ['a', 'b'])).toBe('c');
  });

  it('follows the order given, and leaves out the pages it leaves out', () => {
    expect(nextPageToBuild(PAGES, ['a'], ['d', 'b'])).toBe('d');
    expect(nextPageToBuild(PAGES, ['a', 'd', 'b'], ['d', 'b'])).toBeUndefined();
  });

  it('passes over a name that is not a page', () => {
    expect(nextPageToBuild(PAGES, ['a'], ['x', 'c'])).toBe('c');
  });

  it('is undefined once every page is built', () => {
    expect(nextPageToBuild(PAGES, ['d', 'c', 'b', 'a'])).toBeUndefined();
  });
});

describe('GlassPagePresence', () => {
  it('has the active page present and the others away', () => {
    const presence = new GlassPagePresence('b');
    expect(PAGES.map(page => presence.of(page).current)).toEqual([false, true, false, false]);
  });

  it('keeps one store per page', () => {
    const presence = new GlassPagePresence('a');
    expect(presence.of('c')).toBe(presence.of('c'));
  });

  it('moves presence from the page left to the page shown', () => {
    const presence = new GlassPagePresence('a');
    PAGES.forEach(page => presence.of(page));
    presence.show('c');
    expect(presence.current).toBe('c');
    expect(PAGES.map(page => presence.of(page).current)).toEqual([false, false, true, false]);
    presence.show('a');
    expect(PAGES.map(page => presence.of(page).current)).toEqual([true, false, false, false]);
  });

  it('tells nobody when the page shown is shown again', () => {
    const presence = new GlassPagePresence('a');
    let told = 0;
    presence.of('a').subscribe(() => told++);
    presence.show('a');
    expect(told).toBe(0);
  });

  it('has a page first asked for after a change in the state of that change', () => {
    const presence = new GlassPagePresence('a');
    presence.show('d');
    expect(presence.of('d').current).toBe(true);
    expect(presence.of('a').current).toBe(false);
  });

  it('takes the page left away before the page shown is back', () => {
    const presence = new GlassPagePresence('a');
    const order: string[] = [];
    presence.of('a').subscribe(() => order.push(`a ${presence.of('a').current}`));
    presence.of('b').subscribe(() => order.push(`b ${presence.of('b').current}`));
    presence.show('b');
    expect(order).toEqual(['a false', 'b true']);
  });
});

describe('a page that is away', () => {
  it('is not rendered for a store that changes, and is rendered once when it is back', () => {
    const presence = new GlassPagePresence('a');
    const store = new GlassStore(1);
    const shown = rendersOf(store, presence.of('a'));
    const away = rendersOf(store, presence.of('b'));
    store.set(2);
    store.set(3);
    expect(shown()).toBe(2);
    expect(away()).toBe(0);
    presence.show('b');
    expect(away()).toBe(1);
    expect(shown()).toBe(2);
    // Now the first page is the one away.
    store.set(4);
    expect(away()).toBe(2);
    expect(shown()).toBe(2);
    presence.show('a');
    expect(shown()).toBe(3);
  });

  it('is not rendered when it comes back to stores that did not change', () => {
    const presence = new GlassPagePresence('a');
    const away = rendersOf(new GlassStore(1), presence.of('b'));
    presence.show('b');
    presence.show('a');
    presence.show('b');
    expect(away()).toBe(0);
  });
});

describe('GlassPagePrebuild', () => {
  it('builds the pages not built one per wait, in order, 400 ms apart', () => {
    const { built, prebuild, timers } = pager('a');
    prebuild.schedule();
    expect(built()).toEqual(['a']);
    expect(timers.waits()).toEqual([400]);
    timers.fire();
    expect(built()).toEqual(['a', 'b']);
    expect(timers.waits()).toEqual([400]);
    timers.fire();
    timers.fire();
    expect(built()).toEqual(['a', 'b', 'c', 'd']);
  });

  it('leaves nothing running after the last page', () => {
    const { prebuild, timers } = pager('a');
    prebuild.schedule();
    timers.fire();
    timers.fire();
    timers.fire();
    expect(timers.waits()).toEqual([]);
    expect(prebuild.waiting).toBe(false);
    // Asked again, as a pager asks whenever it is given its view model, it still starts nothing.
    prebuild.schedule();
    expect(timers.waits()).toEqual([]);
  });

  it('has one wait pending however often it is asked', () => {
    const { prebuild, timers } = pager('a');
    prebuild.schedule();
    prebuild.schedule();
    prebuild.schedule();
    expect(timers.waits()).toEqual([400]);
  });

  it('gives the turn of a page shown in the meantime to the page after it', () => {
    const { built, show, prebuild, timers } = pager('a');
    prebuild.schedule();
    show('b');
    expect(built()).toEqual(['a', 'b']);
    expect(timers.waits()).toEqual([400]);
    timers.fire();
    expect(built()).toEqual(['a', 'b', 'c']);
  });

  it('ends on the turn that finds every page shown already', () => {
    const { built, show, prebuild, timers } = pager('a');
    prebuild.schedule();
    show('b');
    show('c');
    show('d');
    timers.fire();
    expect(built()).toEqual(['a', 'b', 'c', 'd']);
    expect(timers.waits()).toEqual([]);
  });

  it('builds in the order given and stops at its end', () => {
    const { built, prebuild, timers } = pager('a', ['d', 'b']);
    prebuild.schedule();
    timers.fire();
    expect(built()).toEqual(['a', 'd']);
    timers.fire();
    expect(built()).toEqual(['a', 'd', 'b']);
    expect(timers.waits()).toEqual([]);
  });

  it('waits as long as it is told at the time', () => {
    const { prebuild, timers, settings } = pager('a');
    settings.intervalMs = 50;
    prebuild.schedule();
    expect(timers.waits()).toEqual([50]);
  });

  it('builds nothing ahead while it is off, and a page is then built when it is shown', () => {
    const { built, show, prebuild, timers, settings } = pager('a');
    settings.intervalMs = undefined;
    prebuild.schedule();
    expect(timers.waits()).toEqual([]);
    show('c');
    expect(built()).toEqual(['a', 'c']);
    expect(timers.waits()).toEqual([]);
  });

  it('drops the pending wait when it is turned off, and starts again when turned on', () => {
    const { built, prebuild, timers, settings } = pager('a');
    prebuild.schedule();
    settings.intervalMs = undefined;
    prebuild.schedule();
    expect(timers.waits()).toEqual([]);
    settings.intervalMs = 400;
    prebuild.schedule();
    timers.fire();
    expect(built()).toEqual(['a', 'b']);
  });

  it('drops the pending wait when stopped', () => {
    const { built, prebuild, timers } = pager('a');
    prebuild.schedule();
    prebuild.stop();
    expect(timers.waits()).toEqual([]);
    expect(prebuild.waiting).toBe(false);
    expect(built()).toEqual(['a']);
  });

  it('drops the pending wait when its pager is destroyed, with nothing for the pager to do', () => {
    const { built, prebuild, owner, timers } = pager('a');
    prebuild.schedule();
    owner.destroy();
    expect(timers.waits()).toEqual([]);
    expect(prebuild.waiting).toBe(false);
    expect(built()).toEqual(['a']);
  });

  it('starts nothing for a pager that is destroyed', () => {
    const { prebuild, owner, timers } = pager('a');
    owner.destroy();
    prebuild.schedule();
    expect(timers.waits()).toEqual([]);
    expect(prebuild.waiting).toBe(false);
  });

  it('registers with its pager once, however many pages it builds', () => {
    const { prebuild, owner, timers } = pager('a');
    prebuild.schedule();
    timers.fire();
    timers.fire();
    timers.fire();
    expect(owner.registered()).toBe(1);
  });

  it('does not build a page whose turn comes while the person is touching or scrolling', () => {
    const { built, prebuild, timers, person } = pager('a');
    prebuild.schedule();
    person.busy = true;
    timers.fire();
    expect(built()).toEqual(['a']);
    // The turn waits for the person, and no other wait is started beside it.
    expect(prebuild.waiting).toBe(true);
    prebuild.schedule();
    expect(timers.waits()).toEqual([]);
    person.rests();
    expect(built()).toEqual(['a', 'b']);
    expect(timers.waits()).toEqual([400]);
  });

  it('gives a turn that waited to the page after one shown in the meantime', () => {
    const { built, show, prebuild, timers, person } = pager('a');
    prebuild.schedule();
    person.busy = true;
    timers.fire();
    show('b');
    person.rests();
    expect(built()).toEqual(['a', 'b', 'c']);
  });

  it('drops the turn that waits for the person when stopped', () => {
    const { built, prebuild, timers, person } = pager('a');
    prebuild.schedule();
    person.busy = true;
    timers.fire();
    prebuild.stop();
    expect(prebuild.waiting).toBe(false);
    person.rests();
    expect(built()).toEqual(['a']);
  });
});

describe('a pager that is destroyed and made again, as when a window goes from compact to wide and back', () => {
  it('builds nothing more in the pager that is gone, and builds each page once in the new one', () => {
    // Compact: the pager shows the first page and has built one more ahead.
    const compact = pager('a');
    compact.prebuild.schedule();
    compact.timers.fire();
    expect(compact.built()).toEqual(['a', 'b']);

    // Wide: the pager is destroyed, with a wait pending.
    expect(compact.timers.waits()).toEqual([400]);
    compact.owner.destroy();
    expect(compact.timers.waits()).toEqual([]);
    expect(compact.builtAhead()).toBe(1);

    // Compact again: a new pager, on the page the app was left on. Nothing of the old one is
    // kept, so each page is built again, once.
    const again = pager('c');
    again.prebuild.schedule();
    expect(again.built()).toEqual(['c']);
    again.timers.fire();
    again.timers.fire();
    again.timers.fire();
    expect(again.built()).toEqual(['c', 'a', 'b', 'd']);
    expect(again.builtAhead()).toBe(3);
    expect(again.timers.waits()).toEqual([]);
    expect(compact.builtAhead()).toBe(1);
  });

  it('builds nothing in the pager that is gone when it was destroyed with a turn waiting for the person', () => {
    const compact = pager('a');
    compact.prebuild.schedule();
    compact.person.busy = true;
    compact.timers.fire();
    compact.owner.destroy();
    compact.person.rests();
    expect(compact.builtAhead()).toBe(0);
  });
});
