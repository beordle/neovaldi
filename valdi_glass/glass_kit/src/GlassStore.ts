import { Component } from 'valdi_core/src/Component';
import { IComponent } from 'valdi_core/src/IComponent';
import { IProviderSource } from 'valdi_core/src/provider/IProviderSource';
import { ProviderComponent } from 'valdi_core/src/provider/ProviderComponent';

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
/**
 * The values provided to `component` by the providers around it. Found from the component
 * itself, not from whatever is rendering at the moment, so it works in a handler and while a
 * child element is being described.
 */
function providerSourceOf(component: IComponent): IProviderSource | undefined {
  let current: IComponent | undefined = component;
  while (current !== undefined) {
    const source = (current as ProviderComponent<any>).$getProviderSource?.();
    if (source !== undefined) {
      return source;
    }
    current = current.renderer.getComponentParent(current);
  }
  return undefined;
}

interface StoreProvider {
  getProviderKey(): unknown;
}

/**
 * A control's view of the nearest provided store. The control keeps one reader and asks it
 * once it is in the tree, while rendering or in a handler; the reader renders the control again when the store changes, until the
 * control is destroyed. `Store` names the store's own class when the control also calls it.
 */
export class GlassStoreReader<T, Store extends GlassStore<T> = GlassStore<T>> {
  private found?: Store;
  private lookedUp = false;

  constructor(private readonly owner: Component<any, any>, private readonly provider: StoreProvider) {}

  private lookUp(): Store | undefined {
    if (!this.lookedUp) {
      this.lookedUp = true;
      const source = providerSourceOf(this.owner);
      const key = this.provider.getProviderKey() as any;
      this.found = source !== undefined && source.hasValue(key) ? source.getValue(key) : undefined;
      if (this.found !== undefined) {
        // The value lives outside the control's view model and state, so a change to it has
        // to ask for the render itself.
        this.owner.registerDisposable(this.found.subscribe(() => this.owner.scheduleRender()));
      }
    }
    return this.found;
  }

  /** The store's value, or undefined when no provider surrounds the control. */
  read(): T | undefined {
    return this.lookUp()?.current;
  }

  /**
   * The store itself, for a control that changes the value as well as showing it. Undefined
   * when no provider surrounds the control.
   */
  get store(): Store | undefined {
    return this.lookUp();
  }
}
