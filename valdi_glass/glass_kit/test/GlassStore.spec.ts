import { GlassPresenceProvider, GlassPresenceStore, GlassStore, GlassStoreReader, watchPartAway } from 'glass_kit/src/GlassStore';
import { GlassOwner } from 'glass_kit/src/GlassLifetime';
import { GlassPagePresence } from 'glass_kit/src/GlassPages';
import 'jasmine/src/jasmine';
import { Component } from 'valdi_core/src/Component';

const VALUE_KEY = { keyName: 'Value' };
const VALUE_PROVIDER = { getProviderKey: () => VALUE_KEY };

interface Control {
  reader: GlassStoreReader<number>;
  /** How many times the reader asked for the control to be rendered again. */
  renders: () => number;
  destroy: () => void;
  /** How many things the control has registered to be undone when it is destroyed. */
  registered: () => number;
}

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

interface ControlOptions {
  presence?: GlassPresenceStore;
  /** What rendering the control does besides showing the value. */
  onRender?: () => void;
  /** Leaves the reader unasked. */
  unread?: boolean;
}

/** A control inside a provider of `store`, and of `presence` if given, with a reader that has read once. */
function control(store: GlassStore<number>, { presence, onRender, unread }: ControlOptions = {}): Control {
  const provided = new Map<unknown, unknown>([[VALUE_KEY, store]]);
  if (presence !== undefined) {
    provided.set(GlassPresenceProvider.getProviderKey(), presence);
  }
  let renders = 0;
  const lifetime = specOwner();
  // A reader needs three things of its control: the providers around it, a place for its
  // subscriptions, and a way to ask for a render.
  const owner = {
    $getProviderSource: () => ({
      hasValue: (key: unknown) => provided.has(key),
      getValue: (key: unknown) => provided.get(key),
    }),
    ...lifetime,
    scheduleRender: () => {
      if (lifetime.isDestroyed()) {
        // What Valdi's renderer does when a destroyed component asks to be rendered.
        throw new Error('Resolved destroyed Component');
      }
      renders++;
      onRender?.();
    },
  } as unknown as Component;
  const reader = new GlassStoreReader<number>(owner, VALUE_PROVIDER);
  if (!unread) {
    reader.read();
  }
  return { reader, renders: () => renders, destroy: lifetime.destroy, registered: lifetime.registered };
}

describe('GlassStoreReader', () => {
  it('renders its control again when the store changes', () => {
    const store = new GlassStore(1);
    const { reader, renders } = control(store);
    store.set(2);
    expect(renders()).toBe(1);
    expect(reader.read()).toBe(2);
  });

  it('renders at once inside a part that is on screen', () => {
    const store = new GlassStore(1);
    const { renders } = control(store, { presence: new GlassPresenceStore(true) });
    store.set(2);
    expect(renders()).toBe(1);
  });

  it('waits while its part is away, and renders once when the part is back', () => {
    const store = new GlassStore(1);
    const presence = new GlassPresenceStore(false);
    const { reader, renders } = control(store, { presence });
    store.set(2);
    store.set(3);
    expect(renders()).toBe(0);
    presence.set(true);
    expect(renders()).toBe(1);
    expect(reader.read()).toBe(3);
  });

  it('does not render a part that comes back to a store that did not change', () => {
    const store = new GlassStore(1);
    const presence = new GlassPresenceStore(true);
    const { renders } = control(store, { presence });
    presence.set(false);
    presence.set(true);
    expect(renders()).toBe(0);
  });
});

describe('a control that is destroyed', () => {
  it('is no longer subscribed to its store, nor to the presence of its part', () => {
    const store = new GlassStore(1);
    const presence = new GlassPresenceStore(false);
    const { renders, destroy, registered } = control(store, { presence });
    expect(registered()).toBe(2);
    store.set(2);
    destroy();
    // Rendering a destroyed component throws, so neither change may reach the reader.
    expect(() => store.set(3)).not.toThrow();
    expect(() => presence.set(true)).not.toThrow();
    expect(renders()).toBe(0);
  });

  it('is not told of the change during which it was destroyed, and the readers after it still are', () => {
    const store = new GlassStore(1);
    // A parent whose render, with the new value, no longer has the child in it.
    let child: Control | undefined;
    const parent = control(store, { onRender: () => child?.destroy() });
    child = control(store);
    const sibling = control(store);
    expect(() => store.set(2)).not.toThrow();
    expect(parent.renders()).toBe(1);
    expect(child.renders()).toBe(0);
    expect(sibling.renders()).toBe(1);
  });

  it('subscribes to nothing when its reader is first asked after it is gone', () => {
    const store = new GlassStore(1);
    const { reader, destroy, registered } = control(store, { unread: true });
    destroy();
    expect(reader.read()).toBeUndefined();
    expect(reader.store).toBeUndefined();
    expect(registered()).toBe(0);
    expect(() => store.set(2)).not.toThrow();
  });
});

describe('GlassStore', () => {
  it('does not call a listener again once its subscription is ended', () => {
    const store = new GlassStore(1);
    let told = 0;
    const end = store.subscribe(() => told++);
    store.set(2);
    end();
    store.set(3);
    expect(told).toBe(1);
  });

  it('does not call a listener whose subscription an earlier listener ended in the same change', () => {
    const store = new GlassStore(1);
    const told: string[] = [];
    let endSecond = (): void => {};
    store.subscribe(() => {
      told.push('first');
      endSecond();
    });
    endSecond = store.subscribe(() => told.push('second'));
    store.subscribe(() => told.push('third'));
    store.set(2);
    expect(told).toEqual(['first', 'third']);
  });

  it('tells nobody when it is set to the value it has', () => {
    const store = new GlassStore(1);
    let told = 0;
    store.subscribe(() => told++);
    store.set(1);
    expect(told).toBe(0);
  });
});

describe('watchPartAway', () => {
  /** A component inside a part with `presence`, if given, and what it registered to be undone when destroyed. */
  function component(presence?: GlassPresenceStore): { owner: Component; destroy: () => void } {
    const disposables: Array<() => void> = [];
    const owner = {
      $getProviderSource: () => ({
        hasValue: (key: unknown) => presence !== undefined && key === GlassPresenceProvider.getProviderKey(),
        getValue: () => presence,
      }),
      registerDisposable: (disposable: () => void) => {
        disposables.push(disposable);
        return true;
      },
    } as unknown as Component;
    return { owner, destroy: () => disposables.forEach(disposable => disposable()) };
  }

  it('tells a field each time its page goes away, and not when the page comes back', () => {
    const pages = new GlassPagePresence('form');
    const { owner } = component(pages.of('form'));
    pages.of('other');
    let ended = 0;
    watchPartAway(owner, () => ended++);
    expect(ended).toBe(0);
    pages.show('other');
    expect(ended).toBe(1);
    pages.show('form');
    expect(ended).toBe(1);
    pages.show('other');
    expect(ended).toBe(2);
  });

  it('tells nothing to a field on another page', () => {
    const pages = new GlassPagePresence('form');
    pages.of('form');
    const { owner } = component(pages.of('other'));
    let ended = 0;
    watchPartAway(owner, () => ended++);
    pages.show('other');
    expect(ended).toBe(0);
  });

  it('tells nothing once the field is destroyed', () => {
    const presence = new GlassPresenceStore(true);
    const { owner, destroy } = component(presence);
    let ended = 0;
    watchPartAway(owner, () => ended++);
    destroy();
    presence.set(false);
    expect(ended).toBe(0);
  });

  it('does nothing for a field with no presence around it', () => {
    const { owner } = component();
    expect(() => watchPartAway(owner, () => fail('a part with no presence is always on screen'))).not.toThrow();
  });
});
