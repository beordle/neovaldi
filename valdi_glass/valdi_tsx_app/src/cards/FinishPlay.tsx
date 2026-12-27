import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { MARGIN, Point } from '../liquid/LiquidGeometry';
import { drawnTo, FLAT, Pose } from '../wall/WallGeometry';
import { middleOf } from './CardGeometry';
import { PickPlayState } from '../play/PickPlay';
import { CardPlay, closeUp } from './CardPlay';
import { CARDS } from './Cards';
import { FoilCard } from './FoilCard';

interface FinishState extends PickPlayState {
  shown: number;
  pose: Pose;
}

const REACH = 260;
const BAR = 48;
/** A new card comes round from its side, so that its foil runs through its colours. */
const ARRIVING: Pose = { tiltX: 16, tiltY: -58 };

/** One card after another up close, to compare what their foils do. */
export class FinishPlay extends CardPlay<FinishState> {
  state: FinishState = { shown: 0, pose: ARRIVING };

  private readonly arriving = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.bouncy,
    onBegin: finger => this.lean(finger),
    onMove: finger => this.lean(finger),
    onEnd: () => this.flow({ pose: FLAT }, GlassMotion.bouncy),
  });

  onCreate(): void {
    this.show(0);
  }
  private show = (shown: number): void => {
    this.put({ shown, pose: ARRIVING });
    this.arriving.after(0, () => this.flow({ pose: FLAT }, GlassMotion.bouncy));
  };
  private lean(finger: Point): void {
    this.arriving.cancel();
    const { tiltX, tiltY } = drawnTo(finger, this.middle, REACH);
    this.flow({ pose: { tiltX, tiltY } }, GlassMotion.select);
  }
  private get middle(): Point {
    const { x, y } = middleOf(this.viewModel.stage);
    return { x, y: y - BAR / 2 };
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const card = CARDS[this.state.shown];
    this.renderTable(card);
    <view key="table" position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel={`${card.name}，${card.finish}`} {...this.drag.handlers}>
      <FoilCard
        // Another card is another element: it does not turn from where the last one was.
        key={`card-${this.state.shown}`}
        card={card}
        place={{ ...this.middle, scale: closeUp({ ...stage, height: stage.height - BAR }), rotation: 0 }}
        pose={this.state.pose}
        lift={1}
      />
    </view>;
  }

  protected renderGlass(): void {
    const { stage } = this.viewModel;
    <view position="absolute" left={MARGIN} top={stage.height - Math.max(20, stage.bottomInset) - BAR} width={stage.width - MARGIN * 2} height={BAR}>
      <GlassSegmentedControl labels={CARDS.map(({ finish }) => finish)} selectedIndex={this.state.shown} onChange={this.show} accessibilityLabel="箔面" />
    </view>;
  }
}
