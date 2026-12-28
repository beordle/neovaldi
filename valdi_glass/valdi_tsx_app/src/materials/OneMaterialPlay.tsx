import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { MARGIN, Point } from '../liquid/LiquidGeometry';
import { LAMP_START, LampPlay, LampPlayState } from './LampPlay';
import { InkTodo, MaterialButton, MaterialSwitch, SWITCH, TODO_HEIGHT } from './MaterialControls';
import { MaterialPiece } from './MaterialPiece';
import { BUTTON, CARD, LOOKS, MATERIALS, MaterialLook } from './Materials';

export interface OneMaterialViewModel extends LiquidDropsViewModel {
  /** The one it starts with. */
  first: number;
}

interface OneMaterialState extends LampPlayState {
  shown: number;
  pressed: boolean;
  from: Point;
  to: Point;
}

const BAR = 48;
const CAPTION = 76;
/** From the card to the button and the switch. */
const ROW_GAP = 36;
/** The pile of velvet gets up again, but takes its time. */
const RISING = { stiffness: 3, damping: 4 };
export const TODOS = ['挑一张封面图', '写首页文案', '发给小林看看'];

/** One material close to: a card to press, a button and a switch of it. */
export class OneMaterialPlay extends LampPlay<OneMaterialState, OneMaterialViewModel> {
  state: OneMaterialState = { ...LAMP_START, shown: this.viewModel.first, pressed: false, from: { x: 0, y: 0 }, to: { x: 0, y: 0 } };

  private readonly touch = new DragGesture(this, {
    claimsScroll: true,
    onBegin: ({ x, y }) => {
      const at = this.fromMiddle(x, y);
      this.put({ from: at, to: at });
      this.flow({ pressed: true }, GlassMotion.select);
    },
    onMove: ({ x, y }) => this.put({ to: this.fromMiddle(x, y) }),
    onEnd: () => this.flow({ pressed: false }, LOOKS[this.state.shown].kind === 'velvet' ? RISING : GlassMotion.bouncy),
  });
  private show = (shown: number): void => this.put({ shown, pressed: false });
  private fromMiddle(x: number, y: number): Point {
    const { width, height } = this.card;
    return { x: x - width / 2, y: y - height / 2 };
  }
  /** As large as there is room for. */
  private get card(): { width: number; height: number; scale: number } {
    const scale = Math.min((this.viewModel.stage.width - MARGIN * 2) / CARD.width, 1.24);
    return { width: CARD.width * scale, height: CARD.height * scale, scale };
  }

  protected renderThings(): void {
    const { stage, palette } = this.viewModel;
    const { shown } = this.state;
    const look = LOOKS[shown];
    const height = stage.height - stage.top - this.foot;
    const { card } = this;
    const all = card.height + ROW_GAP + BUTTON.height;
    <layout key="caption" position="absolute" left={0} top={stage.top + height - CAPTION} width="100%" alignItems="center">
      <label value={look.name} font={systemBoldFont(21)} color={palette.ink} />
      <label value={look.note} font={systemFont(13)} color={palette.dimInk} marginTop={5} />
    </layout>;
    // Each material is an element of its own: one does not turn into the next.
    <view key={`piece-${look.kind}`} position="absolute" left={(stage.width - card.width) / 2} top={stage.top + Math.max((height - CAPTION - all) / 2, 12)} width={card.width} height={all}>
      {look.kind === 'ink' ? this.renderInk() : this.renderMaterial(look)}
    </view>;
  }

  private renderMaterial(look: MaterialLook): void {
    const { lamp, pressed, from, to } = this.state;
    const { width, height, scale } = this.card;
    const row = height + ROW_GAP;
    <view key="card" position="absolute" left={0} top={0} width={width} height={height} accessibilityLabel={`${look.name}卡片`} {...this.touch.handlers}>
      <MaterialPiece
        width={width}
        height={height}
        scale={scale}
        kind={look.kind}
        color={look.card}
        image={look.mark}
        marked={look.marked}
        radius={look.radius}
        edge={look.edge}
        stitched={look.stitched}
        lift={pressed ? 5 : 9}
        pressed={pressed ? 1 : 0}
        from={from}
        to={to}
        lamp={lamp}
      />
    </view>;
    <MaterialButton key="button" left={22} top={row} look={look} lamp={lamp} />;
    <MaterialSwitch key="switch" left={width - SWITCH.width - 22} top={row + (BUTTON.height - SWITCH.height) / 2} look={look} lamp={lamp} label={`${look.name}开关`} />;
  }

  private renderInk(): void {
    const { lamp } = this.state;
    const { width, height, scale } = this.card;
    const { card, radius, edge } = MATERIALS.cotton;
    <MaterialPiece key="sheet" width={width} height={height} scale={scale} kind="cotton" color={card} radius={radius} edge={edge} lift={9} lamp={lamp} />;
    TODOS.forEach((text, i) => {
      <InkTodo key={text} text={text} left={24} top={(height - TODO_HEIGHT * TODOS.length) / 2 + i * TODO_HEIGHT} width={width - 48} lamp={lamp} startsDone={i === 0} />;
    });
  }

  private get foot(): number {
    return Math.max(20, this.viewModel.stage.bottomInset) + BAR + 8;
  }

  protected renderGlass(): void {
    const { stage } = this.viewModel;
    <view position="absolute" left={8} top={stage.height - this.foot + 8} width={stage.width - 16} height={BAR}>
      <GlassSegmentedControl labels={LOOKS.map(({ short }) => short)} selectedIndex={this.state.shown} onChange={this.show} accessibilityLabel="材质" />
    </view>;
  }
}
