import { GlassStore } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from './StoreSource';

/**
 * Which theme is selected: an index into the catalog, or the custom theme's. The gallery root
 * owns the selection and publishes it here beside the theme itself, so the header of a page
 * that is away hears of a change when the page is back rather than while nobody sees it.
 */
export class ThemeSelectionStore extends GlassStore<number> {
  constructor() {
    super(0);
  }
}

export const ThemeSelectionProvider = createProviderComponentWithKeyName<ThemeSelectionStore>('GalleryThemeSelection');

export class ThemeSelectionSource extends StoreSource<number, ThemeSelectionStore> {
  constructor(owner: Component<any, any>) {
    super(owner, ThemeSelectionProvider, 0);
  }
}
