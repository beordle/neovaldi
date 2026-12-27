import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { Point } from '../liquid/LiquidGeometry';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { inHand, middleOf, pointedAt } from './CardGeometry';
import { PickPlayState } from '../play/PickPlay';
import { CardPlay, PUT_BACK } from './CardPlay';
import { CARDS } from './Cards';

interface HandState extends PickPlayState {
  /** The card the finger was last over: it stands out of the hand. */
  raised: number;
  /** Where the finger is, while there is one. */
  finger?: Point;
}

/** Pulled this far up, a card is out of the hand. */
const DRAWN = 70;
const TAP = 8;

/** A hand of cards: the one the finger is over comes up, and is drawn by pulling it further. */
export class HandPlay extends CardPlay<HandState> {
  state: HandState = { raised: 3 };
  private before = 3;

  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.bouncy,
    onBegin: finger => {
      this.before = this.state.raised;
      this.point(finger);
    },
    onMove: finger => this.point(finger),
    onEnd: ({ x, y, deltaX, deltaY, flickY }) => {
      const raised = pointedAt({ x, y }, CARDS.length, this.middle);
      this.flow({ raised, finger: undefined }, GlassMotion.bouncy);
      const tapped = Math.hypot(deltaX, deltaY) < TAP;
      if (deltaY + flickY < -DRAWN || (tapped && raised === this.before)) {
        this.pick(raised);
      }
    },
  });

  private point(finger: Point): void {
    this.flow({ raised: pointedAt(finger, CARDS.length, this.middle), finger: { x: finger.x, y: finger.y } }, GlassMotion.select);
  }
  private get middle(): Point {
    const { x, y } = middleOf(this.viewModel.stage);
    return { x, y: y + 40 };
  }

  protected renderPage(): void {
    const { raised, finger } = this.state;
    const { middle } = this;
    this.renderTable(CARDS[raised]);
    // The whole hand turns a little as the finger goes along it.
    const turned = finger === undefined ? 0 : clamp((finger.x - middle.x) / 9, -18, 18);
    this.renderThings(
      heldOf =>
        CARDS.forEach((card, i) =>
          this.renderCardAt(card.name, card, heldOf(i), {
            place: inHand(i, CARDS.length, raised, middle),
            pose: { tiltX: i === raised ? 6 : 0, tiltY: turned + (i - raised) * 2.5 },
            lift: i === raised ? 0.6 : 0,
            zIndex: i,
          }),
        ),
      { handlers: this.drag.handlers, accessibilityLabel: '一手牌', putBackLabel: PUT_BACK },
    );
  }
}
