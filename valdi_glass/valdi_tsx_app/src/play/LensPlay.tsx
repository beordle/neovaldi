import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from './LiquidPlay';
import { dropAt } from './PlayGeometry';

type LensKind = 'translated' | 'explained';

interface LensState {
  /** The middle of each lens, from where the page begins. */
  translated: Point;
  explained: Point;
  held?: LensKind;
  dx: number;
  dy: number;
}

/** One line of the page, and what is behind it. */
const LINES: readonly { text: string; translated: string; explained: string }[] = [
  { text: 'Springs have no duration.', translated: '弹簧没有固定时长。', explained: '停下来才算完' },
  { text: 'They only have a target,', translated: '它只有一个目标，', explained: '目标随时能换' },
  { text: 'and the speed they carry.', translated: '和它此刻的速度。', explained: '速度不能断' },
  { text: 'Change your mind midway:', translated: '半路改主意也行：', explained: '手指随时插话' },
  { text: 'nothing jumps or restarts.', translated: '不跳，也不重来。', explained: '位置是连续的' },
  { text: 'That is why it feels alive.', translated: '所以它像活的。', explained: '像水，不像幻灯片' },
];
const LINE = 58;
const LENS = 148;

/** A drop of glass that shows another side of the page: what is behind each line, in the line's own place. */
export class LensPlay extends LiquidPlay<LensState> {
  state: LensState = { translated: { x: 150, y: 110 }, explained: { x: 220, y: 300 }, dx: 0, dy: 0 };

  private readonly drags: Readonly<Record<LensKind, DragGesture>> = {
    translated: this.dragOf('translated'),
    explained: this.dragOf('explained'),
  };

  private dragOf(kind: LensKind): DragGesture {
    return new DragGesture(this, {
      begins: 'move',
      settle: GlassMotion.settle,
      onMove: ({ deltaX, deltaY }) => this.put({ held: kind, dx: deltaX, dy: deltaY }),
      onEnd: () => {
        const { stage } = this.viewModel;
        const { x, y } = this.middleOf(kind);
        const at = { x: clamp(x, 60, stage.width - 60), y: clamp(y, 40, stage.height - stage.top - 100) };
        const rest = { held: undefined, dx: 0, dy: 0 };
        this.setState(kind === 'translated' ? { ...rest, translated: at } : { ...rest, explained: at });
      },
    });
  }

  private middleOf(kind: LensKind): Point {
    const { held, dx, dy } = this.state;
    const { x, y } = this.state[kind];
    return held === kind ? { x: x + dx, y: y + dy } : { x, y };
  }

  private renderLines(side: 'text' | LensKind): void {
    const { stage, palette } = this.viewModel;
    LINES.forEach((line, i) => {
      <label
        key={`line-${i}`}
        position="absolute"
        left={0}
        top={26 + i * LINE}
        width={stage.width}
        textAlign="center"
        value={line[side]}
        font={side === 'text' ? systemFont(22) : systemBoldFont(22)}
        color={side === 'text' ? palette.ink : side === 'translated' ? palette.mark : palette.care}
      />;
    });
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    <layout key="lines" position="absolute" left={0} top={stage.top} width="100%" height={LINES.length * LINE + 40}>
      {this.renderLines('text')}
    </layout>;
  }

  protected renderGlass(): void {
    this.renderLens('explained', '解释');
    this.renderLens('translated', '译文');
  }

  private renderLens(kind: LensKind, name: string): void {
    const { stage, palette } = this.viewModel;
    const middle = this.middleOf(kind);
    const rect = dropAt({ x: middle.x, y: middle.y + stage.top }, LENS);
    const rim = 11;
    const inner = LENS - rim * 2;
    this.renderDrop(kind, rect, {
      accessibilityLabel: `${name}镜片`,
      handlers: this.drags[kind].handlers,
      content: () => {
        <view
          position="absolute"
          left={rim}
          top={rim}
          width={inner}
          height={inner}
          borderRadius={inner / 2}
          backgroundColor={palette.solid}
          slowClipping={true}
          touchEnabled={false}
        >
          <layout position="absolute" left={-rect.left - rim} top={stage.top - rect.top - rim} width={stage.width} height={stage.height}>
            {this.renderLines(kind)}
          </layout>
        </view>;
      },
    });
  }
}
