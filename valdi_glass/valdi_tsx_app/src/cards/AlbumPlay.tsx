import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { Point } from '../liquid/LiquidGeometry';
import { drawnTo, FLAT } from '../wall/WallGeometry';
import { laidOut } from './CardGeometry';
import { CardPlay, CardPlayState } from './CardPlay';
import { CARDS } from './Cards';
import { FoilCard } from './FoilCard';

interface AlbumState extends CardPlayState {
  finger?: Point;
}

const ROWS = [3, 2, 3];
const REACH = 210;

/** All eight side by side: they lean to the finger that goes over them, and each foil catches the light in its own way. */
export class AlbumPlay extends CardPlay<AlbumState> {
  state: AlbumState = {};

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.bouncy,
    onBegin: ({ x, y }) => this.put({ finger: { x, y } }),
    onMove: ({ x, y }) => this.flow({ finger: { x, y } }, GlassMotion.select),
    onEnd: () => this.flow({ finger: undefined }, GlassMotion.bouncy),
  });
  private readonly touch = CARDS.map((card, i) => (): void => this.take(card, laidOut(i, ROWS, this.viewModel.stage, BOTTOM)));

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { finger, taken } = this.state;
    this.renderTable(CARDS[3]);
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      {CARDS.forEach((card, i) => {
        if (taken?.card === card) {
          return;
        }
        const place = laidOut(i, ROWS, stage, BOTTOM);
        const drawn = finger === undefined ? { ...FLAT, dx: 0, dy: 0, scale: 1 } : drawnTo(finger, place, REACH);
        <FoilCard
          key={card.name}
          card={card}
          place={{ ...place, scale: place.scale * (1 + (drawn.scale - 1) * 0.4) }}
          pose={{ tiltX: drawn.tiltX, tiltY: drawn.tiltY }}
          accessibilityLabel={`${card.name}，${card.finish}`}
          onTap={this.touch[i]}
        />;
      })}
    </view>;
  }
}

const BOTTOM = 16;
