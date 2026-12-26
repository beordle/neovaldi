import { GlassButton } from 'glass_kit/src/GlassButton';
import { DragRelease, DragSample } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { Point, Rect } from '../liquid/LiquidGeometry';
import { SiteGlow } from '../sites/SiteGlow';
import { FLAT } from '../wall/WallGeometry';
import { Sticker } from './Sticker';
import { heldIn, jitter, POUCH, ShakeCounter, spilled, StickerPlace } from './StickerGeometry';
import { StickerPack } from './StickerPack';
import { STICKER_PLAY_START, StickerPlay, StickerPlayState } from './StickerPlay';
import { insideOfPack, Series, SPILLED, STICKER_LABELS } from './Stickers';

export interface SpillViewModel extends LiquidDropsViewModel {
  series: Series;
  /** Which pack it is: what is in it, and how it is creased, go by this. */
  index: number;
  /** Where the pack comes from, to pour itself out. Without it, it waits to be shaken. */
  from?: StickerPlace;
  doneLabel: string;
  onDone: () => void;
}

interface SpillState extends StickerPlayState {
  /** The pack is where it is shaken. */
  ready: boolean;
  torn: number;
  /** How many have left it, and how many of those have come down. */
  out: number;
  landed: number;
  shake: Point;
  /** Where those lie that a finger has moved. */
  moved: Readonly<Record<number, Point>>;
}

const FALLS_MS = 210;
const POURS_MS = 130;
const PACK_SCALE = 0.78;
/** How much of the pack is on the screen. */
const PACK_SHOWS = 0.86;

/** A pack that stickers jump out of when it is shaken, to lie about and be pushed around. */
export class SpillPlay extends StickerPlay<SpillState, SpillViewModel> {
  state: SpillState = {
    ...STICKER_PLAY_START,
    ready: this.viewModel.from === undefined,
    torn: 0,
    out: 0,
    landed: 0,
    shake: { x: 0, y: 0 },
    moved: {},
  };

  private readonly falling = new GlassTask(this);
  private readonly shakes = new ShakeCounter();
  private shaking = false;

  onCreate(): void {
    if (this.viewModel.from !== undefined) {
      this.play(this.falling, [
        [60, () => this.flow({ torn: 1 }, GlassMotion.settle)],
        [240, () => this.flow({ ready: true }, GlassMotion.settle)],
        ...Array.from({ length: SPILLED }, (_, i): [number, () => void] => [i === 0 ? 260 : POURS_MS, this.jumpOut]),
        [FALLS_MS, this.land],
      ]);
    }
  }

  private get names() {
    return insideOfPack(this.viewModel.series, this.viewModel.index);
  }
  private get pack(): StickerPlace {
    const { stage, from } = this.viewModel;
    const { ready, shake, landed } = this.state;
    if (!ready && from !== undefined) {
      return from;
    }
    return {
      x: stage.width / 2 + shake.x,
      y: stage.height - POUCH.height * PACK_SCALE * (landed === SPILLED ? -0.6 : PACK_SHOWS - 0.5) + shake.y,
      scale: PACK_SCALE,
      rotation: shake.x * 0.003,
    };
  }
  private get table(): Rect {
    const { stage } = this.viewModel;
    const top = stage.top + 14;
    return { left: 8, top, width: stage.width - 16, height: stage.height - top - POUCH.height * PACK_SCALE * PACK_SHOWS - 4 };
  }

  /** One more jumps up out of the pack; the one before it comes down. */
  private jumpOut = (): void => {
    const { out } = this.state;
    if (out < SPILLED) {
      this.flow({ out: out + 1, landed: out }, GlassMotion.bouncy);
    }
  };
  private land = (): void => this.flow({ landed: this.state.out }, GlassMotion.bouncy);

  private pour = (): void => {
    this.flow({ torn: 1 }, GlassMotion.settle);
    this.jumpOut();
    this.falling.after(FALLS_MS * this.viewModel.slowness, this.land);
  };

  protected places(): readonly (StickerPlace | undefined)[] {
    return Array.from({ length: SPILLED }, (_, i) => (i < this.state.landed ? this.lying(i) : undefined));
  }
  private lying(index: number): StickerPlace {
    return { ...spilled(index, SPILLED, this.table), ...this.state.moved[index] };
  }

  protected onStray(from: Point, { deltaX, deltaY }: DragSample): void {
    if (from.y < this.pack.y - (POUCH.height * PACK_SCALE) / 2 && !this.shaking) {
      return;
    }
    if (!this.shaking) {
      this.shaking = true;
      this.shakes.begin();
    }
    this.put({ shake: { x: deltaX, y: Math.min(40, deltaY * 0.6) } });
    if (this.shakes.moveTo(deltaX + deltaY)) {
      this.pour();
    }
  }
  protected onStrayEnd(): void {
    this.shaking = false;
    this.put({ shake: { x: 0, y: 0 } });
  }
  protected onDrop(index: number, at: Point, { flickX, flickY }: DragRelease): void {
    this.put({ moved: { ...this.state.moved, [index]: heldIn(at, flickX * 1.6, flickY * 1.6, this.table) } });
  }

  private done = (): void => this.viewModel.onDone();

  protected renderPage(): void {
    const { series, index } = this.viewModel;
    const { out, landed, torn, held, swing } = this.state;
    const { pack } = this;
    const mouth = pack.y - (POUCH.height * pack.scale) / 2;
    <SiteGlow key="glow" light={series.light} tint={series.tint} />;
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      {this.names.forEach((name, i) => {
        // Only the next one is there yet, behind the front of the pack.
        if (i > out) {
          return;
        }
        const inHand = held?.index === i;
        const place: StickerPlace =
          i < landed
            ? this.lying(i)
            : i < out
              ? { x: pack.x + jitter(i, 6) * 60, y: mouth - 120, scale: 0.9, rotation: jitter(i, 7) * 0.9 }
              : { x: pack.x, y: mouth + 74, scale: 0.6, rotation: 0 };
        <Sticker
          key={`sticker-${i}`}
          name={name}
          place={inHand ? { ...place, ...held.at, scale: place.scale * 1.18 } : place}
          pose={inHand ? swing : FLAT}
          lift={inHand || (i >= landed && i < out) ? 1 : 0}
          zIndex={inHand ? 40 : i < landed ? i + 1 : 0}
          accessibilityLabel={i < landed ? STICKER_LABELS[name] : undefined}
        />;
      })}
      <StickerPack
        key="pack"
        picture={series.picture}
        seed={index}
        place={pack}
        pose={FLAT}
        torn={torn}
        lift={0.4}
        zIndex={20}
        accessibilityLabel={out < SPILLED ? '抖一张出来' : `${series.title}，已经倒空`}
        onTap={out < SPILLED ? this.pour : undefined}
      />
    </view>;
  }

  protected renderGlass(): void {
    const { stage, doneLabel } = this.viewModel;
    if (this.state.landed === SPILLED) {
      <layout key="done" position="absolute" left={stage.width / 2 - 78} top={stage.height - Math.max(16, stage.bottomInset) - 50} width={156} height={48}>
        <GlassButton label={doneLabel} height={48} onTap={this.done} />
      </layout>;
    }
  }
}
