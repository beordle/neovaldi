import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { resizeDismisses } from './GlassAnchor';
import { DragGesture, DragRelease, DragSample } from './GlassDrag';
import { rubberBand } from './GlassGeometry';
import { GlassKeyPress, glassKeys } from './GlassKeys';
import { GlassMotion } from './GlassMotion';
import { followHostReducedMotion } from './GlassReducedMotion';

/** How far fading content travels while it arrives or leaves, in points. */
const FADE_TRAVEL = 36;
/** Content released further than this toward its edge, or flicked that far, is dismissed. */
const DISMISS_DRAG = 75;
/** The same for content that floats over a screen in use, which is a small thing swept aside. */
const SWEEP_DRAG = 24;
/** How far the content follows a finger toward its edge. */
const MAX_DRAG = 280;
/** The most the content stretches when dragged away from its edge. */
const REVERSE_DRAG_LIMIT = 60;

export type GlassOverlayPlacement = 'center' | 'bottom' | 'top' | 'left' | 'right' | 'free';

export type GlassOverlayTransition = 'fade' | 'slide' | 'none';

export interface GlassOverlayViewModel {
  open: boolean;
  /**
   * Called when the area outside the content is tapped, when the content is dragged away, and,
   * for a modal overlay, when Escape is pressed while it is the one on top.
   */
  onDismiss?: () => void;
  /**
   * Where the content sits. `center` centres it; `bottom`, `top`, `left` and `right` place it
   * against that edge, centred along it unless its own `alignSelf` says otherwise; `free` leaves
   * positioning to the content itself, for surfaces anchored to another element. Defaults to
   * `center`.
   */
  placement?: GlassOverlayPlacement;
  /**
   * Whether the overlay takes the screen: touches outside the content do not reach what is
   * underneath, and a tap there dismisses. A banner or a toast sets this false and floats above
   * a screen that stays in use. Defaults to true.
   */
  modal?: boolean;
  /**
   * Whether the content hangs from an element, placed where that element was when the overlay
   * was presented (`hangFrom`). When the overlay's size changes while it is open, the element
   * has moved and the overlay asks to be dismissed, as a platform menu is when its window is
   * resized. Defaults to false.
   */
  anchored?: boolean;
  /** Color dimming everything behind the content of a modal overlay. Leave out for no dimming. */
  scrimColor?: string;
  /** Space kept free between the content and the edge it is placed against. */
  edgeInset?: number;
  /**
   * How the content arrives and leaves. `fade` fades it over a short travel. `slide` moves it in
   * whole from beyond the edge it is placed against, as a sheet or a banner does. `none` leaves
   * it to the content, which stays in place and in sight for as long as it is given. Defaults to
   * `fade`.
   */
  transition?: GlassOverlayTransition;
  /**
   * How far the content travels, in points. A sliding surface gives its own extent plus its
   * inset, which is what takes it just off screen; without it a slide covers the whole overlay,
   * which suits content about as large as the overlay.
   */
  travel?: number;
  /**
   * Whether a drag toward the edge the content came from moves the content with the finger and,
   * released far enough or flicked that way, dismisses. A drag the other way stretches a little
   * and springs back.
   * On a modal overlay the drag is taken anywhere; on one that is not, beside its content the
   * touch is the screen's underneath.
   */
  dragToDismiss?: boolean;
  /**
   * Called with how far the content is dragged toward its edge, in points, as that changes;
   * negative while it is stretched the other way. For content that changes with the drag.
   */
  onDragOffsetChange?: (offset: number) => void;
  children?: unknown;
}

interface GlassOverlayState {
  /** Size of the overlay; 0 until the first layout pass. */
  width: number;
  height: number;
  /** How far the content is dragged toward its edge. */
  dragOffset: number;
  /** Whether the content is to fade in where it stays rather than travel there. */
  still: boolean;
}

/**
 * A full-size layer presenting its children above the rest of the screen. While closed it takes
 * no touches, and its content is either transparent, which the renderer skips entirely, or, when
 * it slides, off screen.
 *
 * The overlay follows `open`; change it inside `animate(GlassMotion.open | dismiss, ...)` to
 * have the content animate in and out. Place it as the last child of the element it should cover.
 */
export class GlassOverlay extends StatefulComponent<GlassOverlayViewModel, GlassOverlayState> {
  state: GlassOverlayState = { width: 0, height: 0, dragOffset: 0, still: followHostReducedMotion().current };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    // Along the content's travel only: a control dragged across it inside the content, or a
    // scroll going across it, keeps its touch. Both ways along it, since the content stretches
    // when pulled away from its edge.
    axis: () => (this.horizontal ? 'horizontal' : 'vertical'),
    onMove: sample => this.onDragMove(sample),
    onEnd: release => this.onDragEnd(release),
  });

  /** Takes this overlay's Escape handler out of `glassKeys`; set while it is in. */
  private stopHandlingEscape?: () => void;

  onCreate(): void {
    this.syncEscape();
    this.registerDisposable(
      followHostReducedMotion().subscribe(() => {
        this.setState({ still: followHostReducedMotion().current });
      }),
    );
  }

  onViewModelUpdate(): void {
    this.syncEscape();
  }

  onDestroy(): void {
    this.stopHandlingEscape?.();
  }

  /**
   * An open modal overlay closes on Escape. It asks for the key as it opens, so of several
   * that are open the one opened last, which is the one on top, is the one that closes.
   */
  private syncEscape(): void {
    const { open, onDismiss } = this.viewModel;
    const handles = open && (this.viewModel.modal ?? true) && onDismiss !== undefined;
    if (handles && this.stopHandlingEscape === undefined) {
      this.stopHandlingEscape = glassKeys.handle(this.onKey);
    } else if (!handles && this.stopHandlingEscape !== undefined) {
      this.stopHandlingEscape();
      this.stopHandlingEscape = undefined;
    }
  }

  private onKey = (press: GlassKeyPress): boolean => {
    if (press.key !== 'Escape' || press.modified || this.isDestroyed()) {
      return false;
    }
    this.onTapOutside();
    return true;
  };

  private get placement(): GlassOverlayPlacement {
    return this.viewModel.placement ?? 'center';
  }

  /** Whether the content arrives and leaves along the horizontal axis. */
  private get horizontal(): boolean {
    return this.placement === 'left' || this.placement === 'right';
  }

  /** 1 when the content leaves toward the bottom or the right, -1 toward the top or the left. */
  private get direction(): number {
    return this.placement === 'top' || this.placement === 'left' ? -1 : 1;
  }

  /** How far the closed content sits from its place; undefined for a slide not yet measured. */
  private closedTravel(): number | undefined {
    const { travel, transition } = this.viewModel;
    if (this.state.still || transition === 'none') {
      return 0;
    }
    if (travel !== undefined) {
      return travel;
    }
    if (transition !== 'slide') {
      return FADE_TRAVEL;
    }
    const extent = this.horizontal ? this.state.width : this.state.height;
    return extent > 0 ? extent : undefined;
  }

  onRender(): void {
    const { open, scrimColor, dragToDismiss } = this.viewModel;
    const placement = this.placement;
    const edgeInset = this.viewModel.edgeInset ?? 0;
    const modal = this.viewModel.modal ?? true;
    const travel = this.closedTravel();
    const offset = (open ? this.state.dragOffset : travel ?? 0) * this.direction;
    const visible = open || this.viewModel.transition === 'none' || (this.viewModel.transition === 'slide' && travel !== undefined && !this.state.still);
    const handlers = dragToDismiss ? this.drag.handlers : undefined;

    <view
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
      touchEnabled={open}
      onLayout={this.onLayout}
      onTouchStart={modal ? handlers?.onTouchStart : undefined}
      onTouchEnd={modal ? handlers?.onTouchEnd : undefined}
      onDrag={modal ? handlers?.onDrag : undefined}
      onDragPredicate={modal ? handlers?.onDragPredicate : undefined}
    >
      {modal ? (
        <view
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          backgroundColor={scrimColor}
          opacity={open ? 1 : 0}
          onTap={this.onTapOutside}
        />
      ) : undefined}
      <view
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        flexDirection={this.horizontal ? 'row' : 'column'}
        justifyContent={
          placement === 'bottom' || placement === 'right'
            ? 'flex-end'
            : placement === 'top' || placement === 'left'
            ? 'flex-start'
            : 'center'
        }
        alignItems={placement === 'free' ? 'stretch' : 'center'}
        paddingBottom={placement === 'bottom' ? edgeInset : 0}
        paddingTop={placement === 'top' ? edgeInset : 0}
        paddingLeft={placement === 'left' ? edgeInset : 0}
        paddingRight={placement === 'right' ? edgeInset : 0}
        opacity={visible ? 1 : 0}
        translationX={this.horizontal ? offset : 0}
        translationY={this.horizontal ? 0 : offset}
      >
        {!modal && handlers !== undefined ? (
          <view width="100%" flexDirection="column" alignItems="center" {...handlers}>
            <slot />
          </view>
        ) : (
          <slot />
        )}
      </view>
    </view>;
  }

  private onLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      const dismisses = resizeDismisses(this.viewModel.open, this.viewModel.anchored === true, this.state, frame);
      this.setState({ width: frame.width, height: frame.height });
      if (dismisses) {
        this.animate(GlassMotion.dismiss, () => {
          this.viewModel.onDismiss?.();
        });
      }
    }
  };

  private onTapOutside = (): void => {
    this.animate(GlassMotion.dismiss, () => {
      this.viewModel.onDismiss?.();
    });
  };

  /** How far `sample` has travelled toward the edge the content leaves by. */
  private toward(sample: DragSample): number {
    return (this.horizontal ? sample.deltaX : sample.deltaY) * this.direction;
  }

  private onDragMove(sample: DragSample): void {
    if (!this.viewModel.open) {
      return;
    }
    const toward = this.toward(sample);
    this.setDragOffset(toward < 0 ? rubberBand(toward, REVERSE_DRAG_LIMIT) : Math.min(MAX_DRAG, toward));
  }

  /** Runs inside the settle animation, so the content springs back, or leaves, from where it was let go. */
  private onDragEnd(release: DragRelease): void {
    const flick = (this.horizontal ? release.flickX : release.flickY) * this.direction;
    if (this.viewModel.open && this.state.dragOffset + flick > ((this.viewModel.modal ?? true) ? DISMISS_DRAG : SWEEP_DRAG)) {
      this.viewModel.onDismiss?.();
    }
    if (!this.isDestroyed()) {
      this.setDragOffset(0);
    }
  }

  private setDragOffset(offset: number): void {
    if (offset !== this.state.dragOffset) {
      this.setState({ dragOffset: offset });
      this.viewModel.onDragOffsetChange?.(offset);
    }
  }
}
