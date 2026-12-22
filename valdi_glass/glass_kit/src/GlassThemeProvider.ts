import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { resolveProviderSource } from 'valdi_core/src/provider/resolveProviderSource';
import { DARK_GLASS_THEME, GlassTheme } from './GlassTheme';

/**
 * Holds the theme the glass controls draw with and tells them when it changes.
 *
 * An app creates one store, provides it once, and calls `set` when the theme changes. Calling
 * `set` inside `animate` makes the controls change theme with that animation.
 */
export class GlassThemeStore {
  private readonly listeners = new Set<() => void>();

  constructor(private theme: GlassTheme = DARK_GLASS_THEME) {}

  get current(): GlassTheme {
    return this.theme;
  }

  set(theme: GlassTheme): void {
    if (theme === this.theme) {
      return;
    }
    this.theme = theme;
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
 * Gives every glass control rendered inside it its theme:
 * `<GlassThemeProvider value={store}>...</GlassThemeProvider>`.
 *
 * The value is the store, which stays the same object for the life of the app: a provider
 * re-creates everything inside it when its value changes, so the theme itself is not the value.
 */
export const GlassThemeProvider = createProviderComponentWithKeyName<GlassThemeStore>('GlassTheme');

/**
 * The theme a control draws with: its own `theme` property when its owner gave one, otherwise
 * the theme of the nearest `GlassThemeProvider`, otherwise the dark theme. A control therefore
 * works inside a provider, with an explicit theme, or with neither.
 *
 * A control keeps one source and asks it while rendering. The source renders the control again
 * when the provided theme changes, until the control is destroyed.
 */
export class GlassThemeSource {
  private store?: GlassThemeStore;
  private lookedUp = false;

  constructor(private readonly owner: Component<any, any>) {}

  /** Call from `onRender`, which is when the control's place in the tree can be resolved. */
  resolve(override?: GlassTheme): GlassTheme {
    if (override !== undefined) {
      return override;
    }
    if (!this.lookedUp) {
      this.lookedUp = true;
      this.store = providedGlassThemeStore();
      if (this.store !== undefined) {
        // The theme lives outside the control's view model and state, so a change to it has
        // to ask for the render itself.
        this.owner.registerDisposable(this.store.subscribe(() => this.owner.scheduleRender()));
      }
    }
    return this.store?.current ?? DARK_GLASS_THEME;
  }
}

function providedGlassThemeStore(): GlassThemeStore | undefined {
  const source = resolveProviderSource();
  const key = GlassThemeProvider.getProviderKey();
  return source !== undefined && source.hasValue(key) ? source.getValue(key) : undefined;
}
