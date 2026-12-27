import { GlassButton } from 'glass_kit/src/GlassButton';
import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassHeld } from 'glass_kit/src/GlassPickUpOrder';
import { canPickPicture, pickPicture } from 'glass_kit/src/GlassSourceColor';
import { Point } from '../liquid/LiquidGeometry';
import { PickPlay, PickPlayState } from '../play/PickPlay';
import { SiteGlow } from '../sites/SiteGlow';
import { drawnTo, FLAT } from '../wall/WallGeometry';
import { SpillPlay } from './SpillPlay';
import { onTable, POUCH, StickerPlace } from './StickerGeometry';
import { StickerPack } from './StickerPack';
import { Series, SERIES } from './Stickers';

interface PackWallState extends PickPlayState {
  /** The pack whose light the room is in: the last that was taken up. */
  lit: number;
  /** Of the one that is taken up: from the flat picture, 0, to the pack, 1. */
  puff: number;
  /** The one that is taken up is held still, to be torn open. */
  still: boolean;
  finger?: Point;
  /** The pictures the person has put on packs, by the pack. */
  own: Readonly<Record<number, string>>;
  /** The pack that pours itself out. */
  pouring?: number;
}

/** When one that is to be torn open is held still. */
const STILL_MS = 260;
const REACH = 150;
const FOOT = 76;
/** How far the packs sway, in degrees: the same on the table and in the hand, so that nothing breaks the swing. */
const SWAY = 8;
/** A new picture is seen flat for this long before it is blown up. */
const FLAT_MS = 450;

/** A table full of packs, each made of a picture: take one up, turn it in the light, put your own on it, pour it out. */
export class PackWallPlay extends PickPlay<PackWallState> {
  state: PackWallState = { still: false, lit: 3, puff: 1, own: {} };

  private readonly moving = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.bouncy,
    onMove: ({ x, y }) => this.flow({ finger: { x, y } }, GlassMotion.select),
    onEnd: () => this.put({ finger: undefined }),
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

  private readonly take = SERIES.map((_, i) => (): void => {
    this.pick(i);
    this.flow({ lit: i }, GlassMotion.open);
  });
  protected putBack = (): void => {
    this.moving.cancel();
    this.put({ picked: undefined });
    this.flow({ puff: 1, still: false }, GlassMotion.dismiss);
  };
  private pour = (): void => {
    this.flow({ still: true, puff: 1 }, GlassMotion.dismiss);
    this.moving.after(STILL_MS * this.viewModel.slowness, () => this.put({ pouring: this.state.picked, picked: undefined, still: false }));
  };
  private onPoured = (): void => this.put({ pouring: undefined });
  private flatten = (): void => this.flow({ puff: this.state.puff > 0.5 ? 0 : 1 }, GlassMotion.settle);
  private choose = (): void => {
    pickPicture(url => {
      const { picked, own } = this.state;
      if (url === undefined || picked === undefined || this.isDestroyed()) {
        return;
      }
      this.put({ own: { ...own, [picked]: url }, puff: 0 });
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
    const { light, tint } = SERIES[this.state.lit];
    <SiteGlow key="glow" light={light} tint={tint} />;
    this.renderThings(heldOf => SERIES.forEach((_, i) => this.renderPack(i, heldOf(i))), { handlers: this.drag.handlers, putBackLabel: '放回桌上' });
  }

  private renderPack(index: number, held: GlassHeld): void {
    const { puff, still, finger } = this.state;
    const { title, picture } = this.pack(index);
    const place = onTable(index, this.viewModel.stage);
    const drawn = finger === undefined || held.raised ? undefined : drawnTo(finger, place, REACH);
    const drawnBy = drawn === undefined ? 0 : drawn.scale - 1;
    <StickerPack
      key={`pack-${index}`}
      picture={picture}
      seed={index}
      puff={held.up ? puff : 1}
      place={held.up ? this.near : { ...place, scale: place.scale * (1 + drawnBy * 0.6) }}
      // Neither a finger's nor held still, it goes on swaying as it did on the table.
      pose={held.turn ?? (held.up && still ? FLAT : drawn)}
      sway={SWAY}
      swayPhase={index}
      lift={held.up ? 1 : drawnBy * 3}
      zIndex={held.zIndex ?? Math.round(drawnBy * 100)}
      accessibilityLabel={held.raised ? undefined : `${title}，拿起来`}
      onTap={this.take[index]}
    />;
  }

  protected renderGlass(): void {
    const { stage } = this.viewModel;
    const { picked, puff } = this.state;
    if (picked === undefined) {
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
