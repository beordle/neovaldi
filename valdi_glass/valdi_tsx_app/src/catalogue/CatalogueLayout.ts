/**
 * Where the blocks of the catalogue's list sit. Every block has a height that is known before
 * it is built, which is what lets its content be built later (`GlassDeferred`) and lets the
 * category index scroll to a category without measuring anything.
 */

/** One block of the list: a category's heading, or an entry. */
export interface CatalogueBlock {
  /** The category the block belongs to. */
  section: string;
  height: number;
}

/** A category as laid out: where its first block starts, and how much its blocks take. */
export interface CatalogueSection {
  id: string;
  top: number;
  height: number;
}

/**
 * The categories of `blocks`, in the order they first appear, with where each starts when the
 * blocks are stacked from `top`. A category's blocks are expected to follow one another.
 */
export function stackSections(blocks: readonly CatalogueBlock[], top = 0): CatalogueSection[] {
  const sections: CatalogueSection[] = [];
  let y = top;
  for (const block of blocks) {
    const last = sections[sections.length - 1];
    if (last !== undefined && last.id === block.section) {
      last.height += block.height;
    } else {
      sections.push({ id: block.section, top: y, height: block.height });
    }
    y += block.height;
  }
  return sections;
}

/** How far the top of a category may be below the top of the list and still be the one showing. */
const SECTION_LEAD = 24;

/**
 * The category showing at the top of a list scrolled to `y`: the last one that starts at or
 * above `y`, counting one that starts just below as there. Undefined for a list without
 * categories.
 */
export function sectionAt(sections: readonly CatalogueSection[], y: number): string | undefined {
  let showing: string | undefined = sections.length > 0 ? sections[0].id : undefined;
  for (const section of sections) {
    if (section.top <= y + SECTION_LEAD) {
      showing = section.id;
    }
  }
  return showing;
}

/** Where to scroll the list to for the category `id` to start at its top; undefined when the list has no such category. */
export function sectionTop(sections: readonly CatalogueSection[], id: string): number | undefined {
  for (const section of sections) {
    if (section.id === id) {
      return section.top;
    }
  }
  return undefined;
}
