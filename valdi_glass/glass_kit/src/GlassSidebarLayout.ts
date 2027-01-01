import { GlassIconName } from './GlassIconOutlines';
import { GLASS_METRICS } from './GlassMetrics';

const { height, spacing } = GLASS_METRICS;

/** One place a sidebar leads to. */
export interface GlassSidebarItem {
  /** Names the item to `selectedId` and `onSelect`. Unique in the sidebar. */
  id: string;
  label: string;
  /** Drawn before the label, and alone in a collapsed sidebar. An item without one shows the first character of its label there. */
  icon?: GlassIconName;
  /** What waits there, at the end of the row: a count. In a collapsed sidebar it is a dot. */
  badge?: string;
  /** False leaves the item in its place and takes it out of use. Defaults to true. */
  enabled?: boolean;
}

/** Items that belong together, under a title. */
export interface GlassSidebarSection {
  /** Names the section. Unique in the sidebar. */
  id: string;
  /** Drawn over the items. A section without one is set apart from the one before by space alone. */
  title?: string;
  /** Whether its title folds the items away and back. Needs a title. Defaults to false. */
  foldable?: boolean;
  items: readonly GlassSidebarItem[];
}

/** The height of an item, and the side of its square in a collapsed sidebar. */
export const SIDEBAR_ITEM_HEIGHT = height.menuRow;
/** The height of a section's title. */
export const SIDEBAR_TITLE_HEIGHT = height.pill;
/** The space between two sections. */
const SECTION_GAP = spacing.cardGap;
/** What an item and the gap under it take. */
const ITEM_STEP = SIDEBAR_ITEM_HEIGHT + spacing.rowGap;

/** Where an item of a sidebar is. */
export interface GlassSidebarPlace {
  item: GlassSidebarItem;
  top: number;
  /** Whether its section is folded: it then lies at the section's title, unseen. */
  folded: boolean;
}

/** Where a section of a sidebar is. */
export interface GlassSidebarSectionPlace {
  section: GlassSidebarSection;
  top: number;
  folded: boolean;
  /** Whether it is set apart by a line in place of its title, as in a collapsed sidebar. */
  line: boolean;
  items: readonly GlassSidebarPlace[];
}

export interface GlassSidebarLayout {
  sections: readonly GlassSidebarSectionPlace[];
  height: number;
}

/**
 * Where everything in a sidebar is, from the top of its list. A collapsed sidebar has no titles,
 * so nothing in it is folded: what a title hid could not be brought back.
 */
export function sidebarLayout(
  sections: readonly GlassSidebarSection[],
  folded: ReadonlySet<string>,
  collapsed: boolean,
): GlassSidebarLayout {
  let top = 0;
  const places = sections.map((section, index): GlassSidebarSectionPlace => {
    if (index > 0) {
      top += SECTION_GAP;
    }
    const start = top;
    const titled = section.title !== undefined && !collapsed;
    const isFolded = titled && section.foldable === true && folded.has(section.id);
    if (titled) {
      top += SIDEBAR_TITLE_HEIGHT;
    }
    const first = top;
    const items = section.items.map((item, place): GlassSidebarPlace => ({
      item,
      top: isFolded ? start : first + place * ITEM_STEP,
      folded: isFolded,
    }));
    if (!isFolded && items.length > 0) {
      top += items.length * ITEM_STEP - spacing.rowGap;
    }
    return { section, top: start, folded: isFolded, line: collapsed && index > 0, items };
  });
  return { sections: places, height: top };
}

/** Where the item named `id` is, unless there is none or its section is folded. */
export function sidebarPlaceOf(layout: GlassSidebarLayout, id: string | undefined): GlassSidebarPlace | undefined {
  for (const { items } of layout.sections) {
    const found = items.find(({ item }) => item.id === id);
    if (found !== undefined) {
      return found.folded ? undefined : found;
    }
  }
  return undefined;
}
