import { GlassButton } from 'glass_kit/src/GlassButton';
import { DragRelease } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { Point, Rect } from '../liquid/LiquidGeometry';
import { SiteGlow } from '../sites/SiteGlow';
import { FLAT } from '../wall/WallGeometry';
import { Sticker } from './Sticker';
import { cellAt, jitter, STICKER, StickerPlace } from './StickerGeometry';
import { STICKER_PLAY_START, StickerPlay, StickerPlayState } from './StickerPlay';
import { STICKER_LABELS, STICKERS } from './Stickers';

interface PuzzleState extends StickerPlayState {
  /** How many sheets were filled before this one. */
  round: number;
  /** The stickers that are in their hollows, by their number. */
  placed: readonly number[];
}

const COLUMNS = 3;
const ROWS = 4;
const LOOSE = 6;
const TRAY_HEIGHT = 84;
/** Let go of this near its hollow, a sticker jumps into it. */
const SNAP = 52;
const WAVE_MS = 90;

/** The stickers that are not in the sheet at the start of round `round`, as they lie in the tray. */
export const looseIn = (round: number): number[] =>
  Array.from({ length: LOOSE }, (_, i) => (i * 5 + round * 2 + (i % 2)) % STICKERS.length).filter((sticker, i, all) => all.indexOf(sticker) === i);

/** The others. */
const fixedIn = (round: number): number[] => {
  const loose = looseIn(round);
  return STICKERS.map((_, i) => i).filter(i => !loose.includes(i));
};

/** A sheet of hollows, and the stickers that were pressed out of them. */
export class PuzzlePlay extends StickerPlay<PuzzleState> {
  state: PuzzleState = { ...STICKER_PLAY_START, round: 0, placed: fixedIn(0) };

  private readonly wave = new GlassTask(this);

  private get sheet(): Rect {
    const { stage } = this.viewModel;
    const top = stage.top + 12;
    return { left: 14, top, width: stage.width - 28, height: this.tray.top - top - 12 };
  }
  private get tray(): Rect {
    const { stage } = this.viewModel;
    return { left: 12, top: stage.height - Math.max(16, stage.bottomInset) - TRAY_HEIGHT, width: stage.width - 24, height: TRAY_HEIGHT };
  }
  private get whole(): boolean {
    return this.state.placed.length === STICKERS.length;
  }
  private hollowOf(sticker: number): StickerPlace {
    const { sheet } = this;
    const scale = Math.min(sheet.width / COLUMNS, sheet.height / ROWS) / STICKER;
    // Each sheet has them in other places.
    const cell = (sticker * 5 + this.state.round * 7) % STICKERS.length;
    return { ...cellAt(cell, COLUMNS, ROWS, sheet), scale: scale * 1.04, rotation: jitter(cell, 8) * 0.42 };
  }
  /** In the tray those that are left close up. */
  private trayPlace(sticker: number): StickerPlace {
    const { tray } = this;
    const left = looseIn(this.state.round).filter(loose => !this.state.placed.includes(loose));
    const pitch = Math.min(76, (tray.width - 16) / left.length);
    return {
      x: tray.left + tray.width / 2 + (left.indexOf(sticker) - (left.length - 1) / 2) * pitch,
      y: tray.top + tray.height / 2,
      scale: (Math.min(pitch, 66) / STICKER) * 1.06,
      rotation: 0,
    };
  }

  protected places(): readonly (StickerPlace | undefined)[] {
    return STICKERS.map((_, i) => (this.state.placed.includes(i) ? undefined : this.trayPlace(i)));
  }
  protected onDrop(index: number, at: Point, _release: DragRelease): void {
    const hollow = this.hollowOf(index);
    if (Math.hypot(at.x - hollow.x, at.y - hollow.y) < SNAP) {
      this.press(index);
    }
  }
  private press(sticker: number): void {
    const placed = [...this.state.placed, sticker];
    this.flow({ placed });
    this.gleamOver(sticker);
    if (placed.length === STICKERS.length) {
      this.celebrate();
    }
  }
  /** Light goes over the whole of a sheet that is full. */
  private celebrate(): void {
    const order = STICKERS.map((_, i) => i).sort((a, b) => this.hollowOf(a).y - this.hollowOf(b).y);
    this.play(
      this.wave,
      order.map((sticker, i): [number, () => void] => [i === 0 ? 420 : WAVE_MS, () => this.gleamOver(sticker)]),
    );
  }
  private another = (): void => {
    const round = this.state.round + 1;
    this.wave.cancel();
    this.put({ round, placed: fixedIn(round), gleaming: undefined });
  };

  protected renderPage(): void {
    const { palette } = this.viewModel;
    const { placed, held, swing, gleaming, gleam } = this.state;
    const { sheet, tray } = this;
    <SiteGlow key="glow" light="#8a5cff" tint="#2747b8" />;
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      <OpticalView
        key="sheet"
        position="absolute"
        {...sheet}
        borderRadius={26}
        backgroundColor="#d9d3ee"
        backgroundColorEnd="#a79fd0"
        gradAngle={150}
        hasShadow
        shadowBlur={30}
        shadowOffsetY={14}
        shadowColor="rgba(0, 0, 0, 0.5)"
        touchEnabled={false}
      />
      <LiquidGlass key="tray" {...this.viewModel.surfaces.read} position="absolute" {...tray} borderRadius={Math.min(30, pillRadius(tray.height))} glassTint={palette.ground} touchEnabled={false} />
      {STICKERS.forEach((name, i) => {
        const isPlaced = placed.includes(i);
        const inHand = held?.index === i;
        const hollow = this.hollowOf(i);
        if (!isPlaced) {
          <Sticker key={`hollow-${i}`} name={name} place={hollow} hollow />;
        }
        const place = isPlaced ? hollow : this.trayPlace(i);
        <Sticker
          key={`sticker-${i}`}
          name={name}
          place={inHand ? { ...held.at, scale: hollow.scale * 1.12, rotation: hollow.rotation } : place}
          pose={inHand ? swing : FLAT}
          lift={inHand ? 1 : isPlaced ? 0 : 0.2}
          gleam={gleaming === i ? gleam : 0}
          zIndex={inHand ? 40 : isPlaced ? 1 : 10}
          accessibilityLabel={isPlaced ? STICKER_LABELS[name] : `${STICKER_LABELS[name]}，放进去`}
          onTap={isPlaced ? undefined : () => this.press(i)}
        />;
      })}
    </view>;
  }

  protected renderGlass(): void {
    const { tray } = this;
    if (this.whole) {
      <layout key="again" position="absolute" left={tray.left + tray.width / 2 - 78} top={tray.top + tray.height / 2 - 24} width={156} height={48}>
        <GlassButton label="再来一张" height={48} onTap={this.another} />
      </layout>;
    }
  }
}
