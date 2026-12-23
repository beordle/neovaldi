import { GlassPresenceProvider, GlassPresenceStore, GlassStore, GlassStoreReader, watchPartAway } from 'glass_kit/src/GlassStore';
import { GlassPagePresence } from 'glass_kit/src/GlassPages';
import 'jasmine/src/jasmine';
import { Component } from 'valdi_core/src/Component';

const VALUE_KEY = { keyName: 'Value' };
const VALUE_PROVIDER = { getProviderKey: () => VALUE_KEY };

interface Control {
  reader: GlassStoreReader<number>;
  /** How many times the reader asked for the control to be rendered again. */
  renders: () => number;
}

/** A control inside a provider of `store`, and of `presence` if given, with a reader that has read once. */
function control(store: GlassStore<number>, presence?: GlassPresenceStore): Control {
  const provided = new Map<unknown, unknown>([[VALUE_KEY, store]]);
  if (presence !== undefined) {
    provided.set(GlassPresenceProvider.getProviderKey(), presence);
  }
  let renders = 0;
  // A reader needs three things of its control: the providers around it, a place for its
  // subscriptions, and a way to ask for a render.
  const owner = {
    $getProviderSource: () => ({
      hasValue: (key: unknown) => provided.has(key),
      getValue: (key: unknown) => provided.get(key),
    }),
    registerDisposable: () => true,
    scheduleRender: () => {
      renders++;
    },
  } as unknown as Component;
  const reader = new GlassStoreReader<number>(owner, VALUE_PROVIDER);
  reader.read();
  return { reader, renders: () => renders };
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
    const { renders } = control(store, new GlassPresenceStore(true));
    store.set(2);
    expect(renders()).toBe(1);
  });

  it('waits while its part is away, and renders once when the part is back', () => {
    const store = new GlassStore(1);
    const presence = new GlassPresenceStore(false);
    const { reader, renders } = control(store, presence);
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
    const { renders } = control(store, presence);
    presence.set(false);
    presence.set(true);
    expect(renders()).toBe(0);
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
