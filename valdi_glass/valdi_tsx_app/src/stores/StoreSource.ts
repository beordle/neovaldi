import { GlassStore, GlassStoreReader } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';

/** What `createProviderComponentWithKeyName` returns, as far as a source needs it. */
interface StoreProvider {
  getProviderKey(): unknown;
}

/**
 * A gallery component's view of one of the gallery's stores: the value to render with, and the
 * store to change it through. The component keeps one source per store it uses and is rendered
 * again when that store changes. The gallery root provides every store; a component rendered
 * outside it shows `fallback` and changes nothing.
 */
export class StoreSource<T, Store extends GlassStore<T>> {
  private readonly reader: GlassStoreReader<T, Store>;

  constructor(owner: Component<any, any>, provider: StoreProvider, private readonly fallback: T) {
    this.reader = new GlassStoreReader<T, Store>(owner, provider);
  }

  /**
   * The first call must come from `onRender`, which is when the component's place in the tree
   * can be resolved; a handler, which runs after a render, may call it too.
   */
  resolve(): T {
    return this.reader.read() ?? this.fallback;
  }

  /** The store, for a handler that changes the value. */
  get store(): Store | undefined {
    return this.reader.store;
  }
}
