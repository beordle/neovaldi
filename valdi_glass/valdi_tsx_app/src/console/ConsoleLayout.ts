import { bumpOn, insideOf, LiquidStage, motherRect, moved, Rect, rectAt } from '../liquid/LiquidGeometry';

/**
 * Who has the bottom of the screen. The tab bar and the composer are both always there; the one
 * that is not needed is a disc, the tabs' at the left and the composer's at the right.
 *
 * - `both`: two rows, the composer over the whole tab bar.
 * - `composer`: one row, the tabs a disc.
 * - `tabs`: one row, the composer a disc.
 */
export type ConsoleRows = 'both' | 'composer' | 'tabs';

export type ConsolePanel = 'none' | 'tools' | 'access' | 'effort' | 'context' | 'ask' | 'danger' | 'changes' | 'voice';

export interface ConsoleSituation {
  rows: ConsoleRows;
  panel: ConsolePanel;
  /** At work, which parts the stop button from the composer. */
  working: boolean;
  /** While something is written the tabs are out of the way, inside the composer. */
  editing: boolean;
}

export interface ConsoleLayout {
  tabs: Rect;
  composer: Rect;
  stop: Rect;
  /** What has grown out of the composer; inside it while nothing has. */
  panel: Rect;
  /** A second drop of the panel: the taking of changes, or a side of the voice. */
  second: Rect;
  third: Rect;
}

const DISC = 52;
const BAR_HEIGHT = 56;
/** Between rows, and between discs and what is beside them: out of the reach of a neck. */
const ROW_GAP = 14;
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
  const { rows, working, editing } = situation;
  // A composer that is a disc has no room for a panel to grow from.
  const panel = rows === 'tabs' ? 'none' : situation.panel;
  const row = motherRect(stage);
  const end = row.left + row.width;
  const disc = (left: number): Rect => ({ left, top: row.top, width: DISC, height: DISC });

  let tabs = disc(row.left);
  let composer: Rect;
  if (rows === 'tabs') {
    composer = disc(end - DISC);
    tabs = { ...row, width: row.width - DISC - APART };
  } else if (rows === 'both') {
    composer = moved(row, 0, -BAR_HEIGHT - ROW_GAP);
    tabs = { ...row, top: row.top + row.height - BAR_HEIGHT, height: BAR_HEIGHT };
  } else if (editing) {
    composer = row;
    tabs = insideOf(row, row.left, 36);
  } else {
    const left = row.left + DISC + APART;
    composer = { ...row, left, width: end - left };
  }

  if (panel === 'voice') {
    // The whole composer gathers into one drop, with a lobe at either side that the voice moves.
    const middle = { x: composer.left + composer.width / 2, y: composer.top + composer.height - 48 };
    const drop = rectAt(middle.x, middle.y, 96, 96);
    return {
      tabs,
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
  return { tabs, composer, stop, panel: grown, second, third: hidden };
}

/** The swelling of the effort panel under the knob, `value` of the way along it. */
export function effortKnob(panel: Rect, value: number): Rect {
  const travel = panel.width - EFFORT_INSET * 2;
  return bumpOn({ ...panel, top: panel.top + 12 }, panel.left + EFFORT_INSET + travel * value, 58, 24, 60);
}

/** Room at either end of the effort panel for the words there. */
export const EFFORT_INSET = 48;
