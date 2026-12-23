import { DARK_GLASS_SEED, LIGHT_GLASS_SEED, darkGlassTheme, glassThemeOf, lightGlassTheme } from 'glass_kit/src/GlassTheme';
import { auditGlassTheme } from 'glass_kit/src/GlassThemeAudit';
import { DEFAULT_THEME_RECIPE } from 'glass_kit/src/GlassThemeGenerator';
import 'jasmine/src/jasmine';
import { GalleryThemeResolver } from 'valdi_tsx_app/src/theme/GalleryThemeResolver';
import { GALLERY_THEMES } from 'valdi_tsx_app/src/theme/themes';

// Every theme of the catalog, measured as the renderer draws it. Runs in the module's test
// target (//valdi_glass/valdi_tsx_app:test) and in node (valdi_glass/tools/run_kit_specs.sh).
describe('the gallery themes', () => {
  GALLERY_THEMES.forEach(entry => {
    it(`holds every pair for ${entry.label}`, () => {
      const failing = auditGlassTheme(glassThemeOf(entry.seed), entry.seed)
        .filter(check => !check.passes)
        .map(check => `${check.pair} over ${check.backdrop}: ${check.contrast} against ${check.floor}`);
      expect(failing).toEqual([]);
    });
  });

  it('shares the kit\'s own dark and light themes instead of making them again', () => {
    const seeds = GALLERY_THEMES.map(entry => entry.seed);
    expect(seeds).toContain(DARK_GLASS_SEED);
    expect(seeds).toContain(LIGHT_GLASS_SEED);
    expect(glassThemeOf(GALLERY_THEMES[seeds.indexOf(DARK_GLASS_SEED)].seed)).toBe(darkGlassTheme());
    expect(glassThemeOf(GALLERY_THEMES[seeds.indexOf(LIGHT_GLASS_SEED)].seed)).toBe(lightGlassTheme());
  });

  it('gives a selection the same theme every time it is shown', () => {
    const resolver = new GalleryThemeResolver();
    const recipe = { ...DEFAULT_THEME_RECIPE, seed: 7 };
    const first = resolver.resolve(3, recipe, undefined).theme;
    resolver.resolve(0, recipe, undefined);
    expect(resolver.resolve(3, recipe, undefined).theme).toBe(first);
  });
});
