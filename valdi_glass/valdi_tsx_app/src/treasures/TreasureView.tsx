import { Crystal, Gem, Minted } from 'glass_kit/src/GlassEffects.generated';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { Component } from 'valdi_core/src/Component';
import { FACING, TreasurePlace, Turn } from './TreasureGeometry';
import { SIZES, Treasure } from './Treasures';

export interface TreasureViewModel {
  treasure: Treasure;
  place: TreasurePlace;
  turn?: Turn;
  /** What it is made of, from 0 to 3; between two of them the finer comes over it. */
  rank: number;
  /** It moves a little by itself, and with the device. */
  alive?: boolean;
  /** How far it is off its shelf, from 0 to 1. */
  lift?: number;
  zIndex?: number;
  accessibilityLabel?: string;
  onTap?: () => void;
}

/** How far it sways, in degrees. */
const SWAY = 7;

/** One treasure, drawn at any size as it is at its own. */
export class TreasureView extends Component<TreasureViewModel> {
  onRender(): void {
    const { treasure, place, lift = 0, zIndex, accessibilityLabel, onTap } = this.viewModel;
    const { width, height } = SIZES[treasure.kind];
    <view
      position="absolute"
      left={place.x - width / 2}
      top={place.y - height / 2}
      width={width}
      height={height}
      scaleX={place.scale}
      scaleY={place.scale}
      ignoreParentViewport
      zIndex={zIndex}
      accessibilityLabel={accessibilityLabel}
      onTap={onTap}
      touchEnabled={onTap !== undefined}
    >
      <OpticalView
        key="shadow"
        position="absolute"
        // Behind the thing, where it is not seen itself.
        left={width * 0.3}
        top={height * 0.55}
        width={width * 0.4}
        height={height * 0.2}
        borderRadius={height * 0.1}
        backgroundColor="rgba(0, 0, 0, 0.4)"
        hasShadow
        shadowBlur={18 + lift * 14}
        shadowOffsetY={height * 0.22 + lift * 12}
        shadowColor="rgba(0, 0, 0, 0.75)"
        touchEnabled={false}
      />
      {this.renderThing(width, height)}
    </view>;
  }

  private renderThing(width: number, height: number): void {
    const { treasure, turn = FACING, rank, alive = false } = this.viewModel;
    const held = { position: 'absolute', left: 0, top: 0, width, height, turnX: turn.x, turnY: turn.y, rank, sway: alive ? SWAY : 0, speed: alive ? 1 : 0, touchEnabled: false } as const;
    switch (treasure.kind) {
      case 'crystal':
        <Crystal key="crystal" {...held} image={treasure.picture} image2={treasure.line} />;
        return;
      case 'badge':
        <Minted key="badge" {...held} image={treasure.art} image2={treasure.relief} shape={treasure.shape} />;
        return;
      case 'card':
        <Minted key="card" {...held} image={treasure.art} image2={treasure.relief} shape="card" thickness={0.018} gloss={0.25} brushed={0.8} />;
        return;
      default:
        <Gem key="gem" {...held} />;
    }
  }
}
