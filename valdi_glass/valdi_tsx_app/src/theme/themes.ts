import { GlassTheme, makeGlassTheme } from 'glass_kit/src/GlassTheme';

export interface GalleryTheme {
  /** Name shown in a list of themes. */
  label: string;
  /** Two-character name for the header selector. */
  shortLabel: string;
  theme: GlassTheme;
}

const SYSTEM_BLUE = '#0A84FF';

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
  {
    label: 'Abyss',
    shortLabel: '深海',
    theme: makeGlassTheme({
      isLight: false,
      wallpaper: ['#0B3B4A', '#0A4A5E', '#0E3F6B', '#0A2F52', '#12458A', '#1A3FA8', '#141A4A', '#2A2A8A', '#4A2FB0'],
      accent: '#5EEAD4',
      accentSelection: true,
    }),
  },
  {
    label: 'Ember',
    shortLabel: '余烬',
    theme: makeGlassTheme({
      isLight: false,
      wallpaper: ['#7A2E14', '#5A1E2E', '#3A1450', '#5E1A26', '#6A1A4A', '#B01A5E', '#3A1030', '#4A1456', '#5A1A7A'],
      accent: '#FFB14E',
      accentSelection: true,
    }),
  },
  {
    label: 'Moss',
    shortLabel: '森野',
    theme: makeGlassTheme({
      isLight: false,
      wallpaper: ['#14402E', '#1A5240', '#0E4A4A', '#1E4A2A', '#24583A', '#145A50', '#2A4A1A', '#1E4A30', '#0E3A3A'],
      accent: '#C6F24E',
      accentSelection: true,
    }),
  },
  {
    label: 'Neon',
    shortLabel: '霓虹',
    theme: makeGlassTheme({
      isLight: false,
      wallpaper: ['#3A0E5A', '#5A1470', '#14204A', '#2A1466', '#3A1E8A', '#12306E', '#0E3A5A', '#14506E', '#0E2A4A'],
      accent: '#FF7AE0',
      accentSelection: true,
    }),
  },
];

/** `themeIndex` of the theme the visitor generated; it follows the catalog in the header selector. */
export const CUSTOM_THEME_INDEX = GALLERY_THEMES.length;
export const CUSTOM_THEME_LABEL = '自定';
