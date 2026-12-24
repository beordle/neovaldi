import { oklchToHex } from './GlassColor';
import { GlassThemePair, GlassThemeSeed } from './GlassTheme';

/**
 * Generates themes from a seed.
 *
 * What makes a generated theme look right is fixed, because it is what colour-preference
 * studies find to matter: a clear lightness structure (one bright region, dark corners), restrained chroma that is higher only on
 * small areas, and very unequal areas (roughly 60/30/10 for the dominant hue, a second hue and
 * a spark). The angle between the hues predicts little, so it is the part left to chance,
 * within a spread the recipe sets. A narrow spread, hues that are neighbours, is the default
 * because similar hues are the combinations people prefer most.
 *
 * Colours are chosen in OKLCH, where equal steps of hue, lightness and chroma look equal.
 *
 * A recipe says nothing of light or dark: it makes a seed for either, with the same hues in the
 * same places, so the two are one theme seen by day and by night.
 */
export interface GlassThemeRecipe {
  /** Picks the hues, the direction the wallpaper flows in and its small variations. The same seed gives the same theme. */
  seed: number;
  /** 0 to 1: how far apart the hues may fall, from one hue (0) to anywhere on the wheel (1). */
  hueSpread: number;
  /** 0 (muted) to 1 (saturated). */
  vividness: number;
  /** 0 to 1: how far the wallpaper moves from the extreme of its mode, towards mid-tones. */
  depth: number;
  /** The dominant hue, in OKLCH degrees (30 red, 70 orange, 145 green, 200 teal, 265 blue, 330 magenta). Left to the seed when absent. */
  hue?: number;
  /** The accent's hue, in OKLCH degrees. The spark's hue when absent. */
  accentHue?: number;
  /**
   * The most chroma the accent has, in OKLCH: 0 makes a grey theme. The wallpaper never has more
   * than it. As much as looks right in either mode when absent.
   */
  accentChroma?: number;
}

/** A recipe with neighbouring hues, the kind that most reliably looks good. */
export const DEFAULT_THEME_RECIPE: Omit<GlassThemeRecipe, 'seed'> = {
  hueSpread: 0.25,
  vividness: 0.65,
  depth: 0.4,
};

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

/** The light or the dark seed of the theme `recipe` describes. */
export function generateGlassThemeSeed(recipe: GlassThemeRecipe, isLight: boolean): GlassThemeSeed {
  const random = randomSource(recipe.seed);
  const vividness = Math.max(0, Math.min(1, recipe.vividness));
  const depth = Math.max(0, Math.min(1, recipe.depth));
  // Drawn even when the recipe names the hue, so the rest of the seed's choices stay the same.
  const drawnHue = random() * 360;
  const root = recipe.hue ?? drawnHue;
  // The second hue falls somewhere inside the spread and the spark near its far edge, on a
  // random side of the root, so the spark is the hue farthest from the dominant one.
  const reach = 180 * Math.max(0, Math.min(1, recipe.hueSpread));
  const side = random() < 0.5 ? 1 : -1;
  const hues = [root, root + side * reach * (0.25 + 0.35 * random()), root + side * reach * (0.75 + 0.25 * random())];

  // The wallpaper flows from one corner to the opposite one: points are ranked by how far along
  // that diagonal they lie, and the hues take them in order, so each hue covers one region.
  const flowX = random() < 0.5 ? 1 : -1;
  const flowY = random() < 0.5 ? 1 : -1;
  const ranked = [0, 1, 2, 3, 4, 5, 6, 7, 8]
    .map(point => ({ point, along: flowX * ((point % 3) - 1) + flowY * (Math.floor(point / 3) - 1) + random() * 0.5 }))
    .sort((a, b) => a.along - b.along);

  // Light pools where the spark is and falls away from it, so a dark wallpaper has near-black
  // corners and one bright region for the glass to show through.
  const glow = ranked[8].point;
  const glowDistance = (point: number): number =>
    Math.hypot((point % 3) - (glow % 3), Math.floor(point / 3) - Math.floor(glow / 3)) / Math.hypot(2, 2);
  const baseLightness = isLight ? 0.95 - 0.1 * depth : 0.12 + 0.16 * depth;
  const glowLift = isLight ? -0.05 : 0.2;
  const mostChroma = recipe.accentChroma ?? Infinity;
  const baseChroma = Math.min(mostChroma, isLight ? 0.02 + 0.07 * vividness : 0.05 + 0.13 * vividness);
  const wallpaper: string[] = new Array<string>(9);
  ranked.forEach(({ point }, rank) => {
    const role = rank < DOMINANT_POINTS ? 0 : rank < DOMINANT_POINTS + SECONDARY_POINTS ? 1 : 2;
    // A little variation so no two points match.
    const lightness = baseLightness + glowLift * Math.pow(1 - glowDistance(point), 1.6) + (random() - 0.5) * 0.03;
    // The spark is the most saturated; the dominant hue is the calmest, since it covers the most area.
    const chroma = baseChroma * (role === 2 ? 1.25 : role === 1 ? 1.0 : 0.85);
    wallpaper[point] = oklchToHex(lightness, chroma, hues[role] + (random() - 0.5) * 14);
  });

  // Unless the recipe names one, the accent shares the spark's hue. What makes it stand out is
  // its lightness and chroma against the wallpaper, which hold whatever the hue.
  const accentHue = recipe.accentHue ?? hues[2];
  const accent = isLight ? oklchToHex(0.56, Math.min(mostChroma, 0.19), accentHue) : oklchToHex(0.85, Math.min(mostChroma, 0.15), accentHue);
  // Cards take the dominant hue, a step lighter than the wallpaper's dark end so they read as
  // coloured glass rather than as holes.
  const surface = oklchToHex(0.3, baseChroma * 0.9, root);
  return { isLight, wallpaper, accent, surface };
}

/** Both seeds of the theme `recipe` describes. */
export function generateGlassThemePair(recipe: GlassThemeRecipe): GlassThemePair {
  return { light: generateGlassThemeSeed(recipe, true), dark: generateGlassThemeSeed(recipe, false) };
}
