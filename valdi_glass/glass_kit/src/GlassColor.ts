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

/** The dark ink an on-colour is when white does not read: near-black, never pure black. */
export const INK = '#10131A';

/**
 * The colour of text and icons on a fill of `hex`: white where white reaches `floor` (3, the
 * floor of a bold label or an icon), since white on a saturated mid-tone such as a system blue
 * is the convention, and the dark ink elsewhere. `hex` is the fill as rendered; for translucent
 * glass pass its `renderedOver` composite, not the tint.
 */
export function readableOn(hex: string, floor = 3): string {
  return contrast('#FFFFFF', hex) >= floor ? '#FFFFFF' : INK;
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

// ---------------------------------------------------------------------------------------------
// What a colour looks like once the renderer has drawn it.
//
// The renderer blends in linear light: a view's fill, a label and a glass tint are all
// `mix(below, colour, alpha)` on linear RGB (`valdi_glass.wgsl`: sprites write premultiplied
// linear colour, glass does `mix(backdrop, tint.rgb, tint.a)`), and the frame is encoded to sRGB
// only when it is presented. An alpha tuned by eye in sRGB therefore lands elsewhere: black at
// 0.56 over a light card leaves 44% of the card's *light*, which is a mid grey, not a dark one,
// and a mid-tone accent at 0.62 over a bright backdrop is a pastel. Every token of a theme is
// chosen against the colour these functions predict, never against the token's own RGB.
// ---------------------------------------------------------------------------------------------

type Linear = readonly [number, number, number];

function decode(byte: number): number {
  const c = byte / 255;
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

function encode(linear: number): number {
  const c = Math.max(0, Math.min(1, linear));
  return (c <= 0.0031308 ? 12.92 * c : 1.055 * Math.pow(c, 1 / 2.4) - 0.055) * 255;
}

/** A `#RRGGBB` or `rgba(r,g,b,a)` colour as linear RGB and its alpha. */
function parse(color: string): { rgb: Linear; alpha: number } {
  if (color.charAt(0) === '#') {
    return { rgb: [decode(channel(color, 0)), decode(channel(color, 1)), decode(channel(color, 2))], alpha: 1 };
  }
  const parts = color.slice(color.indexOf('(') + 1, color.lastIndexOf(')')).split(',').map(Number);
  return { rgb: [decode(parts[0]), decode(parts[1]), decode(parts[2])], alpha: parts.length > 3 ? parts[3] : 1 };
}

function toHex(rgb: Linear): string {
  return hexOf(encode(rgb[0]), encode(rgb[1]), encode(rgb[2]));
}

/** The opaque part of `color`, as `#RRGGBB`. */
export function opaque(color: string): string {
  return toHex(parse(color).rgb);
}

/** The alpha of `color`: 1 for a `#RRGGBB` colour. */
export function alphaOf(color: string): number {
  return parse(color).alpha;
}

/**
 * The colour `foreground` (`#RRGGBB` or `rgba()`) shows as when the renderer draws it over an
 * opaque `background`: the two mixed by the foreground's alpha in linear light.
 */
export function renderedOver(foreground: string, background: string): string {
  const fg = parse(foreground);
  const bg = parse(background).rgb;
  const a = fg.alpha;
  return toHex([bg[0] + (fg.rgb[0] - bg[0]) * a, bg[1] + (fg.rgb[1] - bg[1]) * a, bg[2] + (fg.rgb[2] - bg[2]) * a]);
}

/**
 * How a glass treats its backdrop before tinting it, as the shader's adaptive vibrancy does with
 * the default optics: saturation raised about its luminance and a small lift, both smaller on a
 * bright backdrop.
 */
const GLASS_SATURATION = 1.38;
const GLASS_LIFT = 0.014;

/**
 * The colour a glass surface tinted `tint` shows as over a `backdrop` it blurs: the backdrop
 * after the glass's vibrancy, mixed with the tint in linear light. The rim, the bevel and the
 * sheen at the top of a surface are left out; they brighten its edge, not the field text sits on.
 */
export function glassOver(tint: string, backdrop: string): string {
  const bg = parse(backdrop).rgb;
  const luma = 0.2126 * bg[0] + 0.7152 * bg[1] + 0.0722 * bg[2];
  const t = Math.max(0, Math.min(1, (luma - 0.62) / (0.96 - 0.62)));
  const bright = t * t * (3 - 2 * t);
  const saturation = GLASS_SATURATION * 1.06 + (Math.max(Math.min(GLASS_SATURATION, 1.12), GLASS_SATURATION * 0.9) - GLASS_SATURATION * 1.06) * bright;
  const lift = GLASS_LIFT + 0.014 + (GLASS_LIFT * 0.55 - (GLASS_LIFT + 0.014)) * bright;
  const seen: Linear = [
    Math.max(0, luma + (bg[0] - luma) * saturation + lift),
    Math.max(0, luma + (bg[1] - luma) * saturation + lift),
    Math.max(0, luma + (bg[2] - luma) * saturation + lift),
  ];
  return renderedOver(tint, toHex(seen));
}

/**
 * The luminance a rendered colour reaches the screen with. Presenting a frame in standard range
 * compresses what is above 0.88 linear, so a white label shows as about #F4F4F4; contrast is
 * measured after that.
 */
function presentedLuminance(hex: string): number {
  const present = (linear: number): number => {
    const over = linear - 0.88;
    return over <= 0 ? linear : 0.88 + (over / (1 + over * 2.2)) * 0.24;
  };
  const rgb = parse(hex).rgb;
  return 0.2126 * present(rgb[0]) + 0.7152 * present(rgb[1]) + 0.0722 * present(rgb[2]);
}

/**
 * How light an opaque colour looks as it is presented, 0 (black) to 100 (white): CIE L*. Equal
 * steps of it look like equal steps, which equal steps of luminance do not, so it is what a
 * dimming is measured in.
 */
export function lightness(hex: string): number {
  const y = presentedLuminance(hex);
  return y > 216 / 24389 ? 116 * Math.cbrt(y) - 16 : (24389 / 27) * y;
}

/** The WCAG contrast ratio, 1 to 21, of two opaque colours as they are presented. */
export function contrast(a: string, b: string): number {
  const la = presentedLuminance(a);
  const lb = presentedLuminance(b);
  return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

/** `from` mixed toward `to` by `amount` (0 to 1) in linear light. */
export function mixColors(from: string, to: string, amount: number): string {
  return renderedOver(withAlpha(opaque(to), amount), opaque(from));
}

// ---------------------------------------------------------------------------------------------
// OKLCH: lightness (0 to 1), chroma (0 is grey) and hue (degrees), each of which can be moved
// while the other two look the same. It is what a colour is moved in when it has to stay itself.
// ---------------------------------------------------------------------------------------------

export interface Oklch {
  lightness: number;
  chroma: number;
  hue: number;
}

function oklchToLinear({ lightness, chroma, hue }: Oklch): Linear {
  const angle = (hue * Math.PI) / 180;
  const a = chroma * Math.cos(angle);
  const b = chroma * Math.sin(angle);
  const l = Math.pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3);
  const m = Math.pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3);
  const s = Math.pow(lightness - 0.0894841775 * a - 1.291485548 * b, 3);
  return [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
  ];
}

/** Below this a chroma is no colour an eye can tell from grey. */
const LEAST_CHROMA = 0.0005;

/** An OKLCH colour as `#RRGGBB`. A colour a screen cannot show keeps its hue and lightness and gives up chroma. */
export function oklchToHex(lightness: number, chroma: number, hue: number): string {
  // At either end there is one colour, whatever the hue.
  if (lightness <= 0 || lightness >= 1) {
    return lightness <= 0 ? '#000000' : '#FFFFFF';
  }
  let shown = chroma;
  let rgb = oklchToLinear({ lightness, chroma: shown, hue });
  while (shown > LEAST_CHROMA && rgb.some(value => value < -0.0005 || value > 1.0005)) {
    shown *= 0.92;
    rgb = oklchToLinear({ lightness, chroma: shown, hue });
  }
  return toHex(rgb);
}

/** The opaque part of `color` in OKLCH. */
export function oklchOf(color: string): Oklch {
  const [red, green, blue] = parse(color).rgb;
  const l = Math.cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue);
  const m = Math.cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue);
  const s = Math.cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue);
  const a = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  const b = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  const hue = (Math.atan2(b, a) * 180) / Math.PI;
  return {
    lightness: 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    chroma: Math.hypot(a, b),
    hue: hue < 0 ? hue + 360 : hue,
  };
}

/** The colour `colors` blur to: their mean in linear light, which is what a glass's blur takes. */
export function blurredColor(colors: readonly string[]): string {
  const sum = [0, 0, 0];
  colors.forEach(color => parse(color).rgb.forEach((value, index) => (sum[index] += value)));
  return toHex([sum[0] / colors.length, sum[1] / colors.length, sum[2] / colors.length]);
}

/** `hex` with its light scaled, keeping its hue and saturation, so that its luminance is `target`. */
export function atLuminance(hex: string, target: number): string {
  const rgb = parse(hex).rgb;
  const current = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
  if (current <= 0) {
    return toHex([target, target, target]);
  }
  const scale = target / current;
  return toHex([rgb[0] * scale, rgb[1] * scale, rgb[2] * scale]);
}

/**
 * `hex` with more light and the hue and saturation it has: 0 is the colour itself, 1 the
 * brightest colour of that hue, where its strongest channel is full. A colour whose strongest
 * channel is full already has nowhere to go this way, and comes back as it is.
 */
export function brightened(hex: string, amount: number): string {
  const rgb = parse(hex).rgb;
  const strongest = Math.max(rgb[0], rgb[1], rgb[2]);
  if (strongest <= 0) {
    return opaque(hex);
  }
  const scale = 1 + amount * (1 / strongest - 1);
  return toHex([rgb[0] * scale, rgb[1] * scale, rgb[2] * scale]);
}

/**
 * The smallest value from `low` to `high` that `passes`, to `steps` halvings, given that every
 * value above one that passes also does. `high` when none passes.
 */
export function leastPassing(low: number, high: number, passes: (value: number) => boolean, steps = 12): number {
  if (passes(low)) {
    return low;
  }
  if (!passes(high)) {
    return high;
  }
  let below = low;
  let above = high;
  for (let i = 0; i < steps; i++) {
    const middle = (below + above) / 2;
    if (passes(middle)) {
      above = middle;
    } else {
      below = middle;
    }
  }
  return above;
}
