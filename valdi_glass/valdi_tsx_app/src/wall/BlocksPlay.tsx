import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { MARGIN, Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { Block, chainOf, snapped, TEAR } from './WallGeometry';

interface BlocksState {
  blocks: readonly Block[];
}

const STEPS: readonly { label: string; icon: GlassIconName }[] = [
  { label: '说需求', icon: 'mic' },
  { label: '出设计', icon: 'sparkle' },
  { label: '搭页面', icon: 'layers' },
  { label: '发布', icon: 'arrowUp' },
];
const WIDTH = 176;
const HEIGHT = 58;

/** Steps of glass with a pole at either end: near enough they snap into one, and a turned one is thrown off. */
export class BlocksPlay extends LiquidPlay<BlocksState> {
  state: BlocksState = {
    blocks: [
      { x: 24, y: 40, turned: false },
      { x: 24, y: 40 + HEIGHT, turned: false },
      { x: 180, y: 250, turned: false },
      { x: 40, y: 370, turned: false },
    ],
  };
  /** Where the held one was, and whether it hung on another then: it holds on until it is pulled hard enough. */
  private from: Point = { x: 0, y: 0 };
  private hung = false;
  private caught = false;

  private readonly drags = STEPS.map(
    (_, i) =>
      new DragGesture(this, {
        begins: 'move',
        settle: GlassMotion.settle,
        onBegin: () => {
          this.from = this.state.blocks[i];
          this.hung = chainOf(this.state.blocks, i, HEIGHT).length > 1;
          this.caught = false;
        },
        onMove: ({ deltaX, deltaY }) => this.pullTo(i, deltaX, deltaY),
        onEnd: () => this.letGo(i),
      }),
  );
  private readonly turns = STEPS.map((_, i) => (): void => this.letGo(i, !this.state.blocks[i].turned));

  private pullTo(i: number, deltaX: number, deltaY: number): void {
    if (this.hung && Math.hypot(deltaX, deltaY) < TEAR) {
      // It gives a little, and the neck between the two gets thin.
      this.put({ blocks: this.moved(i, { x: this.from.x + deltaX * 0.3, y: this.from.y + deltaY * 0.3 }) });
      return;
    }
    const tore = this.hung;
    this.hung = false;
    const block = { ...this.state.blocks[i], x: this.from.x + deltaX, y: this.from.y + deltaY };
    const others = this.state.blocks.filter((_, at) => at !== i);
    const place = snapped(block, others, HEIGHT);
    const caught = place !== undefined;
    const blocks = this.moved(i, place ?? block);
    if (tore || caught !== this.caught) {
      this.caught = caught;
      this.flow({ blocks }, GlassMotion.bouncy);
    } else {
      this.put({ blocks });
    }
  }
  private letGo(i: number, turned = this.state.blocks[i].turned): void {
    const block = this.hung ? { ...this.state.blocks[i], ...this.from, turned } : { ...this.state.blocks[i], turned };
    this.hung = false;
    const place = snapped(block, this.state.blocks.filter((_, at) => at !== i), HEIGHT) ?? block;
    this.flow({ blocks: this.state.blocks.map((other, at) => (at === i ? { ...this.kept(place), turned } : other)) }, GlassMotion.bouncy);
  }
  private moved(i: number, to: Point): Block[] {
    return this.state.blocks.map((block, at) => (at === i ? { ...block, ...this.kept(to) } : block));
  }
  private kept({ x, y }: Point): Point {
    const { stage } = this.viewModel;
    return {
      x: clamp(x, MARGIN, stage.width - WIDTH - MARGIN),
      y: clamp(y, 10, stage.height - stage.top - HEIGHT - 110),
    };
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { blocks } = this.state;
    const chain = chainOf(blocks, 0, HEIGHT).sort((a, b) => blocks[a].y - blocks[b].y);
    const done = chain.length === STEPS.length && chain.every((step, i) => step === i);
    this.renderCard(
      'how',
      { left: MARGIN, top: stage.height - Math.max(24, stage.bottomInset) - 76, width: stage.width - MARGIN * 2, height: 76 },
      done ? '一条流程，拼好了' : chain.length > 1 ? `连上了 ${chain.length} 步` : '都散着',
      done ? '从说需求到发布，一口气跑完。' : '拖近会吸上；用力扯才断；点一下翻面会相斥。',
    );
  }

  protected renderGlass(): void {
    const { stage, palette } = this.viewModel;
    this.state.blocks.forEach(({ x, y, turned }, i) => {
      const { label, icon } = STEPS[i];
      this.renderDrop(`block-${i}`, { left: x, top: stage.top + y, width: WIDTH, height: HEIGHT }, {
        borderRadius: 18,
        accessibilityLabel: turned ? `${label}，翻面了` : label,
        onTap: this.turns[i],
        handlers: this.drags[i].handlers,
        content: () => {
          const color = turned ? palette.danger : palette.ink;
          <layout flexDirection="row" alignItems="center">
            <GlassIcon name={turned ? 'swap' : icon} size={20} color={color} />
            <label value={label} font={systemBoldFont(16)} color={color} marginLeft={10} />
          </layout>;
        },
      });
    });
  }
}
