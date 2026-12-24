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
  /** Glass that is out only while the bar is in pieces; otherwise it is in the bar and goes where that goes. */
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
/** Glass that parts holds on to itself: slower than glass that meets, so that the neck is seen to give. */
const PARTING: SpringAnimationOptions = { stiffness: 150, damping: 19, beginFromCurrentState: true };

const slotOf = (row: Rect, index: number): number => row.left + (row.width * (index + 0.5)) / TAB_COUNT;
const barOf = (row: Rect): Rect => ({ ...row, top: row.top + row.height - BAR_HEIGHT, height: BAR_HEIGHT });

const beadsIn = (bar: Rect): Rect[] => [1, 2, 3].map(index => insideOf(bar, slotOf(bar, index)));

/** `row` is where the composer is when there is one row, and what the tab bar takes when there are two. */
export function twoRows(row: Rect): RowPose {
  const composer = moved(row, 0, -BAR_HEIGHT - ROW_GAP);
  const bar = barOf(row);
  return {
    composer,
    bar,
    beads: beadsIn(bar),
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
    beads: beadsIn(style === 'beads' ? row : bar[style]),
    face: { rect: slot, whole: false, shown: true },
  };
}

/**
 * The poses from two rows to one, `gathering`, or from one to two. The first is set out for at once.
 *
 * It is one movement, however many poses it goes by: the composer is sent to where it stays, once,
 * and the bar is given its next target while it is still at speed, so nothing halts on the way.
 */
export function rowPassage(style: PassageStyle, gathering: boolean, row: Rect): readonly PassageStep[] {
  const spring = gathering ? GlassMotion.settle : PARTING;
  const rest = gathering ? oneRow(row, style) : twoRows(row);
  /** A piece of the tab bar's row, hanging into the composer above it. */
  const hanging = (left: number, width: number, top: number, height: number): Rect => ({ left, width, top: row.top + top, height });
  const alone = (rect: Rect): TabFace => ({ rect, whole: false, shown: true });
  /** Where the chosen tab's icon waits for the others until there is room for them. */
  const firstOf = (bar: Rect): TabFace => alone({ ...bar, width: bar.width / TAB_COUNT });

  if (style === 'beads') {
    const bar = barOf(row);
    const drop = (index: number, y: number): Rect => rectAt(slotOf(row, index), y, BEAD, BEAD);
    const drops = [1, 2, 3].map(index => drop(index, bar.top + BAR_HEIGHT / 2));
    const whole: TabFace = { rect: bar, whole: true, shown: true };
    const inside = (index: number): Rect => insideOf(row, slotOf(row, index));
    if (gathering) {
      // The composer comes down to them, and takes them from the far end to the near one.
      const taking = (left: number): RowPose => ({
        composer: rest.composer,
        bar: drop(0, bar.top + BAR_HEIGHT / 2),
        beads: drops.map((bead, index) => (index < left ? bead : inside(index + 1))),
        face: { rect: bar, whole: false, shown: false },
      });
      return [
        { after: 0, pose: { ...taking(3), composer: twoRows(row).composer, face: whole }, spring },
        { after: 90, pose: taking(3), spring },
        { after: 40, pose: taking(2), spring },
        { after: 45, pose: taking(1), spring },
        { after: 45, pose: taking(0), spring },
        { after: 45, spring },
      ];
    }
    // The composer leaves them behind one after another, and they run together.
    const leaving = (count: number): RowPose => ({
      composer: rest.composer,
      bar: drop(0, bar.top + BAR_HEIGHT / 2),
      beads: drops.map((bead, index) => (index + 1 < count ? bead : inside(index + 1))),
      face: count > 2 ? whole : firstOf(bar),
    });
    return [
      { after: 0, pose: leaving(1), spring },
      { after: 55, pose: leaving(2), spring },
      { after: 55, pose: leaving(3), spring },
      { after: 55, pose: leaving(4), spring },
      { after: 100, spring },
    ];
  }

  let bar: Rect;
  let face: TabFace;
  if (style === 'draw') {
    bar = gathering ? hanging(row.left + 4, row.width * 0.5, 14, 38) : hanging(row.left + 4, 124, 6, 46);
    face = alone({ ...bar, width: gathering ? TAB_SLOT + 12 : bar.width });
  } else if (style === 'drip') {
    const width = gathering ? row.width * 0.4 : 104;
    bar = hanging(row.left + (row.width - width) / 2, width, gathering ? 14 : 4, gathering ? 38 : 48);
    // The icon's places are not over the drop, so it is seen only at either end.
    face = { rect: gathering ? rest.face.rect : bar, whole: false, shown: false };
  } else {
    bar = hanging(row.left, row.width, gathering ? 12 : 8, gathering ? 40 : 44);
    face = gathering ? { rect: bar, whole: true, shown: true } : firstOf(bar);
  }
  return [
    { after: 0, pose: { ...rest, bar, beads: beadsIn(bar), face }, spring },
    { after: gathering ? 70 : 110, spring },
  ];
}
