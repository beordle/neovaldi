import { AnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Component } from 'valdi_core/src/Component';
import { IComponent } from 'valdi_core/src/IComponent';
import { IRenderer } from 'valdi_core/src/IRenderer';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { IProviderSource } from 'valdi_core/src/provider/IProviderSource';
import { ProviderComponent } from 'valdi_core/src/provider/ProviderComponent';

/**
 * The controls a change to a store renders again with an animation. They are rendered together,
 * inside one `animate` of their renderer, once the renderer is free: at once when the store is
 * set from a handler or a timer, and after the render pass when it is set during one.
 */
export class GlassAnimatedRenders {
  private readonly owners = new Map<IRenderer, Component<any, any>[]>();

  constructor(private readonly animation: AnimationOptions) {}

  /** Has `owner` rendered again with the animation. */
  add(owner: Component<any, any>): void {
    const owners = this.owners.get(owner.renderer);
    if (owners === undefined) {
      this.owners.set(owner.renderer, [owner]);
    } else {
      owners.push(owner);
    }
  }

  /** Renders what was added. Called once, when every listener has been told. */
  flush(): void {
    this.owners.forEach((owners, renderer) => {
      // While a component renders, a render that is asked for waits for the end of the pass,
      // by when an `animate` around the request has ended and the render would change its
      // elements unanimated. So the animation is entered when the renderer is free, around
      // the renders themselves.
      renderer.onRenderComplete(() => {
        renderer.animate(this.animation, () => {
          for (const owner of owners) {
            if (!owner.isDestroyed()) {
              owner.scheduleRender();
            }
          }
        });
      });
    });
  }
}

/**
 * Told when a store changes. `animated` is there when the change is to be animated: a listener
 * that renders a control adds the control to it instead of asking for the render itself.
 */
export type GlassStoreListener = (animated?: GlassAnimatedRenders) => void;

/**
 * A value that lives outside any one control and tells its readers when it changes.
 *
 * An app creates the store once and provides it once; the provider's value is the store, which
 * stays the same object for the life of the app, because a provider re-creates everything
 * inside it when its value changes. So a provider says who can reach a value and a store says
 * when it changed: what changes while the app runs is never a provider's value itself.
 *
 * To have the readers change with an animation, hand the animation to `set`:
 * `store.set(value, GlassMotion.settle)`. That holds wherever `set` is called from. An `animate`
 * around the call is not the way: it reaches the readers only when no component is rendering,
 * and a `set` made from `onViewModelUpdate` or `onRender` would change them unanimated.
 */
export class GlassStore<T> {
  private readonly listeners = new Set<GlassStoreListener>();

  constructor(private value: T) {}

  get current(): T {
    return this.value;
  }

  /** Changes the value and tells the readers, which change with `animation` if one is given. */
  set(value: T, animation?: AnimationOptions): void {
    if (value === this.value) {
      return;
    }
    this.value = value;
    const animated = animation === undefined ? undefined : new GlassAnimatedRenders(animation);
    // A listener may unsubscribe while being told, so the set is copied first. One whose
    // subscription has ended by the time its turn comes is not told: what an earlier listener
    // did, a render that removed a control, may have destroyed the component it belongs to.
    Array.from(this.listeners).forEach(listener => {
      if (this.listeners.has(listener)) {
        listener(animated);
      }
    });
    animated?.flush();
  }

  /**
   * Returns the function that ends the subscription, after which the listener is not called
   * again. A component hands that function to its own lifetime as it subscribes:
   * `this.registerDisposable(store.subscribe(this.onChanged))`.
   */
  subscribe(listener: GlassStoreListener): () => void {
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

/** What the nearest `provider` around `component` provides, or undefined when there is none. */
export function providedTo<T>(component: IComponent, provider: StoreProvider): T | undefined {
  const source = providerSourceOf(component);
  const key = provider.getProviderKey() as any;
  return source !== undefined && source.hasValue(key) ? source.getValue(key) : undefined;
}

/**
 * Calls `onAway` each time the part of the tree `component` is in goes away, until the
 * component is destroyed: for what must not go on where nobody sees it, as the editing of a
 * text field. Called once, when the component is in the tree; with no presence around the
 * component it does nothing, since such a part is always on screen.
 */
export function watchPartAway(component: Component<any, any>, onAway: () => void): void {
  const presence = providedTo<GlassPresenceStore>(component, GlassPresenceProvider);
  if (presence === undefined) {
    return;
  }
  component.registerDisposable(
    presence.subscribe(() => {
      if (!presence.current) {
        onAway();
      }
    }),
  );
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
      if (this.owner.isDestroyed()) {
        // Asked for the first time by something that outlived the control: there is no place
        // in the tree to look from, and nothing to render.
        return undefined;
      }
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

  private onStoreChanged = (animated?: GlassAnimatedRenders): void => {
    if (this.presence !== undefined && !this.presence.current) {
      // Nobody sees the control: it is rendered with the value when it comes back.
      this.stale = true;
      return;
    }
    if (animated !== undefined) {
      animated.add(this.owner);
    } else {
      this.owner.scheduleRender();
    }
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
