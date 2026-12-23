import { averageColor, lighten, luminance, readableOn, rgbNumber, shade, withAlpha } from './GlassColor';

/**
 * Colors a glass control draws with on top of a wallpaper. A control takes the theme of the
 * `GlassThemeProvider` around it, or the one given as its `theme` property, which lets one
 * screen mix light and dark surfaces.
 */
export interface GlassTheme {
  /** Whether the wallpaper behind the controls is light. */
  isLight: boolean;
  /** The nine control colours of the wallpaper's mesh gradient, as `MeshGradient.meshColors` takes them. */
  wallpaper: readonly number[];
  primaryText: string;
  secondaryText: string;
  /** Tint of a large glass surface such as a card. */
  surfaceTint: string;
  /** Fill of a recessed track (segmented control, slider). */
  trackFill: string;
  /** Fill of a flat secondary control such as a step button. */
  controlFill: string;
  /** Fill of a recess drawn on a glass surface (a tile, a key), and the same while a finger is on it. */
  platterFill: string;
  platterPressedFill: string;
  /** Tint of a raised glass selection pill. */
  selectionTint: string;
  /** Tint of floating chrome such as a tab bar. */
  chromeTint: string;
  /** Tint of a panel that floats over the page and carries text: a sheet, an alert, a menu, a toast. */
  panelTint: string;
  /** A hairline between two things on the same surface. */
  separator: string;
  /** Fill of a knob that rides on a track. It carries a shadow, which is what shows it on a light surface. */
  thumbFill: string;
  /** The colour of what is on, selected or the main action. */
  accent: string;
  /** Text and icons on a fill of `accent`. */
  onAccent: string;
  /**
   * The accent as the colour of text or an icon on a glass surface: a value, a link, a chosen row's
   * mark. A mid-tone accent that suits a fill is too dark to read on dark glass, so this is lighter there.
   */
  accentText: string;
  /** Tint of a glass button carrying the main action. */
  accentTint: string;
  /** The colour of an action that deletes or cannot be undone. The same in every theme. */
  destructive: string;
  /** `destructive` as the colour of text or an icon on a glass surface: lighter on dark glass, where the fill colour does not read. */
  destructiveText: string;
  /** The colour of something that went well or is ready. The same in every theme. */
  positive: string;
  /** The colour of something that needs attention. The same in every theme. */
  warning: string;
  /** Text and icons on a fill of `destructive`, `positive` or `warning`. */
  onStatus: string;
}

/**
 * What distinguishes one theme from another. Everything else a control draws with is derived
 * from these by `makeGlassTheme`.
 */
export interface GlassThemeSeed {
  isLight: boolean;
  /** Nine `#RRGGBB` colours of the wallpaper, row by row from the top left. */
  wallpaper: readonly string[];
  accent: string;
  /**
   * How glass surfaces are tinted. `frosted` (the default) is a neutral milky white that lets the
   * wallpaper through. `deep` tints them with a darkened wallpaper colour, so cards read as
   * coloured glass with crisp white text, and marks the selection with the accent. Only a dark
   * theme can be `deep`; a light one is frosted whatever this says.
   */
  surfaces?: 'frosted' | 'deep';
  /** The colour `deep` surfaces are tinted with. Defaults to the colour the wallpaper averages to. */
  surface?: string;
}

const DESTRUCTIVE = '#FF453A';
const POSITIVE = '#30D158';
const WARNING = '#FF9F0A';

const DARK_SURFACES = {
  primaryText: '#FFFFFF',
  secondaryText: 'rgba(255,255,255,0.62)',
  surfaceTint: 'rgba(255,255,255,0.11)',
  trackFill: 'rgba(255,255,255,0.10)',
  controlFill: 'rgba(255,255,255,0.20)',
  platterFill: 'rgba(255,255,255,0.10)',
  platterPressedFill: 'rgba(255,255,255,0.20)',
  selectionTint: 'rgba(255,255,255,0.20)',
  chromeTint: 'rgba(20,24,38,0.46)',
  panelTint: 'rgba(22,26,42,0.80)',
  separator: 'rgba(255,255,255,0.16)',
  thumbFill: '#FFFFFF',
};

const LIGHT_SURFACES = {
  primaryText: '#16161E',
  secondaryText: 'rgba(22,22,30,0.56)',
  surfaceTint: 'rgba(255,255,255,0.44)',
  trackFill: 'rgba(0,0,0,0.06)',
  controlFill: 'rgba(0,0,0,0.10)',
  platterFill: 'rgba(0,0,0,0.055)',
  platterPressedFill: 'rgba(0,0,0,0.11)',
  selectionTint: 'rgba(255,255,255,0.82)',
  chromeTint: 'rgba(255,255,255,0.62)',
  panelTint: 'rgba(255,255,255,0.84)',
  separator: 'rgba(0,0,0,0.10)',
  thumbFill: '#FFFFFF',
};

/** The surface tints of a `deep` dark theme. */
function deepSurfaces(seed: GlassThemeSeed): typeof DARK_SURFACES {
  const surface = seed.surface ?? averageColor(seed.wallpaper);
  return {
    ...DARK_SURFACES,
    surfaceTint: withAlpha(surface, 0.44),
    chromeTint: withAlpha(shade(surface, 0.65), 0.6),
    panelTint: withAlpha(shade(surface, 0.55), 0.84),
    trackFill: 'rgba(0,0,0,0.26)',
    controlFill: 'rgba(255,255,255,0.13)',
    // On coloured glass a recess is darker than the surface, not lighter.
    platterFill: 'rgba(0,0,0,0.24)',
    platterPressedFill: 'rgba(0,0,0,0.38)',
  };
}

/** The accent made legible as text: lighter on dark glass, darker on light glass, when it is not already. */
function accentAsText(accent: string, isLight: boolean): string {
  const brightness = luminance(accent);
  if (isLight) {
    return brightness > 0.3 ? shade(accent, 0.62) : accent;
  }
  return brightness < 0.4 ? lighten(accent, 0.5) : accent;
}

export function makeGlassTheme(seed: GlassThemeSeed): GlassTheme {
  const deep = seed.surfaces === 'deep' && !seed.isLight;
  const surfaces = seed.isLight ? LIGHT_SURFACES : deep ? deepSurfaces(seed) : DARK_SURFACES;
  return {
    ...surfaces,
    isLight: seed.isLight,
    wallpaper: seed.wallpaper.map(rgbNumber),
    selectionTint: deep ? withAlpha(seed.accent, 0.42) : surfaces.selectionTint,
    accent: seed.accent,
    onAccent: readableOn(seed.accent),
    accentText: accentAsText(seed.accent, seed.isLight),
    accentTint: withAlpha(seed.accent, 0.62),
    destructive: DESTRUCTIVE,
    destructiveText: seed.isLight ? shade(DESTRUCTIVE, 0.85) : lighten(DESTRUCTIVE, 0.45),
    positive: POSITIVE,
    warning: WARNING,
    onStatus: '#FFFFFF',
  };
}

const SYSTEM_BLUE = '#0A84FF';

/** The dark theme a control falls back to outside any `GlassThemeProvider`. */
export const DARK_GLASS_THEME: GlassTheme = makeGlassTheme({
  isLight: false,
  wallpaper: ['#0D0F24', '#1A1F47', '#0A142E', '#2E1442', '#17335C', '#0F2447', '#0A0D1A', '#24173D', '#0D1224'],
  accent: SYSTEM_BLUE,
});

export const LIGHT_GLASS_THEME: GlassTheme = makeGlassTheme({
  isLight: true,
  wallpaper: ['#F2D9E0', '#D6E6FC', '#CCEDFA', '#F7E3CC', '#E0DBFA', '#C2E0FC', '#E6DBF5', '#D6EBFA', '#E0D1F2'],
  accent: SYSTEM_BLUE,
});
