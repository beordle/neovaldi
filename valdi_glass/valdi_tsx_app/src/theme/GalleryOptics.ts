import { GLASS_FLAG_FROST_GRAIN_SHIFT } from 'glass_kit/src/GlassAbi.generated';
import { GlassMaterial, GlassMode } from 'glass_kit/src/GlassAttributes';
import { GlassStore } from 'glass_kit/src/GlassStore';
import { Component } from 'valdi_core/src/Component';
import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { StoreSource } from '../stores/StoreSource';

/**
 * The materials the visitor picks from, in the order `GalleryOptics.materialIndex` counts them,
 * each with the blur its cards take and whether they are frosted glass or a clear lens.
 */
export const GLASS_MATERIALS: Array<{ label: string; material: GlassMaterial; blur: number; mode: GlassMode }> = [
  { label: 'Regular', material: 'liquid',  blur: 1.5,  mode: 'frosted' },
  { label: 'Crystal', material: 'crystal', blur: 1.2,  mode: 'frosted' },
  { label: 'Opal',    material: 'opal',    blur: 2.1,  mode: 'frosted' },
  { label: 'Clear',   material: 'acrylic', blur: 0.35, mode: 'lens' },
];

/**
 * `materialFlags` of liquid glass with the faintest frost grain (level 1 of 15, in the bits
 * above the material profile), which no named material has.
 */
export const FAINT_GRAIN_MATERIAL_FLAGS = 1 << GLASS_FLAG_FROST_GRAIN_SHIFT;

/** Refraction strength of a card for a slider position from 0 to 1. */
export function refractStrengthFor(refraction: number): number {
  return 6 + refraction * 10;
}

/**
 * The optical settings the visitor chooses for the glass on the page, and what a card takes
 * from them.
 */
export interface GalleryOptics {
  /** Whether the header switch leaves the cards their full backdrop blur. */
  blurOn: boolean;
  /** From 0 to 1, shown and set by the control card's slider. */
  refraction: number;
  /** Into `GLASS_MATERIALS`: 0 = Regular Liquid, 1 = Faceted Crystal, 2 = Frosted Opal, 3 = Clear Lens. */
  materialIndex: number;
  /** Refraction strength of a card at `refraction`. */
  liveRefract: number;
  /** The material at `materialIndex`. */
  activeMaterial: GlassMaterial;
  /** Backdrop blur of a card of that material, reduced while `blurOn` is off. */
  cardBlur: number;
  /** Whether a card of that material is frosted glass or a clear lens. */
  cardMode: GlassMode;
}

function makeGalleryOptics(blurOn: boolean, refraction: number, materialIndex: number): GalleryOptics {
  const preset = GLASS_MATERIALS[materialIndex] ?? GLASS_MATERIALS[0];
  return {
    blurOn,
    refraction,
    materialIndex,
    liveRefract: refractStrengthFor(refraction),
    activeMaterial: preset.material,
    cardBlur: blurOn ? preset.blur : Math.min(0.7, preset.blur),
    cardMode: preset.mode,
  };
}

/** The optics a visitor starts with and "reset all optics" returns to. */
const DEFAULT_OPTICS = makeGalleryOptics(true, 0.72, 0);

/** Holds the page's optical settings. A change made inside `animate` animates every card. */
export class GalleryOpticsStore extends GlassStore<GalleryOptics> {
  constructor() {
    super(DEFAULT_OPTICS);
  }

  setBlurOn(blurOn: boolean): void {
    this.change(blurOn, this.current.refraction, this.current.materialIndex);
  }

  setRefraction(refraction: number): void {
    this.change(this.current.blurOn, refraction, this.current.materialIndex);
  }

  selectMaterial(materialIndex: number): void {
    this.change(this.current.blurOn, this.current.refraction, materialIndex);
  }

  reset(): void {
    this.set(DEFAULT_OPTICS);
  }

  private change(blurOn: boolean, refraction: number, materialIndex: number): void {
    const { current } = this;
    if (blurOn !== current.blurOn || refraction !== current.refraction || materialIndex !== current.materialIndex) {
      this.set(makeGalleryOptics(blurOn, refraction, materialIndex));
    }
  }
}

export const GalleryOpticsProvider = createProviderComponentWithKeyName<GalleryOpticsStore>('GalleryOptics');

export class GalleryOpticsSource extends StoreSource<GalleryOptics, GalleryOpticsStore> {
  constructor(owner: Component<any, any>) {
    super(owner, GalleryOpticsProvider, DEFAULT_OPTICS);
  }
}
