/** Colour arithmetic for themes. Colours are `#RRGGBB` strings. */

function channel(hex: string, index: number): number {
  return parseInt(hex.slice(1 + index * 2, 3 + index * 2), 16);
}

/** `hex` as the 0xRRGGBB number the mesh gradient takes. */
export function rgbNumber(hex: string): number {
  return parseInt(hex.slice(1, 7), 16);
}

/** `hex` at `alpha` (0 to 1), as an `rgba()` string. */
export function withAlpha(hex: string, alpha: number): string {
  return `rgba(${channel(hex, 0)},${channel(hex, 1)},${channel(hex, 2)},${alpha})`;
}

/** Relative luminance of `hex`, 0 (black) to 1 (white), as WCAG defines it. */
export function luminance(hex: string): number {
  const linear = (index: number): number => {
    const c = channel(hex, index) / 255;
    return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * linear(0) + 0.7152 * linear(1) + 0.0722 * linear(2);
}

/** The text colour that reads best on a fill of `hex`: near-black on a bright fill, white on a dark one. */
export function readableOn(hex: string): string {
  // White stays on saturated mid-tone fills such as a system blue, where it is the convention;
  // only a fill this bright needs dark text.
  return luminance(hex) > 0.35 ? '#10131A' : '#FFFFFF';
}

function hexOf(red: number, green: number, blue: number): string {
  const byte = (value: number): string => {
    const clamped = Math.max(0, Math.min(255, Math.round(value)));
    return (clamped < 16 ? '0' : '') + clamped.toString(16).toUpperCase();
  };
  return `#${byte(red)}${byte(green)}${byte(blue)}`;
}

/** The average of `colors`. */
export function averageColor(colors: readonly string[]): string {
  const sum = [0, 1, 2].map(index => colors.reduce((total, hex) => total + channel(hex, index), 0));
  return hexOf(sum[0] / colors.length, sum[1] / colors.length, sum[2] / colors.length);
}

/** `hex` with its brightness multiplied by `factor`: below 1 darkens it, keeping its hue. */
export function shade(hex: string, factor: number): string {
  return hexOf(channel(hex, 0) * factor, channel(hex, 1) * factor, channel(hex, 2) * factor);
}

/** `hex` mixed toward white by `amount`, from 0 (unchanged) to 1 (white). */
export function lighten(hex: string, amount: number): string {
  const value = rgbNumber(hex);
  const mix = (channel: number): number => Math.round(channel + (255 - channel) * amount);
  const rgb = (mix((value >> 16) & 0xff) << 16) | (mix((value >> 8) & 0xff) << 8) | mix(value & 0xff);
  return `#${rgb.toString(16).padStart(6, '0').toUpperCase()}`;
}
