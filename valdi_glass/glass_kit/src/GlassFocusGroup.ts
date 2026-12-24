import { moveFocus } from 'glass_kit/src/GlassHostBridge';
import { IRenderedElementBase } from 'valdi_tsx/src/IRenderedElementBase';
import { IRenderedElementHolder } from 'valdi_tsx/src/IRenderedElementHolder';
import { GlassKeyPress, GlassKeys, glassKeys } from './GlassKeys';

/** Acts on a press that comes while the item at `index` has keyboard focus, and returns whether it did. */
export type GlassFocusGroupHandler = (index: number, press: GlassKeyPress) => boolean;

/**
 * Items that take keyboard focus one by one and pass it among themselves: the rows of a list.
 *
 * A component keeps one as a field and gives `item(index)` as the `ref` (or `elementRef`) of the
 * element focus stops at in each item. The handler is asked, before any handler of `glassKeys`,
 * about the presses that come while an item has focus, and `focus(index)` moves the focus on.
 * It is in use for as long as an item is rendered with it, so there is nothing to undo.
 *
 * Where only one of the items should be reached with Tab, use `GlassFocusKeys` on that one.
 */
export class GlassFocusGroup {
  private readonly holders: Array<IRenderedElementHolder<any>> = [];
  /** The rendered element of each item, by its place. */
  private readonly elements = new Map<number, number>();
  private stop?: () => void;

  constructor(
    private readonly handler: GlassFocusGroupHandler,
    private readonly keys: GlassKeys = glassKeys,
    private readonly move: ((element: number) => void) | undefined = moveFocus,
  ) {}

  /** The `ref` of the item at `index`: the same one each time, so that it alone renders nothing anew. */
  item(index: number): IRenderedElementHolder<any> {
    return this.holders[index] ?? (this.holders[index] = this.makeHolder(index));
  }

  /** The item whose element is `element`; -1 when it is none of them. */
  indexOf(element: number | undefined): number {
    for (const [index, id] of this.elements) {
      if (id === element) {
        return index;
      }
    }
    return -1;
  }

  /**
   * Moves keyboard focus to the item at `index`, scrolled into sight. Does nothing when the item
   * is not rendered or is out of use, or on a host that cannot move it.
   */
  focus(index: number): void {
    const element = this.elements.get(index);
    if (element !== undefined) {
      this.move?.(element);
    }
  }

  private makeHolder(index: number): IRenderedElementHolder<any> {
    const added = (element: IRenderedElementBase<any>): void => {
      const { id } = element as { id?: number };
      if (id === undefined) {
        return;
      }
      this.elements.set(index, id);
      if (this.stop === undefined) {
        this.stop = this.keys.handleFocused(
          focused => this.indexOf(focused) >= 0,
          press => this.handler(this.indexOf(press.focus), press),
        );
      }
    };
    return {
      onElementCreated: added,
      onElementDestroyed: element => {
        // An item that changed places may have had its successor put in already.
        if (this.elements.get(index) !== (element as { id?: number }).id) {
          return;
        }
        this.elements.delete(index);
        if (this.elements.size === 0) {
          this.stop?.();
          this.stop = undefined;
        }
      },
      setElements: elements => elements.forEach(added),
    };
  }
}
