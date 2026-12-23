import { GlassStore } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from './StoreSource';

export const PICKER_MODES: string[] = [
  '60Hz · 节能标准',
  '90Hz · 顺滑响应',
  '120Hz · ProMotion',
  '144Hz · 电竞高刷',
  '240Hz · 极限低延迟',
];

export const MAX_REFRACTION_LEVEL = 10;

export interface DisplaySettings {
  /** The refresh mode the wheel picker has picked, as an index into `PICKER_MODES`. */
  modeIndex: number;
  /** The level the stepper has stepped to, from 0 to `MAX_REFRACTION_LEVEL`. */
  refractionLevel: number;
}

const DEFAULT_SETTINGS: DisplaySettings = { modeIndex: 2, refractionLevel: 7 };

/**
 * The two settings the wheel picker and the stepper set. The navigation detail lists both and
 * the preview menu names the mode.
 */
export class DisplaySettingsStore extends GlassStore<DisplaySettings> {
  constructor() {
    super(DEFAULT_SETTINGS);
  }

  selectMode(modeIndex: number): void {
    if (modeIndex !== this.current.modeIndex) {
      this.set({ ...this.current, modeIndex });
    }
  }

  setRefractionLevel(refractionLevel: number): void {
    if (refractionLevel !== this.current.refractionLevel) {
      this.set({ ...this.current, refractionLevel });
    }
  }

  resetRefractionLevel(): void {
    this.setRefractionLevel(DEFAULT_SETTINGS.refractionLevel);
  }
}

export const DisplaySettingsProvider = createProviderComponentWithKeyName<DisplaySettingsStore>('GalleryDisplaySettings');

export class DisplaySettingsSource extends StoreSource<DisplaySettings, DisplaySettingsStore> {
  constructor(owner: Component<any, any>) {
    super(owner, DisplaySettingsProvider, DEFAULT_SETTINGS);
  }
}
