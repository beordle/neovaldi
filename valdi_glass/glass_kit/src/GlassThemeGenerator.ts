import { GlassThemeSeed } from './GlassTheme';

/**
 * Generates themes by colour harmony, the way a chord is built from a root note and intervals.
 *
 * A harmony is a root hue plus fixed hue intervals. Colours are chosen in OKLCH, where equal
 * steps of hue, lightness and chroma look equal, so an interval means the same thing wherever
 * on the wheel the root falls. The wallpaper gives its area to the hues roughly 60/30/10
 * (dominant, secondary, spark), and the accent takes the hue farthest from the root, so it
 * stands out against what it sits on.
 */
export type GlassHarmony = 'monochrome' | 'analogous' | 'complementary' | 'splitComplementary' | 'triadic' | 'tetradic';

/** Hue intervals of each harmony in degrees from the root, nearest first. The last one carries the accent. */
export const HARMONY_INTERVALS: Readonly<Record<GlassHarmony, readonly number[]>> = {
  monochrome: [0],
  analogous: [0, -30, 30],
  complementary: [0, 180],
  splitComplementary: [0, 150, 210],
  triadic: [0, 120, 240],
  tetradic: [0, 90, 270, 180],
};

export interface GlassThemeRecipe {
  /** Picks the root hue, the direction the wallpaper flows in and its small variations. The same seed gives the same theme. */
  seed: number;
  harmony: GlassHarmony;
  isLight: boolean;
  /** 0 (muted) to 1 (saturated). */
  vividness: number;
  /** 0 to 1: how far the wallpaper moves from the extreme of its mode, towards mid-tones. */
  depth: number;
}

/** How many of the wallpaper's nine points the dominant and the secondary hue take; the rest go to the spark. */
const DOMINANT_POINTS = 5;
const SECONDARY_POINTS = 3;

/** A small deterministic generator (mulberry32) returning numbers from 0 to 1. */
function randomSource(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function oklchToLinearRgb(lightness: number, chroma: number, hueDegrees: number): [number, number, number] {
  const hue = (hueDegrees * Math.PI) / 180;
  const a = chroma * Math.cos(hue);
  const b = chroma * Math.sin(hue);
  const l = Math.pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3);
  const m = Math.pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3);
  const s = Math.pow(lightness - 0.0894841775 * a - 1.291485548 * b, 3);
  return [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
  ];
}

function hexByte(linear: number): string {
  const encoded = linear <= 0.0031308 ? 12.92 * linear : 1.055 * Math.pow(linear, 1 / 2.4) - 0.055;
  const byte = Math.round(Math.max(0, Math.min(1, encoded)) * 255);
  return (byte < 16 ? '0' : '') + byte.toString(16).toUpperCase();
}

/** An OKLCH colour as `#RRGGBB`. A colour a screen cannot show keeps its hue and lightness and gives up chroma. */
export function oklchToHex(lightness: number, chroma: number, hueDegrees: number): string {
  let c = chroma;
  let rgb = oklchToLinearRgb(lightness, c, hueDegrees);
  for (let i = 0; i < 24 && rgb.some(v => v < -0.0005 || v > 1.0005); i++) {
    c *= 0.92;
    rgb = oklchToLinearRgb(lightness, c, hueDegrees);
  }
  return `#${hexByte(rgb[0])}${hexByte(rgb[1])}${hexByte(rgb[2])}`;
}

export function generateGlassThemeSeed(recipe: GlassThemeRecipe): GlassThemeSeed {
  const random = randomSource(recipe.seed);
  const vividness = Math.max(0, Math.min(1, recipe.vividness));
  const depth = Math.max(0, Math.min(1, recipe.depth));
  const root = random() * 360;
  const intervals = HARMONY_INTERVALS[recipe.harmony];
  const hueAt = (index: number): number => root + intervals[Math.min(index, intervals.length - 1)];

  // The wallpaper flows from one corner to the opposite one: points are ranked by how far along
  // that diagonal they lie, and the hues take them in order, so each hue covers one region.
  const flowX = random() < 0.5 ? 1 : -1;
  const flowY = random() < 0.5 ? 1 : -1;
  const ranked = [0, 1, 2, 3, 4, 5, 6, 7, 8]
    .map(point => ({ point, along: flowX * ((point % 3) - 1) + flowY * (Math.floor(point / 3) - 1) + random() * 0.5 }))
    .sort((a, b) => a.along - b.along);

  const baseLightness = recipe.isLight ? 0.95 - 0.1 * depth : 0.2 + 0.22 * depth;
  const baseChroma = recipe.isLight ? 0.02 + 0.07 * vividness : 0.05 + 0.13 * vividness;
  const wallpaper: string[] = new Array<string>(9);
  ranked.forEach(({ point }, rank) => {
    const role = rank < DOMINANT_POINTS ? 0 : rank < DOMINANT_POINTS + SECONDARY_POINTS ? 1 : 2;
    const row = Math.floor(point / 3);
    // Lighter towards the top, as if lit from above, and a little variation so no two points match.
    const lightness = baseLightness + (1 - row) * 0.045 + (random() - 0.5) * 0.04;
    // The spark is the most saturated; the dominant hue is the calmest, since it covers the most area.
    const chroma = baseChroma * (role === 2 ? 1.25 : role === 1 ? 1.0 : 0.85);
    wallpaper[point] = oklchToHex(lightness, chroma, hueAt(role) + (random() - 0.5) * 14);
  });

  const accentHue = root + intervals[intervals.length - 1];
  const accent = recipe.isLight ? oklchToHex(0.56, 0.19, accentHue) : oklchToHex(0.85, 0.15, accentHue);
  return { isLight: recipe.isLight, wallpaper, accent, accentSelection: true };
}
