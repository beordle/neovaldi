import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { Point } from '../liquid/LiquidGeometry';
import { drawnTo, FLAT } from '../wall/WallGeometry';
import { laidOut } from './CardGeometry';
import { PickPlayState } from '../play/PickPlay';
import { CardPlay, PUT_BACK } from './CardPlay';
import { CARDS } from './Cards';

interface AlbumState extends PickPlayState {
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
  private readonly touch = CARDS.map((_, i) => (): void => this.pick(i));

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { finger } = this.state;
    this.renderTable(CARDS[3]);
    this.renderThings(
      heldOf =>
        CARDS.forEach((card, i) => {
          const place = laidOut(i, ROWS, stage, BOTTOM);
          const { tiltX, tiltY, scale } = finger === undefined ? { ...FLAT, scale: 1 } : drawnTo(finger, place, REACH);
          this.renderCardAt(card.name, card, heldOf(i), {
            place: { ...place, scale: place.scale * (1 + (scale - 1) * 0.4) },
            pose: { tiltX, tiltY },
            onTap: this.touch[i],
          });
        }),
      { handlers: this.drag.handlers, putBackLabel: PUT_BACK },
    );
  }
}

const BOTTOM = 16;
