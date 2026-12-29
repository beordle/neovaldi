import { alphaOf, contrast, glassOver, lightness, oklchOf, oklchToHex, renderedOver, withAlpha } from 'glass_kit/src/GlassColor';
import {
  DARK_GLASS_SEED,
  GLASS_CONTRAST,
  GLASS_DIMMING,
  GlassThemeSeed,
  glassBackdrops,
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

/** The seeds of `count` recipes across everything the theme lab can ask for, half of them light. */
function generatedSeeds(count: number): Array<{ recipe: GlassThemeRecipe; seed: GlassThemeSeed }> {
  const random = randomSource(20261223);
  const made: Array<{ recipe: GlassThemeRecipe; seed: GlassThemeSeed }> = [];
  for (let i = 0; i < count; i++) {
    const recipe = { seed: Math.floor(random() * 100000), hueSpread: random(), vividness: random(), depth: random() };
    made.push({ recipe, seed: generateGlassThemeSeed(recipe, i % 2 === 1) });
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

  it('predicts a white-tinted glass over a dark wallpaper: mixed in display values', () => {
    expect(distance(glassOver('rgba(255,255,255,0.11)', '#19264E'), '#323E61')).toBeLessThan(3);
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
    for (const { recipe, seed } of generatedSeeds(200)) {
      for (const failure of failures(seed)) {
        failing.push(`seed ${recipe.seed} ${seed.isLight ? 'light' : 'dark'}: ${failure}`);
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
    for (const { seed } of generatedSeeds(200)) {
      const theme = makeGlassTheme(seed);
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

describe('OKLCH', () => {
  it('is read from a colour and written back as the same one', () => {
    for (const hex of ['#0A84FF', '#6750A4', '#FF453A', '#30D158', '#FFFFFF', '#000000', '#808080', '#16161E']) {
      const { lightness: l, chroma, hue } = oklchOf(hex);
      expect(distance(oklchToHex(l, chroma, hue), hex)).toBeLessThanOrEqual(1);
    }
  });

  it('ends in white and black, whatever the hue', () => {
    for (let hue = 0; hue < 360; hue += 30) {
      expect(oklchToHex(1, 0.2, hue)).toBe('#FFFFFF');
      expect(oklchToHex(0, 0.2, hue)).toBe('#000000');
    }
  });
});

describe('an accent used as text', () => {
  // Hues whose text on dark glass was a grey when it was mixed toward white to make it readable.
  for (const accent of ['#6750A4', '#AF52DE', '#5C38D6', '#0A84FF']) {
    it(`stays the colour it is: ${accent}`, () => {
      const own = oklchOf(accent);
      for (const seed of [DARK_SEED, LIGHT_SEED]) {
        const { accentText } = makeGlassTheme({ ...seed, accent });
        const text = oklchOf(accentText);
        const turned = Math.abs(((text.hue - own.hue + 540) % 360) - 180);
        expect(turned).toBeLessThan(4);
        // As much chroma as it had, or what a screen has left at that lightness.
        const most = oklchOf(oklchToHex(text.lightness, own.chroma, own.hue)).chroma;
        expect(text.chroma).toBeGreaterThan(Math.min(own.chroma, most) * 0.9);
      }
    });
  }
});

describe('an accent as glass on a light theme', () => {
  it('keeps the hue of the accent and is no greyer than white glass has to make it', () => {
    for (const accent of ['#1D8678', '#34C759', '#6750A4', '#FF9500', '#FF2D55']) {
      const seed = { ...LIGHT_SEED, accent };
      const theme = makeGlassTheme(seed);
      const card = glassOver(theme.surfaceTint, glassBackdrops(seed).middle);
      const before = oklchOf(renderedOver(withAlpha(theme.accent, 0.62), card)).chroma;
      for (const tint of [theme.accentTint, theme.selectionTint]) {
        const seen = oklchOf(renderedOver(tint, card));
        expect(seen.chroma).toBeGreaterThan(before * 1.3);
        expect(Math.abs(((seen.hue - oklchOf(accent).hue + 540) % 360) - 180)).toBeLessThan(25);
      }
    }
  });
});

describe('a scrim', () => {
  const themes = [
    { name: 'dark', seed: DARK_GLASS_SEED },
    { name: 'light', seed: LIGHT_GLASS_SEED },
  ];

  themes.forEach(({ name, seed }) => {
    it(`leaves a card of the ${name} theme the share of its lightness that its dimming names`, () => {
      const theme = glassThemeOf(seed);
      const card = glassOver(theme.surfaceTint, glassBackdrops(seed).middle);
      const kept = (scrim: string): number => lightness(renderedOver(scrim, card)) / lightness(card);
      // To a hundredth or so: a dark card has few 8-bit steps of lightness to land on.
      expect(Math.abs(kept(theme.modalScrim) - GLASS_DIMMING.modal)).toBeLessThan(0.015);
      expect(Math.abs(kept(theme.sheetScrim) - GLASS_DIMMING.sheet)).toBeLessThan(0.015);
      // The alpha that names the same share when encoded values are blended dims far less here.
      expect(kept('rgba(0,0,0,0.32)')).toBeGreaterThan(GLASS_DIMMING.modal + 0.09);
      expect(alphaOf(theme.modalScrim)).toBeGreaterThan(alphaOf(theme.sheetScrim));
    });
  });

  it('is denser over a light page than over a dark one, for the same dimming', () => {
    expect(alphaOf(lightGlassTheme().modalScrim)).toBeGreaterThan(alphaOf(darkGlassTheme().modalScrim));
  });
});

describe('a knob and the lens it turns into', () => {
  it('keep the look where the look holds', () => {
    for (const theme of [darkGlassTheme(), lightGlassTheme()]) {
      expect(theme.lensTint).toBe('rgba(255,255,255,0.12)');
      expect(theme.knobShadow).toBe('0 1 4 rgba(0,0,0,0.24)');
    }
  });

  it('show on the card they are on: the lens by its lift on dark glass, the knob by its shadow on light', () => {
    const darkCard = glassOver(darkGlassTheme().surfaceTint, glassBackdrops(DARK_GLASS_SEED).middle);
    expect(contrast(renderedOver(darkGlassTheme().lensTint, darkCard), darkCard)).toBeGreaterThan(GLASS_CONTRAST.step);
    const lightCard = glassOver(lightGlassTheme().surfaceTint, glassBackdrops(LIGHT_GLASS_SEED).middle);
    expect(contrast(renderedOver('rgba(0,0,0,0.24)', lightCard), lightCard)).toBeGreaterThan(GLASS_CONTRAST.step);
  });

  it('get a deeper shadow on a light card so bright that the look would not show', () => {
    // A light theme whose glass is asked to be nearly opaque white is as bright as a card gets.
    const seed: GlassThemeSeed = { isLight: true, wallpaper: Array(9).fill('#FFFFFF'), accent: '#0A84FF' };
    const theme = makeGlassTheme(seed);
    const card = glassOver(theme.surfaceTint, glassBackdrops(seed).middle);
    const shadow = theme.knobShadow.slice(theme.knobShadow.indexOf('rgba'));
    expect(contrast(renderedOver(shadow, card), card)).toBeGreaterThanOrEqual(GLASS_CONTRAST.step);
  });
});

describe('the content of a disabled control', () => {
  /** The contrast of primary text at `opacity` on a card of the theme `seed` makes, over the wallpaper's hardest end. */
  function onCard(seed: GlassThemeSeed, opacity: number): number {
    const theme = makeGlassTheme(seed);
    const card = glassOver(theme.surfaceTint, glassBackdrops(seed).hardest);
    return contrast(renderedOver(withAlpha(theme.primaryText, opacity), card), card);
  }

  it('keeps the look where the look holds: white at 0.38 reads on dark glass', () => {
    expect(darkGlassTheme().disabledOpacity).toBe(0.38);
    expect(onCard(DARK_GLASS_SEED, 0.38)).toBeGreaterThanOrEqual(GLASS_CONTRAST.disabled);
  });

  it('is more opaque on light glass, where ink at 0.38 could not be made out', () => {
    // Blended in linear light, a translucent dark over a light ground is far weaker than its alpha says.
    expect(onCard(LIGHT_GLASS_SEED, 0.38)).toBeLessThan(GLASS_CONTRAST.disabled);
    const { disabledOpacity } = lightGlassTheme();
    expect(disabledOpacity).toBeGreaterThan(0.38);
    expect(onCard(LIGHT_GLASS_SEED, disabledOpacity)).toBeGreaterThanOrEqual(GLASS_CONTRAST.disabled);
  });

  it('is made out, and is not taken for secondary text, in every theme', () => {
    const seeds = [DARK_GLASS_SEED, LIGHT_GLASS_SEED, ...generatedSeeds(60).map(({ seed }) => seed)];
    for (const seed of seeds) {
      const theme = makeGlassTheme(seed);
      expect(theme.disabledOpacity).toBeLessThan(alphaOf(theme.secondaryText));
      const checks = auditGlassTheme(theme, seed).filter(check => check.pair.indexOf('disabled content') === 0);
      // On each of two backdrops: eight surfaces a control is on, and six where it meets secondary text.
      expect(checks.length).toBe(28);
      expect(checks.filter(check => !check.passes).map(check => check.pair)).toEqual([]);
    }
  });

  it('has a floor below that of a label and a gap that is a visible step', () => {
    expect(GLASS_CONTRAST.disabled).toBeLessThan(GLASS_CONTRAST.label);
    expect(GLASS_CONTRAST.disabled).toBeGreaterThan(GLASS_CONTRAST.raised);
    expect(GLASS_CONTRAST.dimmed).toBeGreaterThan(GLASS_CONTRAST.step);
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

describe('a control under the pointer', () => {
  /** A glass of this tint as it is drawn on the theme's card, over the middle of the wallpaper. */
  function onCard(seed: GlassThemeSeed, tint: string): string {
    const theme = makeGlassTheme(seed);
    return renderedOver(tint, glassOver(theme.surfaceTint, glassBackdrops(seed).middle));
  }

  const TINTS = [
    ['controlTint', 'controlTintHover', 'primaryText'],
    ['surfaceTint', 'surfaceTintHover', 'primaryText'],
    ['chromeTint', 'chromeTintHover', 'primaryText'],
    ['accentTint', 'accentTintHover', 'onAccentTint'],
    ['destructiveTint', 'destructiveTintHover', 'onDestructiveTint'],
    ['positiveTint', 'positiveTintHover', 'onPositiveTint'],
    ['warningTint', 'warningTintHover', 'onWarningTint'],
  ] as const;
  const FILLS = [
    ['accent', 'accentHover', 'onAccent'],
    ['destructive', 'destructiveHover', 'onDestructive'],
    ['positive', 'positiveHover', 'onPositive'],
    ['warning', 'warningHover', 'onWarning'],
  ] as const;

  it('has a floor that shows and is less than a recess', () => {
    // 1.06 measured as a step nobody saw; a hover that reached `step` would read as a recess.
    expect(GLASS_CONTRAST.hover).toBeGreaterThan(1.08);
    expect(GLASS_CONTRAST.hover).toBeLessThan(GLASS_CONTRAST.step);
  });

  it('changes a tinted glass on a card by a step that shows, and its text still reads', () => {
    for (const seed of [DARK_SEED, LIGHT_SEED]) {
      const theme = makeGlassTheme(seed);
      for (const [rest, hover, on] of TINTS) {
        const resting = onCard(seed, theme[rest]);
        const hovered = onCard(seed, theme[hover]);
        expect(contrast(hovered, resting)).toBeGreaterThanOrEqual(GLASS_CONTRAST.hover);
        expect(contrast(renderedOver(theme[on], hovered), hovered)).toBeGreaterThanOrEqual(GLASS_CONTRAST.text);
      }
    }
  });

  it('changes an opaque fill by a step that shows, and its label still reads', () => {
    for (const seed of [DARK_SEED, LIGHT_SEED]) {
      const theme = makeGlassTheme(seed);
      for (const [rest, hover, on] of FILLS) {
        expect(contrast(theme[hover], theme[rest])).toBeGreaterThanOrEqual(GLASS_CONTRAST.hover);
        expect(contrast(theme[on], theme[hover])).toBeGreaterThanOrEqual(GLASS_CONTRAST.label);
        expect(alphaOf(theme[hover])).toBe(1);
      }
    }
  });

  it('leaves the glass translucent', () => {
    for (const seed of [DARK_SEED, LIGHT_SEED]) {
      const theme = makeGlassTheme(seed);
      for (const [rest, hover] of TINTS) {
        // The same, or on light glass a little more of a coloured tint: never less, never opaque.
        expect(alphaOf(theme[hover])).toBeGreaterThanOrEqual(alphaOf(theme[rest]));
        expect(alphaOf(theme[hover])).toBeLessThan(alphaOf(theme[rest]) + 0.121);
      }
    }
    for (const { seed } of generatedSeeds(200)) {
      const theme = makeGlassTheme(seed);
      for (const [, hover] of TINTS) {
        expect(alphaOf(theme[hover])).toBeLessThan(0.861);
      }
    }
  });

  it('lifts a tint further off the card where its text allows, and sinks it where it does not', () => {
    const dark = makeGlassTheme(DARK_SEED);
    const light = makeGlassTheme(LIGHT_SEED);
    // The neutral control: lighter on dark glass, darker on light glass.
    expect(lightness(onCard(DARK_SEED, dark.controlTintHover))).toBeGreaterThan(lightness(onCard(DARK_SEED, dark.controlTint)));
    expect(lightness(onCard(LIGHT_SEED, light.controlTintHover))).toBeLessThan(lightness(onCard(LIGHT_SEED, light.controlTint)));
    // Whichever way a role's tint went, the text on it lost nothing it needs.
    for (const [rest, hover, on] of TINTS) {
      const hovered = onCard(DARK_SEED, dark[hover]);
      expect(dark[hover]).not.toBe(dark[rest]);
      expect(contrast(renderedOver(dark[on], hovered), hovered)).toBeGreaterThanOrEqual(GLASS_CONTRAST.text);
    }
  });

  it('deepens a platter under a finger, and half as far under the pointer', () => {
    for (const seed of [DARK_SEED, LIGHT_SEED]) {
      const theme = makeGlassTheme(seed);
      const card = glassOver(theme.surfaceTint, glassBackdrops(seed).middle);
      const rest = renderedOver(theme.platterFill, card);
      const hover = renderedOver(theme.platterHoverFill, card);
      const pressed = renderedOver(theme.platterPressedFill, card);
      expect(contrast(pressed, rest)).toBeGreaterThanOrEqual(GLASS_CONTRAST.press);
      expect(alphaOf(theme.platterHoverFill)).toBeCloseTo((alphaOf(theme.platterFill) + alphaOf(theme.platterPressedFill)) / 2, 2);
      expect(alphaOf(theme.platterFill)).toBeLessThan(alphaOf(theme.platterHoverFill));
      expect(alphaOf(theme.platterHoverFill)).toBeLessThan(alphaOf(theme.platterPressedFill));
      expect(contrast(renderedOver(theme.primaryText, hover), hover)).toBeGreaterThanOrEqual(GLASS_CONTRAST.text);
    }
  });

  it('washes a card by a step that shows', () => {
    for (const seed of [DARK_SEED, LIGHT_SEED]) {
      const theme = makeGlassTheme(seed);
      const card = glassOver(theme.surfaceTint, glassBackdrops(seed).middle);
      expect(contrast(renderedOver(theme.hoverWash, card), card)).toBeGreaterThanOrEqual(GLASS_CONTRAST.hover);
    }
  });
});
