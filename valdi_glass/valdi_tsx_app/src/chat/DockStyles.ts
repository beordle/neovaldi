import { beadPose, blend, columnPose, DockPose, DockSpace, editingPose, mergedPose, scalePose, stackedPose } from './DockForm';
import { DockScroll, DockScrollFollower, DockScrollLatch } from './DockScroll';

/** What the person is doing, as far as the dock is concerned. */
export interface DockSituation {
  /** 0 with everything out, 1 drawn back for reading. */
  quiet: number;
  editing: boolean;
  /** A finger is on its way from the bead to a tab. */
  choosing: boolean;
}

/**
 * One answer to the same question: while someone reads, how does the screen go to what is read
 * and writing and the tabs stay within reach? All of them have the dock's two rows in common.
 * They differ in what the rows become (`quietPose`), in what brings that about (`newScroll`),
 * and in what the dock is then for.
 */
export interface DockStyle {
  label: string;
  hint: string;
  quietPose: (space: DockSpace) => DockPose;
  newScroll: () => DockScroll;
  /** Whether the composer, while reading, is about the passage being read. */
  asksAboutPassage?: boolean;
}

const latch = (): DockScroll => new DockScrollLatch();

export const DOCK_STYLES: readonly DockStyle[] = [
  { label: '合并', hint: '往回翻，两行并成一行', quietPose: mergedPose, newScroll: latch },
  { label: '跟手', hint: '没有开关，手指走多少，底栏变多少', quietPose: mergedPose, newScroll: () => new DockScrollFollower() },
  { label: '成珠', hint: '整条收成一颗：点它输入，从它往上滑换标签', quietPose: beadPose, newScroll: latch },
  { label: '追问', hint: '停在哪一段，输入框就问哪一段', quietPose: mergedPose, newScroll: latch, asksAboutPassage: true },
  { label: '刻度', hint: '标签栏立成刻度，上下拖动定位', quietPose: scalePose, newScroll: latch },
];

export function dockPose(style: DockStyle, situation: DockSituation, space: DockSpace): DockPose {
  if (situation.editing) {
    return editingPose(space);
  }
  if (situation.choosing) {
    return columnPose(space);
  }
  return blend(stackedPose(space), style.quietPose(space), situation.quiet);
}
