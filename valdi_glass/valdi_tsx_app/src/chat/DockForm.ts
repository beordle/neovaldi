/** Where an element of the dock is: from the left and up from the bottom of the screen, in points. */
export interface DockFrame {
  left: number;
  bottom: number;
  width: number;
  height: number;
}

/** Something inside the bar: from the bar's left and top edges, and how much of it is seen, 0 to 1. */
export interface BarItem {
  left: number;
  top: number;
  width: number;
  height: number;
  shown: number;
}

/**
 * Everything about the dock that changes with its form, as numbers alone. Every element has a
 * place in every pose, so going from one pose to another inside an animation carries each along,
 * and a pose between two others is their blend.
 */
export interface DockPose {
  composer: DockFrame;
  /** How much of the composer is a field to write in: 1 all of it, 0 its round button alone. */
  field: number;
  bar: DockFrame;
  barShown: number;
  tabs: readonly BarItem[];
  /** The patch behind the chosen tab. */
  chosen: BarItem;
  /** How much the bar is a scale of the conversation. */
  scale: number;
  /** The round button at the end of the tab bar's row. */
  accessory: DockFrame;
  accessoryShown: number;
  /** How high above the bottom the dock's top edge is, which what floats over it keeps clear of. */
  top: number;
  /** How far up from the bottom the conversation is faded into the page, for the dock to read on. */
  veil: number;
}

/** What the dock is laid out in, and the tabs it has. */
export interface DockSpace {
  width: number;
  /** The strip at the bottom that system UI covers. */
  bottomInset: number;
  /** How much of the bottom the keyboard covers; 0 while it is hidden. */
  keyboardInset: number;
  tabCount: number;
  /** The tab the bar points out; none, and it points out none. */
  chosenTab: number | undefined;
}

export const DOCK_MARGIN = 16;
/** The composer's height, and so the diameter of the disc that stands beside it. */
export const COMPOSER_HEIGHT = 52;
/** The height of one tab of the column that rises over the bead. */
export const COLUMN_STEP = 52;
export const COLUMN_GAP = 8;
/** The scale's room before its first mark and after its last. */
export const SCALE_PADDING = 18;
const SCALE_WIDTH = 34;
const SCALE_HEIGHT = 264;
/** The scale stands above the button that goes to the newest message, which stands above the dock. */
const SCALE_RISE = 64;
const BAR_HEIGHT = 60;
const BAR_PADDING = 5;
const ROW_GAP = 11;
const KEYBOARD_GAP = 8;
const LEAST_BOTTOM = 20;

const restOf = (space: DockSpace): number => Math.max(LEAST_BOTTOM, space.bottomInset);
const endOf = (space: DockSpace): number => Math.max(DOCK_MARGIN, space.width - DOCK_MARGIN);

function tabsOf(space: DockSpace, place: (index: number) => BarItem): BarItem[] {
  const tabs: BarItem[] = [];
  for (let index = 0; index < space.tabCount; index++) {
    tabs.push(place(index));
  }
  return tabs;
}

/** The composer over the tab bar, two rows. */
export function stackedPose(space: DockSpace): DockPose {
  const rest = restOf(space);
  const end = endOf(space);
  const inner = end - DOCK_MARGIN;
  const composerBottom = rest + BAR_HEIGHT + ROW_GAP;
  const barWidth = Math.max(0, inner - BAR_HEIGHT - COLUMN_GAP);
  const step = Math.max(0, barWidth - BAR_PADDING * 2) / Math.max(1, space.tabCount);
  const top = composerBottom + COMPOSER_HEIGHT;
  return {
    composer: { left: DOCK_MARGIN, bottom: composerBottom, width: inner, height: COMPOSER_HEIGHT },
    field: 1,
    bar: { left: DOCK_MARGIN, bottom: rest, width: barWidth, height: BAR_HEIGHT },
    barShown: 1,
    tabs: tabsOf(space, index => ({ left: BAR_PADDING + index * step, top: 0, width: step, height: BAR_HEIGHT, shown: 1 })),
    chosen: {
      left: BAR_PADDING + (space.chosenTab ?? 0) * step,
      top: BAR_PADDING,
      width: step,
      height: BAR_HEIGHT - BAR_PADDING * 2,
      shown: 1,
    },
    scale: 0,
    accessory: { left: end - BAR_HEIGHT, bottom: rest, width: BAR_HEIGHT, height: BAR_HEIGHT },
    accessoryShown: 1,
    top,
    veil: top,
  };
}

/**
 * One row: the tab bar a disc showing the chosen tab, and the composer down beside it. The edges
 * that stay put are what makes it read as one thing changing shape: the bar keeps its left and
 * bottom edges and the composer its right edge, while its left edge gives way to the disc.
 */
export function mergedPose(space: DockSpace): DockPose {
  const rest = restOf(space);
  const end = endOf(space);
  const left = DOCK_MARGIN + COMPOSER_HEIGHT + COLUMN_GAP;
  const whole = { left: 0, top: 0, width: COMPOSER_HEIGHT, height: COMPOSER_HEIGHT };
  const top = rest + COMPOSER_HEIGHT;
  return {
    composer: { left, bottom: rest, width: Math.max(0, end - left), height: COMPOSER_HEIGHT },
    field: 1,
    bar: { left: DOCK_MARGIN, bottom: rest, width: COMPOSER_HEIGHT, height: COMPOSER_HEIGHT },
    barShown: 1,
    tabs: tabsOf(space, index => ({ ...whole, shown: index === space.chosenTab ? 1 : 0 })),
    chosen: { ...whole, shown: 0 },
    scale: 0,
    accessory: { left: end - COMPOSER_HEIGHT, bottom: rest, width: COMPOSER_HEIGHT, height: COMPOSER_HEIGHT },
    accessoryShown: 0,
    top,
    veil: top,
  };
}

/** Everything drawn into the composer's round button, under the thumb: the page is all conversation. */
export function beadPose(space: DockSpace): DockPose {
  const merged = mergedPose(space);
  const bead = merged.accessory;
  return {
    ...merged,
    composer: bead,
    field: 0,
    bar: bead,
    barShown: 0,
    veil: 0,
  };
}

/** The bead with the tabs risen over it in a column, to be picked by sliding on without lifting. */
export function columnPose(space: DockSpace): DockPose {
  const bead = beadPose(space);
  const width = COMPOSER_HEIGHT;
  const chosen = space.chosenTab;
  const slot = (index: number) => ({ left: 0, top: index * COLUMN_STEP, width, height: COLUMN_STEP });
  return {
    ...bead,
    bar: {
      left: bead.composer.left,
      bottom: bead.top + COLUMN_GAP,
      width,
      height: COLUMN_STEP * space.tabCount,
    },
    barShown: 1,
    tabs: tabsOf(space, index => ({ ...slot(index), shown: 1 })),
    chosen: {
      left: 4,
      top: (chosen ?? space.tabCount - 1) * COLUMN_STEP + 4,
      width: width - 8,
      height: COLUMN_STEP - 8,
      shown: chosen === undefined ? 0 : 1,
    },
  };
}

/** The tab a finger that slid `rise` points up from the bead is on, or none below the column. */
export function columnTabAt(rise: number, tabCount: number): number | undefined {
  const fromBottom = Math.floor((rise - COMPOSER_HEIGHT / 2 - COLUMN_GAP) / COLUMN_STEP);
  return fromBottom < 0 ? undefined : Math.max(0, tabCount - 1 - fromBottom);
}

/** The bead, and over it the tab bar stood on end as a scale of the whole conversation. */
export function scalePose(space: DockSpace): DockPose {
  const bead = beadPose(space);
  const centre = { left: 0, top: (SCALE_HEIGHT - SCALE_WIDTH) / 2, width: SCALE_WIDTH, height: SCALE_WIDTH, shown: 0 };
  return {
    ...bead,
    bar: {
      left: bead.composer.left + (COMPOSER_HEIGHT - SCALE_WIDTH) / 2,
      bottom: bead.top + SCALE_RISE,
      width: SCALE_WIDTH,
      height: SCALE_HEIGHT,
    },
    barShown: 1,
    tabs: tabsOf(space, () => centre),
    chosen: centre,
    scale: 1,
  };
}

/** The composer alone, across the screen and above the keyboard. */
export function editingPose(space: DockSpace): DockPose {
  const merged = mergedPose(space);
  const bottom = space.keyboardInset > 0 ? space.keyboardInset + KEYBOARD_GAP : restOf(space);
  const top = bottom + COMPOSER_HEIGHT;
  return {
    ...merged,
    composer: { left: DOCK_MARGIN, bottom, width: endOf(space) - DOCK_MARGIN, height: COMPOSER_HEIGHT },
    barShown: 0,
    top,
    veil: top,
  };
}

/** What is `t` of the way from `a` to `b`, number by number; both have the same shape. */
export function blend<T>(a: T, b: T, t: number): T {
  if (t <= 0) {
    return a;
  }
  if (t >= 1) {
    return b;
  }
  return mix(a, b, t) as T;
}

function mix(a: unknown, b: unknown, t: number): unknown {
  if (typeof a === 'number') {
    return a + ((b as number) - a) * t;
  }
  if (Array.isArray(a)) {
    return a.map((item, index) => mix(item, (b as unknown[])[index], t));
  }
  const from = a as Record<string, unknown>;
  const to = b as Record<string, unknown>;
  const result: Record<string, unknown> = {};
  Object.keys(from).forEach(key => (result[key] = mix(from[key], to[key], t)));
  return result;
}
