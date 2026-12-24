import { GlassDate } from 'glass_kit/src/GlassDate';
import { GlassStore } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from './StoreSource';

const DEFAULT_DATE: GlassDate = { year: 2026, month: 12, day: 22 };

/** The day the date picker has selected, one of December 2026. Its trigger card shows it. */
export class DateSelectionStore extends GlassStore<GlassDate> {
  constructor() {
    super(DEFAULT_DATE);
  }
}

export const DateSelectionProvider = createProviderComponentWithKeyName<DateSelectionStore>('GalleryDateSelection');

export class DateSelectionSource extends StoreSource<GlassDate, DateSelectionStore> {
  constructor(owner: Component<any, any>) {
    super(owner, DateSelectionProvider, DEFAULT_DATE);
  }
}
