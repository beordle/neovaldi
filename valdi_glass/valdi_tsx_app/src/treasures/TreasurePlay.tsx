import { GlassButton } from 'glass_kit/src/GlassButton';
import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { canPickPicture, pickPicture } from 'glass_kit/src/GlassSourceColor';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { MARGIN } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { SiteGlow } from '../sites/SiteGlow';
import { atRest, FACING, Turn, turnedOn, turnedOver, TreasurePlace } from './TreasureGeometry';
import { RANKS, SIZES, Treasure } from './Treasures';
import { TreasureView } from './TreasureView';

export interface TreasurePlayViewModel extends LiquidDropsViewModel {
  /** All of one kind. */
  treasures: readonly Treasure[];
  /** What the first is made of at the start. */
  rank: number;
}

interface TreasurePlayState {
  shown: number;
  rank: number;
  turn: Turn;
  /** The picture the person has put into the crystal. */
  own?: string;
}

const BAR = 48;
const CAPTION = 62;
const BUTTON = 48;
/** Going round once, slowly enough to see what comes over it. */
const ROUND = { stiffness: 34, damping: 10.5 };
/** A tap is a finger that has gone no further. */
const TAP = 8;

/** One treasure in the light: turn it, tap it to see its back, and make it of something finer. */
export class TreasurePlay extends LiquidPlay<TreasurePlayState, TreasurePlayViewModel> {
  state: TreasurePlayState = { shown: 0, rank: this.viewModel.rank, turn: { x: 14, y: -70 } };

  /** How it was turned when the finger took it. */
  private taken: Turn = FACING;
  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.bouncy,
    onBegin: () => {
      this.taken = this.state.turn;
    },
    onMove: ({ deltaX, deltaY }) => this.flow({ turn: turnedOn(this.taken, deltaX, deltaY) }, GlassMotion.select),
    onEnd: ({ deltaX, deltaY, flickX, flickY }) => {
      const tapped = Math.hypot(deltaX, deltaY) < TAP;
      this.flow({ turn: tapped ? turnedOver(this.taken) : atRest(turnedOn(this.taken, deltaX + flickX, deltaY + flickY)) }, tapped ? ROUND : GlassMotion.bouncy);
    },
  });

  onCreate(): void {
    this.flow({ turn: FACING }, ROUND);
  }

  private get treasure(): Treasure {
    const { treasures } = this.viewModel;
    const { shown, own } = this.state;
    const treasure = treasures[shown];
    return own !== undefined && treasure.kind === 'crystal' ? { ...treasure, name: '你的图', picture: own, line: undefined } : treasure;
  }
  private get foot(): number {
    return Math.max(20, this.viewModel.stage.bottomInset) + BAR;
  }
  private get place(): TreasurePlace {
    const { stage } = this.viewModel;
    const size = SIZES[this.treasure.kind];
    const height = stage.height - stage.top - this.foot - BUTTON - CAPTION - 28;
    return { x: stage.width / 2, y: stage.top + 8 + height / 2, scale: Math.min((stage.width - 8) / size.width, height / size.height, 1.5) };
  }

  private remake = (rank: number): void => {
    const rest = atRest(this.state.turn);
    this.flow({ rank, turn: { x: 0, y: rest.y + (rank > this.state.rank ? 360 : -360) } }, ROUND);
  };
  private another = (): void => {
    this.put({ shown: (this.state.shown + 1) % this.viewModel.treasures.length, own: undefined, turn: { x: 14, y: -70 } });
    this.flow({ turn: FACING }, ROUND);
  };
  private choose = (): void => {
    pickPicture(own => {
      if (own !== undefined && !this.isDestroyed()) {
        this.put({ own, turn: { x: 14, y: -70 } });
        this.flow({ turn: FACING }, ROUND);
      }
    });
  };

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { shown, rank, turn } = this.state;
    const { treasure } = this;
    <SiteGlow key="glow" light={treasure.light} tint={treasure.tint} />;
    <view key="room" position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel={`${treasure.name}，翻面`} {...this.drag.handlers}>
      <TreasureView
        // Another one is another element: it does not turn from where the last one was.
        key={`treasure-${shown}`}
        treasure={treasure}
        place={this.place}
        turn={turn}
        rank={rank}
        lift={1}
        alive
      />
    </view>;
    <layout key="caption" position="absolute" left={MARGIN} right={MARGIN} top={stage.height - this.foot - BUTTON - CAPTION - 20} height={CAPTION} alignItems="center">
      <label value={`${treasure.name} · ${RANKS[treasure.kind][rank]}`} font={systemBoldFont(21)} color="#ffffff" />
      <label value={treasure.note} font={systemFont(13)} color="rgba(255, 255, 255, 0.66)" marginTop={5} />
    </layout>;
  }

  protected renderGlass(): void {
    const { stage, treasures } = this.viewModel;
    const { kind } = treasures[0];
    const own = kind === 'crystal' && canPickPicture();
    <layout key="actions" position="absolute" left={0} top={stage.height - this.foot - BUTTON - 12} width={stage.width} height={BUTTON} flexDirection="row" justifyContent="center">
      {treasures.length > 1 ? (
        <layout key="another" width={118}>
          <GlassButton label="换一件" height={BUTTON} onTap={this.another} />
        </layout>
      ) : undefined}
      {own ? (
        <layout key="own" width={118} marginLeft={10}>
          <GlassButton label="封我的图" height={BUTTON} onTap={this.choose} />
        </layout>
      ) : undefined}
    </layout>;
    <view key="ranks" position="absolute" left={MARGIN} top={stage.height - this.foot} width={stage.width - MARGIN * 2} height={BAR}>
      <GlassSegmentedControl labels={[...RANKS[kind]]} selectedIndex={this.state.rank} onChange={this.remake} accessibilityLabel="材质" />
    </view>;
  }
}
