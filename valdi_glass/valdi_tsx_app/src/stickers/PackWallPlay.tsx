import { GlassButton } from 'glass_kit/src/GlassButton';
import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { canPickPicture, pickPicture } from 'glass_kit/src/GlassSourceColor';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { SiteGlow } from '../sites/SiteGlow';
import { drawnTo, Pose } from '../wall/WallGeometry';
import { SpillPlay } from './SpillPlay';
import { onTable, POUCH, StickerPlace } from './StickerGeometry';
import { StickerPack } from './StickerPack';
import { Series, SERIES } from './Stickers';

interface PackWallState {
  /** The pack that is taken up. */
  taken?: number;
  /** It is up close, or on its way back. */
  up: boolean;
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

const BACK_MS = 280;
const REACH = 150;
const FOOT = 76;
/** How far the packs sway, in degrees: on the table, and in the hand. */
const TABLE_SWAY = 7;
const HELD_SWAY = 10;
/** Degrees it is turned for each point a finger moves, and at the most. */
const TURN = 0.22;
const MOST_TURN = 34;
/** A new picture is seen flat for this long before it is blown up. */
const FLAT_MS = 450;

/** A table full of packs, each made of a picture: take one up, turn it in the light, put your own on it, pour it out. */
export class PackWallPlay extends LiquidPlay<PackWallState> {
  state: PackWallState = { up: false, puff: 1, own: {} };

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
    this.moving.after(0, () => this.flow({ up: true }, GlassMotion.open));
  }
  private putBack = (): void => {
    this.flow({ up: false, puff: 1, held: undefined }, GlassMotion.dismiss);
    this.moving.after(BACK_MS * this.viewModel.slowness, () => this.put({ taken: undefined }));
  };
  private pour = (): void => this.put({ pouring: this.state.taken, taken: undefined, up: false, puff: 1 });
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
    const { stage } = this.viewModel;
    const { taken, up, puff, held, finger } = this.state;
    const lit = SERIES[taken ?? 3];
    <SiteGlow key="glow" light={lit.light} tint={lit.tint} />;
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      <OpticalView key="packs" position="absolute" left={0} top={0} width="100%" height="100%" contentBlur={up ? 9 : 0}>
        {SERIES.forEach((_, i) => {
          if (i === taken) {
            return;
          }
          const { title, picture } = this.pack(i);
          const place = onTable(i, stage);
          const drawn = finger === undefined ? undefined : drawnTo(finger, place, REACH);
          <StickerPack
            key={`pack-${i}`}
            picture={picture}
            seed={i}
            place={drawn === undefined ? place : { ...place, scale: place.scale * (1 + (drawn.scale - 1) * 0.6) }}
            pose={drawn}
            sway={taken === undefined ? TABLE_SWAY : 0}
            swayPhase={i}
            piled
            lift={drawn === undefined ? 0 : (drawn.scale - 1) * 3}
            zIndex={drawn === undefined ? 0 : Math.round(drawn.scale * 100)}
            accessibilityLabel={`${title}，拿起来`}
            onTap={taken === undefined ? () => this.take(i) : undefined}
          />;
        })}
      </OpticalView>
      {taken === undefined ? undefined : (
        <view key="veil" position="absolute" left={0} top={0} width="100%" height="100%" backgroundColor="rgba(8, 6, 20, 0.42)" opacity={up ? 1 : 0} accessibilityLabel="放回桌上" onTap={this.putBack} />
      )}
      {taken === undefined ? undefined : (
        <StickerPack
          key="taken"
          picture={this.pack(taken).picture}
          seed={taken}
          puff={puff}
          place={up ? this.near : onTable(taken, stage)}
          pose={held}
          sway={up ? HELD_SWAY : 0}
          swayPhase={taken}
          lift={up ? 1 : 0}
          zIndex={10}
        />
      )}
    </view>;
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
