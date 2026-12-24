import { GLASS_THEME_PAIR, GlassThemePair } from 'glass_kit/src/GlassTheme';
import { generateGlassThemePair, GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';

export interface GalleryTheme {
  /** Name shown in a list of themes. */
  label: string;
  /** Two-character name for the header selector. */
  shortLabel: string;
  /** What the theme is made from, light and dark. Which of the two shows is the appearance, not the theme. */
  pair: GlassThemePair;
}

/** A theme made by the generator from a recipe, which is all there is to keep of it. */
function generated(label: string, shortLabel: string, recipe: GlassThemeRecipe): GalleryTheme {
  return { label, shortLabel, pair: generateGlassThemePair(recipe) };
}

/** The themes a visitor can switch between. */
export const GALLERY_THEMES: readonly GalleryTheme[] = [
  {
    label: 'Tahoe Aurora',
    shortLabel: '极光',
    pair: {
      dark: {
        isLight: false,
        wallpaper: ['#F2546B', '#946BDB', '#2970F5', '#EB7580', '#6B7AD1', '#2E80F0', '#703DB8', '#424CC7', '#5C38D6'],
        // An aurora's green: the one hue this pink-to-blue wallpaper does not already hold, so it reads on all of it.
        accent: '#5EEAD4',
      },
      // The same sky by day: each point keeps its hue, at a third of its chroma.
      light: {
        isLight: true,
        wallpaper: ['#FED5D6', '#E0D3FE', '#C1D8FF', '#FDDBDC', '#D0D8FA', '#C5DCFD', '#D1C3F2', '#BDC9F9', '#C6C6FB'],
        accent: '#1D8678',
      },
    },
  },
  // The kit's own theme, which a control outside any provider draws with: one theme, not a copy of it.
  { label: 'Classic Glass', shortLabel: '经典', pair: GLASS_THEME_PAIR },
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
