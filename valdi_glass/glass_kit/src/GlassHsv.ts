import { hexOf, rgbNumber } from './GlassColor';
import { clamp } from './GlassGeometry';

/**
 * A colour by its hue, saturation and brightness, each from 0 to 1. The hue goes round: 0 and 1
 * are both red. It is what a person picks a colour by; what is picked is a `#RRGGBB` string.
 */
export interface GlassHsv {
  hue: number;
  saturation: number;
  brightness: number;
}

/** The three channels of `hex`, from 0 to 1. */
export function channelsOf(hex: string): [number, number, number] {
  const value = rgbNumber(hex);
  return [((value >> 16) & 0xff) / 255, ((value >> 8) & 0xff) / 255, (value & 0xff) / 255];
}

/** The `#RRGGBB` colour of `hsv`. */
export function hsvToHex({ hue, saturation, brightness }: GlassHsv): string {
  const channel = (offset: number): number => {
    const turn = (offset + hue * 6) % 6;
    return 255 * brightness * (1 - saturation * clamp(Math.min(turn, 4 - turn), 0, 1));
  };
  return hexOf(channel(5), channel(3), channel(1));
}

/** The hue, saturation and brightness of `hex`. A grey has no hue and black no saturation either: they are 0. */
export function hsvOf(hex: string): GlassHsv {
  const [red, green, blue] = channelsOf(hex);
  const brightness = Math.max(red, green, blue);
  const spread = brightness - Math.min(red, green, blue);
  if (spread === 0) {
    return { hue: 0, saturation: 0, brightness };
  }
  const sixths =
    brightness === red
      ? ((green - blue) / spread + 6) % 6
      : brightness === green
      ? (blue - red) / spread + 2
      : (red - green) / spread + 4;
  return { hue: sixths / 6, saturation: spread / brightness, brightness };
}

/**
 * `hex` as a picker that was at `previous` shows it. A picker's place says more than the colour
 * does: every hue is the same grey at no saturation, and every place along the bottom is black.
 * So the place is kept while it still gives `hex`, and what `hex` does not say is kept with it.
 */
export function hsvKept(previous: GlassHsv, hex: string): GlassHsv {
  if (hsvToHex(previous) === hex.toUpperCase()) {
    return previous;
  }
  const next = hsvOf(hex);
  if (next.brightness === 0) {
    return { ...previous, brightness: 0 };
  }
  return next.saturation === 0 ? { ...next, hue: previous.hue } : next;
}

/** The colour a person typed as `#RRGGBB`: six digits or three, with or without the `#`. Undefined while it is not one. */
export function parseHex(text: string): string | undefined {
  const digits = text.trim().replace(/^#/, '').toUpperCase();
  if (/^[0-9A-F]{6}$/.test(digits)) {
    return `#${digits}`;
  }
  return /^[0-9A-F]{3}$/.test(digits) ? `#${digits.replace(/./g, '$&$&')}` : undefined;
}

export const COLOR_GRID_COLUMNS = 12;
export const COLOR_GRID_ROWS = 10;
/** The brightness of the rows darker than the full colours, and the saturation of the ones lighter. */
const DARKER = [0.3, 0.46, 0.62, 0.8];
const LIGHTER = [0.8, 0.6, 0.42, 0.24];

function makeColorGrid(): string[][] {
  const columns = Array.from({ length: COLOR_GRID_COLUMNS }, (_, column) => column);
  const greys = columns.map(column => hsvToHex({ hue: 0, saturation: 0, brightness: 1 - column / (COLOR_GRID_COLUMNS - 1) }));
  const row = (saturation: number, brightness: number): string[] =>
    columns.map(column => hsvToHex({ hue: column / COLOR_GRID_COLUMNS, saturation, brightness }));
  return [greys, ...DARKER.map(brightness => row(1, brightness)), row(1, 1), ...LIGHTER.map(saturation => row(saturation, 1))];
}

/** The colours of a picker's grid, row by row: the greys from white to black, then every hue from dark to light. */
export const COLOR_GRID: readonly (readonly string[])[] = makeColorGrid();

/** The place of `hex` in the grid, or undefined when it is none of its colours. */
export function colorGridPlace(hex: string): { row: number; column: number } | undefined {
  const sought = hex.toUpperCase();
  for (let row = 0; row < COLOR_GRID.length; row++) {
    const column = COLOR_GRID[row].indexOf(sought);
    if (column >= 0) {
      return { row, column };
    }
  }
  return undefined;
}

/** The most stops the renderer draws a gradient with. */
const GRADIENT_STOPS = 8;
/** The power that takes a display value to light, near enough. */
const DISPLAY_GAMMA = 2.2;

/**
 * `colors` from the left to the right, evenly spread. Valdi counts a gradient's angle from the
 * one that runs down, turning toward the left: 90 degrees runs from the right to the left, so the
 * colours are given in that order.
 */
export function acrossGradient(...colors: string[]): string {
  return `linear-gradient(90deg, ${colors.reverse().join(', ')})`;
}

/** Every hue from the left to the right. */
export const HUE_GRADIENT = acrossGradient(
  ...[0, 1, 2, 3, 4, 5, 6].map(sixth => hsvToHex({ hue: sixth / 6, saturation: 1, brightness: 1 })),
);

/**
 * Black that comes in from the top to the bottom, so that a colour under it shows at the
 * brightness its place stands for. The renderer lays it over the colour in linear light, where
 * brightness is a power and not a line, so it comes in along that curve.
 */
export const SHADE_GRADIENT = `linear-gradient(${Array.from({ length: GRADIENT_STOPS }, (_, stop) => {
  const left = 1 - stop / (GRADIENT_STOPS - 1);
  return `rgba(0,0,0,${(1 - Math.pow(left, DISPLAY_GAMMA)).toFixed(4)})`;
}).join(', ')})`;
