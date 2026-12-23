import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { GlassStore, GlassStoreReader } from './GlassStore';
import { DARK_GLASS_THEME, GlassTheme } from './GlassTheme';

/**
 * Holds the theme the glass controls draw with. An app creates one, provides it once, and
 * calls `set` when the theme changes.
 */
export class GlassThemeStore extends GlassStore<GlassTheme> {
  constructor(theme: GlassTheme = DARK_GLASS_THEME) {
    super(theme);
  }
}

/**
 * Gives every glass control rendered inside it its theme:
 * `<GlassThemeProvider value={store}>...</GlassThemeProvider>`.
 */
export const GlassThemeProvider = createProviderComponentWithKeyName<GlassThemeStore>('GlassTheme');

/**
 * The theme a control draws with: its own `theme` property when its owner gave one, otherwise
 * the theme of the nearest `GlassThemeProvider`, otherwise the dark theme. A control therefore
 * works inside a provider, with an explicit theme, or with neither.
 */
export class GlassThemeSource {
  private readonly provided: GlassStoreReader<GlassTheme>;

  constructor(owner: Component<any, any>) {
    this.provided = new GlassStoreReader<GlassTheme>(owner, GlassThemeProvider);
  }

  /** Call from `onRender`. */
  resolve(override?: GlassTheme): GlassTheme {
    return override ?? this.provided.read() ?? DARK_GLASS_THEME;
  }
}
