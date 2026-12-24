import { AnimationOptions } from 'valdi_core/src/AnimationOptions';
import { IRenderer } from 'valdi_core/src/IRenderer';

/** What an animated change needs of the component it changes. Every Valdi `Component` is one. */
export interface GlassAnimatedOwner {
  readonly renderer: IRenderer;
  isDestroyed(): boolean;
}

/**
 * Makes `change`, a `setState` of `owner`, with `animation`, wherever it is called from.
 *
 * `Component.animate` does so only from a handler or a timer. While a component renders, and
 * `onViewModelUpdate` is part of that, the render a `setState` asks for joins the pass that is
 * under way, and the elements are put in their new places at once. So the change waits for the
 * end of that pass. It is made before this returns only if no
 * render is under way or due, which a `setState` just before is enough to bring about: a caller does
 * not read the changed state back.
 */
export function animateChange(owner: GlassAnimatedOwner, animation: AnimationOptions, change: () => void): void {
  const { renderer } = owner;
  renderer.onRenderComplete(() => {
    if (!owner.isDestroyed()) {
      renderer.animate(animation, change);
    }
  });
}
