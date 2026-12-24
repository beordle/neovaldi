import { DragGesture, DragRelease } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { demoReply } from '../chat/ChatContent';
import { centreOf, gapBetween, insideOf, moved, neckBeads, Rect, rectAt } from './LiquidGeometry';
import { LiquidIdea, LiquidIdeaState } from './LiquidIdea';

/** Joined to the composer, it works; torn off, it rests; at the screen's edge, it works out of sight. */
type Tie = 'idle' | 'joined' | 'torn' | 'aside';

interface TetherState extends LiquidIdeaState {
  tie: Tie;
  done: number;
  /** Where the torn drop is. */
  x: number;
  y: number;
  dragging: boolean;
  dx: number;
  dy: number;
}

const SIZE = 52;
const TICK_MS = 400;
/** The neck breaks at this travel of the finger. */
const BREAK_AT = 120;
/** Until then the drop lags behind the finger, as something held back does. */
const GIVE = 0.72;
/** A torn drop let go of within this of the composer is taken back. */
const REJOIN = 46;
const EDGE = 34;
const BEADS = 5;

/** E: joined means it goes on, torn means it has stopped. */
export class TetherIdea extends LiquidIdea<TetherState> {
  state: TetherState = { draft: '', editing: false, tie: 'idle', done: 0, x: 0, y: 0, dragging: false, dx: 0, dy: 0 };
  protected readonly sample = '查三份资料';

  private readonly clock = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    onBegin: () => this.put({ dragging: true, dx: 0, dy: 0 }),
    onMove: sample => this.pull(sample.deltaX, sample.deltaY),
    onEnd: release => this.letGo(release),
  });

  protected onSend(text: string): void {
    this.viewModel.say({ kind: 'sent', text });
    this.flow({ tie: 'joined', done: 0, dragging: false }, GlassMotion.bouncy);
    this.tick();
  }

  private tick(): void {
    this.clock.after(TICK_MS * this.viewModel.slowness, () => {
      const { tie, done } = this.state;
      if (tie !== 'joined' && tie !== 'aside') {
        return;
      }
      if (done >= 1) {
        this.flow({ tie: 'idle', dragging: false, dx: 0, dy: 0 }, GlassMotion.bouncy);
        this.viewModel.say(demoReply());
        return;
      }
      this.flow({ done: Math.min(1, done + 0.035) });
      this.tick();
    });
  }

  private pull(dx: number, dy: number): void {
    if (this.state.tie === 'joined' && Math.hypot(dx, dy) > BREAK_AT) {
      // It snaps, and the drop catches up with the finger.
      this.clock.cancel();
      const home = centreOf(this.home);
      this.flow({ tie: 'torn', x: home.x, y: home.y, dx, dy }, GlassMotion.bouncy);
      return;
    }
    this.put({ dx, dy });
  }

  private letGo(release: DragRelease): void {
    const { tie, x, y } = this.state;
    if (tie === 'joined') {
      this.flow({ dragging: false, dx: 0, dy: 0 }, GlassMotion.bouncy);
      return;
    }
    if (tie === 'idle') {
      this.put({ dragging: false, dx: 0, dy: 0 });
      return;
    }
    const { stage } = this.viewModel;
    const at = rectAt(x + release.deltaX, y + release.deltaY, SIZE, SIZE);
    if (gapBetween(at, this.mother) < REJOIN) {
      this.rejoin();
      return;
    }
    const centre = centreOf(at);
    const aside = centre.x > stage.width - EDGE || centre.x < EDGE;
    this.flow({
      tie: aside ? 'aside' : 'torn',
      dragging: false,
      x: aside ? (centre.x < EDGE ? 4 : stage.width - 4) : centre.x,
      y: clamp(centre.y, stage.top + 40, this.mother.top - 60),
      dx: 0,
      dy: 0,
    });
    if (aside) {
      this.tick();
    }
  }

  private onTap = (): void => {
    if (this.state.tie === 'torn' || this.state.tie === 'aside') {
      this.rejoin();
    }
  };

  private rejoin = (): void => {
    this.flow({ tie: 'joined', dragging: false, dx: 0, dy: 0 }, GlassMotion.bouncy);
    this.tick();
  };

  /** The drop's place at the end of the composer. The neck thickens as the work nears its end. */
  private get home(): Rect {
    const mother = this.mother;
    const gap = 6 - this.state.done * 16;
    return { left: this.composer.left + this.composer.width + gap, top: mother.top, width: SIZE, height: SIZE };
  }

  private get composer(): Rect {
    const mother = this.mother;
    const { tie, done } = this.state;
    return tie === 'joined' ? { ...mother, width: mother.width - SIZE - 6 + done * 16 } : mother;
  }

  onRender(): void {
    const { tie, done, x, y, dragging, dx, dy } = this.state;
    const { palette } = this.viewModel;
    const percent = `${Math.round(done * 100)}%`;
    this.renderMother(
      this.composer,
      { idle: '派个活，再试着扯断它', joined: done > 0.7 ? '就快好了' : '在查资料…', torn: '停了，按回来接着做', aside: '它在后台做' }[tie],
    );
    const home = this.home;
    const drop: Rect =
      tie === 'idle'
        ? insideOf(this.mother, this.mother.left + this.mother.width)
        : tie === 'joined'
          ? moved(home, dx * GIVE, dy * GIVE)
          : rectAt(x + dx, y + dy, SIZE, SIZE);
    if (tie === 'joined' && dragging) {
      neckBeads(centreOf(home), centreOf(drop), BEADS).forEach((bead, index) => this.renderDrop(`bead-${index}`, bead));
    }
    this.renderDrop('work', drop, {
      label: tie === 'idle' ? undefined : tie === 'torn' ? '▶' : percent,
      fontSize: 13,
      color: tie === 'torn' ? palette.mark : undefined,
      onTap: tie === 'idle' ? undefined : this.onTap,
      handlers: tie === 'idle' ? undefined : this.drag.handlers,
      accessibilityLabel: tie === 'torn' ? '接着做' : '进行中的任务',
    });
  }
}
