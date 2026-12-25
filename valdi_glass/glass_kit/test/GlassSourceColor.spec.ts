import { oklchOf } from 'glass_kit/src/GlassColor';
import { sourceColorsOf, themeRecipeOf } from 'glass_kit/src/GlassSourceColor';
import { glassThemeOf } from 'glass_kit/src/GlassTheme';
import { auditGlassTheme } from 'glass_kit/src/GlassThemeAudit';
import { generateGlassThemePair } from 'glass_kit/src/GlassThemeGenerator';
import 'jasmine/src/jasmine';

/** Pixels of the given colours, each as many times as it says. */
function pixels(...parts: Array<[string, number, number?]>): Uint8Array {
  const bytes: number[] = [];
  for (const [hex, count, alpha] of parts) {
    const rgb = parseInt(hex.slice(1), 16);
    for (let i = 0; i < count; i++) {
      bytes.push(rgb >> 16, (rgb >> 8) & 255, rgb & 255, alpha ?? 255);
    }
  }
  return new Uint8Array(bytes);
}

const hueApart = (a: string, b: string): number => Math.abs(((oklchOf(a).hue - oklchOf(b).hue + 540) % 360) - 180);

describe('the source colours of a picture', () => {
  it('are its hues, the strongest first', () => {
    const [first, second, ...rest] = sourceColorsOf(pixels(['#1E6FD9', 600], ['#F0F0F0', 1000], ['#E0452B', 200]));
    expect(first).toBe('#1E6FD9');
    expect(second).toBe('#E0452B');
    expect(rest).toEqual([]);
  });

  it('do not hide a vivid shape behind a large dull one', () => {
    expect(sourceColorsOf(pixels(['#8FA3B5', 2000], ['#E0452B', 200]))[0]).toBe('#E0452B');
  });

  it('leave out a speck, and what is transparent', () => {
    expect(sourceColorsOf(pixels(['#1E6FD9', 1000], ['#E0452B', 5], ['#30D158', 900, 0]))).toEqual(['#1E6FD9']);
  });

  it('are each of a hue of its own, and no more than asked for', () => {
    const wheel = pixels(['#E0452B', 100], ['#E0602B', 100], ['#30A858', 100], ['#1E6FD9', 100], ['#A040C0', 100]);
    const colors = sourceColorsOf(wheel);
    expect(colors.length).toBe(3);
    colors.forEach((a, i) => colors.slice(i + 1).forEach(b => expect(hueApart(a, b)).toBeGreaterThanOrEqual(40)));
    expect(sourceColorsOf(wheel, 1)).toEqual([colors[0]]);
  });

  it('are the most common grey where there is no colour, and nothing where there is no picture', () => {
    expect(sourceColorsOf(pixels(['#9A9A9A', 300], ['#303030', 100]))).toEqual(['#9A9A9A']);
    expect(sourceColorsOf(new Uint8Array(0))).toEqual([]);
  });
});

describe('a theme made of a colour', () => {
  it('has its hue, light and dark', () => {
    for (const color of ['#1E6FD9', '#E0452B', '#30A858', '#6750A4', '#C9A227']) {
      const pair = generateGlassThemePair(themeRecipeOf(color));
      expect(hueApart(pair.light.accent, color)).toBeLessThan(6);
      expect(hueApart(pair.dark.accent, color)).toBeLessThan(6);
    }
  });

  it('is grey for a grey', () => {
    const pair = generateGlassThemePair(themeRecipeOf('#8A8A8A'));
    for (const seed of [pair.light, pair.dark]) {
      [seed.accent, ...seed.wallpaper].forEach(color => expect(oklchOf(color).chroma).toBeLessThan(0.01));
    }
  });

  it('holds every pair, whatever the colour', () => {
    const failing: string[] = [];
    for (const red of ['00', '55', 'AA', 'FF']) {
      for (const green of ['00', '55', 'AA', 'FF']) {
        for (const blue of ['00', '80', 'FF']) {
          const color = `#${red}${green}${blue}`;
          const pair = generateGlassThemePair(themeRecipeOf(color));
          for (const seed of [pair.light, pair.dark]) {
            auditGlassTheme(glassThemeOf(seed), seed)
              .filter(check => !check.passes)
              .forEach(check => failing.push(`${color} ${seed.isLight ? 'light' : 'dark'} ${check.pair}: ${check.contrast} < ${check.floor}`));
          }
        }
      }
    }
    expect(failing).toEqual([]);
  });
});
