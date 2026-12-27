import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { animateChange } from './GlassAnimatedChange';
import { DragGesture, DragHandlers } from './GlassDrag';
import { GlassKeyPress, glassKeys } from './GlassKeys';
import { GlassMotion } from './GlassMotion';
import { GLASS_PICK_UP_VEIL, GlassHeld, GlassPickUpId, GlassPickUpOrder, GlassTurn, heldIn, raisedTo, settled, turnedBy } from './GlassPickUpOrder';
import { VariableBlur } from './GlassSurface';

export interface GlassPickUpViewModel {
  /** The thing that is up close. Undefined while all are in their places. */
  picked?: GlassPickUpId;
  /** Called when the person puts it back: by a tap anywhere, or Escape. Clear `picked`. */
  onPutBack: () => void;
  /**
   * Draws the things, each a direct child with a `key` of its own, where `held(id)` says. A thing is
   * written once, whatever is done with it, so that it is one element from its place to up close and
   * back, and what goes on in it goes on.
   *
   * What cannot leave its place, inside a tilted or clipped wall, is drawn a second time here while
   * `held(id).raised`, and flies from where the first is.
   */
  render: (held: (id: GlassPickUpId) => GlassHeld) => void;
  /** Handlers for a finger among the things. It has none while one is up: the finger turns that one. */
  handlers?: DragHandlers;
  accessibilityLabel?: string;
  /** What the area that puts the thing back says to a screen reader. */
  putBackLabel?: string;
  /** What everything else goes under: how dark, and how far out of focus as a level of the blur. */
  veilColor?: string;
  veilBlur?: number;
  /** How far a finger can turn what is up, in degrees. 0 leaves it as it is. */
  mostTurn?: number;
  /** The springs it comes up and goes back by. */
  opens?: SpringAnimationOptions;
  closes?: SpringAnimationOptions;
}

interface GlassPickUpState extends GlassPickUpOrder {
  turn?: GlassTurn;
}

const VEIL_COLOR = 'rgba(8, 6, 20, 0.42)';
const VEIL_BLUR = 3;
const MOST_TURN = 34;
const WHOLE = { position: 'absolute', left: 0, top: 0, width: '100%', height: '100%' } as const;

/**
 * Things of which one can be taken up for a closer look and put back: it rises over a veil that puts
 * the rest out of focus, turns under the finger, and lies in its place again only once it has come
 * to rest there. Fills the element it is in.
 */
export class GlassPickUp extends StatefulComponent<GlassPickUpViewModel, GlassPickUpState> {
  state: GlassPickUpState = { raised: [] };

  private picked?: GlassPickUpId;
  /** Takes the Escape handler out of `glassKeys`; set while one is up. */
  private stopHandlingEscape?: () => void;
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.bouncy,
    onMove: ({ deltaX, deltaY }) => {
      const turn = turnedBy(deltaX, deltaY, this.viewModel.mostTurn ?? MOST_TURN);
      this.animate(GlassMotion.select, () => this.setState({ turn }));
    },
    onEnd: () => this.setState({ turn: undefined }),
  });

  onCreate(): void {
    this.follow();
  }
  onViewModelUpdate(): void {
    this.follow();
  }
  onDestroy(): void {
    this.stopHandlingEscape?.();
  }

  private follow(): void {
    const { picked, opens = GlassMotion.open, closes = GlassMotion.dismiss } = this.viewModel;
    if (picked === this.picked) {
      return;
    }
    this.picked = picked;
    if (picked === undefined) {
      this.stopHandlingEscape?.();
      this.stopHandlingEscape = undefined;
    } else {
      this.stopHandlingEscape ??= glassKeys.handle(this.onKey);
      // Over the veil first, still in its place: that is where it sets off from.
      this.setState(raisedTo(this.state, picked));
    }
    const spring = picked === undefined ? closes : opens;
    animateChange(this, { ...spring, completion: this.onRest }, () => this.setState({ up: picked, turn: undefined }));
  }

  private onRest = (): void => {
    // One that turned round on the way is told by the animation that took over.
    if (!this.isDestroyed() && this.state.up === this.picked) {
      this.setState(settled(this.state));
    }
  };
  private onKey = (press: GlassKeyPress): boolean => {
    if (press.key !== 'Escape' || press.modified || this.isDestroyed()) {
      return false;
    }
    this.viewModel.onPutBack();
    return true;
  };
  private onTap = (): void => this.viewModel.onPutBack();
  private held = (id: GlassPickUpId): GlassHeld => heldIn(this.state, id, this.state.turn);

  onRender(): void {
    const { picked, render, handlers, accessibilityLabel, putBackLabel, veilColor = VEIL_COLOR, veilBlur = VEIL_BLUR } = this.viewModel;
    const { up, raised } = this.state;
    <layout {...WHOLE}>
      <view {...WHOLE} accessibilityLabel={accessibilityLabel} {...handlers}>
        {render(this.held)}
        {raised.length === 0 ? undefined : (
          <VariableBlur
            key="glass-pick-up-veil"
            {...WHOLE}
            zIndex={GLASS_PICK_UP_VEIL}
            // The same all over: it would end far below the screen.
            varBlurGradX0={0}
            varBlurGradY0={0}
            varBlurGradX1={0}
            varBlurGradY1={1000}
            varBlurMaxLod={up === undefined ? 0 : veilBlur}
            glassTint={veilColor}
            opacity={up === undefined ? 0 : 1}
            touchEnabled={false}
          />
        )}
      </view>
      {/* Beside the things and not among them: a touch goes to the one or to the other, never to both. */}
      {picked === undefined ? undefined : (
        <view key="glass-pick-up-hands" {...WHOLE} accessibilityLabel={putBackLabel} onTap={this.onTap} {...this.drag.handlers} />
      )}
    </layout>;
  }
}
