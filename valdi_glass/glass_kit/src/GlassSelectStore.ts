import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { GlassAnchor, GlassAnchorBounds } from './GlassAnchor';
import { GlassIconName } from './GlassIconOutlines';
import { GlassKeyPress, GlassKeys, glassKeys } from './GlassKeys';
import { GlassListMove, GlassTypeAhead, listMoveOf, movedHighlight } from './GlassListKeys';
import { GlassMotion } from './GlassMotion';
import { GlassStore } from './GlassStore';

/** One of the things a select offers. */
export interface GlassSelectOption {
  /** What the select's `value` is while this one is chosen. */
  id: string;
  title: string;
  /** Drawn before the title. */
  icon?: GlassIconName;
  /** False shows the option without letting it be chosen. Defaults to true. */
  enabled?: boolean;
}

/** The select a list belongs to, as far as the list needs it. */
export interface GlassSelectSource {
  /** The person chose the option `id`; the list is closing. */
  onChoose(id: string): void;
}

/** The list a select has open, or had open last: it is kept while it leaves the screen. */
export interface GlassSelectPresentation {
  /** Another number for each time a list is opened. */
  serial: number;
  open: boolean;
  source: GlassSelectSource;
  /** Where the field was when the list was opened. */
  anchor: GlassAnchor;
  options: readonly GlassSelectOption[];
  /** The chosen option's id. */
  value?: string;
  /** The option the arrows are on; -1 for none. */
  highlighted: number;
}

function usableOf(options: readonly GlassSelectOption[]): (index: number) => boolean {
  return index => options[index] !== undefined && options[index].enabled !== false;
}

/** The option a list opens on: the chosen one, or the first that can be chosen. */
function openingHighlight(options: readonly GlassSelectOption[], value: string | undefined): number {
  const usable = usableOf(options);
  const chosen = options.findIndex(option => option.id === value);
  return chosen >= 0 && usable(chosen) ? chosen : movedHighlight(-1, 'first', options.length, usable);
}

/**
 * The one list of options that is open in an app, whichever `GlassSelect` it belongs to. A
 * select sits deep in a page and its list covers the screen, so the select puts the list here
 * and the `GlassSelectHost` at the root shows it. The app creates one store and provides it
 * around both with `GlassSelectProvider`.
 *
 * While a list is open the store is on top of the app's keys (`glassKeys`): the arrows, Home
 * and End move the highlight, Enter and Space choose, typed text finds an option. Escape is the
 * overlay's.
 */
export class GlassSelectStore extends GlassStore<GlassSelectPresentation | undefined> {
  private serial = 0;
  private stopKeys?: () => void;
  private readonly typeAhead: GlassTypeAhead;

  constructor(private readonly keys: GlassKeys = glassKeys, now?: () => number) {
    super(undefined);
    this.typeAhead = new GlassTypeAhead(now);
  }

  /** Whether the list that is open is the one of `source`. */
  isOpenFor(source: GlassSelectSource): boolean {
    return this.current !== undefined && this.current.open && this.current.source === source;
  }

  /** Opens the list of `source` in place of whichever is open. Does nothing without options. */
  present(source: GlassSelectSource, anchor: GlassAnchor, options: readonly GlassSelectOption[], value: string | undefined): void {
    if (options.length === 0) {
      return;
    }
    const highlighted = openingHighlight(options, value);
    const presentation = { serial: ++this.serial, open: false, source, anchor, options, value, highlighted };
    this.typeAhead.reset();
    // In place first and then opened, so the list arrives where it hangs instead of travelling there.
    this.set(presentation);
    this.set({ ...presentation, open: true }, GlassMotion.open);
    if (this.stopKeys === undefined) {
      this.stopKeys = this.keys.handle(this.onKey);
    }
  }

  /** The select's options or its choice changed while its list may be open. */
  update(source: GlassSelectSource, options: readonly GlassSelectOption[], value: string | undefined): void {
    const { current } = this;
    if (current === undefined || !this.isOpenFor(source) || (current.options === options && current.value === value)) {
      return;
    }
    if (options.length === 0) {
      this.dismiss(source);
      return;
    }
    // The highlight stays on the option it was on, wherever that is now.
    const on = current.options[current.highlighted];
    const kept = on === undefined ? -1 : options.findIndex(option => option.id === on.id);
    const highlighted = kept >= 0 && usableOf(options)(kept) ? kept : openingHighlight(options, value);
    this.set({ ...current, options, value, highlighted });
  }

  /** Closes the list; given a source, only if the list is that select's. */
  dismiss(source?: GlassSelectSource): void {
    const { current } = this;
    if (current === undefined || !current.open || (source !== undefined && current.source !== source)) {
      return;
    }
    this.stopKeys?.();
    this.stopKeys = undefined;
    this.set({ ...current, open: false }, GlassMotion.dismiss);
  }

  /** Closes the list and hands the option at `index` to its select. An option out of use does nothing. */
  choose(index: number): void {
    const { current } = this;
    if (current === undefined || !current.open || !usableOf(current.options)(index)) {
      return;
    }
    this.dismiss();
    current.source.onChoose(current.options[index].id);
  }

  highlight(index: number): void {
    const { current } = this;
    if (current !== undefined && current.open && index >= 0 && index !== current.highlighted) {
      this.set({ ...current, highlighted: index });
    }
  }

  /** Moves the highlight from the option at `from`. Returns the option it is on, or -1 when none can be chosen. */
  moveHighlight(move: GlassListMove, from: number): number {
    const { current } = this;
    if (current === undefined || !current.open) {
      return -1;
    }
    const next = movedHighlight(from, move, current.options.length, usableOf(current.options));
    this.highlight(next);
    return next;
  }

  private onKey = (press: GlassKeyPress): boolean => {
    const { current } = this;
    if (current === undefined || !current.open || press.modified) {
      return false;
    }
    const { options, highlighted } = current;
    const usable = usableOf(options);
    const move = listMoveOf(press);
    if (move !== undefined) {
      this.moveHighlight(move, highlighted);
      return true;
    }
    if (press.key === 'Enter' || press.key === 'Space') {
      this.choose(highlighted);
      return true;
    }
    if (press.key === 'Text' && press.text !== undefined) {
      const found = this.typeAhead.find(press.text, options.map(option => option.title), highlighted, usable);
      if (found !== undefined) {
        this.highlight(found);
      }
      return true;
    }
    // Left and right have nothing to do in a list, and are not for the page under it.
    return press.key === 'ArrowLeft' || press.key === 'ArrowRight';
  };
}

/** Provides the app's one `GlassSelectStore` to its selects and to their host. */
export const GlassSelectProvider = createProviderComponentWithKeyName<GlassSelectStore>('GlassSelect');

/**
 * The height of a list `content` high that hangs from `anchor`: its own, or, when neither side
 * of the field has room for it, what the roomier side has, where it scrolls.
 */
export function selectListHeight(content: number, anchor: GlassAnchor, bounds: GlassAnchorBounds, gap: number): number {
  const under = bounds.height - bounds.bottom - (anchor.y + anchor.height + gap);
  const above = anchor.y - gap - bounds.top;
  return Math.max(0, Math.min(content, Math.max(under, above)));
}
