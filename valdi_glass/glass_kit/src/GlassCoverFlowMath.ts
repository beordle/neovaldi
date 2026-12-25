import { clamp } from './GlassGeometry';

/** Palette driving a cover card's fallback artwork, ambient drop shadow, and OKLab MeshGradient aura. */
export interface GlassCoverFlowPalette {
  readonly name: string;
  readonly coverBackground: string;
  readonly accentGlow: string;
  readonly discCore: string;
  readonly shadowColor: string;
  readonly meshDark: readonly number[];
  readonly meshLight: readonly number[];
}

/** A single item displayed in `GlassCoverFlow`. */
export interface GlassCoverFlowItem {
  readonly id: string;
  readonly title: string;
  readonly subtitle?: string;
  readonly badge?: string;
  readonly badgeColor?: string;
  /** Optional artwork image URI; when omitted, renders the built-in stylized vinyl artwork. */
  readonly imageSrc?: string;
  /** Optional 1-2 character monogram fallback when no image or custom artwork is provided. */
  readonly monogram?: string;
  /** Optional custom palette; defaults to a deterministic built-in palette based on `id`. */
  readonly palette?: GlassCoverFlowPalette;
}

export interface GlassCoverFlowLayoutOptions {
  readonly cardWidth?: number;
  readonly cardAspectRatio?: number;
  readonly gap?: number;
}

export interface GlassCoverFlowLayout {
  readonly cardWidth: number;
  readonly cardHeight: number;
  readonly gap: number;
  readonly stride: number;
  readonly sidePadding: number;
}

export interface GlassCoverFlowPoseOptions {
  /** Scale attenuation for side cards (default 0.125 -> side cards sit at 0.875). */
  readonly scaleFalloff?: number;
  /** Maximum fan tilt in radians for side cards (default 0.068 ≈ 3.9°). */
  readonly maxTiltRad?: number;
  /** Vertical arc drop in pts for side cards (default 14). */
  readonly arcDropPts?: number;
  /** Opacity attenuation for side cards (default 0.24 -> side cards sit at 0.76). */
  readonly opacityFalloff?: number;
  /** When true, suppresses fan rotation and arc drop while keeping gentle focus emphasis. */
  readonly reducedMotion?: boolean;
}

export interface GlassCoverFlowPose {
  readonly offset: number;
  readonly focus: number;
  readonly scale: number;
  readonly rotation: number;
  readonly translationY: number;
  readonly opacity: number;
  readonly rimIntensity: number;
}

/** Built-in Apple Music / Apple TV+ inspired cinematic palettes. */
export const GLASS_COVER_FLOW_PALETTES: readonly GlassCoverFlowPalette[] = [
  {
    name: 'aurora-indigo',
    coverBackground: 'linear-gradient(135deg, #2E2B7A 0%, #5B46F5 48%, #20B8E8 100%)',
    accentGlow: 'rgba(130, 210, 255, 0.34)',
    discCore: '#7C6CFF',
    shadowColor: 'rgba(72, 62, 235, 0.42)',
    meshDark: [0x121530, 0x1d1a4d, 0x10283d, 0x1c1747, 0x2c2473, 0x12344d, 0x0d111a, 0x15152c, 0x0d1522],
    meshLight: [0xe6e8ff, 0xede7ff, 0xdff5ff, 0xebe6ff, 0xf4f0ff, 0xe4f6ff, 0xf5f7fc, 0xf2f0ff, 0xedf7fc],
  },
  {
    name: 'sunset-coral',
    coverBackground: 'linear-gradient(135deg, #7A1F3D 0%, #E84A5F 50%, #FF9A56 100%)',
    accentGlow: 'rgba(255, 196, 136, 0.36)',
    discCore: '#FF6B6B',
    shadowColor: 'rgba(232, 74, 95, 0.42)',
    meshDark: [0x2c111d, 0x451727, 0x3b2116, 0x361422, 0x5c2233, 0x47281a, 0x120e14, 0x211218, 0x1c1412],
    meshLight: [0xffe7eb, 0xffece3, 0xfff1de, 0xffeef0, 0xfff2eb, 0xfff5e6, 0xfcf6f5, 0xfff3f0, 0xfef7f0],
  },
  {
    name: 'emerald-tide',
    coverBackground: 'linear-gradient(135deg, #0D3B36 0%, #118A7E 52%, #3CD0A2 100%)',
    accentGlow: 'rgba(114, 245, 200, 0.32)',
    discCore: '#1DB89C',
    shadowColor: 'rgba(17, 138, 126, 0.42)',
    meshDark: [0x0c2120, 0x0f332f, 0x133b35, 0x0d2624, 0x14453d, 0x184740, 0x0b1214, 0x0e1c1b, 0x0e1f1d],
    meshLight: [0xdff7f2, 0xe2faf3, 0xe8fbf5, 0xe8f9f5, 0xecfcf7, 0xf0fdf9, 0xf4faf8, 0xf2fbf8, 0xf4fbf9],
  },
  {
    name: 'midnight-sakura',
    coverBackground: 'linear-gradient(135deg, #3B185F 0%, #A12568 50%, #F06292 100%)',
    accentGlow: 'rgba(255, 160, 206, 0.34)',
    discCore: '#D9468F',
    shadowColor: 'rgba(161, 37, 104, 0.42)',
    meshDark: [0x1f1130, 0x361642, 0x3d1935, 0x261238, 0x4a1d4f, 0x4a203e, 0x100e17, 0x1c1124, 0x1f121e],
    meshLight: [0xf4e8ff, 0xfce6f3, 0xffeaf4, 0xf7edff, 0xfdeef6, 0xfff0f7, 0xfaf5fc, 0xfdf4f9, 0xfef5f9],
  },
  {
    name: 'amber-vinyl',
    coverBackground: 'linear-gradient(135deg, #4A2810 0%, #C8711D 48%, #F6C358 100%)',
    accentGlow: 'rgba(255, 224, 140, 0.36)',
    discCore: '#E5942C',
    shadowColor: 'rgba(200, 113, 29, 0.42)',
    meshDark: [0x24170c, 0x3b2410, 0x3d2c12, 0x2b1b0e, 0x4d3014, 0x4a3617, 0x12100d, 0x1c1610, 0x1e1811],
    meshLight: [0xfff2df, 0xfff5e3, 0xfff8e6, 0xfff5e8, 0xfff8eb, 0xfffaed, 0xfcf9f2, 0xfefaf2, 0xfefbf4],
  },
  {
    name: 'nebula-violet',
    coverBackground: 'linear-gradient(135deg, #1E1442 0%, #6A35D8 52%, #C06CF8 100%)',
    accentGlow: 'rgba(216, 158, 255, 0.35)',
    discCore: '#8D52F0',
    shadowColor: 'rgba(106, 53, 216, 0.44)',
    meshDark: [0x15102b, 0x27194f, 0x2e1a4a, 0x1b1336, 0x372169, 0x3d2261, 0x0e0d17, 0x161229, 0x191329],
    meshLight: [0xede6ff, 0xf2e8ff, 0xf7ebff, 0xf1ecff, 0xf5efff, 0xfaf2ff, 0xf7f5fc, 0xf9f5fe, 0xfbf6fe],
  },
  {
    name: 'glacier-cyan',
    coverBackground: 'linear-gradient(135deg, #0D2D4E 0%, #1978C8 50%, #57D6F5 100%)',
    accentGlow: 'rgba(148, 232, 255, 0.34)',
    discCore: '#2A9DF4',
    shadowColor: 'rgba(25, 120, 200, 0.42)',
    meshDark: [0x0c1b2e, 0x102c4a, 0x12374f, 0x0d2136, 0x153a61, 0x184561, 0x0b1017, 0x0e1824, 0x0e1c26],
    meshLight: [0xe0f1ff, 0xe3f4ff, 0xe6f8ff, 0xe8f4ff, 0xebf7ff, 0xedfaff, 0xf4f8fc, 0xf2f9fe, 0xf3fafe],
  },
  {
    name: 'crimson-cinema',
    coverBackground: 'linear-gradient(135deg, #3D0E1E 0%, #B8243E 52%, #F26B5B 100%)',
    accentGlow: 'rgba(255, 164, 150, 0.34)',
    discCore: '#D93B4E',
    shadowColor: 'rgba(184, 36, 62, 0.42)',
    meshDark: [0x240d15, 0x3d1321, 0x3d1a19, 0x2b1019, 0x52192b, 0x4f2120, 0x120d10, 0x1f1015, 0x1f1213],
    meshLight: [0xffe6ea, 0xffe9e8, 0xffece8, 0xffeef0, 0xfff0ee, 0xfff2ee, 0xfcf5f6, 0xfef4f4, 0xfef5f4],
  },
];

function fnv1a32(value: string): number {
  let h = 2166136261;
  for (let i = 0; i < value.length; i++) {
    h ^= value.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

/** Deterministic palette selection for an item identifier. */
export function coverFlowPaletteFor(id: string): GlassCoverFlowPalette {
  return GLASS_COVER_FLOW_PALETTES[fnv1a32(id) % GLASS_COVER_FLOW_PALETTES.length]!;
}

/** Fallback 1-2 character monogram derived from a title. */
export function coverFlowMonogram(title: string, explicit?: string): string {
  const source = (explicit ?? title ?? '').trim();
  return source ? source.slice(0, 2).toUpperCase() : 'V';
}

/** Computes card geometry and centering side padding for a given viewport width. */
export function computeCoverFlowLayout(
  viewportWidth: number,
  options: GlassCoverFlowLayoutOptions = {},
): GlassCoverFlowLayout {
  const vw = Math.max(240, viewportWidth || 390);
  const cardWidth = Math.round(options.cardWidth ?? clamp(vw * 0.62, 218, 272));
  const aspect = options.cardAspectRatio ?? 1.12;
  const cardHeight = Math.round(cardWidth * aspect);
  const gap = Math.round(options.gap ?? 16);
  const stride = Math.max(1, cardWidth + gap);
  const sidePadding = Math.max(16, Math.round((vw - cardWidth) * 0.5));
  return { cardWidth, cardHeight, gap, stride, sidePadding };
}

/** Computes the depth scale, fan rotation, vertical arc, opacity, and glass rim intensity for one card. */
export function coverFlowCardPose(
  index: number,
  scrollX: number,
  stride: number,
  pressed: boolean,
  options: GlassCoverFlowPoseOptions = {},
): GlassCoverFlowPose {
  const safeStride = Math.max(1, stride);
  const offset = (index * safeStride - scrollX) / safeStride;
  const absOffset = Math.min(1.6, Math.abs(offset));
  const clampedUnit = Math.min(1, absOffset);
  const focus = clamp(1 - absOffset, 0, 1);

  const scaleFalloff = options.scaleFalloff ?? 0.125;
  const maxTiltRad = options.reducedMotion ? 0 : (options.maxTiltRad ?? 0.068);
  const arcDropPts = options.reducedMotion ? 0 : (options.arcDropPts ?? 14);
  const opacityFalloff = options.opacityFalloff ?? 0.24;

  const baseScale = 1 - clampedUnit * scaleFalloff;
  const scale = baseScale * (pressed ? 0.965 : 1);
  const rotation = clamp(offset, -1.25, 1.25) * maxTiltRad;
  const translationY = Math.min(1.4, absOffset) * arcDropPts;
  const opacity = 1 - clampedUnit * opacityFalloff;
  const rimIntensity = 1.15 + focus * 0.7;

  return { offset, focus, scale, rotation, translationY, opacity, rimIntensity };
}

/** Returns the nearest valid item index for a horizontal scroll position. */
export function coverFlowNearestIndex(scrollX: number, stride: number, count: number): number {
  if (count <= 0) return 0;
  return clamp(Math.round(Math.max(0, scrollX) / Math.max(1, stride)), 0, count - 1);
}

/** Projects a release velocity forward to pick the natural magnetic snap target index. */
export function coverFlowProjectedIndex(
  scrollX: number,
  velocityX: number,
  stride: number,
  count: number,
  projectionSeconds = 0.14,
): number {
  if (count <= 0) return 0;
  const projected = Math.max(0, scrollX + velocityX * projectionSeconds);
  return coverFlowNearestIndex(projected, stride, count);
}
