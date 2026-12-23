import { GlassStore } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from './StoreSource';

const DEFAULT_LOUPE_POSITION = 0.62;

/**
 * Where the loupe slider's thumb is, from 0 to 1. It is kept outside the slider's exhibit so
 * that "reset all optics" can put it back whether or not the exhibit is on screen.
 */
export class LoupeStore extends GlassStore<number> {
  constructor() {
    super(DEFAULT_LOUPE_POSITION);
  }

  reset(): void {
    this.set(DEFAULT_LOUPE_POSITION);
  }
}

export const LoupeProvider = createProviderComponentWithKeyName<LoupeStore>('GalleryLoupe');

export class LoupeSource extends StoreSource<number, LoupeStore> {
  constructor(owner: Component<any, any>) {
    super(owner, LoupeProvider, DEFAULT_LOUPE_POSITION);
  }
}
