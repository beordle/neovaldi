import { ElementRef } from 'valdi_core/src/ElementRef';
import { ScrollViewInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassKeyPress } from './GlassKeys';

/**
 * Moving a highlight over a list that is worked from the keyboard, and finding an item in it by
 * typing: what a select, a command palette and a table have in common.
 */

/** Where a key asks a highlight to go: by so many items, or to an end. */
export type GlassListMove = number | 'first' | 'last';

/**
 * The move a press asks for in a list that runs down the screen, undefined for a key that asks
 * for none. A shortcut (`modified`) asks for none.
 */
export function listMoveOf(press: GlassKeyPress): GlassListMove | undefined {
  if (press.modified) {
    return undefined;
  }
  switch (press.key) {
    case 'ArrowDown':
      return 1;
    case 'ArrowUp':
      return -1;
    case 'Home':
      return 'first';
    case 'End':
      return 'last';
    default:
      return undefined;
  }
}

/**
 * The index a highlight at `current` is on after `move`, among `count` items of which `usable`
 * says the ones it may stop at. It passes over the others and stays where it is when there is
 * none further on: it does not go around the ends. With nothing highlighted (`current` is -1) a
 * move down starts at the top and a move up at the bottom. Returns -1 when no item is usable.
 */
export function movedHighlight(
  current: number,
  move: GlassListMove,
  count: number,
  usable: (index: number) => boolean,
): number {
  const seek = (from: number, step: number): number => {
    for (let index = from; index >= 0 && index < count; index += step) {
      if (usable(index)) {
        return index;
      }
    }
    return -1;
  };
  if (move === 'first') {
    return seek(0, 1);
  }
  if (move === 'last') {
    return seek(count - 1, -1);
  }
  const step = move < 0 ? -1 : 1;
  let at = current >= 0 && current < count ? current : step > 0 ? -1 : count;
  for (let left = Math.abs(move); left > 0; left--) {
    const next = seek(at + step, step);
    if (next < 0) {
      break;
    }
    at = next;
  }
  return at >= 0 && at < count && usable(at) ? at : -1;
}

/**
 * How far a list is scrolled once the item from `top` to `top + height` shows whole in a window
 * `viewport` high, changed as little as that takes. An item taller than the window shows its top.
 */
export function scrollShowing(offset: number, viewport: number, top: number, height: number): number {
  if (top < offset || height > viewport) {
    return top;
  }
  return Math.max(offset, top + height - viewport);
}

/** Scrolls the vertical list `ref` holds to `offset`, at once. Does nothing while there is no list. */
export function scrollListTo(ref: ElementRef<ScrollViewInteractive>, offset: number): void {
  const list = ref.single();
  if (list === undefined) {
    return;
  }
  // The offset it was last given is ignored, though the person may have scrolled away since.
  const contentOffsetY = list.getAttribute('contentOffsetY') === offset ? offset + 0.01 : offset;
  list.setAttributes({ contentOffsetX: 0, contentOffsetY, contentOffsetAnimated: false });
}

/** How long after the last character typing starts a new word. */
export const TYPE_AHEAD_PAUSE_MS = 1000;

/**
 * Finds an item by what is typed while a list has the keyboard, as a platform menu does: the
 * characters typed one after another make a word, and the item whose title begins with it is
 * found, whatever the case. The same character again and again goes through the items that begin
 * with it. After a pause a new word begins.
 */
export class GlassTypeAhead {
  private word = '';
  private typedAt = 0;

  /** `now` is the clock, in milliseconds. */
  constructor(private readonly now: () => number = () => Date.now()) {}

  /**
   * Adds `text` to the word and returns the index of the item it finds, looking from `current`
   * on and around the end; undefined when no usable item begins with the word.
   */
  find(text: string, titles: readonly string[], current: number, usable: (index: number) => boolean): number | undefined {
    const time = this.now();
    const typed = text.toLowerCase();
    if (typed.length === 0 || titles.length === 0) {
      return undefined;
    }
    this.word = time - this.typedAt > TYPE_AHEAD_PAUSE_MS ? typed : this.word + typed;
    this.typedAt = time;
    const first = this.word.charAt(0);
    const repeated = this.word.split('').every(character => character === first);
    const wanted = repeated ? first : this.word;
    // One character asks for another item than the current one; a longer word may still be it.
    const start = repeated ? current + 1 : Math.max(0, current);
    for (let step = 0; step < titles.length; step++) {
      const index = (start + step) % titles.length;
      if (usable(index) && titles[index].trim().toLowerCase().indexOf(wanted) === 0) {
        return index;
      }
    }
    return undefined;
  }

  /** Begins a new word at the next character. */
  reset(): void {
    this.word = '';
  }
}
