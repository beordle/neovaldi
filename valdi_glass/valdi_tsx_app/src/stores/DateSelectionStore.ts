import { GlassStore } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from './StoreSource';

const DEFAULT_DAY = 22;

/** The day of December 2026 the date picker has selected, from 1 to 31. Its trigger card shows it. */
export class DateSelectionStore extends GlassStore<number> {
  constructor() {
    super(DEFAULT_DAY);
  }
}

export const DateSelectionProvider = createProviderComponentWithKeyName<DateSelectionStore>('GalleryDateSelection');

export class DateSelectionSource extends StoreSource<number, DateSelectionStore> {
  constructor(owner: Component<any, any>) {
    super(owner, DateSelectionProvider, DEFAULT_DAY);
  }
}
