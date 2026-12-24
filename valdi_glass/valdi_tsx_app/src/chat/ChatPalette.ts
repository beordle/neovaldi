import { GlassTheme, GlassThemeSeed, glassThemeOf } from 'glass_kit/src/GlassTheme';

/** The colours of the chat screen: the theme its glass is made with, and what the page itself is painted with. */
export interface ChatPalette {
  theme: GlassTheme;
  /** The page behind the messages, which the conversation fades into under the bars. */
  page: string;
  pageFaded: string;
  pageClear: string;
  card: string;
  /** A bar that lets nothing behind it through. */
  solid: string;
  /** The body of ground glass: light enough on it that text reads over any picture. */
  ground: string;
  bubble: string;
  ink: string;
  dimInk: string;
  /** The mark of what is new: the divider and the count. */
  mark: string;
  markLine: string;
  onMark: string;
  /** The one opaque button of the composer. */
  action: string;
  onAction: string;
  /** Behind the chosen tab. */
  chosen: string;
}

const LIGHT_SEED: GlassThemeSeed = {
  isLight: true,
  wallpaper: ['#F6F5F2', '#F6F5F2', '#F6F5F2', '#F6F5F2', '#F6F5F2', '#F6F5F2', '#F6F5F2', '#F6F5F2', '#F6F5F2'],
  accent: '#B5462B',
};
const DARK_SEED: GlassThemeSeed = {
  isLight: false,
  wallpaper: ['#1C1B19', '#1C1B19', '#1C1B19', '#1C1B19', '#1C1B19', '#1C1B19', '#1C1B19', '#1C1B19', '#1C1B19'],
  accent: '#E0785A',
};

export function chatPalette(dark: boolean): ChatPalette {
  return dark
    ? {
        theme: glassThemeOf(DARK_SEED),
        page: '#1C1B19',
        pageFaded: 'rgba(28,27,25,0.86)',
        pageClear: 'rgba(28,27,25,0)',
        card: '#2B2927',
        solid: '#353230',
        ground: 'rgba(53,50,48,0.62)',
        bubble: '#3A3734',
        ink: '#F3F1ED',
        dimInk: '#A8A39B',
        mark: '#E0785A',
        markLine: 'rgba(224,120,90,0.5)',
        onMark: '#1C1B19',
        action: '#F3F1ED',
        onAction: '#151412',
        chosen: 'rgba(255,255,255,0.13)',
      }
    : {
        theme: glassThemeOf(LIGHT_SEED),
        page: '#F6F5F2',
        pageFaded: 'rgba(246,245,242,0.86)',
        pageClear: 'rgba(246,245,242,0)',
        card: '#EEEAE8',
        solid: '#FFFFFF',
        ground: 'rgba(255,255,255,0.5)',
        bubble: '#E2DDD8',
        ink: '#141413',
        dimInk: '#6E6A64',
        mark: '#B5462B',
        markLine: 'rgba(181,70,43,0.4)',
        onMark: '#FFFFFF',
        action: '#0E0E0D',
        onAction: '#FFFFFF',
        chosen: 'rgba(20,20,19,0.08)',
      };
}
