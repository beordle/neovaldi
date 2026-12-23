import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';

/**
 * The few measures every size in the kit is derived from. A different density is a different
 * base: `makeGlassMetrics({ ...DEFAULT_METRICS_BASE, unit: 5 })`.
 */
export interface GlassMetricsBase {
  /** The spacing unit. Every padding, gap and control height is a whole number of units. */
  unit: number;
  /** Corner radius of a content card, which the other radii follow from. */
  cardRadius: number;
  /** Font size of body text, which the other type sizes are fixed steps from. */
  typeSize: number;
  /** The smallest corner radius a nested surface is given, however tight its parent's padding. */
  minRadius: number;
}

export const DEFAULT_METRICS_BASE: GlassMetricsBase = { unit: 4, cardRadius: 24, typeSize: 13, minRadius: 6 };

/** A label's font and the height of its line box, spread onto it: `<label {...type.title} />`. */
export interface GlassTextStyle {
  font: string;
  height: number;
}

/**
 * The corner radius of a surface inset by `padding` inside a surface of radius `outerRadius`,
 * so that the two edges stay parallel around the corner.
 */
export function concentricRadius(outerRadius: number, padding: number, minRadius = DEFAULT_METRICS_BASE.minRadius): number {
  return Math.max(outerRadius - padding, minRadius);
}

/** The corner radius that makes a surface of `height` a capsule. */
export function pillRadius(height: number): number {
  return height / 2;
}

/** The height of the line box of a label set in `fontSize`: 1.4 times the size, on an even number of points. */
export function lineHeight(fontSize: number): number {
  return Math.round(fontSize * 0.7) * 2;
}

/** The font and line box of a label set in the system font at `fontSize`. */
export function textStyle(fontSize: number, bold = false): GlassTextStyle {
  return { font: bold ? systemBoldFont(fontSize) : systemFont(fontSize), height: lineHeight(fontSize) };
}

export interface GlassMetrics {
  base: GlassMetricsBase;
  /** `steps` spacing units, in points. */
  space(steps: number): number;
  spacing: {
    /** Padding of a content card: 3 units. */
    cardPadding: number;
    /** Padding of a tile, and of a pill or a row at its ends: 3 units. */
    tilePadding: number;
    /** Padding of a menu, whose rows sit close to its edge: 3 units. */
    menuPadding: number;
    /** Padding of a dialog, a sheet or a pushed page: 5 units. */
    panelPadding: number;
    /** Gap between cards stacked on a page: 3 units. */
    cardGap: number;
    /** Gap between neighbours of one group: tiles, chips, keys, the rows of a list: 2 units. */
    gap: number;
    /** Gap between the rows of a menu, and between an icon and its label: 1 unit. */
    rowGap: number;
  };
  radius: {
    /** A content card: the base radius. */
    card: number;
    /** A panel floating over the page (alert, sheet, menu, popover): one unit rounder than a card. */
    panel: number;
    /** A glass tile standing on the wallpaper, one of a row: one unit tighter than a card. */
    tile: number;
    /** A row or option inside a panel: concentric with the panel at the menu padding. */
    row: number;
    /** A tile or row inside a card: concentric with the card at the card padding. */
    inset: number;
    /** An icon well: 2 units. */
    well: number;
  };
  height: {
    /** A control or a row holding one: a button, a slider, an option. 11 units. */
    control: number;
    /** A floating bar or capsule that holds controls or a line of text: a tab bar, a toast. 12 units. */
    bar: number;
    /** A menu row: 10 units. */
    menuRow: number;
    /** A compact control such as a step button: 9 units. */
    compact: number;
    /** A small pill button: 7 units. */
    pill: number;
    /** A trigger tile holding a title and a subtitle: 17 units. */
    tile: number;
    /** An icon well, square: 7 units. */
    well: number;
    /**
     * The smallest a touch target is, in either direction: 11 units, 44 points. A control drawn
     * smaller reaches it with `touchExtension`.
     */
    touch: number;
  };
  /** How thick a bar that shows a value is, by what the bar is for. */
  bar: {
    /** A bar the finger drags: its whole thickness is the handle. 7 units. */
    slider: number;
    /** A bar that only shows a value: a gauge, a progress bar. 3 units. */
    gauge: number;
    /** A rail a knob rides on: the knob is the handle, the rail a line. 2 units. */
    rail: number;
  };
  type: {
    /** Title of a panel, a dialog or a sheet: bold, 4 steps above body. */
    headline: GlassTextStyle;
    /** Text typed into a field: 2 steps above body. */
    input: GlassTextStyle;
    /** Title of a card or a tile, and the label of a button: bold, 1 step above body. */
    title: GlassTextStyle;
    /** An item of a menu or a sidebar that is not the chosen one: 1 step above body. */
    item: GlassTextStyle;
    /** Body text and values. */
    body: GlassTextStyle;
    bodyStrong: GlassTextStyle;
    /** Secondary text of a row or a panel: 1 step below body. Bold, the label of a small pill button. */
    label: GlassTextStyle;
    labelStrong: GlassTextStyle;
    /** Subtitle under a title, and bold, a section header: 2 steps below body. */
    caption: GlassTextStyle;
    captionStrong: GlassTextStyle;
  };
}

/**
 * Derives every size from `base`: spacing and control heights as multiples of the unit, nested
 * radii by the concentric rule, type sizes as fixed steps from the body size, and each line box
 * from its font size by `lineHeight`.
 */
export function makeGlassMetrics(base: GlassMetricsBase): GlassMetrics {
  const space = (steps: number): number => steps * base.unit;
  const spacing = {
    cardPadding: space(3),
    tilePadding: space(3),
    menuPadding: space(3),
    panelPadding: space(5),
    cardGap: space(3),
    gap: space(2),
    rowGap: space(1),
  };
  const panel = base.cardRadius + base.unit;
  const size = base.typeSize;
  return {
    base,
    space,
    spacing,
    radius: {
      card: base.cardRadius,
      panel,
      tile: concentricRadius(base.cardRadius, base.unit, base.minRadius),
      row: concentricRadius(panel, spacing.menuPadding, base.minRadius),
      inset: concentricRadius(base.cardRadius, spacing.cardPadding, base.minRadius),
      well: space(2),
    },
    height: {
      control: space(11),
      bar: space(12),
      menuRow: space(10),
      compact: space(9),
      pill: space(7),
      tile: space(17),
      well: space(7),
      touch: space(11),
    },
    bar: {
      slider: space(7),
      gauge: space(3),
      rail: space(2),
    },
    type: {
      headline: textStyle(size + 4, true),
      input: textStyle(size + 2),
      title: textStyle(size + 1, true),
      item: textStyle(size + 1),
      body: textStyle(size),
      bodyStrong: textStyle(size, true),
      label: textStyle(size - 1),
      labelStrong: textStyle(size - 1, true),
      caption: textStyle(size - 2),
      captionStrong: textStyle(size - 2, true),
    },
  };
}

/** The metrics the kit's controls are drawn with, and an app built on them lays out by. */
export const GLASS_METRICS: GlassMetrics = makeGlassMetrics(DEFAULT_METRICS_BASE);

/**
 * How far the touch area of a control `size` points across reaches past each of its two edges,
 * so that it is `GLASS_METRICS.height.touch` across. Nothing for a control already that large.
 */
export function touchExtension(size: number): number {
  return Math.max(0, (GLASS_METRICS.height.touch - size) / 2);
}

/** The four touch-area attributes that bring a control `width` by `height` points up to the smallest touch target. */
export function touchArea(
  width: number,
  height: number,
): { touchAreaExtensionTop: number; touchAreaExtensionBottom: number; touchAreaExtensionLeft: number; touchAreaExtensionRight: number } {
  const vertical = touchExtension(height);
  const horizontal = touchExtension(width);
  return {
    touchAreaExtensionTop: vertical,
    touchAreaExtensionBottom: vertical,
    touchAreaExtensionLeft: horizontal,
    touchAreaExtensionRight: horizontal,
  };
}

/**
 * The sizes of the controls the kit draws at one size only, for an app that leaves room for one
 * or lines something up with it. A control reads its own size from here.
 *
 * The values that are whole numbers of units are derived from `GLASS_METRICS`. The others are
 * off the scale: they are the sizes the controls were drawn at before the scale was made, kept
 * to the pixel and written out here, in one place, until it is decided which way each moves
 * (the kit guide lists each with the nearest value on the scale). `GlassMetrics.spec.ts` holds
 * the list, so a size cannot join it or leave it unnoticed.
 */
export const GLASS_CONTROL_SIZES = {
  toggle: {
    /** 13 units. */
    width: GLASS_METRICS.space(13),
    /** Off the scale: 7.5 units. */
    height: 30,
    /** Off the scale: half a unit between the knob and the edge of the track, which makes the knob 26. */
    knobInset: 2,
    /** How wide the knob stretches under a finger: 8 units. */
    pressedKnobWidth: GLASS_METRICS.space(8),
  },
  tabBar: {
    /** `height.bar`: 12 units. */
    height: GLASS_METRICS.height.bar,
    /** Between the bar's edge and its tabs: 1 unit. */
    padding: GLASS_METRICS.space(1),
    /** Height of a tab and of the lens on the selected one. Off the scale: 9.5 units, 2 points short of filling the padded bar. */
    lens: 38,
  },
  textField: {
    /** Off the scale: 12.5 units. */
    height: 50,
    /** Before the text. Off the scale: 4.5 units. */
    paddingLeading: 18,
    /** After the text and its accessories. Off the scale: 2.5 units. */
    paddingTrailing: 10,
  },
  segmentedControl: {
    /** `height.menuRow`: 10 units. */
    height: GLASS_METRICS.height.menuRow,
    /** Between the track's edge and the selection pill. Off the scale: three quarters of a unit. */
    inset: 3,
  },
  actionSheet: {
    /** Height of the cancel pill under the list. Off the scale: 13.5 units. */
    cancelHeight: 54,
  },
  sheet: {
    /** Between the sheet and either side of the screen: 3 units. */
    margin: GLASS_METRICS.space(3),
    /** The grabber at its top: 11 units wide. */
    grabberWidth: GLASS_METRICS.space(11),
    /** Off the scale: a unit and a quarter. */
    grabberHeight: 5,
    /** Under the grabber. Off the scale: 3.5 units. */
    grabberGap: 14,
  },
} as const;
