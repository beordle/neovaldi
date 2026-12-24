import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { insideOf, moved, Rect, rectAt } from '../liquid/LiquidGeometry';

/**
 * How the tab bar goes into the composer and comes out of it. Every way starts and ends in the
 * same two pictures; they differ in where the two pieces of glass meet and part.
 *
 * - `draw`: at the left, where the chosen tab's icon stays.
 * - `drip`: in the middle.
 * - `press`: along their whole length.
 * - `beads`: a drop for each tab, one after another.
 */
export type PassageStyle = 'draw' | 'drip' | 'press' | 'beads';

/** Where the tabs' icons are drawn, over whatever glass is there. */
export interface TabFace {
  rect: Rect;
  /** All of them side by side; otherwise the chosen one alone, in the middle. */
  whole: boolean;
  shown: boolean;
}

/** The two rows at one moment. */
export interface RowPose {
  composer: Rect;
  /** The glass of the tab bar. */
  bar: Rect;
  /** Glass that is out only while the bar is in pieces. */
  beads: readonly Rect[];
  face: TabFace;
}

/** A pose, and how long after the one before it is set out for. */
export interface PassageStep {
  after: number;
  /** Undefined for the pose at rest. */
  pose?: RowPose;
  spring: SpringAnimationOptions;
}

export const BAR_HEIGHT = 56;
/** Between the rows: out of the reach of a neck. */
export const ROW_GAP = 14;
/** The chosen tab's place in the composer while they are one row. */
export const TAB_SLOT = 44;
export const TAB_COUNT = 4;
const BEAD = 46;

const slotOf = (row: Rect, index: number): number => row.left + (row.width * (index + 0.5)) / TAB_COUNT;
const barOf = (row: Rect): Rect => ({ ...row, top: row.top + row.height - BAR_HEIGHT, height: BAR_HEIGHT });

/** `row` is where the composer is when there is one row, and what the tab bar takes when there are two. */
export function twoRows(row: Rect): RowPose {
  const composer = moved(row, 0, -BAR_HEIGHT - ROW_GAP);
  const bar = barOf(row);
  return {
    composer,
    bar,
    // Inside the bar, each where its drop comes from.
    beads: [1, 2, 3].map(index => insideOf(bar, slotOf(row, index))),
    face: { rect: bar, whole: true, shown: true },
  };
}

export function oneRow(row: Rect, style: PassageStyle): RowPose {
  const slot: Rect = { left: row.left + 4, top: row.top + (row.height - TAB_SLOT) / 2, width: TAB_SLOT, height: TAB_SLOT };
  const middle = row.top + row.height / 2;
  const bar: Record<PassageStyle, Rect> = {
    draw: insideOf(row, slot.left + TAB_SLOT / 2),
    drip: insideOf(row),
    press: rectAt(row.left + row.width / 2, middle, row.width - row.height, 12),
    beads: insideOf(row, slotOf(row, 0)),
  };
  return {
    composer: row,
    bar: bar[style],
    beads: [1, 2, 3].map(index => insideOf(row, slotOf(row, index))),
    face: { rect: slot, whole: false, shown: true },
  };
}

/** The poses from two rows to one, `gathering`, or from one to two. The first is set out for at once. */
export function rowPassage(style: PassageStyle, gathering: boolean, row: Rect): readonly PassageStep[] {
  const { settle, bouncy } = GlassMotion;
  const rest = gathering ? oneRow(row, style) : twoRows(row);
  const lifted = (by: number): Rect => moved(row, 0, -by);
  /** A piece of the tab bar's row, hanging into the composer above it. */
  const hanging = (left: number, width: number, top: number, height: number): Rect => ({ left, width, top: row.top + top, height });
  const alone = (rect: Rect): TabFace => ({ rect, whole: false, shown: true });

  if (style === 'beads') {
    const bar = barOf(row);
    const drop = (index: number, y: number): Rect => rectAt(slotOf(row, index), y, BEAD, BEAD);
    const apart: RowPose = {
      composer: lifted(BAR_HEIGHT + ROW_GAP),
      bar: drop(0, bar.top + BAR_HEIGHT / 2),
      beads: [1, 2, 3].map(index => drop(index, bar.top + BAR_HEIGHT / 2)),
      face: { rect: bar, whole: true, shown: true },
    };
    if (gathering) {
      // The composer comes down to them, and takes them from the far end to the near one.
      const taking = (left: number): RowPose => ({
        composer: lifted(24),
        bar: apart.bar,
        beads: apart.beads.map((bead, index) => (index < left ? bead : insideOf(lifted(24), slotOf(row, index + 1)))),
        face: { rect: bar, whole: false, shown: false },
      });
      return [
        { after: 0, pose: apart, spring: settle },
        { after: 190, pose: taking(2), spring: settle },
        { after: 80, pose: taking(1), spring: settle },
        { after: 80, pose: taking(0), spring: settle },
        { after: 80, spring: settle },
      ];
    }
    // They hang from it, let go of one after another, and run together.
    const hung = (y: number, index: number, count: number): Rect =>
      index < count ? drop(index, bar.top + BAR_HEIGHT / 2) : drop(index, y);
    const letting = (count: number): RowPose => {
      const composer = lifted(34 + count * 9);
      const y = composer.top + composer.height + 10;
      return {
        composer,
        bar: hung(y, 0, count),
        beads: [1, 2, 3].map(index => hung(y, index, count)),
        face: { rect: bar, whole: true, shown: count > 1 },
      };
    };
    return [
      { after: 0, pose: letting(0), spring: settle },
      { after: 130, pose: letting(1), spring: settle },
      { after: 70, pose: letting(2), spring: settle },
      { after: 70, pose: letting(3), spring: settle },
      { after: 70, pose: apart, spring: bouncy },
      { after: 170, spring: settle },
    ];
  }

  let composer: Rect;
  let bar: Rect;
  let face: TabFace;
  if (style === 'draw') {
    composer = lifted(gathering ? 26 : 40);
    bar = gathering ? hanging(row.left + 4, row.width * 0.5, 14, 38) : hanging(row.left + 4, 124, 6, 46);
    face = alone({ ...bar, width: gathering ? TAB_SLOT + 12 : bar.width });
  } else if (style === 'drip') {
    composer = lifted(gathering ? 26 : 42);
    const width = gathering ? row.width * 0.4 : 104;
    bar = hanging(row.left + (row.width - width) / 2, width, gathering ? 14 : 4, gathering ? 38 : 48);
    // The icon's places are not over the drop, so it is seen only at either end.
    face = { rect: gathering ? rest.face.rect : bar, whole: !gathering, shown: false };
  } else {
    composer = lifted(gathering ? 34 : 38);
    bar = hanging(row.left, row.width, gathering ? 12 : 8, gathering ? 40 : 44);
    face = { rect: bar, whole: true, shown: true };
  }
  return [
    { after: 0, pose: { composer, bar, beads: [1, 2, 3].map(index => insideOf(composer, slotOf(row, index))), face }, spring: settle },
    { after: gathering ? 150 : 170, spring: settle },
  ];
}
