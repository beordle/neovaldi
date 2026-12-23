import { contrast, glassOver, renderedOver } from 'glass_kit/src/GlassColor';
import {
  DARK_GLASS_SEED,
  GLASS_CONTRAST,
  GlassThemeSeed,
  LIGHT_GLASS_SEED,
  darkGlassTheme,
  glassThemeOf,
  lightGlassTheme,
  makeGlassTheme,
} from 'glass_kit/src/GlassTheme';
import { auditGlassTheme } from 'glass_kit/src/GlassThemeAudit';
import { generateGlassThemeSeed, GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';
import 'jasmine/src/jasmine';

function channels(hex: string): number[] {
  return [1, 3, 5].map(at => parseInt(hex.slice(at, at + 2), 16));
}

/** The largest difference between two colours on any channel, out of 255. */
function distance(a: string, b: string): number {
  const ca = channels(a);
  return Math.max(...channels(b).map((value, index) => Math.abs(value - ca[index])));
}

/** The pairs of a theme that miss their floor, each as one line. */
function failures(seed: GlassThemeSeed): string[] {
  return auditGlassTheme(makeGlassTheme(seed), seed)
    .filter(check => !check.passes)
    .map(check => `${check.pair} over ${check.backdrop}: ${check.contrast} against ${check.floor}`);
}

/** The generator the theme lab's own seeds come from (mulberry32), so the recipes here are fixed. */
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

/** `count` recipes across everything the theme lab can ask for, half of them light. */
function recipes(count: number): GlassThemeRecipe[] {
  const random = randomSource(20261223);
  const made: GlassThemeRecipe[] = [];
  for (let i = 0; i < count; i++) {
    made.push({ seed: Math.floor(random() * 100000), isLight: i % 2 === 1, hueSpread: random(), vividness: random(), depth: random() });
  }
  return made;
}

const DARK_SEED: GlassThemeSeed = {
  isLight: false,
  wallpaper: ['#0D0F24', '#1A1F47', '#0A142E', '#2E1442', '#17335C', '#0F2447', '#0A0D1A', '#24173D', '#0D1224'],
  accent: '#0A84FF',
};
const LIGHT_SEED: GlassThemeSeed = {
  isLight: true,
  wallpaper: ['#F2D9E0', '#D6E6FC', '#CCEDFA', '#F7E3CC', '#E0DBFA', '#C2E0FC', '#E6DBF5', '#D6EBFA', '#E0D1F2'],
  accent: '#0A84FF',
};

describe('the rendering model', () => {
  // Each sample was read off a frame the renderer drew.
  it('predicts a translucent label on a light card', () => {
    const seen = renderedOver('rgba(22,22,30,0.56)', '#F2F0F2');
    expect(distance(seen, '#ACA8AD')).toBeLessThan(6);
    expect(Math.abs(contrast(seen, '#F2F0F2') - 2.08)).toBeLessThan(0.1);
  });

  it('predicts an accent tint over white glass', () => {
    expect(distance(renderedOver('rgba(10,132,255,0.62)', '#FFFFFF'), '#A6C0FF')).toBeLessThan(6);
  });

  it('predicts a white-tinted glass over a dark wallpaper', () => {
    expect(distance(glassOver('rgba(255,255,255,0.11)', '#19264E'), '#686F86')).toBeLessThan(6);
  });

  it('is not a blend of the sRGB values', () => {
    // Blending the encoded values would give #777278, far darker than what is drawn.
    expect(distance(renderedOver('rgba(22,22,30,0.56)', '#F2F0F2'), '#777278')).toBeGreaterThan(40);
  });
});

describe('a derived theme', () => {
  it('holds every pair for the kit dark theme', () => {
    expect(failures(DARK_SEED)).toEqual([]);
  });

  it('holds every pair for the kit light theme', () => {
    expect(failures(LIGHT_SEED)).toEqual([]);
  });

  it('holds every pair for 200 generated themes', () => {
    const failing: string[] = [];
    for (const recipe of recipes(200)) {
      for (const failure of failures(generateGlassThemeSeed(recipe))) {
        failing.push(`seed ${recipe.seed} ${recipe.isLight ? 'light' : 'dark'}: ${failure}`);
      }
    }
    expect(failing).toEqual([]);
  });

  it('holds every pair whatever accent a visitor picks', () => {
    const failing: string[] = [];
    for (const accent of ['#0A84FF', '#AF52DE', '#FF2D55', '#FF9500', '#30D158', '#5AC8FA', '#FFFFFF', '#000000']) {
      for (const seed of [DARK_SEED, LIGHT_SEED]) {
        for (const failure of failures({ ...seed, accent })) {
          failing.push(`${accent} ${seed.isLight ? 'light' : 'dark'}: ${failure}`);
        }
      }
    }
    expect(failing).toEqual([]);
  });

  it('keeps its glass translucent', () => {
    // A card over a dark wallpaper is the look, untouched; no card is denser than four fifths.
    const alpha = (tint: string): number => Number(tint.slice(tint.lastIndexOf(',') + 1, -1));
    expect(alpha(darkGlassTheme().surfaceTint)).toBe(0.44);
    expect(alpha(lightGlassTheme().surfaceTint)).toBe(0.44);
    for (const recipe of recipes(200)) {
      const theme = makeGlassTheme(generateGlassThemeSeed(recipe));
      expect(alpha(theme.surfaceTint)).toBeLessThan(0.801);
      expect(alpha(theme.accentTint)).toBeLessThan(0.861);
    }
  });

  it('gives a pastel tint dark text and a deep tint white text', () => {
    expect(lightGlassTheme().onAccentTint).toBe('#10131A');
    expect(darkGlassTheme().onAccentTint).toBe('#FFFFFF');
    expect(darkGlassTheme().onWarning).toBe('#10131A');
    expect(contrast(darkGlassTheme().onDestructive, darkGlassTheme().destructive)).toBeGreaterThan(GLASS_CONTRAST.label);
  });
});

describe('glassThemeOf', () => {
  it('makes the theme a seed makes', () => {
    expect(glassThemeOf(DARK_GLASS_SEED)).toEqual(makeGlassTheme({ ...DARK_GLASS_SEED }));
    expect(glassThemeOf(LIGHT_GLASS_SEED)).toEqual(makeGlassTheme({ ...LIGHT_GLASS_SEED }));
  });

  it('makes it once: the same seed is the same theme, so nothing drawing from it is told of a change', () => {
    const seed: GlassThemeSeed = { ...DARK_GLASS_SEED, accent: '#FF9F0A' };
    expect(glassThemeOf(seed)).toBe(glassThemeOf(seed));
    expect(darkGlassTheme()).toBe(glassThemeOf(DARK_GLASS_SEED));
    expect(lightGlassTheme()).toBe(glassThemeOf(LIGHT_GLASS_SEED));
  });

  it('keeps apart seeds that are different objects', () => {
    expect(glassThemeOf({ ...DARK_GLASS_SEED })).not.toBe(darkGlassTheme());
  });
});
