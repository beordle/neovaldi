import { Component } from 'valdi_core/src/Component';
import { IComponent } from 'valdi_core/src/IComponent';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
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

/**
 * Whether a part of the tree is on screen. An app that keeps a part alive while it is away, a
 * tab's page while another tab shows, creates one for it, provides it around that part and sets
 * it as the part leaves and comes back. While it is false the store readers inside the part do
 * not render their controls again when a store changes; they do so once, when it turns true.
 * A part with no presence around it is taken to be on screen.
 */
export class GlassPresenceStore extends GlassStore<boolean> {
  constructor(present = true) {
    super(present);
  }
}

/** Says whether everything rendered inside it is on screen: `<GlassPresenceProvider value={presence}>...</GlassPresenceProvider>`. */
export const GlassPresenceProvider = createProviderComponentWithKeyName<GlassPresenceStore>('GlassPresence');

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

/** What `createProviderComponentWithKeyName` returns, as far as a reader needs it. */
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
  private presence?: GlassPresenceStore;
  private lookedUp = false;
  /** Whether the store changed while the control was away, so it has yet to be rendered with the value. */
  private stale = false;

  constructor(private readonly owner: Component<any, any>, private readonly provider: StoreProvider) {}

  private lookUp(): Store | undefined {
    if (!this.lookedUp) {
      this.lookedUp = true;
      const source = providerSourceOf(this.owner);
      const key = this.provider.getProviderKey() as any;
      this.found = source !== undefined && source.hasValue(key) ? source.getValue(key) : undefined;
      if (this.found !== undefined) {
        const presenceKey = GlassPresenceProvider.getProviderKey() as any;
        this.presence = source!.hasValue(presenceKey) ? source!.getValue(presenceKey) : undefined;
        // The value lives outside the control's view model and state, so a change to it has
        // to ask for the render itself.
        this.owner.registerDisposable(this.found.subscribe(this.onStoreChanged));
        if (this.presence !== undefined) {
          this.owner.registerDisposable(this.presence.subscribe(this.onPresenceChanged));
        }
      }
    }
    return this.found;
  }

  private onStoreChanged = (): void => {
    if (this.presence !== undefined && !this.presence.current) {
      // Nobody sees the control: it is rendered with the value when it comes back.
      this.stale = true;
      return;
    }
    this.owner.scheduleRender();
  };

  private onPresenceChanged = (): void => {
    if (this.stale && this.presence!.current) {
      this.stale = false;
      this.owner.scheduleRender();
    }
  };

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
