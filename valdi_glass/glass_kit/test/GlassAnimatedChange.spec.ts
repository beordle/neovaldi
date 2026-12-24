import 'jasmine/src/jasmine';
import { animateChange, GlassAnimatedOwner } from 'glass_kit/src/GlassAnimatedChange';
import { GlassMotion } from 'glass_kit/src/GlassMotion';

/** A renderer as far as a change sees it: it is rendering or it is free. */
class Page {
  rendering = false;
  animating = false;
  destroyed = false;
  private waiting: (() => void)[] = [];

  readonly owner = {
    isDestroyed: () => this.destroyed,
    renderer: {
      onRenderComplete: (callback: () => void) => {
        if (this.rendering) {
          this.waiting.push(callback);
        } else {
          callback();
        }
      },
      animate: (_options: unknown, block: () => void) => {
        this.animating = !this.rendering;
        block();
        this.animating = false;
      },
    },
  } as unknown as GlassAnimatedOwner;

  endRender(): void {
    this.rendering = false;
    this.waiting.splice(0).forEach(callback => callback());
  }
}

describe('animateChange', () => {
  it('changes at once, animated, when nothing renders', () => {
    const page = new Page();
    const animated: boolean[] = [];
    animateChange(page.owner, GlassMotion.settle, () => animated.push(page.animating));
    expect(animated).toEqual([true]);
  });

  it('waits for the render that is under way, and is animated then', () => {
    const page = new Page();
    page.rendering = true;
    const animated: boolean[] = [];
    animateChange(page.owner, GlassMotion.settle, () => animated.push(page.animating));
    expect(animated).toEqual([]);
    page.endRender();
    expect(animated).toEqual([true]);
  });

  it('does nothing for a component that is gone by then', () => {
    const page = new Page();
    page.rendering = true;
    let changes = 0;
    animateChange(page.owner, GlassMotion.settle, () => changes++);
    page.destroyed = true;
    page.endRender();
    expect(changes).toBe(0);
  });
});
