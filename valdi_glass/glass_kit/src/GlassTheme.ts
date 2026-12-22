/**
 * Colors a glass control draws with on top of a wallpaper. A control takes the theme of the
 * `GlassThemeProvider` around it, or the one given as its `theme` property, which lets one
 * screen mix light and dark surfaces.
 */
export interface GlassTheme {
  /** Whether the wallpaper behind the controls is light. */
  isLight: boolean;
  primaryText: string;
  secondaryText: string;
  /** Tint of a large glass surface such as a card. */
  surfaceTint: string;
  /** Fill of a recessed track (segmented control, slider). */
  trackFill: string;
  /** Fill of a flat secondary control such as a step button. */
  controlFill: string;
  /** Tint of a raised glass selection pill. */
  selectionTint: string;
  /** Tint of floating chrome such as a tab bar. */
  chromeTint: string;
  accent: string;
}

export const DARK_GLASS_THEME: GlassTheme = {
  isLight: false,
  primaryText: '#FFFFFF',
  secondaryText: 'rgba(255,255,255,0.62)',
  surfaceTint: 'rgba(255,255,255,0.11)',
  trackFill: 'rgba(255,255,255,0.10)',
  controlFill: 'rgba(255,255,255,0.20)',
  selectionTint: 'rgba(255,255,255,0.20)',
  chromeTint: 'rgba(20,24,38,0.46)',
  accent: '#0A84FF',
};

export const LIGHT_GLASS_THEME: GlassTheme = {
  isLight: true,
  primaryText: '#16161E',
  secondaryText: 'rgba(22,22,30,0.56)',
  surfaceTint: 'rgba(255,255,255,0.44)',
  trackFill: 'rgba(0,0,0,0.06)',
  controlFill: 'rgba(0,0,0,0.10)',
  selectionTint: 'rgba(255,255,255,0.82)',
  chromeTint: 'rgba(255,255,255,0.62)',
  accent: '#0A84FF',
};
