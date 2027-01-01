import { GlassStore } from 'glass_kit/src/GlassStore';
import { GlassThemePair } from 'glass_kit/src/GlassTheme';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from './StoreSource';

/** The accents the colour picker offers in place of the theme's own. */
export const SWATCH_COLORS: Array<{ name: string; hex: string }> = [
  { name: '海湾蓝', hex: '#0A84FF' },
  { name: '星云紫', hex: '#AF52DE' },
  { name: '绯红粉', hex: '#FF2D55' },
  { name: '落日橙', hex: '#FF9500' },
  { name: '翡翠绿', hex: '#30D158' },
  { name: '冰川青', hex: '#5AC8FA' },
];

/**
 * The accent the colour picker selects, `#RRGGBB`: one of `SWATCH_COLORS` or any other colour, or
 * undefined for the accent of the theme itself, which is the default. The gallery root builds the theme everything
 * draws from with the picked colour as its accent, so nothing but the picker reads this store;
 * a picked colour stays through a change of theme.
 */
export class SwatchStore extends GlassStore<string | undefined> {
  /**
   * The selected theme as it is when no swatch is picked, for the picker's "theme" dot. The
   * gallery root keeps it current as it replaces the theme, which is what renders the picker again.
   */
  ownTheme: GlassThemePair;

  constructor(ownTheme: GlassThemePair) {
    super(undefined);
    this.ownTheme = ownTheme;
  }
}

export const SwatchProvider = createProviderComponentWithKeyName<SwatchStore>('GallerySwatch');

export class SwatchSource extends StoreSource<string | undefined, SwatchStore> {
  constructor(owner: Component<any, any>) {
    super(owner, SwatchProvider, undefined);
  }
}
