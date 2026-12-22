import { systemFont, systemSemiboldFont } from 'valdi_core/src/SystemFont';

export const lightColors = {
  canvas: '#F2F2F7',
  surface: '#FFFFFF',
  recessed: '#E5E5EA',
  border: 'rgba(60, 60, 67, 0.19)',
  ink: '#171821',
  muted: '#63636E',
  disabled: '#797984',
  accent: '#2850C3',
  success: '#34C759',
  danger: '#AD2134',
  dangerSurface: '#FBE7E9',
  trackOff: 'rgba(60, 60, 67, 0.30)',
  trackSoft: 'rgba(116, 116, 128, 0.12)',
  trackSubtle: 'rgba(116, 116, 128, 0.08)',
  overlay: 'rgba(22, 22, 29, 0.36)',
  alert: 'rgba(249, 249, 252, 0.94)',
};

export type ColorTokens = typeof lightColors;

export const darkColors: ColorTokens = {
  canvas: '#000000',
  surface: '#1C1C1E',
  recessed: '#2C2C2E',
  border: 'rgba(84, 84, 88, 0.45)',
  ink: '#FFFFFF',
  muted: 'rgba(235, 235, 245, 0.60)',
  disabled: 'rgba(235, 235, 245, 0.30)',
  accent: '#4C7EFF',
  success: '#30D158',
  danger: '#FF453A',
  dangerSurface: 'rgba(255, 69, 58, 0.18)',
  trackOff: 'rgba(120, 120, 128, 0.36)',
  trackSoft: 'rgba(120, 120, 128, 0.24)',
  trackSubtle: 'rgba(120, 120, 128, 0.18)',
  overlay: 'rgba(0, 0, 0, 0.56)',
  alert: 'rgba(44, 44, 46, 0.92)',
};

export const colors = lightColors;

export function themeColors(dark = false): ColorTokens {
  return dark ? darkColors : lightColors;
}

export const radii = { group: 20, pill: 28, alert: 30 };
export const type = {
  body: systemFont(17),
  detail: systemFont(13),
  button: systemSemiboldFont(16),
  section: systemSemiboldFont(17),
  display: systemSemiboldFont(34),
};
