import { GLASS_THEME_PAIR, glassThemeOf } from 'glass_kit/src/GlassTheme';
import { auditGlassTheme } from 'glass_kit/src/GlassThemeAudit';
import { DEFAULT_THEME_RECIPE } from 'glass_kit/src/GlassThemeGenerator';
import 'jasmine/src/jasmine';
import { SWATCH_COLORS } from 'valdi_tsx_app/src/stores/SwatchStore';
import { GalleryThemeResolver } from 'valdi_tsx_app/src/theme/GalleryThemeResolver';
import { CUSTOM_THEME_INDEX, GALLERY_THEMES } from 'valdi_tsx_app/src/theme/themes';

// Every theme of the catalog, light and dark, measured as the renderer draws it. Runs in the
// module's test target (//valdi_glass/valdi_tsx_app:test) and in node
// (valdi_glass/tools/run_kit_specs.sh).
describe('the gallery themes', () => {
  GALLERY_THEMES.forEach(entry => {
    for (const side of ['light', 'dark'] as const) {
      it(`holds every pair for ${entry.label}, ${side}`, () => {
        const seed = entry.pair[side];
        expect(seed.isLight).toBe(side === 'light');
        const failing = auditGlassTheme(glassThemeOf(seed), seed)
          .filter(check => !check.passes)
          .map(check => `${check.pair} over ${check.backdrop}: ${check.contrast} against ${check.floor}`);
        expect(failing).toEqual([]);
      });
    }
  });

  it("shares the kit's own theme instead of making it again", () => {
    expect(GALLERY_THEMES.map(entry => entry.pair)).toContain(GLASS_THEME_PAIR);
  });

  it('gives a selection the same seeds every time it is shown', () => {
    const resolver = new GalleryThemeResolver();
    const recipe = { ...DEFAULT_THEME_RECIPE, seed: 7 };
    const first = resolver.resolve(3, recipe, undefined).pair;
    const custom = resolver.resolve(CUSTOM_THEME_INDEX, recipe, undefined).pair;
    resolver.resolve(0, recipe, undefined);
    expect(resolver.resolve(3, recipe, undefined).pair).toBe(first);
    expect(resolver.resolve(CUSTOM_THEME_INDEX, recipe, undefined).pair).toBe(custom);
  });

  it('gives both sides the accent that was picked, and still knows the theme\'s own', () => {
    const resolver = new GalleryThemeResolver();
    const recipe = { ...DEFAULT_THEME_RECIPE, seed: 7 };
    const accent = SWATCH_COLORS[1].hex;
    const { pair, own } = resolver.resolve(0, recipe, accent);
    expect([pair.light.accent, pair.dark.accent]).toEqual([accent, accent]);
    expect(own).toBe(GALLERY_THEMES[0].pair);
    expect(resolver.resolve(0, recipe, accent).pair).toBe(pair);
  });
});
