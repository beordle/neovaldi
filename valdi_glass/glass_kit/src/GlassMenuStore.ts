import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { GlassAnchor } from './GlassAnchor';
import { GlassIconName } from './GlassIconOutlines';
import { GlassKeyPress, GlassKeys, glassKeys } from './GlassKeys';
import { GlassListMove, listMoveOf, movedHighlight } from './GlassListKeys';
import { GlassMotion } from './GlassMotion';
import { GlassRole } from './GlassRole';
import { GlassStore } from './GlassStore';

/** One of the things a menu does. */
export interface GlassMenuItem {
  title: string;
  /** Drawn before the title. */
  icon?: GlassIconName;
  /** Drawn at the end of the row in secondary text. */
  detail?: string;
  /** `destructive` colours the row as a warning. Defaults to `normal`. */
  role?: GlassRole;
  /** For one of several exclusive choices: whether it is the chosen one. Leave out for an action. */
  selected?: boolean;
  /** False shows the item without letting it be chosen. Defaults to true. */
  enabled?: boolean;
  /** The person chose the item; the menu is closing. */
  onTap: () => void;
}

/** What the glass of a menu shows while it is still its button. */
export interface GlassMenuFace {
  icon: GlassIconName;
  /** The size the icon is drawn at in the button, in points. */
  iconSize: number;
}

/** A menu that is out of its button: opening, open, or on its way back. */
export interface GlassMenuPresentation {
  /** Another number for each time a menu comes out. */
  serial: number;
  /** False before it grows and while it shrinks back. */
  open: boolean;
  /** Whose menu it is: the button, which draws nothing while the menu has its glass. */
  source: object;
  /** Where the button was. */
  anchor: GlassAnchor;
  face: GlassMenuFace;
  items: readonly GlassMenuItem[];
  /** The item the arrows are on; -1 for none. */
  highlighted: number;
}

function usableOf(items: readonly GlassMenuItem[]): (index: number) => boolean {
  return index => items[index] !== undefined && items[index].enabled !== false;
}

/**
 * The one menu that is out in an app, whichever `GlassMenuButton` it grew from. The button sits
 * deep in a page and its menu lies over the screen, so the button hands its glass over here and
 * the `GlassMenuHost` at the root draws it, from the button's shape to the menu's and back. The
 * value is undefined once the glass is the button's again.
 */
export class GlassMenuStore extends GlassStore<GlassMenuPresentation | undefined> {
  private serial = 0;
  private stopKeys?: () => void;

  constructor(private readonly keys: GlassKeys = glassKeys) {
    super(undefined);
  }

  /** Whether the menu that is out has the glass of `source`. */
  isOutFor(source: object): boolean {
    return this.current !== undefined && this.current.source === source;
  }

  /** Grows the menu of `source` out of its button. Does nothing without items. */
  present(source: object, anchor: GlassAnchor, face: GlassMenuFace, items: readonly GlassMenuItem[]): void {
    if (items.length === 0) {
      return;
    }
    let { current } = this;
    if (current === undefined || current.source !== source) {
      current = { serial: ++this.serial, open: false, source, anchor, face, items, highlighted: -1 };
      // As the button first, so that the menu grows from it.
      this.set(current);
    }
    // One on its way back turns round where it is.
    this.set({ ...current, items, highlighted: -1, open: true }, GlassMotion.grow);
    if (this.stopKeys === undefined) {
      this.stopKeys = this.keys.handle(this.onKey);
    }
  }

  /** Shrinks the menu back into its button; given a source, only if the menu is that one's. */
  dismiss(source?: object): void {
    const { current } = this;
    if (current === undefined || !current.open || (source !== undefined && current.source !== source)) {
      return;
    }
    this.stopKeys?.();
    this.stopKeys = undefined;
    const leaving = { ...current, open: false };
    this.set(leaving, {
      ...GlassMotion.shrink,
      completion: () => {
        // Unless it was opened again, or another took its place.
        if (this.current === leaving) {
          this.set(undefined);
        }
      },
    });
  }

  /** The button of the menu is gone, so there is nothing to shrink back into. */
  abandon(source: object): void {
    if (this.isOutFor(source)) {
      this.stopKeys?.();
      this.stopKeys = undefined;
      this.set(undefined);
    }
  }

  /** Closes the menu and does what the item at `index` does. An item out of use does nothing. */
  choose(index: number): void {
    const { current } = this;
    if (current === undefined || !current.open || !usableOf(current.items)(index)) {
      return;
    }
    this.dismiss();
    current.items[index].onTap();
  }

  /** Moves the highlight from the item at `from`. Returns the item it is on, or -1 when none can be chosen. */
  moveHighlight(move: GlassListMove, from: number): number {
    const { current } = this;
    if (current === undefined || !current.open) {
      return -1;
    }
    const highlighted = movedHighlight(from, move, current.items.length, usableOf(current.items));
    if (highlighted >= 0 && highlighted !== current.highlighted) {
      this.set({ ...current, highlighted });
    }
    return highlighted;
  }

  private onKey = (press: GlassKeyPress): boolean => {
    const { current } = this;
    if (current === undefined || !current.open || press.modified) {
      return false;
    }
    const move = listMoveOf(press);
    if (move !== undefined) {
      this.moveHighlight(move, current.highlighted);
      return true;
    }
    if ((press.key === 'Enter' || press.key === 'Space') && current.highlighted >= 0) {
      this.choose(current.highlighted);
      return true;
    }
    return press.key === 'ArrowLeft' || press.key === 'ArrowRight';
  };
}

/** Provides the app's one `GlassMenuStore` to its menu buttons and to their host. */
export const GlassMenuProvider = createProviderComponentWithKeyName<GlassMenuStore>('GlassMenu');
