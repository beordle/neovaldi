import { IRenderedElementBase } from 'valdi_tsx/src/IRenderedElementBase';
import { IRenderedElementHolder } from 'valdi_tsx/src/IRenderedElementHolder';
import { GlassKeyHandler, GlassKeys, glassKeys } from './GlassKeys';

/**
 * What a kit element that wraps one element of its own takes, so that its owner can keep track
 * of that element as it would with `ref` on the element itself. A component's own `ref` is the
 * component, not what it renders.
 */
export interface GlassElementRef {
  elementRef?: IRenderedElementHolder<any>;
}

/**
 * The keys of one control while it has keyboard focus: the arrows that move a slider, step a
 * stepper or flip a switch.
 *
 * A control keeps one as a field and gives it as the `ref` of the element keyboard focus stops
 * at, the one that carries its `accessibilityCategory`, or of each such element when it has
 * several:
 *
 *     private readonly keys = new GlassFocusKeys(press => this.onKey(press));
 *     ...
 *     <view ref={this.keys} accessibilityCategory="input" ... />
 *
 * A `LiquidGlass`, a `JfaGlass` or a `GlassPressable` takes it as `elementRef`.
 *
 * The handler gets the presses that come while one of those elements has focus, before any
 * handler of `glassKeys`, and returns whether it acted. It is in use for as long as an element
 * is rendered with it, so there is nothing to undo when the control goes.
 */
export class GlassFocusKeys implements IRenderedElementHolder<any> {
  private readonly elements = new Set<number>();
  private stop?: () => void;

  constructor(private readonly handler: GlassKeyHandler, private readonly keys: GlassKeys = glassKeys) {}

  /** Whether `element`, the `id` of a rendered element, is one this was given to. */
  owns(element: number): boolean {
    return this.elements.has(element);
  }

  onElementCreated(element: IRenderedElementBase<any>): void {
    const id = (element as { id?: number }).id;
    if (id === undefined) {
      return;
    }
    this.elements.add(id);
    if (this.stop === undefined) {
      this.stop = this.keys.handleFocused(focused => this.elements.has(focused), this.handler);
    }
  }

  onElementDestroyed(element: IRenderedElementBase<any>): void {
    const id = (element as { id?: number }).id;
    if (id === undefined || !this.elements.delete(id)) {
      return;
    }
    if (this.elements.size === 0) {
      this.stop?.();
      this.stop = undefined;
    }
  }

  setElements(elements: IRenderedElementBase<any>[]): void {
    for (const element of elements) {
      this.onElementCreated(element);
    }
  }
}
