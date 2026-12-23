import { DARK_GLASS_SEED, GlassThemeSeed, LIGHT_GLASS_SEED } from 'glass_kit/src/GlassTheme';
import { generateGlassThemeSeed, GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';

export interface GalleryTheme {
  /** Name shown in a list of themes. */
  label: string;
  /** Two-character name for the header selector. */
  shortLabel: string;
  /**
   * What the theme is made from. `glassThemeOf(seed)` is the theme with its own accent, made
   * when the theme is first shown; the root makes it again with another accent when the visitor
   * picks one.
   */
  seed: GlassThemeSeed;
}

function seeded(label: string, shortLabel: string, seed: GlassThemeSeed): GalleryTheme {
  return { label, shortLabel, seed };
}

/** A dark theme made by the generator from a recipe, which is all there is to keep of it. */
function generated(label: string, shortLabel: string, recipe: Omit<GlassThemeRecipe, 'isLight'>): GalleryTheme {
  return seeded(label, shortLabel, generateGlassThemeSeed({ ...recipe, isLight: false }));
}

/** The themes a visitor can switch between. Each is a wallpaper, an accent and whether it is light. */
export const GALLERY_THEMES: readonly GalleryTheme[] = [
  seeded('Tahoe Aurora', '极光', {
    isLight: false,
    wallpaper: ['#F2546B', '#946BDB', '#2970F5', '#EB7580', '#6B7AD1', '#2E80F0', '#703DB8', '#424CC7', '#5C38D6'],
    // An aurora's green: the one hue this pink-to-blue wallpaper does not already hold, so it reads on all of it.
    accent: '#5EEAD4',
  }),
  // The kit's own two themes, which a control outside any provider draws with: one theme each, not two.
  seeded('Midnight Glass', '暗夜', DARK_GLASS_SEED),
  seeded('Morning Mist', '晨雾', LIGHT_GLASS_SEED),
  generated('Abyss', '深海', { seed: 12, hue: 205, accentHue: 180, hueSpread: 0.5, vividness: 0.7, depth: 0.45 }),
  generated('Ember', '余烬', { seed: 10, hue: 40, accentHue: 75, hueSpread: 0.5, vividness: 0.75, depth: 0.45 }),
  generated('Moss', '森野', { seed: 15, hue: 155, accentHue: 125, hueSpread: 0.2, vividness: 0.55, depth: 0.45 }),
  generated('Neon', '霓虹', { seed: 8, hue: 315, accentHue: 340, hueSpread: 0.5, vividness: 0.8, depth: 0.45 }),
];

/** A seed for a generated theme, drawn at random. */
export function newThemeSeed(): number {
  return Math.floor(Math.random() * 100000);
}

/** `themeIndex` of the theme the visitor generated; it follows the catalog in the header selector. */
export const CUSTOM_THEME_INDEX = GALLERY_THEMES.length;
export const CUSTOM_THEME_LABEL = '自定';
