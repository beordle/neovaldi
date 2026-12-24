import { bumpOn, insideOf, LiquidStage, motherRect, Rect, rectAt } from '../liquid/LiquidGeometry';
import { oneRow, PassageStyle, RowPose, TabFace, twoRows } from './RowPassage';

/**
 * Who has the bottom of the screen. The tab bar and the composer can both always be reached.
 *
 * - `both`: two rows, the composer over the whole tab bar.
 * - `composer`: one row. The tab bar is in the composer, which shows the chosen tab's icon.
 * - `tabs`: one row, the composer a disc at the right.
 */
export type ConsoleRows = 'both' | 'composer' | 'tabs';

export type ConsolePanel = 'none' | 'tools' | 'access' | 'effort' | 'context' | 'ask' | 'danger' | 'changes' | 'voice';

export interface ConsoleSituation {
  rows: ConsoleRows;
  panel: ConsolePanel;
  /** At work, which parts the stop button from the composer. */
  working: boolean;
  /** While something is written the tabs' icon is out of the way too. */
  editing: boolean;
  style: PassageStyle;
  /** Between one row and two, where the rows are; at rest, where they belong. */
  pose?: RowPose;
}

export interface ConsoleLayout {
  /** The glass of the tab bar, its pieces, and where its icons are. */
  tabs: Rect;
  beads: readonly Rect[];
  face: TabFace;
  composer: Rect;
  stop: Rect;
  /** What has grown out of the composer; inside it while nothing has. */
  panel: Rect;
  /** A second drop of the panel: the taking of changes, or a side of the voice. */
  second: Rect;
  third: Rect;
}

const DISC = 52;
/** Between a disc and what is beside it: out of the reach of a neck. */
const APART = 12;
/** Between the composer and its stop button: well within it. */
const JOINED = 5;
/** How deep a panel sits in the composer, so that the two are one. */
const ROOT = 5;

const PANEL_HEIGHTS: Record<ConsolePanel, number> = {
  none: 0,
  tools: 56,
  access: 52,
  effort: 56,
  context: 168,
  ask: 108,
  danger: 108,
  changes: 52,
  voice: 0,
};

export function consoleLayout(situation: ConsoleSituation, stage: LiquidStage): ConsoleLayout {
  const { rows, working, editing, style } = situation;
  // A composer that is a disc has no room for a panel to grow from.
  const panel = rows === 'tabs' ? 'none' : situation.panel;
  const row = motherRect(stage);
  const end = row.left + row.width;
  const disc = (left: number): Rect => ({ left, top: row.top, width: DISC, height: DISC });

  let { composer, bar: tabs, beads, face } = situation.pose ?? (rows === 'both' ? twoRows(row) : oneRow(row, style));
  if (rows === 'tabs') {
    composer = disc(end - DISC);
    tabs = { ...row, width: row.width - DISC - APART };
    beads = beads.map(() => insideOf(tabs));
    face = { rect: tabs, whole: true, shown: true };
  } else if (editing || panel === 'voice') {
    face = { ...face, shown: false };
  }

  if (panel === 'voice') {
    // The whole composer gathers into one drop, with a lobe at either side that the voice moves.
    const middle = { x: composer.left + composer.width / 2, y: composer.top + composer.height - 48 };
    const drop = rectAt(middle.x, middle.y, 96, 96);
    return {
      tabs: insideOf(drop),
      beads: beads.map(() => insideOf(drop)),
      face,
      composer: drop,
      stop: insideOf(drop),
      panel: insideOf(drop),
      second: rectAt(middle.x - 44, middle.y, 44, 44),
      third: rectAt(middle.x + 44, middle.y, 44, 44),
    };
  }

  const whole = composer;
  let stop = insideOf(composer, end);
  if (working && rows !== 'tabs') {
    composer = { ...composer, width: composer.width - DISC - JOINED };
    stop = { ...disc(end - DISC), top: composer.top };
  }
  const hidden = insideOf(composer);
  const height = PANEL_HEIGHTS[panel];
  const over: Rect = { left: whole.left + 8, top: whole.top - height + ROOT, width: whole.width - 16, height };
  let grown = over;
  let second = hidden;
  if (panel === 'none') {
    grown = hidden;
  } else if (panel === 'context') {
    grown = { ...over, left: end - 8 - 58, width: 58 };
  } else if (panel === 'changes') {
    const taking = 88;
    grown = { ...over, width: over.width - taking - JOINED };
    second = { ...over, left: over.left + over.width - taking, width: taking };
  }
  return { tabs, beads, face, composer, stop, panel: grown, second, third: hidden };
}

/** The swelling of the effort panel under the knob, `value` of the way along it. */
export function effortKnob(panel: Rect, value: number): Rect {
  const travel = panel.width - EFFORT_INSET * 2;
  return bumpOn({ ...panel, top: panel.top + 12 }, panel.left + EFFORT_INSET + travel * value, 58, 24, 60);
}

/** Room at either end of the effort panel for the words there. */
export const EFFORT_INSET = 48;
