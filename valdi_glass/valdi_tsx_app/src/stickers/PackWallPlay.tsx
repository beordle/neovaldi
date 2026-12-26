import { GlassButton } from 'glass_kit/src/GlassButton';
import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp, rubberBandClamp } from 'glass_kit/src/GlassGeometry';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { SiteGlow } from '../sites/SiteGlow';
import { drawnTo } from '../wall/WallGeometry';
import { SpillPlay } from './SpillPlay';
import { onTable, POUCH, StickerPlace } from './StickerGeometry';
import { StickerPack } from './StickerPack';
import { SERIES, VOLUMES } from './Stickers';

interface PackWallState {
  /** The series that is taken up. */
  taken?: number;
  /** It is up close, or on its way back. */
  up: boolean;
  /** The volume in the middle; between two of them while a finger turns them. */
  turn: number;
  finger?: Point;
  /** The pack that pours itself out. */
  pouring?: { series: number; volume: number };
}

const BACK_MS = 280;
const REACH = 150;
const FOOT = 76;
/** How far the packs sway, in degrees: on the table, and in the hand. */
const TABLE_SWAY = 7;
const HELD_SWAY = 10;

/** A table full of packs: take one up, go through its volumes, and pour one out. */
export class PackWallPlay extends LiquidPlay<PackWallState> {
  state: PackWallState = { up: false, turn: 0 };

  private readonly moving = new GlassTask(this);
  private turnAtBegin = 0;
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.settle,
    onBegin: () => {
      this.turnAtBegin = this.state.turn;
    },
    onMove: ({ x, y, deltaX }) => {
      if (this.state.up) {
        this.put({ turn: rubberBandClamp(this.turnAtBegin - deltaX / this.pitch, 0, VOLUMES - 1) });
      } else {
        this.flow({ finger: { x, y } }, GlassMotion.select);
      }
    },
    onEnd: ({ deltaX, flickX }) => {
      if (this.state.up) {
        this.put({ turn: clamp(Math.round(this.turnAtBegin - (deltaX + flickX) / this.pitch), 0, VOLUMES - 1) });
      } else {
        this.put({ finger: undefined });
      }
    },
  });

  private get middle(): Point {
    const { stage } = this.viewModel;
    return { x: stage.width / 2, y: stage.top + (stage.height - stage.top - FOOT) / 2 };
  }
  private get near(): number {
    const { stage } = this.viewModel;
    return Math.min((stage.width - 130) / POUCH.width, (stage.height - stage.top - FOOT - 60) / POUCH.height, 1.6);
  }
  /** From one volume to the next. */
  private get pitch(): number {
    return POUCH.width * this.near * 0.96;
  }

  private take(series: number): void {
    this.put({ taken: series, up: false, turn: 0, finger: undefined });
    this.moving.after(0, () => this.flow({ up: true }, GlassMotion.open));
  }
  private putBack = (): void => {
    this.flow({ up: false }, GlassMotion.dismiss);
    this.moving.after(BACK_MS * this.viewModel.slowness, () => this.put({ taken: undefined }));
  };
  private pour = (): void => {
    const { taken, turn } = this.state;
    if (taken !== undefined) {
      this.put({ pouring: { series: taken, volume: clamp(Math.round(turn), 0, VOLUMES - 1) }, taken: undefined, up: false });
    }
  };
  private onPoured = (): void => this.put({ pouring: undefined });

  onRender(): void {
    const { pouring } = this.state;
    if (pouring === undefined) {
      super.onRender();
      return;
    }
    <SpillPlay
      key="spill"
      {...this.viewModel}
      series={SERIES[pouring.series]}
      volume={pouring.volume}
      from={{ ...this.middle, scale: this.near, rotation: 0 }}
      doneLabel="收起来"
      onDone={this.onPoured}
    />;
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { taken, up, turn, finger } = this.state;
    const lit = SERIES[taken ?? 1];
    <SiteGlow key="glow" light={lit.color} tint={lit.colorEnd} />;
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" {...this.drag.handlers}>
      <OpticalView key="packs" position="absolute" left={0} top={0} width="100%" height="100%" contentBlur={up ? 9 : 0}>
        {SERIES.forEach((series, i) => {
          if (i === taken) {
            return;
          }
          const place = onTable(i, stage);
          const drawn = finger === undefined ? undefined : drawnTo(finger, place, REACH);
          <StickerPack
            key={`pack-${i}`}
            series={series}
            volume={0}
            place={drawn === undefined ? place : { ...place, scale: place.scale * (1 + (drawn.scale - 1) * 0.6) }}
            pose={drawn}
            sway={taken === undefined ? TABLE_SWAY : 0}
            swayPhase={i}
            piled
            lift={drawn === undefined ? 0 : (drawn.scale - 1) * 3}
            zIndex={drawn === undefined ? 0 : Math.round(drawn.scale * 100)}
            accessibilityLabel={`${series.title}，拿起来`}
            onTap={taken === undefined ? () => this.take(i) : undefined}
          />;
        })}
      </OpticalView>
      {taken === undefined ? undefined : (
        <view key="veil" position="absolute" left={0} top={0} width="100%" height="100%" backgroundColor="rgba(8, 6, 20, 0.42)" opacity={up ? 1 : 0} accessibilityLabel="放回桌上" onTap={this.putBack} />
      )}
      {taken === undefined ? undefined : this.renderVolumes(taken, up, turn)}
    </view>;
  }

  /** The volumes of a series side by side, the one in the middle nearest. They come out from under the first. */
  private renderVolumes(taken: number, up: boolean, turn: number): void {
    const { stage } = this.viewModel;
    const table = onTable(taken, stage);
    for (let volume = 0; volume < VOLUMES; volume++) {
      const away = volume - turn;
      const near: StickerPlace = {
        x: this.middle.x + away * this.pitch,
        y: this.middle.y,
        scale: this.near * (1 - 0.16 * Math.min(1, Math.abs(away))),
        rotation: 0,
      };
      <StickerPack
        key={`volume-${volume}`}
        series={SERIES[taken]}
        volume={volume}
        place={up ? near : table}
        // Those at its sides are turned to it. The one that is looked at sways.
        pose={up && Math.abs(away) < 0.01 ? undefined : { tiltX: 0, tiltY: up ? clamp(-away * 30, -44, 44) : 0 }}
        sway={up ? HELD_SWAY : 0}
        swayPhase={volume}
        lift={up ? 1 : 0}
        opacity={up || volume === 0 ? 1 : 0}
        zIndex={10 - Math.round(Math.abs(away))}
      />;
    }
  }

  protected renderGlass(): void {
    const { stage } = this.viewModel;
    if (this.state.up) {
      <layout key="pour" position="absolute" left={stage.width / 2 - 82} top={stage.height - Math.max(16, stage.bottomInset) - 56} width={164} height={48}>
        <GlassButton label="拆开倒出来" height={48} onTap={this.pour} />
      </layout>;
    }
  }
}
