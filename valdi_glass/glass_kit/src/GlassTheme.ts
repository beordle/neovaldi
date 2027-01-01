import {
  alphaOf,
  atLuminance,
  blurredColor,
  brightened,
  contrast,
  glassOver,
  INK,
  leastPassing,
  lightness,
  luminance,
  mixColors,
  oklchOf,
  oklchToHex,
  opaque,
  readableOn,
  renderedOver,
  rgbNumber,
  withAlpha,
} from './GlassColor';
import { seriesColors } from './GlassSeriesColors';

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
  /**
   * How opaque the content of a control that cannot be used is drawn: its label, its icon, its
   * fill, its knob. One number, so every disabled control steps back by the same amount. Primary
   * text at this opacity still reads on every surface (`GLASS_CONTRAST.disabled`) and sits
   * visibly below secondary text there (`GLASS_CONTRAST.dimmed`).
   */
  disabledOpacity: number;
  /** Tint of a large glass surface such as a card. */
  surfaceTint: string;
  /** Fill of a recessed track: a segmented control, the empty part of a value bar. */
  trackFill: string;
  /**
   * Fill of a thin rail a knob rides on, and of a switch that is off. The rail is what shows
   * where such a control is, so it stands out from the card and from the knob alike.
   */
  railFill: string;
  /** Fill of a flat secondary control such as a step button. */
  controlFill: string;
  /** Tint of a secondary control that is glass of its own: a glass button, a pill on the wallpaper. */
  controlTint: string;
  /**
   * `controlTint` while a pointer is over the control. A glass that lies on another glass is
   * drawn as its tint, so there the tint is what can answer the pointer: it is raised further
   * from the card (`GLASS_CONTRAST.hover`), lighter on dark glass and darker on light glass, and
   * primary text still reads on it.
   */
  controlTintHover: string;
  /**
   * `surfaceTint` while a pointer is over a control made of it (a filter chip that is not
   * chosen), and `chromeTint` likewise (a neutral icon button): solved as `controlTintHover` is.
   */
  surfaceTintHover: string;
  chromeTintHover: string;
  /** Tint of a recessed track that is glass of its own, on the wallpaper rather than on a card. */
  trackTint: string;
  /** Fill of a recess drawn on a glass surface (a tile, a key), and the same while a finger is on it. */
  platterFill: string;
  platterPressedFill: string;
  /**
   * Fill of such a recess while a pointer hovers over it: between the two, and told from each
   * of them (`GLASS_CONTRAST.hover`).
   */
  platterHoverFill: string;
  /**
   * A veil laid over a control that has no fill of its own to change, or whose fill is a colour
   * the theme did not solve, under what it shows, while a pointer hovers over it. It can be told
   * from the card (`GLASS_CONTRAST.hover`) and primary text still reads on it.
   */
  hoverWash: string;
  /**
   * The ring around the control that has keyboard focus. The accent, moved as far toward the
   * text colour as it takes to stand out (`GLASS_CONTRAST.boundary`) from what a control can be
   * on: a card, the chrome, and the wallpaper as glass sees it. Against the wallpaper's hardest
   * end, which no colour clears by that much in every theme, it keeps `GLASS_CONTRAST.tinted`.
   */
  focusRing: string;
  /** Tint of a raised glass selection pill. */
  selectionTint: string;
  /** Text and icons on a selection pill. */
  selectionText: string;
  /** Tint of floating chrome such as a tab bar. */
  chromeTint: string;
  /** Tint of a panel that floats over the page and carries text: a sheet, an alert, a menu, a toast. */
  panelTint: string;
  /** A hairline between two things on the same surface. */
  separator: string;
  /** Fill of a knob that rides on a track. It carries `knobShadow`, which is what shows it on a light surface. */
  thumbFill: string;
  /**
   * The shadow under a knob that rides on a track, a slider's thumb or a toggle's knob, as
   * `boxShadow` takes it. On a light surface the knob is the surface's colour and the shadow is
   * its edge.
   */
  knobShadow: string;
  /**
   * Tint of a clear magnifying droplet, as a held thumb turns into (`GlassMaterials.lens`): a
   * lift that shows the droplet on dark glass and leaves what is under it to be seen. On light
   * glass no lift can show, and the droplet is its rim and what it bends.
   */
  lensTint: string;
  /**
   * The dimming behind an overlay that takes the screen until it is answered: an alert, a menu,
   * a picker (`GlassOverlay.scrimColor`). A card of the page keeps `GLASS_DIMMING.modal` of
   * its lightness behind it.
   */
  modalScrim: string;
  /** The lighter dimming behind a sheet or a side panel, which leaves the page readable: `GLASS_DIMMING.sheet`. */
  sheetScrim: string;
  /**
   * The colour of what is on, selected or the main action, as an opaque fill. It is the seed's
   * accent, moved only as far as it takes to stand out from a card.
   */
  accent: string;
  /** Text and icons on a fill of `accent`. */
  onAccent: string;
  /**
   * A fill of `accent` while a pointer is over it: the same colour a step away
   * (`GLASS_CONTRAST.hover`), on which `onAccent` still reads. Each role has one.
   */
  accentHover: string;
  /**
   * The accent as the colour of text or an icon on a glass surface: a value, a link, a chosen row's
   * mark. A mid-tone accent that suits a fill is too dark to read on dark glass, so this is lighter there.
   */
  accentText: string;
  /** Tint of glass carrying the main action or a chosen state: a prominent button, a chosen chip. */
  accentTint: string;
  /**
   * Text and icons on glass tinted `accentTint`. Not always `onAccent`: over a light wallpaper a
   * translucent accent is a pastel, which takes dark text where the opaque accent takes white.
   */
  onAccentTint: string;
  /**
   * `accentTint` while a pointer is over the glass: as translucent, a step away
   * (`GLASS_CONTRAST.hover`) wherever the glass is drawn, and `onAccentTint` still reads on it.
   * The step is the way a control is raised from its card, lighter on dark glass and darker on
   * light glass, unless the text on it would not read that way; then it is the other way. Each
   * role has one.
   */
  accentTintHover: string;
  /** Fill of a recess on glass tinted `accentTint`, such as a pill on an accent card. */
  accentTintRecess: string;
  /** A faint wash of the accent marking a chosen row. Text on it stays `primaryText` and `secondaryText`. */
  accentWash: string;
  /** Tint of a glass surface that has the focus or is the chosen one of several: `surfaceTint` with the accent washed over it. */
  focusTint: string;
  /**
   * The colours of a chart's series, as opaque fills: the accent, then hues that stand out from a
   * card as it does and are told apart from it and from each other, also by someone who cannot
   * tell red from green. A series keeps its place in the order, however many are shown.
   */
  series: readonly string[];
  /** The colour of an action that deletes or cannot be undone, as an opaque fill. The same in every theme. */
  destructive: string;
  onDestructive: string;
  destructiveHover: string;
  /** `destructive` as the colour of text or an icon on a glass surface. */
  destructiveText: string;
  /** Tint of glass carrying a destructive action, and the text on it. */
  destructiveTint: string;
  onDestructiveTint: string;
  destructiveTintHover: string;
  /** The colour of something that went well or is ready, as an opaque fill. The same in every theme. */
  positive: string;
  onPositive: string;
  positiveHover: string;
  positiveText: string;
  positiveTint: string;
  onPositiveTint: string;
  positiveTintHover: string;
  /** The colour of something that needs attention, as an opaque fill. The same in every theme. */
  warning: string;
  onWarning: string;
  warningHover: string;
  warningText: string;
  warningTint: string;
  onWarningTint: string;
  warningTintHover: string;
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
   * The colour a dark theme's glass is tinted with. Defaults to the colour the wallpaper blurs
   * to, brought to the depth of a card. A light theme's glass is a neutral milky white whatever
   * this says.
   */
  surface?: string;
}

/**
 * One theme by day and by night: a seed for a light system and one for a dark one. What an app
 * offers as a theme is a pair, so that whichever the system asks for, there is one to show.
 */
export interface GlassThemePair {
  readonly light: GlassThemeSeed;
  readonly dark: GlassThemeSeed;
}

const DESTRUCTIVE = '#FF453A';
const POSITIVE = '#30D158';
const WARNING = '#FF9F0A';
const WHITE = '#FFFFFF';
const LIGHT_INK = '#16161E';

/**
 * The contrast every theme is solved for. Ratios are WCAG's, measured between colours as the
 * renderer shows them (`renderedOver`, `glassOver`), not between tokens.
 */
export const GLASS_CONTRAST = {
  /** Text at body size and smaller, whatever its role. */
  text: 4.5,
  /** A bold label or an icon on a fill of its own colour. */
  label: 3,
  /** The edge that shows where a control is or which state it is in: a rail, a fill, a knob. */
  boundary: 3,
  /** A recess against the surface it is cut into: visible, and no more. */
  step: 1.12,
  /**
   * What a control changes by under the pointer: a veil against the surface around it, a recess
   * or a tint against itself at rest. Less than `step`, since it appears as the pointer arrives
   * and the change is what is seen, and no less than this: three steps of lightness (CIE L*) or
   * so, where one is the least an eye picks out between two patches side by side. At 1.06 the
   * change was under two, and was missed.
   */
  hover: 1.1,
  /**
   * A recess under a finger against itself at rest. Less than `hover`: a press is felt as it is
   * made and its control scales with it, so the fill only has to follow.
   */
  press: 1.06,
  /** A control's fill against the surface it stands on. */
  raised: 1.45,
  /**
   * A selection pill on a light ground. Tinted glass over a bright ground cannot reach `boundary`
   * and stay translucent; its hue sets it apart as well.
   */
  tinted: 1.8,
  /** The most a large shape of the page may show through a panel that carries text. */
  ghost: 1.5,
  /**
   * The content of a control that cannot be used, on the surface it is on. Below `label`: it is
   * not asked to be read at a glance, only to be made out, and to be seen for what it is.
   */
  disabled: 2,
  /**
   * How far below secondary text the content of a disabled control sits, as the ratio of their
   * two contrasts on the same surface: enough that it is not taken for secondary text.
   */
  dimmed: 1.25,
} as const;

/**
 * How much of its lightness (`lightness`: CIE L*, as presented) a card of the page keeps behind
 * a scrim. A scrim's alpha is not this number: the renderer blends in linear light, where black
 * at 0.32 leaves a card about 0.82 of its lightness, not the 0.68 the same alpha gives when the
 * encoded values are blended. Each theme's scrims are solved to these.
 */
export const GLASS_DIMMING = {
  /** Behind an alert, a menu or a picker: the page steps back, and is still the page. */
  modal: 0.68,
  /** Behind a sheet or a side panel: the page is still read. */
  sheet: 0.76,
} as const;

/** What a token is solved to beyond its floor, so that rounding an alpha or a channel cannot undo it. */
const MARGIN = 0.06;

/** Luminance a dark theme's surface colour is brought to when the seed names none: OKLCH lightness 0.3. */
const SURFACE_LUMINANCE = 0.06;
/** How strongly glass is tinted before a theme asks for more: these alphas are the look. */
const CARD_ALPHA = 0.44;
const CHROME_ALPHA = 0.6;
const PANEL_ALPHA = 0.84;
const TINT_ALPHA = 0.62;
/** A light theme's tints: denser, since what shows through is white, which takes the colour out of them. */
const LIGHT_TINT_ALPHA = 0.78;
const SELECTION_ALPHA = 0.25;
/** The alpha of white that secondary text on dark glass starts from. */
const SECONDARY_ALPHA = 0.62;
/** The opacity the content of a disabled control starts from: the look where the look holds. */
const DISABLED_OPACITY = 0.38;
/** The alpha of white a lens is tinted with, and of black under a knob, before a theme asks for more. */
const LENS_ALPHA = 0.12;
/** The most a lens may cover of what is under it and still be clear. */
const MOST_LENS_ALPHA = 0.3;
const KNOB_SHADOW_ALPHA = 0.24;
/** The most a tint may cover of what is behind it and still be glass. */
const MOST_TINT_ALPHA = 0.86;
const MOST_SELECTION_ALPHA = 0.8;
const MOST_CARD_ALPHA = 0.8;
const MOST_PANEL_ALPHA = 0.97;
/**
 * Contrast of primary text on a card over the wallpaper's hardest end, which leaves room for
 * secondary text to sit visibly below it. It is what decides how dense a card has to be over a
 * bright wallpaper; over a dark one a card passes at `CARD_ALPHA`.
 */
const CARD_TEXT = 5.5;
/** Contrast of primary text on a wash of the accent: a wash is fainter than a card is dense. */
const WASH_TEXT = 7;

/**
 * The wallpaper as a glass sees it. `middle` is what it blurs to, the backdrop boundaries are
 * solved against. `hardest` is its end that works against the text, the three lightest points
 * of a dark wallpaper or the three darkest of a light one, blurred: text is solved against that,
 * so it holds over every region the size of a card.
 */
function backdropsOf(seed: GlassThemeSeed): { middle: string; hardest: string } {
  const ranked = seed.wallpaper.slice().sort((a, b) => luminance(a) - luminance(b));
  return {
    middle: blurredColor(seed.wallpaper),
    hardest: blurredColor(seed.isLight ? ranked.slice(0, 3) : ranked.slice(-3)),
  };
}

const black = (alpha: number): string => `rgba(0,0,0,${round(alpha)})`;
const white = (alpha: number): string => `rgba(255,255,255,${round(alpha)})`;

function round(alpha: number): number {
  return Math.round(alpha * 1000) / 1000;
}

function least(contrasts: readonly number[]): number {
  return Math.min(...contrasts);
}

/**
 * `color` at the first alpha from `from` to `to` at which `passes` holds for the fill it makes,
 * and at the alpha that comes closest when none does.
 */
function firstAlpha(color: string, from: number, to: number, score: (fill: string) => number, target: number): string {
  let best = withAlpha(color, from);
  let bestScore = -1;
  const steps = Math.max(1, Math.round(Math.abs(to - from) / 0.01));
  for (let i = 0; i <= steps; i++) {
    const fill = withAlpha(color, round(from + ((to - from) * i) / steps));
    const reached = score(fill);
    if (reached >= target) {
      return fill;
    }
    if (reached >= bestScore) {
      best = fill;
      bestScore = reached;
    }
  }
  return best;
}

/**
 * `color` made lighter (on a dark theme) or darker (on a light one) by the least that makes it
 * reach `target` against every one of `grounds`. Only its lightness moves: mixed toward white
 * instead, a violet ends as a grey with a hint of violet. It gives up chroma only where a screen
 * has no colour of that hue as light or as dark.
 */
function legibleOn(color: string, grounds: readonly string[], isLight: boolean, target: number): string {
  const { lightness: own, chroma, hue } = oklchOf(color);
  const at = (amount: number): string =>
    amount === 0 ? opaque(color) : oklchToHex(own + ((isLight ? 0 : 1) - own) * amount, chroma, hue);
  return at(leastPassing(0, 1, amount => least(grounds.map(ground => contrast(at(amount), ground))) >= target));
}

interface Tint {
  tint: string;
  on: string;
}

/** The most a tint's alpha grows under a pointer where growing it is the first choice: it stays glass. */
const HOVER_DENSER = 0.12;

/**
 * `color`, a fill or a tint with its alpha, as it is while a pointer is over it: its colour
 * moved toward `raised` by the least that sets it `GLASS_CONTRAST.hover` apart from itself at
 * rest, on every ground `shown` draws it on, its alpha kept. Toward white it is first given more
 * light in the hue it has, and white is mixed in only where that is not enough. Where `on`, what is written on it,
 * would no longer reach `floor` that way, it is moved toward `sunk` instead. A tint that can go
 * neither way, a black one under white text, is made denser instead, within what is still
 * glass. Where nothing both shows and reads, it is what reads and shows most.
 */
function hoverOf(
  color: string,
  on: string,
  floor: number,
  shown: (color: string) => readonly string[],
  raised: string,
  sunk: string,
): string {
  const rest = shown(color);
  const step = (candidate: string): number => least(shown(candidate).map((ground, index) => contrast(ground, rest[index])));
  const reads = (candidate: string): boolean => shown(candidate).every(ground => contrast(on, ground) >= floor);
  const target = GLASS_CONTRAST.hover + MARGIN / 4;
  const alpha = alphaOf(color);
  const leastMove = (moved: (amount: number) => string): string => {
    const at = (amount: number): string => (alpha < 1 ? withAlpha(moved(amount), alpha) : moved(amount));
    return at(leastPassing(0, 1, amount => step(at(amount)) >= target));
  };
  const candidates = [raised, sunk].map(toward => leastMove(amount => mixColors(opaque(color), toward, amount)));
  if (raised === WHITE) {
    // Lighter in its own hue first: mixing white in is what washes a colour out.
    candidates.unshift(leastMove(amount => brightened(opaque(color), amount)));
  }
  if (alpha < MOST_TINT_ALPHA) {
    if (raised !== WHITE) {
      // On light glass a tint is a pastel, and black mixed into it is a grey over the white
      // behind it. A little more of the tint itself is the same step with its colour kept, so
      // that comes first there. A tint that would need much more of itself (a light colour, or
      // a white one, which has nothing to add) goes on to the next way instead.
      candidates.unshift(firstAlpha(opaque(color), alpha, Math.min(MOST_TINT_ALPHA, alpha + HOVER_DENSER), step, target));
    }
    candidates.push(firstAlpha(opaque(color), alpha, MOST_TINT_ALPHA, step, target));
  }
  let fallback = color;
  let fallbackStep = 0;
  for (const moved of candidates) {
    if (reads(moved)) {
      if (step(moved) >= GLASS_CONTRAST.hover) {
        return moved;
      }
      if (step(moved) > fallbackStep) {
        fallback = moved;
        fallbackStep = step(moved);
      }
    }
  }
  return fallback;
}

/**
 * A tint of `color` for glass that carries text, and the colour of that text. The glass shows
 * over each of `backdrops`; `grounds` are the opaque surfaces it may also be drawn on.
 *
 * White text is kept where the tint can stay translucent with it, deepening the tint a little if
 * need be. Where it cannot (over a light backdrop any translucent tint is a pastel) the text is
 * the dark ink, and the tint stays as translucent as it started.
 */
function tintFor(color: string, backdrops: readonly string[], grounds: readonly string[]): Tint {
  const reached = (tint: string, on: string): number =>
    least([...backdrops.map(b => contrast(on, glassOver(tint, b))), ...grounds.map(g => contrast(on, renderedOver(tint, g)))]);
  let best: Tint = { tint: withAlpha(color, TINT_ALPHA), on: WHITE };
  let bestScore = -1;
  for (const on of [WHITE, INK]) {
    // Deepening is for white text only, and only so far that the colour stays itself.
    const deepenings = on === WHITE ? [0, 0.1, 0.2, 0.3] : [0];
    for (const deepening of deepenings) {
      for (let alpha = TINT_ALPHA; alpha <= MOST_TINT_ALPHA + 0.001; alpha += 0.02) {
        const tint = withAlpha(mixColors(color, '#000000', deepening), round(alpha));
        const score = reached(tint, on);
        if (score >= GLASS_CONTRAST.text + MARGIN) {
          return { tint, on };
        }
        if (score > bestScore) {
          best = { tint, on };
          bestScore = score;
        }
      }
    }
  }
  return best;
}

/**
 * A tint of `color` for glass on a light theme that carries dark ink, `alpha` dense.
 *
 * An accent dark enough to be a fill on a light card is a grey once white shows through it, so
 * the tint is the same hue made lighter, as far as the glass gains colour by it. `shown` gives
 * what a tint shows as, each beside the ground it has to stay `apart` from. The colour is kept
 * as it is where nothing lighter holds.
 */
function lightTintFor(color: string, alpha: number, shown: (tint: string) => readonly { glass: string; ground: string }[], apart: number): string {
  const { lightness: own, chroma, hue } = oklchOf(color);
  let best = withAlpha(opaque(color), alpha);
  let bestChroma = -1;
  for (let lighter = own; lighter < 1; lighter += 0.01) {
    // White takes a share of the chroma, so the tint is given that much more, up to what a screen has.
    const tint = withAlpha(oklchToHex(lighter, chroma / alpha, hue), alpha);
    const seen = shown(tint);
    const reached = oklchOf(seen[0].glass).chroma;
    if (
      reached > bestChroma &&
      seen.every(({ glass, ground }) => contrast(INK, glass) >= GLASS_CONTRAST.text + MARGIN && contrast(glass, ground) >= apart + MARGIN / 4)
    ) {
      best = tint;
      bestChroma = reached;
    }
  }
  return best;
}

export function makeGlassTheme(seed: GlassThemeSeed): GlassTheme {
  const { isLight } = seed;
  const { middle, hardest } = backdropsOf(seed);
  const primaryText = isLight ? LIGHT_INK : WHITE;

  // Glass surfaces. A dark theme tints them with its surface colour; a light one with white.
  // Each starts at the alpha that is the look and is deepened, then made denser, only until
  // primary text on it has the contrast that leaves room for secondary text below it.
  const surface = isLight ? WHITE : seed.surface ?? atLuminance(middle, SURFACE_LUMINANCE);
  const glassTint = (base: string, alpha: number, mostAlpha: number, holds: (tint: string) => boolean): string => {
    // The first half of the range darkens the tint to half its light, the second raises its alpha.
    const at = (t: number): string =>
      withAlpha(
        isLight ? base : atLuminance(base, luminance(base) * (1 - Math.min(t, 0.5))),
        round(alpha + (mostAlpha - alpha) * Math.max(0, t - 0.5) * 2),
      );
    return at(leastPassing(0, 1, t => holds(at(t))));
  };
  const textOn = (tint: string, over: string): number => contrast(primaryText, glassOver(tint, over));
  const surfaceTint = glassTint(surface, CARD_ALPHA, MOST_CARD_ALPHA, tint => textOn(tint, hardest) >= CARD_TEXT);
  const chromeTint = isLight
    ? white(0.62)
    : glassTint(atLuminance(surface, luminance(surface) * 0.4), CHROME_ALPHA, MOST_TINT_ALPHA, tint => textOn(tint, hardest) >= CARD_TEXT);
  const card = glassOver(surfaceTint, middle);
  const hardCard = glassOver(surfaceTint, hardest);
  const chrome = glassOver(chromeTint, middle);
  const hardChrome = glassOver(chromeTint, hardest);

  // Recesses and controls on a card. A recess is darker than the surface in both modes; a
  // control is raised from it, lighter on dark glass and darker on light glass.
  const recess = (from: number, target: number): string =>
    firstAlpha('#000000', from, 0.7, fill => contrast(renderedOver(fill, card), card), target + MARGIN / 4);
  const platterFill = recess(isLight ? 0.055 : 0.24, GLASS_CONTRAST.step);
  // A recess under a finger is deeper than at rest by the look, whatever the input: a touch goes
  // from rest straight to it. Under the pointer it sits half-way, so a hover is the lighter of
  // the two and a press on a hovered recess still deepens; the rest of a press is its scale.
  const platterPressedFill = firstAlpha(
    '#000000',
    alphaOf(platterFill) + (isLight ? 0.08 : 0.14),
    0.85,
    fill => least([card, hardCard].map(ground => contrast(renderedOver(fill, ground), renderedOver(platterFill, ground)))),
    GLASS_CONTRAST.press + MARGIN / 4,
  );
  const platterHoverFill = black((alphaOf(platterFill) + alphaOf(platterPressedFill)) / 2);
  const trackFill = recess(isLight ? 0.06 : 0.26, GLASS_CONTRAST.step);
  // A control's fill carries a label in primary text, which bounds how far it may leave the card.
  const raisedFrom = (fill: string): number => contrast(renderedOver(fill, card), card);
  const controlFill = isLight
    ? firstAlpha('#000000', 0.1, 0.6, raisedFrom, GLASS_CONTRAST.raised + MARGIN)
    : // On dark glass the look is a lift of 0.13, backed off only where a label on it would not read.
      firstAlpha(WHITE, 0.13, 0.03, fill => (contrast(primaryText, renderedOver(fill, hardCard)) >= GLASS_CONTRAST.text + MARGIN ? 1 : 0), 1);
  // A control or a track that is glass of its own, on the wallpaper rather than on a card, is
  // tinted with what its fill makes of the surface colour, as dense as a card, and denser only
  // where its label would not read over the wallpaper's hardest end.
  const asGlass = (fill: string): string =>
    glassTint(renderedOver(fill, opaque(surfaceTint)), alphaOf(surfaceTint), MOST_TINT_ALPHA, tint => textOn(tint, hardest) >= GLASS_CONTRAST.text + MARGIN);
  const controlTint = asGlass(controlFill);
  const trackTint = asGlass(trackFill);
  const thumbFill = WHITE;
  // A knob on a light card is the card's colour: its shadow, at its densest, is the edge that
  // shows it. On a dark card the white knob shows by itself and the shadow is only depth.
  const knobShadowColour = isLight
    ? firstAlpha('#000000', KNOB_SHADOW_ALPHA, 0.6, raisedFrom, GLASS_CONTRAST.step + MARGIN / 4)
    : black(KNOB_SHADOW_ALPHA);
  // A lens is clear: a lift of white, enough to show the droplet on a dark card. No lift shows
  // on a light one, where the droplet is left to its rim and its refraction.
  const lensTint = isLight ? white(LENS_ALPHA) : firstAlpha(WHITE, LENS_ALPHA, MOST_LENS_ALPHA, raisedFrom, GLASS_CONTRAST.step + MARGIN / 4);
  // A scrim takes from a card of the page the share of its lightness that the dimming names.
  const scrim = (share: number): string =>
    black(leastPassing(0, 1, alpha => lightness(renderedOver(black(alpha), card)) <= share * lightness(card)));
  const modalScrim = scrim(GLASS_DIMMING.modal);
  const sheetScrim = scrim(GLASS_DIMMING.sheet);
  // A switch that is off is found by whichever of its knob and its rail stands out from the
  // card, and read by the knob standing out from the rail. On a dark card the white knob does
  // the first, so the rail is a lift the knob still reads on. On a light card the knob is the
  // card's colour, so the rail does both: it is the darkest thing on the card after text.
  const knobOnRail = (fill: string): number => contrast(thumbFill, renderedOver(fill, card));
  const railFill = isLight
    ? firstAlpha('#000000', 0.2, 0.9, fill => Math.min(raisedFrom(fill), knobOnRail(fill)), GLASS_CONTRAST.boundary + MARGIN)
    : firstAlpha(WHITE, 0.22, 0.03, fill => (knobOnRail(fill) >= GLASS_CONTRAST.boundary + MARGIN ? 1 : 0), 1);

  // A panel carries text over a page it does not hide. It is dense enough that the page's large
  // shapes (a card, the accent, the status colours) show through it at no more than a ghost.
  const pageShapes = [card, hardCard, middle, hardest, seed.accent, DESTRUCTIVE, POSITIVE, WARNING];
  const panelBase = isLight ? WHITE : atLuminance(surface, luminance(surface) * 0.3);
  const ghost = (tint: string): number => {
    const seen = pageShapes.map(shape => renderedOver(tint, shape)).sort((a, b) => luminance(a) - luminance(b));
    return contrast(seen[0], seen[seen.length - 1]);
  };
  const panelTint = withAlpha(
    panelBase,
    round(leastPassing(PANEL_ALPHA, MOST_PANEL_ALPHA, alpha => ghost(withAlpha(panelBase, alpha)) <= GLASS_CONTRAST.ghost - MARGIN)),
  );
  // What a panel shows, whatever is behind it: the page, or the page under the scrim of an
  // overlay that takes the screen.
  const panels = [...pageShapes, ...pageShapes.map(shape => renderedOver(modalScrim, shape))].map(shape => renderedOver(panelTint, shape));

  // The accent as a fill stands out from the card it is on and from the track it fills. What is
  // made of the accent below (its tint, its wash, the selection, its text) starts from this one.
  const accent = legibleOn(seed.accent, [card, renderedOver(trackFill, card)], isLight, GLASS_CONTRAST.boundary + MARGIN);
  // A wash of the accent is a surface of its own: primary text keeps on it the room it has on a
  // card over a dark wallpaper, and secondary text is solved on it with the others below.
  const accentWash = firstAlpha(
    accent,
    0.26,
    0.04,
    fill => ([hardCard, ...panels].every(ground => contrast(primaryText, renderedOver(fill, ground)) >= WASH_TEXT) ? 1 : 0),
    1,
  );

  // Every surface text is set on, each over the wallpaper's hardest end.
  const hardPlatter = renderedOver(platterFill, hardCard);
  const hardTrack = renderedOver(trackFill, hardCard);
  const textGrounds = [hardCard, hardPlatter, hardTrack, hardChrome, ...panels, renderedOver(accentWash, hardCard)];
  const secondaryText = withAlpha(
    primaryText,
    round(
      leastPassing(isLight ? 0.56 : SECONDARY_ALPHA, 1, alpha =>
        textGrounds.every(ground => contrast(renderedOver(withAlpha(primaryText, alpha), ground), ground) >= GLASS_CONTRAST.text + MARGIN),
      ),
    ),
  );
  // The content of a disabled control is primary text, less opaque: as faint as the look where
  // that still reads, and no more opaque than it takes where it does not. Ink on light glass
  // needs more, since the renderer blends in linear light, where a translucent dark is weak.
  const disabledGrounds = [...textGrounds, renderedOver(controlFill, hardCard), glassOver(controlTint, hardest)];
  const disabledOpacity = round(
    leastPassing(DISABLED_OPACITY, alphaOf(secondaryText), opacity =>
      disabledGrounds.every(ground => contrast(renderedOver(withAlpha(primaryText, opacity), ground), ground) >= GLASS_CONTRAST.disabled + MARGIN),
    ),
  );
  // Under the pointer a control with no fill of its own takes a veil that sinks it as a recess
  // deepens, darker in both modes: as faint as can be told from the card, at either end of the
  // wallpaper.
  const hoverWash = firstAlpha(
    '#000000',
    isLight ? 0.03 : 0.08,
    0.6,
    fill => Math.min(raisedFrom(fill), contrast(renderedOver(fill, hardCard), hardCard)),
    GLASS_CONTRAST.hover + MARGIN / 4,
  );
  // A colour used as text keeps to the surfaces and their recesses; a track and a control carry labels in the text colours.
  const colouredTextGrounds = [hardCard, hardPlatter, hardChrome, ...panels];
  const asText = (color: string): string => legibleOn(color, colouredTextGrounds, isLight, GLASS_CONTRAST.text + MARGIN);

  const backdrops = [middle, hardest];
  const grounds = [card, hardCard];
  const roleTint = (color: string): Tint => {
    const tint = tintFor(color, backdrops, grounds);
    if (!isLight || tint.on === WHITE) {
      return tint;
    }
    const onGrounds = (candidate: string) => [
      ...grounds.map(ground => ({ glass: renderedOver(candidate, ground), ground })),
      ...backdrops.map(ground => ({ glass: glassOver(candidate, ground), ground })),
    ];
    return { tint: lightTintFor(color, LIGHT_TINT_ALPHA, onGrounds, GLASS_CONTRAST.raised), on: INK };
  };
  const accentTint = roleTint(accent);
  const accentGlass = [...backdrops.map(b => glassOver(accentTint.tint, b)), ...grounds.map(g => renderedOver(accentTint.tint, g))];
  // A recess on tinted glass moves away from the text on it, so the text only gains: darker under white, lighter under ink.
  const accentTintRecess = firstAlpha(
    accentTint.on === WHITE ? '#000000' : WHITE,
    0.1,
    0.6,
    fill => least(accentGlass.map(glass => contrast(renderedOver(fill, glass), glass))),
    GLASS_CONTRAST.step + MARGIN,
  );
  // The selection pill is the accent as glass. It is as translucent as it can be and still
  // stand out from the two grounds it rides on, a track and the chrome.
  const selectionGrounds = [renderedOver(trackFill, card), chrome];
  const selectionScore = (tint: string): number => least(selectionGrounds.map(ground => contrast(renderedOver(tint, ground), ground)));
  const selectionTint = isLight
    ? lightTintFor(
        accent,
        MOST_SELECTION_ALPHA,
        tint => [...selectionGrounds, hardTrack, hardChrome].map(ground => ({ glass: renderedOver(tint, ground), ground })),
        GLASS_CONTRAST.tinted,
      )
    : firstAlpha(accent, SELECTION_ALPHA, MOST_TINT_ALPHA, selectionScore, GLASS_CONTRAST.boundary + MARGIN);
  const pills = [hardTrack, hardChrome, ...selectionGrounds].map(ground => renderedOver(selectionTint, ground));
  const selectionText = least(pills.map(pill => contrast(WHITE, pill))) >= GLASS_CONTRAST.label ? WHITE : INK;

  const destructiveTint = roleTint(DESTRUCTIVE);
  const positiveTint = roleTint(POSITIVE);
  const warningTint = roleTint(WARNING);
  // Under the pointer a tint or a fill is raised a step further from the card, as a control is
  // raised from it at rest, or sunk a step where what is written on it would not read raised.
  const raised = isLight ? '#000000' : WHITE;
  const sunk = isLight ? WHITE : '#000000';
  const asTint = (tint: string): readonly string[] => [...backdrops.map(b => glassOver(tint, b)), ...grounds.map(g => renderedOver(tint, g))];
  const tintHover = (tint: string, on: string): string => hoverOf(tint, on, GLASS_CONTRAST.text, asTint, raised, sunk);
  const fillHover = (fill: string): string =>
    hoverOf(fill, readableOn(fill, GLASS_CONTRAST.label), GLASS_CONTRAST.label, color => [color], raised, sunk);
  const separatorGrounds = [card, ...panels];
  return {
    isLight,
    wallpaper: seed.wallpaper.map(rgbNumber),
    primaryText,
    secondaryText,
    disabledOpacity,
    surfaceTint,
    trackFill,
    railFill,
    controlFill,
    controlTint,
    controlTintHover: tintHover(controlTint, primaryText),
    surfaceTintHover: tintHover(surfaceTint, primaryText),
    chromeTintHover: tintHover(chromeTint, primaryText),
    trackTint,
    platterFill,
    platterPressedFill,
    platterHoverFill,
    hoverWash,
    focusRing: legibleOn(accent, [card, hardCard, chrome, hardChrome, middle], isLight, GLASS_CONTRAST.boundary + MARGIN),
    selectionTint,
    selectionText,
    chromeTint,
    panelTint,
    separator: firstAlpha(
      isLight ? '#000000' : WHITE,
      isLight ? 0.1 : 0.06,
      0.5,
      fill => least(separatorGrounds.map(ground => contrast(renderedOver(fill, ground), ground))),
      GLASS_CONTRAST.raised,
    ),
    thumbFill,
    knobShadow: `0 1 4 ${knobShadowColour}`,
    lensTint,
    modalScrim,
    sheetScrim,
    accent,
    onAccent: readableOn(accent, GLASS_CONTRAST.label),
    accentHover: fillHover(accent),
    accentText: asText(accent),
    accentTint: accentTint.tint,
    onAccentTint: accentTint.on,
    accentTintHover: tintHover(accentTint.tint, accentTint.on),
    accentTintRecess,
    accentWash,
    focusTint: withAlpha(mixColors(opaque(surfaceTint), accent, alphaOf(accentWash)), alphaOf(surfaceTint)),
    series: seriesColors(accent, isLight, hue => legibleOn(hue, [card], isLight, GLASS_CONTRAST.boundary + MARGIN)),
    destructive: DESTRUCTIVE,
    onDestructive: readableOn(DESTRUCTIVE, GLASS_CONTRAST.label),
    destructiveHover: fillHover(DESTRUCTIVE),
    destructiveText: asText(DESTRUCTIVE),
    destructiveTint: destructiveTint.tint,
    onDestructiveTint: destructiveTint.on,
    destructiveTintHover: tintHover(destructiveTint.tint, destructiveTint.on),
    positive: POSITIVE,
    onPositive: readableOn(POSITIVE, GLASS_CONTRAST.label),
    positiveHover: fillHover(POSITIVE),
    positiveText: asText(POSITIVE),
    positiveTint: positiveTint.tint,
    onPositiveTint: positiveTint.on,
    positiveTintHover: tintHover(positiveTint.tint, positiveTint.on),
    warning: WARNING,
    onWarning: readableOn(WARNING, GLASS_CONTRAST.label),
    warningHover: fillHover(WARNING),
    warningText: asText(WARNING),
    warningTint: warningTint.tint,
    onWarningTint: warningTint.on,
    warningTintHover: tintHover(warningTint.tint, warningTint.on),
  };
}

/**
 * The opaque colour of `tint` (a `GlassTheme` glass tint) over what a `seed`'s wallpaper blurs
 * to: what a card of that theme looks like, for a swatch or a preview that cannot be glass.
 */
export function glassColor(tint: string, seed: GlassThemeSeed): string {
  return glassOver(tint, backdropsOf(seed).middle);
}

/** The backdrops `makeGlassTheme` solves a seed's theme against: what its wallpaper blurs to, and its end that works against text. */
export function glassBackdrops(seed: GlassThemeSeed): { middle: string; hardest: string } {
  return backdropsOf(seed);
}

const SYSTEM_BLUE = '#0A84FF';

/** What the kit's own dark theme is made from. */
export const DARK_GLASS_SEED: GlassThemeSeed = {
  isLight: false,
  wallpaper: ['#0D0F24', '#1A1F47', '#0A142E', '#2E1442', '#17335C', '#0F2447', '#0A0D1A', '#24173D', '#0D1224'],
  accent: SYSTEM_BLUE,
};

/** What the kit's own light theme is made from. */
export const LIGHT_GLASS_SEED: GlassThemeSeed = {
  isLight: true,
  wallpaper: ['#F2D9E0', '#D6E6FC', '#CCEDFA', '#F7E3CC', '#E0DBFA', '#C2E0FC', '#E6DBF5', '#D6EBFA', '#E0D1F2'],
  accent: SYSTEM_BLUE,
};

/** The kit's own theme, light and dark. */
export const GLASS_THEME_PAIR: GlassThemePair = { light: LIGHT_GLASS_SEED, dark: DARK_GLASS_SEED };

const themesBySeed = new WeakMap<GlassThemeSeed, GlassTheme>();

/**
 * The theme `seed` makes: made the first time it is asked for, and the same object every time
 * after. For the seeds an app keeps for its whole life, a catalog of themes: none is solved
 * until it is shown, and two entries with the same seed object share one theme. The seed is
 * not to be changed afterwards; a seed made for the occasion goes to `makeGlassTheme`.
 */
export function glassThemeOf(seed: GlassThemeSeed): GlassTheme {
  let theme = themesBySeed.get(seed);
  if (theme === undefined) {
    theme = makeGlassTheme(seed);
    themesBySeed.set(seed, theme);
  }
  return theme;
}

/** The dark theme a control falls back to outside any `GlassThemeProvider`. Made when first asked for. */
export function darkGlassTheme(): GlassTheme {
  return glassThemeOf(DARK_GLASS_SEED);
}

/** The kit's light theme. Made when first asked for. */
export function lightGlassTheme(): GlassTheme {
  return glassThemeOf(LIGHT_GLASS_SEED);
}
