import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassButton } from 'glass_kit/src/GlassButton';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { Point } from '../liquid/LiquidGeometry';
import { drawnTo, FLAT, Pose } from '../wall/WallGeometry';
import { CardPlace, laidOut, middleOf } from './CardGeometry';
import { PickPlayState } from '../play/PickPlay';
import { CardPlay, PUT_BACK } from './CardPlay';
import { Card, CARD, PACK_SIZE, packOf } from './Cards';
import { FoilCard } from './FoilCard';
import { FoilPack, PACK } from './FoilPack';

interface PackState extends PickPlayState {
  /** How many packs were opened before this one. */
  opened: number;
  /** How much of its seal is torn, from 0 to 1. */
  torn: number;
  /** The seal is off, and then the pack is gone. */
  pack: 'sealed' | 'open' | 'gone';
  /** How many cards have been looked at and put down. */
  dealt: number;
  faceUp: boolean;
  /** How the pack, and then the card on top, is held. */
  pose: Pose;
}

const NEW_PACK = { torn: 0, pack: 'sealed', dealt: 0, faceUp: false, pose: FLAT } as const;
/** Torn this far, the rest goes by itself. */
const GIVES = 0.55;
/** Nearly edge on, where a card is swapped for its other side. */
const EDGE_ON = 80;
const TURN_MS = 130;
const PACK_FALLS_MS = 520;
const TRAY_HEIGHT = 104;
const FOOT = 76;
const REACH = 260;
/** A flick this long sends the card on its way. */
const THROWN = 70;

/** A pack to tear open along its seal, with five cards in it to turn over one by one. */
export class PackPlay extends CardPlay<PackState> {
  state: PackState = { opened: 0, ...NEW_PACK };

  private readonly turning = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.bouncy,
    onMove: ({ x, y, deltaX }) => {
      if (this.state.pack === 'sealed') {
        this.put({ torn: clamp(deltaX / (PACK.width * this.packScale), 0, 1), pose: { tiltX: 0, tiltY: clamp(deltaX / 24, -10, 10) } });
      } else if (!this.done) {
        const { tiltX, tiltY } = drawnTo({ x, y }, this.middle, REACH);
        this.flow({ pose: { tiltX, tiltY } }, GlassMotion.select);
      }
    },
    onEnd: ({ deltaX, flickX }) => {
      if (this.state.pack === 'sealed') {
        if ((deltaX + flickX) / (PACK.width * this.packScale) > GIVES) {
          this.tearOpen();
        } else {
          this.flow({ torn: 0, pose: FLAT }, GlassMotion.settle);
        }
      } else if (this.state.faceUp && Math.abs(flickX) > THROWN) {
        this.putDown();
      } else {
        this.flow({ pose: FLAT }, GlassMotion.bouncy);
      }
    },
  });

  private get done(): boolean {
    return this.state.dealt === PACK_SIZE;
  }
  private get middle(): Point {
    const { x, y } = middleOf(this.viewModel.stage);
    return { x, y: y - (this.state.pack === 'gone' ? TRAY_HEIGHT / 2 : 0) };
  }
  private get packScale(): number {
    const { stage } = this.viewModel;
    return Math.min(1.1, (stage.width - 60) / PACK.width, (stage.height - stage.top - 60) / PACK.height);
  }

  private tearOpen = (): void => {
    this.play(this.turning, [
      [0, () => this.flow({ torn: 1, pose: FLAT }, GlassMotion.select)],
      [140, () => this.flow({ pack: 'open' }, SLOW_FALL)],
      [PACK_FALLS_MS, () => this.flow({ pack: 'gone' }, GlassMotion.settle)],
    ]);
  };
  private onTap = (): void => {
    const { pack, faceUp } = this.state;
    if (pack === 'sealed') {
      this.tearOpen();
    } else if (pack === 'gone' && !this.done) {
      if (faceUp) {
        this.putDown();
      } else {
        this.turnOver();
      }
    }
  };
  /** The card turns until it is edge on, is swapped for its face, and goes on turning. */
  private turnOver(): void {
    if (this.turning.pending) {
      return;
    }
    this.flow({ pose: { tiltX: 0, tiltY: EDGE_ON } }, GlassMotion.select);
    this.play(this.turning, [
      [TURN_MS, () => this.put({ faceUp: true, pose: { tiltX: 10, tiltY: -EDGE_ON } })],
      [0, () => this.flow({ pose: FLAT }, GlassMotion.bouncy)],
    ]);
  }
  private putDown(): void {
    this.turning.cancel();
    this.flow({ dealt: this.state.dealt + 1, faceUp: false, pose: FLAT }, GlassMotion.settle);
  }
  private another = (): void => this.put({ opened: this.state.opened + 1, ...NEW_PACK });

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { opened, torn, pack, dealt, faceUp, pose } = this.state;
    const cards = packOf(opened);
    const shown = cards[Math.min(dealt, PACK_SIZE - 1)];
    this.renderTable(faceUp || this.done ? shown : cards[PACK_SIZE - 1]);
    <view
      key="table"
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
      accessibilityLabel={pack === 'sealed' ? '撕开卡包' : this.done ? undefined : faceUp ? `${shown.name}，收下` : '翻开'}
      onTap={this.done ? undefined : this.onTap}
      {...(this.done ? undefined : this.drag.handlers)}
    >
      {this.done ? this.renderDealt(cards) : cards.forEach((card, i) => {
        // Nothing shows of what is in a sealed pack.
        if (pack === 'sealed') {
          return;
        }
        const onTop = i === dealt && pack === 'gone';
        <FoilCard
          key={`card-${opened}-${i}`}
          card={card}
          place={this.placeOf(i)}
          faceDown={i > dealt || (i === dealt && !faceUp)}
          covered={i > dealt + 1}
          pose={onTop ? pose : FLAT}
          lift={onTop ? 0.8 : 0}
          zIndex={i < dealt ? i : 20 - i}
        />;
      })}
      {pack === 'gone' ? undefined : (
        <layout key="pack" position="absolute" left={0} top={0} width="100%" height="100%" zIndex={30}>
          <FoilPack
            middle={this.middle}
            scale={this.packScale}
            pose={pose}
            torn={torn}
            open={pack === 'open'}
            drop={stage.height}
            note={`第 ${opened + 1} 包 · ${PACK_SIZE} 张`}
            foilSeed={opened + 1}
          />
        </layout>
      )}
    </view>;
  }

  /** All have been looked at, and lie side by side. */
  private renderDealt(cards: readonly Card[]): void {
    this.renderThings(
      heldOf =>
        cards.forEach((card, i) =>
          this.renderCardAt(`card-${this.state.opened}-${i}`, card, heldOf(i), { place: this.placeOf(i), zIndex: i, onTap: () => this.pick(i) }),
        ),
      { putBackLabel: PUT_BACK },
    );
  }

  /** In the pack and then on the pile, in the row under it once looked at, and side by side at the end. */
  private placeOf(index: number): CardPlace {
    const { stage } = this.viewModel;
    const { dealt, pack } = this.state;
    if (this.done) {
      return laidOut(index, [3, 2], stage, FOOT + stage.bottomInset);
    }
    if (index < dealt) {
      const pitch = Math.min(74, (stage.width - 24) / PACK_SIZE);
      return {
        x: stage.width / 2 + (index - (PACK_SIZE - 1) / 2) * pitch,
        y: stage.height - Math.max(16, stage.bottomInset) - TRAY_HEIGHT / 2,
        scale: 0.27,
        rotation: 0,
      };
    }
    const under = index - dealt;
    const { middle } = this;
    const near = Math.min((stage.width - 96) / CARD.width, (stage.height - stage.top - TRAY_HEIGHT - 80) / CARD.height, 1.25);
    // In the pack they are a little smaller than it, and lie straight.
    return pack === 'gone'
      ? { x: middle.x + under * 3, y: middle.y + under * 5, scale: near * (1 - under * 0.018), rotation: under === 0 ? 0 : (under % 2 === 0 ? 1 : -1) * 0.022 * under }
      : { ...middle, y: middle.y + 14, scale: this.packScale * 0.98, rotation: 0 };
  }

  protected renderGlass(): void {
    const { stage } = this.viewModel;
    if (this.done && this.state.picked === undefined) {
      <layout key="again" position="absolute" left={stage.width / 2 - 82} top={stage.height - Math.max(16, stage.bottomInset) - 56} width={164} height={48}>
        <GlassButton label="再拆一包" height={48} onTap={this.another} />
      </layout>;
    }
  }
}

/** The empty pack falls, and does not come to rest where it can be seen. */
const SLOW_FALL = { stiffness: 90, damping: 20 };
