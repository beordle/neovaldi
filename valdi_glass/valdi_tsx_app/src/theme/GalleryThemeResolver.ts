import { GlassThemePair } from 'glass_kit/src/GlassTheme';
import { GlassThemeRecipe, generateGlassThemePair } from 'glass_kit/src/GlassThemeGenerator';
import { CUSTOM_THEME_INDEX, GALLERY_THEMES } from './themes';

/** What a selection shows: the theme's pair of seeds, with its own accent and with the one picked in its place. */
export interface ResolvedGalleryTheme {
  /** The seeds to show. The same as `own` when no accent was picked. */
  pair: GlassThemePair;
  /** The theme as it is by itself, whose accents are its own. */
  own: GlassThemePair;
}

/**
 * Finds the theme a selection shows: the catalog's, or in the custom slot the one a recipe
 * generates, with the accent the visitor picked if there is one. The seeds are the same objects
 * until the selection, the recipe or the accent changes, so `glassThemeOf` solves each once and
 * nothing that draws from a theme is told of a change that is none.
 */
export class GalleryThemeResolver {
  // The pair the custom recipe generates, kept until the recipe is replaced.
  private custom?: { recipe: GlassThemeRecipe; pair: GlassThemePair };
  // The last pair given another accent, kept until its theme or its accent changes.
  private accented?: { own: GlassThemePair; accent: string; pair: GlassThemePair };

  private customPairOf(recipe: GlassThemeRecipe): GlassThemePair {
    if (this.custom?.recipe !== recipe) {
      this.custom = { recipe, pair: generateGlassThemePair(recipe) };
    }
    return this.custom.pair;
  }

  /**
   * `themeIndex` is into `GALLERY_THEMES`, or `CUSTOM_THEME_INDEX` for the theme `customRecipe`
   * generates. `accent` is the colour picked in place of the theme's own, if any.
   */
  resolve(themeIndex: number, customRecipe: GlassThemeRecipe, accent: string | undefined): ResolvedGalleryTheme {
    const own =
      themeIndex === CUSTOM_THEME_INDEX ? this.customPairOf(customRecipe) : (GALLERY_THEMES[themeIndex] ?? GALLERY_THEMES[0]).pair;
    if (accent === undefined) {
      return { pair: own, own };
    }
    if (this.accented?.own !== own || this.accented.accent !== accent) {
      this.accented = { own, accent, pair: { light: { ...own.light, accent }, dark: { ...own.dark, accent } } };
    }
    return { pair: this.accented.pair, own };
  }
}
