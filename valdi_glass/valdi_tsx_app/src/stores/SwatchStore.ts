import { GlassStore } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from './StoreSource';

export const SWATCH_COLORS: Array<{ name: string; hex: string; tint: string }> = [
  { name: '海湾蓝', hex: '#0A84FF', tint: 'rgba(10,132,255,0.46)' },
  { name: '星云紫', hex: '#AF52DE', tint: 'rgba(175,82,222,0.46)' },
  { name: '绯红粉', hex: '#FF2D55', tint: 'rgba(255,45,85,0.46)' },
  { name: '落日橙', hex: '#FF9500', tint: 'rgba(255,149,0,0.46)' },
  { name: '翡翠绿', hex: '#30D158', tint: 'rgba(48,209,88,0.46)' },
  { name: '冰川青', hex: '#5AC8FA', tint: 'rgba(90,200,250,0.46)' },
];

const DEFAULT_SWATCH = 0;

/**
 * The accent swatch the colour picker selects, as an index into `SWATCH_COLORS`. The list
 * exhibits and the date picker colour themselves with it.
 */
export class SwatchStore extends GlassStore<number> {
  constructor() {
    super(DEFAULT_SWATCH);
  }
}

export const SwatchProvider = createProviderComponentWithKeyName<SwatchStore>('GallerySwatch');

export class SwatchSource extends StoreSource<number, SwatchStore> {
  constructor(owner: Component<any, any>) {
    super(owner, SwatchProvider, DEFAULT_SWATCH);
  }
}
