import { GlassTheme, GlassThemeSeed, glassThemeOf, makeGlassTheme } from 'glass_kit/src/GlassTheme';
import { GlassThemeRecipe, generateGlassThemeSeed } from 'glass_kit/src/GlassThemeGenerator';
import { CUSTOM_THEME_INDEX, GALLERY_THEMES } from './themes';

/** The theme a selection shows, and the seed it was made from, whose accent is the theme's own. */
export interface ResolvedGalleryTheme {
  theme: GlassTheme;
  seed: GlassThemeSeed;
}

/**
 * Finds the theme a selection shows: the catalog's, or in the custom slot the one a recipe
 * generates, made again with the accent the visitor picked if there is one. The theme is the
 * same object until the selection, the recipe or the accent changes, so nothing that draws from
 * it is told of a change that is none.
 */
export class GalleryThemeResolver {
  // The seed the custom recipe generates, kept until the recipe is replaced.
  private customSeed?: { recipe: GlassThemeRecipe; seed: GlassThemeSeed };
  // The last theme made here rather than taken from the catalog, kept until its seed or its accent changes.
  private madeTheme?: { seed: GlassThemeSeed; accent: string | undefined; theme: GlassTheme };

  /** The seed `customRecipe` generates, the same object for as long as the recipe is. */
  private customSeedOf(customRecipe: GlassThemeRecipe): GlassThemeSeed {
    if (this.customSeed?.recipe !== customRecipe) {
      this.customSeed = { recipe: customRecipe, seed: generateGlassThemeSeed(customRecipe) };
    }
    return this.customSeed.seed;
  }

  /**
   * `themeIndex` is into `GALLERY_THEMES`, or `CUSTOM_THEME_INDEX` for the theme `customRecipe`
   * generates. `accent` is the colour picked in place of the theme's own, if any.
   */
  resolve(themeIndex: number, customRecipe: GlassThemeRecipe, accent: string | undefined): ResolvedGalleryTheme {
    const entry = themeIndex === CUSTOM_THEME_INDEX ? undefined : GALLERY_THEMES[themeIndex] ?? GALLERY_THEMES[0];
    const seed = entry?.seed ?? this.customSeedOf(customRecipe);
    let theme = accent === undefined && entry !== undefined ? glassThemeOf(entry.seed) : undefined;
    if (theme === undefined) {
      if (this.madeTheme?.seed !== seed || this.madeTheme.accent !== accent) {
        this.madeTheme = { seed, accent, theme: makeGlassTheme(accent === undefined ? seed : { ...seed, accent }) };
      }
      theme = this.madeTheme.theme;
    }
    return { theme, seed };
  }
}
