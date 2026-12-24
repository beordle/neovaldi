import { DragGesture, DragRelease } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { dropWidth, MARGIN, Point, rectAt } from '../liquid/LiquidGeometry';
import { LiquidPlay } from './LiquidPlay';
import { BALL, ballAtRest, dropAt, edgeOf, edgeSwell, halfCircle, Side, sideNear, tether, TETHER_BREAK } from './PlayGeometry';

interface EdgeState {
  side: Side;
  /** Down the screen, as a part of its height, so that it is somewhere before the screen is measured. */
  height: number;
  dx: number;
  dy: number;
  /** The neck to the edge has given, and stays so until the ball is let go of. */
  free: boolean;
  open: boolean;
  done?: string;
}

const ACTIONS: readonly { icon: GlassIconName; label: string }[] = [
  { icon: 'chat', label: '问一句' },
  { icon: 'mic', label: '听一段' },
  { icon: 'cards', label: '收起来' },
];
/** An open ball has come out of the edge this far. */
const OPEN_OUT = 62;

/** A ball that has half sunk into the edge of the screen. It is pulled out by a neck, and sinks in where it lands. */
export class EdgePlay extends LiquidPlay<EdgeState> {
  state: EdgeState = { side: 'right', height: 0.62, dx: 0, dy: 0, free: false, open: false };

  private readonly telling = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    settle: GlassMotion.bouncy,
    onBegin: () => this.setState({ open: false }),
    onMove: ({ deltaX, deltaY }) => {
      const { width } = this.viewModel.stage;
      const out = Math.abs(ballAtRest(this.state.side, width) + deltaX - edgeOf(this.state.side, width));
      this.put({ dx: deltaX, dy: deltaY, free: this.state.free || out > TETHER_BREAK });
    },
    onEnd: release => this.land(release),
  });

  private get ball(): Point {
    const { stage } = this.viewModel;
    const { side, height, dx, dy, open } = this.state;
    const out = open ? OPEN_OUT * (side === 'left' ? 1 : -1) : 0;
    return { x: ballAtRest(side, stage.width) + dx + out, y: stage.height * height + dy };
  }

  /** It sinks into the edge it is thrown at. */
  private land({ flickX, flickY }: DragRelease): void {
    const { stage } = this.viewModel;
    const { x, y } = this.ball;
    const height = clamp(y + flickY, stage.top + 90, stage.height - 120) / Math.max(1, stage.height);
    this.setState({ side: sideNear(x + flickX, stage.width), height, dx: 0, dy: 0, free: false });
  }

  private onTap = (): void => this.flow({ open: !this.state.open }, GlassMotion.bouncy);

  private act(label: string): void {
    this.flow({ open: false, done: label }, GlassMotion.bouncy);
    this.telling.after(1400 * this.viewModel.slowness, () => this.flow({ done: undefined }));
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const width = stage.width - MARGIN * 2;
    this.renderCard('one', { left: MARGIN, top: stage.top + 14, width, height: 112 }, '贴着边，不挡路', '它有一半沉在屏幕边里。往外拽，会拉出一条脖子；拽远了，脖子断开，它就跟着手走。');
    this.renderCard('two', { left: MARGIN, top: stage.top + 138, width, height: 94 }, '扔到哪边，沉进哪边', '松手时往哪边甩，它就飞到哪边，贴上去，再沉进去一半。上下的位置也听你的。');
    this.renderCard('three', { left: MARGIN, top: stage.top + 244, width, height: 94 }, '点一下，分出三滴', '三滴从它身上分出来，点一滴做一件事，再流回去。');
  }

  protected renderGlass(): void {
    const { stage, palette } = this.viewModel;
    const { side, open, free, done } = this.state;
    const ball = this.ball;
    const rect = dropAt(ball, BALL);
    const saying = done !== undefined;
    this.renderDrop('edge', edgeSwell(ball, stage.width), { borderRadius: 4 });
    tether({ x: edgeOf(side, stage.width), y: ball.y }, rect, free || open || Math.abs(ball.x - edgeOf(side, stage.width)) < BALL / 2).forEach((bead, i) =>
      this.renderDrop(`bead-${i}`, bead),
    );
    halfCircle(ball, side, ACTIONS.length, 76).forEach((point, i) => {
      const { icon, label } = ACTIONS[i];
      this.renderDrop(label, open ? dropAt(point, 50) : dropAt(ball, 12), {
        accessibilityLabel: label,
        onTap: open ? () => this.act(label) : undefined,
        content: open ? () => <GlassIcon name={icon} size={22} color={palette.ink} /> : undefined,
      });
    });
    const told = dropWidth(`好，${done ?? ''}`);
    const away = side === 'left' ? 1 : -1;
    this.renderDrop('told', saying ? rectAt(ball.x + away * (BALL / 2 + told / 2 + 4), ball.y, told, 44) : dropAt(ball, 12), {
      label: saying ? `好，${done}` : undefined,
    });
    this.renderDrop('ball', rect, {
      accessibilityLabel: '悬浮球',
      onTap: this.onTap,
      handlers: this.drag.handlers,
      content: () => <GlassIcon name={open ? 'close' : 'sparkle'} size={24} color={palette.mark} />,
    });
  }
}
