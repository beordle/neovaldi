import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassHeld } from 'glass_kit/src/GlassPickUpOrder';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { PickPlay, PickPlayState } from '../play/PickPlay';
import { SiteGlow } from '../sites/SiteGlow';
import { onShelf, TreasurePlace } from './TreasureGeometry';
import { COLLECTION, RANKS, SIZES, Treasure } from './Treasures';
import { TreasureView } from './TreasureView';

interface CabinetState extends PickPlayState {
  /** The one whose light the room is in: the last that was taken out. */
  lit: number;
}

/** A cabinet of all that was earned: they stand still on their shelves, and come alive in the hand. */
export class CabinetPlay extends PickPlay<CabinetState> {
  state: CabinetState = { lit: 1 };

  private readonly take = COLLECTION.map((_, i) => (): void => {
    this.pick(i);
    this.flow({ lit: i }, GlassMotion.open);
  });

  private onShelf(index: number): TreasurePlace & { shelf: number } {
    const { stage } = this.viewModel;
    return onShelf(index, COLLECTION.length, SIZES[COLLECTION[index].treasure.kind], stage, Math.max(12, stage.bottomInset));
  }
  private near(treasure: Treasure): TreasurePlace {
    const { stage } = this.viewModel;
    const size = SIZES[treasure.kind];
    const height = stage.height - stage.top;
    return { x: stage.width / 2, y: stage.top + height / 2 - 30, scale: Math.min((stage.width - 8) / size.width, (height - 130) / size.height, 1.4) };
  }

  protected renderPage(): void {
    const { light, tint } = COLLECTION[this.state.lit].treasure;
    <SiteGlow key="glow" light={light} tint={tint} />;
    this.renderThings(
      heldOf => {
        COLLECTION.forEach((_, i) => {
          this.renderShelf(i);
          this.renderTreasure(i, heldOf(i));
        });
      },
      { accessibilityLabel: '藏品柜', putBackLabel: '放回柜子里' },
    );
  }

  private renderShelf(index: number): void {
    const { stage } = this.viewModel;
    const { shelf } = this.onShelf(index);
    const half = stage.width / 2;
    const left = (index % 2) * half;
    if (index % 2 === 0) {
      <OpticalView
        key={`shelf-${index}`}
        position="absolute"
        left={14}
        top={shelf}
        width={stage.width - 28}
        height={3}
        borderRadius={1.5}
        backgroundColor="rgba(255, 255, 255, 0.34)"
        backgroundColorEnd="rgba(255, 255, 255, 0.1)"
        gradAngle={90}
        touchEnabled={false}
      />;
    }
    <label
      key={`name-${index}`}
      position="absolute"
      left={left}
      top={shelf + 9}
      width={half}
      textAlign="center"
      value={COLLECTION[index].treasure.name}
      font={systemFont(12)}
      color="rgba(255, 255, 255, 0.72)"
    />;
  }

  private renderTreasure(index: number, held: GlassHeld): void {
    const { treasure, rank } = COLLECTION[index];
    const near = this.near(treasure);
    <TreasureView
      key={`treasure-${index}`}
      treasure={treasure}
      place={held.up ? near : this.onShelf(index)}
      turn={held.turn === undefined ? undefined : { x: held.turn.tiltX, y: held.turn.tiltY }}
      rank={rank}
      alive={held.up}
      lift={held.up ? 1 : 0}
      zIndex={held.zIndex}
      accessibilityLabel={held.raised ? undefined : `${treasure.name}，拿起来`}
      onTap={this.take[index]}
    />;
    if (held.raised) {
      const top = near.y + (SIZES[treasure.kind].height * near.scale) / 2 + 22;
      <label key={`title-${index}`} position="absolute" left={0} top={top} width="100%" zIndex={held.zIndex} opacity={held.up ? 1 : 0} textAlign="center" value={`${treasure.name} · ${RANKS[treasure.kind][rank]}`} font={systemBoldFont(20)} color="#ffffff" />;
      <label key={`note-${index}`} position="absolute" left={0} top={top + 31} width="100%" zIndex={held.zIndex} opacity={held.up ? 1 : 0} textAlign="center" value={treasure.note} font={systemFont(13)} color="rgba(255, 255, 255, 0.7)" />;
    }
  }
}
