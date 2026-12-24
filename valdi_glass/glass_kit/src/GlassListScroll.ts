import { ElementRef } from 'valdi_core/src/ElementRef';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { ScrollViewInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { GlassScrollActivity } from './GlassInteraction';
import { GlassOwner } from './GlassLifetime';
import { scrollShowing } from './GlassListKeys';

/**
 * The scroll of a list whose highlight the keyboard moves: where it is, how much of it shows,
 * and bringing an item into view. The list keeps one as a field and gives its `<scroll>` the
 * `ref` and the handlers:
 *
 *     private readonly scroll = new GlassListScroll(this);
 *     ...
 *     <scroll ref={this.scroll.ref} {...this.scroll.handlers}>
 */
export class GlassListScroll {
  readonly ref = new ElementRef<ScrollViewInteractive>();
  private readonly activity: GlassScrollActivity;
  private scrolled = 0;
  private shown = 0;
  /** An item asked for before the list was laid out. */
  private awaited?: { top: number; height: number };

  /** `onMoved` is called when the list was scrolled by the person or laid out in another size. */
  constructor(owner: GlassOwner, private readonly onMoved?: () => void) {
    this.activity = new GlassScrollActivity(owner);
  }

  /** How far the list is scrolled. */
  get offset(): number {
    return this.scrolled;
  }

  /** How much of the list shows; 0 until it is laid out. */
  get viewport(): number {
    return this.shown;
  }

  readonly handlers = {
    onLayout: (frame: ElementFrame): void => {
      const resized = frame.height !== this.shown;
      this.shown = frame.height;
      const { awaited } = this;
      this.awaited = undefined;
      if (awaited !== undefined) {
        this.show(awaited.top, awaited.height);
      }
      if (resized) {
        this.onMoved?.();
      }
    },
    onDragStart: (): void => this.activity.onDragStart(),
    onScroll: (event: { y: number }): void => {
      this.activity.onScroll();
      this.moved(event.y);
    },
    onScrollEnd: (event: { y: number }): void => {
      this.activity.onScrollEnd();
      this.moved(event.y);
    },
  };

  private moved(offset: number): void {
    if (offset !== this.scrolled) {
      this.scrolled = offset;
      this.onMoved?.();
    }
  }

  /** The list's scroll element is about to be another one, at its top and not laid out. */
  reset(): void {
    this.scrolled = 0;
    this.shown = 0;
    this.awaited = undefined;
  }

  /** Scrolls the item from `top` to `top + height` into view, if it is not; once the list is laid out, if it is not yet. */
  show(top: number, height: number): void {
    if (this.shown <= 0) {
      this.awaited = { top, height };
      return;
    }
    const offset = scrollShowing(this.scrolled, this.shown, top, height);
    if (offset !== this.scrolled) {
      this.scrollTo(offset);
    }
  }

  /** Scrolls to `offset` at once. */
  scrollTo(offset: number): void {
    this.awaited = undefined;
    const list = this.ref.single();
    if (list === undefined) {
      return;
    }
    // The offset it was last given is ignored, though the person may have scrolled away since.
    const contentOffsetY = list.getAttribute('contentOffsetY') === offset ? offset + 0.01 : offset;
    list.setAttributes({ contentOffsetX: 0, contentOffsetY, contentOffsetAnimated: false });
    this.moved(offset);
  }
}
