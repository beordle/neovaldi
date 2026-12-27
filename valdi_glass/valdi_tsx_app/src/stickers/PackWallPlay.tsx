import { GlassButton } from 'glass_kit/src/GlassButton';
import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { canPickPicture, pickPicture } from 'glass_kit/src/GlassSourceColor';
import { VariableBlur } from 'glass_kit/src/GlassSurface';
import { Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { SiteGlow } from '../sites/SiteGlow';
import { drawnTo, FLAT, Pose } from '../wall/WallGeometry';
import { SpillPlay } from './SpillPlay';
import { onTable, POUCH, StickerPlace } from './StickerGeometry';
import { StickerPack } from './StickerPack';
import { Series, SERIES } from './Stickers';

interface PackWallState {
  /** The pack that is taken up. */
  taken?: number;
  /** It is up close, or on its way back. */
  up: boolean;
  /** The pack whose light the room is in: the last that was taken up. */
  lit: number;
  /** Of the one that is taken up: from the flat picture, 0, to the pack, 1. */
  puff: number;
  /** How a finger holds the one that is taken up. */
  held?: Pose;
  finger?: Point;
  /** The pictures the person has put on packs, by the pack. */
  own: Readonly<Record<number, string>>;
  /** The pack that pours itself out. */
  pouring?: number;
}

/** When a pack that goes back is at rest on the table. */
const BACK_MS = 420;
/** When one that is to be torn open is held still. */
const STILL_MS = 260;
const REACH = 150;
const FOOT = 76;
/** How far the packs sway, in degrees: the same on the table and in the hand, so that nothing breaks the swing. */
const SWAY = 8;
/** How far out of focus the table is while a pack is up, as a level of the blur, and how dark. */
const TABLE_BLUR = 3;
const VEIL = 'rgba(8, 6, 20, 0.42)';
/** What the veil and the pack that is taken up lie above: every pack a finger draws up. */
const VEIL_Z = 1000;
/** Degrees it is turned for each point a finger moves, and at the most. */
const TURN = 0.22;
const MOST_TURN = 34;
/** A new picture is seen flat for this long before it is blown up. */
const FLAT_MS = 450;

/** A table full of packs, each made of a picture: take one up, turn it in the light, put your own on it, pour it out. */
export class PackWallPlay extends LiquidPlay<PackWallState> {
  state: PackWallState = { up: false, lit: 3, puff: 1, own: {} };

  private readonly moving = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.bouncy,
    onMove: ({ x, y, deltaX, deltaY }) => {
      if (this.state.up) {
        const held = { tiltX: clamp(-deltaY * TURN, -MOST_TURN, MOST_TURN), tiltY: clamp(deltaX * TURN, -MOST_TURN, MOST_TURN) };
        this.flow({ held }, GlassMotion.select);
      } else {
        this.flow({ finger: { x, y } }, GlassMotion.select);
      }
    },
    onEnd: () => this.put({ finger: undefined, held: undefined }),
  });

  private get near(): StickerPlace {
    const { stage } = this.viewModel;
    const scale = Math.min((stage.width - 110) / POUCH.width, (stage.height - stage.top - FOOT - 60) / POUCH.height, 1.6);
    return { x: stage.width / 2, y: stage.top + (stage.height - stage.top - FOOT) / 2, scale, rotation: 0 };
  }
  private pack(index: number): Series {
    const own = this.state.own[index];
    return own === undefined ? SERIES[index] : { ...SERIES[index], title: '你的图', picture: own };
  }

  private take(index: number): void {
    this.put({ taken: index, up: false, puff: 1, finger: undefined });
    this.moving.after(0, () => this.flow({ up: true, lit: index }, GlassMotion.open));
  }
  private putBack = (): void => {
    this.flow({ up: false, puff: 1, held: undefined }, GlassMotion.dismiss);
    this.moving.after(BACK_MS * this.viewModel.slowness, () => this.put({ taken: undefined }));
  };
  private pour = (): void => {
    const { taken } = this.state;
    this.flow({ held: FLAT, puff: 1 }, GlassMotion.dismiss);
    this.moving.after(STILL_MS * this.viewModel.slowness, () => this.put({ pouring: taken, taken: undefined, up: false, held: undefined }));
  };
  private onPoured = (): void => this.put({ pouring: undefined });
  private flatten = (): void => this.flow({ puff: this.state.puff > 0.5 ? 0 : 1 }, GlassMotion.settle);
  private choose = (): void => {
    pickPicture(url => {
      const { taken, own } = this.state;
      if (url === undefined || taken === undefined || this.isDestroyed()) {
        return;
      }
      this.put({ own: { ...own, [taken]: url }, puff: 0 });
      this.moving.after(FLAT_MS * this.viewModel.slowness, () => this.flow({ puff: 1 }, GlassMotion.settle));
    });
  };

  onRender(): void {
    const { pouring } = this.state;
    if (pouring === undefined) {
      super.onRender();
      return;
    }
    <SpillPlay key="spill" {...this.viewModel} series={this.pack(pouring)} index={pouring} from={this.near} doneLabel="收起来" onDone={this.onPoured} />;
  }

  protected renderPage(): void {
    const { taken, up, lit } = this.state;
    const { light, tint } = SERIES[lit];
    <SiteGlow key="glow" light={light} tint={tint} />;
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      {SERIES.forEach((_, i) => this.renderPack(i))}
      {taken === undefined ? undefined : (
        <VariableBlur
          key="veil"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          zIndex={VEIL_Z}
          // The same all over: it would end far below the screen.
          varBlurGradX0={0}
          varBlurGradY0={0}
          varBlurGradX1={0}
          varBlurGradY1={1000}
          varBlurMaxLod={up ? TABLE_BLUR : 0}
          glassTint={VEIL}
          opacity={up ? 1 : 0}
          accessibilityLabel="放回桌上"
          onTap={this.putBack}
        />
      )}
    </view>;
  }

  /**
   * A pack is one element wherever it is: taking it up lifts it over the veil and never makes it anew.
   * So it is written once, whatever is done with it: written twice, it would be two.
   */
  private renderPack(index: number): void {
    const { stage } = this.viewModel;
    const { taken, up, puff, held, finger } = this.state;
    const { title, picture } = this.pack(index);
    const place = onTable(index, stage);
    const inHand = index === taken;
    const drawn = finger === undefined || inHand ? undefined : drawnTo(finger, place, REACH);
    const drawnBy = drawn === undefined ? 0 : drawn.scale - 1;
    <StickerPack
      key={`pack-${index}`}
      picture={picture}
      seed={index}
      puff={inHand ? puff : 1}
      place={inHand && up ? this.near : { ...place, scale: place.scale * (1 + drawnBy * 0.6) }}
      pose={inHand ? held : drawn}
      sway={SWAY}
      swayPhase={index}
      lift={inHand && up ? 1 : drawnBy * 3}
      zIndex={inHand ? VEIL_Z + 1 : Math.round(drawnBy * 100)}
      accessibilityLabel={inHand ? undefined : `${title}，拿起来`}
      onTap={taken === undefined ? () => this.take(index) : undefined}
    />;
  }

  protected renderGlass(): void {
    const { stage } = this.viewModel;
    const { up, puff } = this.state;
    if (!up) {
      return;
    }
    <layout key="actions" position="absolute" left={0} top={stage.height - Math.max(16, stage.bottomInset) - 56} width={stage.width} height={48} flexDirection="row" justifyContent="center">
      <layout key="flat" width={ACTION_WIDTH}>
        <GlassButton label={puff > 0.5 ? '看原图' : '变成卡包'} height={48} onTap={this.flatten} />
      </layout>
      {canPickPicture() ? (
        <layout key="own" width={ACTION_WIDTH} marginLeft={ACTION_GAP}>
          <GlassButton label="换我的图" height={48} onTap={this.choose} />
        </layout>
      ) : undefined}
      <layout key="pour" width={ACTION_WIDTH} marginLeft={ACTION_GAP}>
        <GlassButton label="拆开" height={48} onTap={this.pour} />
      </layout>
    </layout>;
  }
}

const ACTION_WIDTH = 110;
const ACTION_GAP = 10;
