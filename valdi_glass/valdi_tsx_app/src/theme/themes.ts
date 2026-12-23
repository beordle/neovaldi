import { GlassTheme, makeGlassTheme } from 'glass_kit/src/GlassTheme';
import { generateGlassThemeSeed, GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';

export interface GalleryTheme {
  /** Name shown in a list of themes. */
  label: string;
  /** Two-character name for the header selector. */
  shortLabel: string;
  theme: GlassTheme;
}

const SYSTEM_BLUE = '#0A84FF';

/** A dark theme made by the generator from a recipe, which is all there is to keep of it. */
function generated(label: string, shortLabel: string, recipe: Omit<GlassThemeRecipe, 'isLight'>): GalleryTheme {
  return { label, shortLabel, theme: makeGlassTheme(generateGlassThemeSeed({ ...recipe, isLight: false })) };
}

/** The themes a visitor can switch between. Each is a wallpaper, an accent and whether it is light. */
export const GALLERY_THEMES: readonly GalleryTheme[] = [
  {
    label: 'Tahoe Aurora',
    shortLabel: '极光',
    theme: makeGlassTheme({
      isLight: false,
      wallpaper: ['#F2546B', '#946BDB', '#2970F5', '#EB7580', '#6B7AD1', '#2E80F0', '#703DB8', '#424CC7', '#5C38D6'],
      accent: SYSTEM_BLUE,
    }),
  },
  {
    label: 'Midnight Glass',
    shortLabel: '暗夜',
    theme: makeGlassTheme({
      isLight: false,
      wallpaper: ['#0D0F24', '#1A1F47', '#0A142E', '#2E1442', '#17335C', '#0F2447', '#0A0D1A', '#24173D', '#0D1224'],
      accent: SYSTEM_BLUE,
    }),
  },
  {
    label: 'Morning Mist',
    shortLabel: '晨雾',
    theme: makeGlassTheme({
      isLight: true,
      wallpaper: ['#F2D9E0', '#D6E6FC', '#CCEDFA', '#F7E3CC', '#E0DBFA', '#C2E0FC', '#E6DBF5', '#D6EBFA', '#E0D1F2'],
      accent: SYSTEM_BLUE,
    }),
  },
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
