import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { Point } from '../liquid/LiquidGeometry';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { inHand, middleOf, pointedAt } from './CardGeometry';
import { CardPlay, CardPlayState } from './CardPlay';
import { CARDS } from './Cards';
import { FoilCard } from './FoilCard';

interface HandState extends CardPlayState {
  picked: number;
  /** Where the finger is, while there is one. */
  finger?: Point;
}

/** Pulled this far up, a card is out of the hand. */
const DRAWN = 70;
const TAP = 8;

/** A hand of cards: the one the finger is over comes up, and is drawn by pulling it further. */
export class HandPlay extends CardPlay<HandState> {
  state: HandState = { picked: 3 };
  private before = 3;

  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.bouncy,
    onBegin: finger => {
      this.before = this.state.picked;
      this.point(finger);
    },
    onMove: finger => this.point(finger),
    onEnd: ({ x, y, deltaX, deltaY, flickY }) => {
      const picked = pointedAt({ x, y }, CARDS.length, this.middle);
      this.flow({ picked, finger: undefined }, GlassMotion.bouncy);
      const tapped = Math.hypot(deltaX, deltaY) < TAP;
      if (deltaY + flickY < -DRAWN || (tapped && picked === this.before)) {
        this.take(CARDS[picked], inHand(picked, CARDS.length, picked, this.middle));
      }
    },
  });

  private point(finger: Point): void {
    this.flow({ picked: pointedAt(finger, CARDS.length, this.middle), finger: { x: finger.x, y: finger.y } }, GlassMotion.select);
  }
  private get middle(): Point {
    const { x, y } = middleOf(this.viewModel.stage);
    return { x, y: y + 40 };
  }

  protected renderPage(): void {
    const { picked, finger, taken } = this.state;
    const { middle } = this;
    this.renderTable(CARDS[picked]);
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel="一手牌" {...this.drag.handlers}>
      {CARDS.forEach((card, i) => {
        if (taken?.card === card) {
          return;
        }
        // The whole hand turns a little as the finger goes along it.
        const turned = finger === undefined ? 0 : clamp((finger.x - middle.x) / 9, -18, 18);
        <FoilCard
          key={card.name}
          card={card}
          place={inHand(i, CARDS.length, picked, middle)}
          pose={{ tiltX: i === picked ? 6 : 0, tiltY: turned + (i - picked) * 2.5 }}
          lift={i === picked ? 0.6 : 0}
          zIndex={i}
        />;
      })}
    </view>;
  }
}
