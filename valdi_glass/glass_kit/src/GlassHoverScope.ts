import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';

/** Where a pointer is over an element: in the element and in the root, both counted from the leading edge. */
export interface GlassPointerPlace {
  x: number;
  y: number;
  absoluteX: number;
  absoluteY: number;
}

/**
 * Something that is told about the pointer over the controls inside it.
 *
 * The engine reports hover to the innermost element that listens and to none around it, so what
 * wraps a button never hears of it. Everything pressable in the kit therefore passes it on to the
 * nearest scope around it, which a component puts there with `GlassHoverScopeProvider`.
 */
export interface GlassHoverScope {
  /** The pointer came over `element`, which is `size` large. */
  pointerCame(element: object, place: GlassPointerPlace, size: { width: number; height: number }): void;
  /** The pointer left `element`, or `element` is gone. May come after another element was come over. */
  pointerLeft(element: object): void;
  /** A control inside is being pressed. */
  pressed(): void;
}

/** Says what is told about the pointer over the controls inside it. */
export const GlassHoverScopeProvider = createProviderComponentWithKeyName<GlassHoverScope>('GlassHoverScope');
