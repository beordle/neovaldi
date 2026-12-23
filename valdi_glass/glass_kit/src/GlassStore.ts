import { Component } from 'valdi_core/src/Component';
import { resolveProviderSource } from 'valdi_core/src/provider/resolveProviderSource';

/**
 * A value that lives outside any one control and tells its readers when it changes.
 *
 * An app creates the store once and provides it once; the provider's value is the store, which
 * stays the same object for the life of the app, because a provider re-creates everything
 * inside it when its value changes. Calling `set` inside `animate` makes the readers change
 * with that animation.
 */
export class GlassStore<T> {
  private readonly listeners = new Set<() => void>();

  constructor(private value: T) {}

  get current(): T {
    return this.value;
  }

  set(value: T): void {
    if (value === this.value) {
      return;
    }
    this.value = value;
    // A listener may unsubscribe while being told, so the set is copied first.
    Array.from(this.listeners).forEach(listener => listener());
  }

  /** Returns the function that ends the subscription. */
  subscribe(listener: () => void): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }
}

/** What `createProviderComponentWithKeyName` returns, as far as a reader needs it. */
interface StoreProvider {
  getProviderKey(): unknown;
}

/**
 * A control's view of the nearest provided store. The control keeps one reader and asks it
 * while rendering; the reader renders the control again when the store changes, until the
 * control is destroyed. `Store` names the store's own class when the control also calls it.
 */
export class GlassStoreReader<T, Store extends GlassStore<T> = GlassStore<T>> {
  private found?: Store;
  private lookedUp = false;

  constructor(private readonly owner: Component<any, any>, private readonly provider: StoreProvider) {}

  /**
   * The store's value, or undefined when no provider surrounds the control. Call from
   * `onRender`, which is when the control's place in the tree can be resolved.
   */
  read(): T | undefined {
    if (!this.lookedUp) {
      this.lookedUp = true;
      const source = resolveProviderSource();
      const key = this.provider.getProviderKey() as any;
      this.found = source !== undefined && source.hasValue(key) ? source.getValue(key) : undefined;
      if (this.found !== undefined) {
        // The value lives outside the control's view model and state, so a change to it has
        // to ask for the render itself.
        this.owner.registerDisposable(this.found.subscribe(() => this.owner.scheduleRender()));
      }
    }
    return this.found?.current;
  }

  /**
   * The store itself, for a control that changes the value as well as showing it. Undefined
   * when no provider surrounds the control, and until the first `read`, so it is for handlers,
   * which run after a render.
   */
  get store(): Store | undefined {
    return this.found;
  }
}
