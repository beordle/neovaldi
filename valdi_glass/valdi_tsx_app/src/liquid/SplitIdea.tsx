import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { ChatEntry } from '../chat/ChatContent';
import { bumpOn, dropWidth, gapBetween, insideOf, moved, Rect, rectAt } from './LiquidGeometry';
import { LiquidIdea, LiquidIdeaState } from './LiquidIdea';

type JobPhase = 'inside' | 'bud' | 'working' | 'asking' | 'returning';

interface Job {
  id: number;
  name: string;
  phase: JobPhase;
  /** How much is done, 0 to 1. */
  done: number;
  /** Works until this much is done before it asks to go on; undefined if it never does. */
  asksAt?: number;
  /** Where it floats. */
  x: number;
  y: number;
}

interface SplitState extends LiquidIdeaState {
  jobs: readonly Job[];
  held?: number;
  dx: number;
  dy: number;
}

const TICK_MS = 500;
const HEIGHT = 46;
const ASK = '能发出去吗？点我';

/** D: a drop is a piece of work. It leaves the composer, floats while it is done, and flows back. */
export class SplitIdea extends LiquidIdea<SplitState> {
  state: SplitState = { draft: '', editing: false, jobs: [], dx: 0, dy: 0 };
  protected readonly sample = '写一篇周报，配张图，发给大家';

  private nextId = 1;
  private readonly clock = new GlassTask(this);
  private readonly story = new GlassTask(this);
  private readonly drags = new Map<number, DragGesture>();
  private finished: string[] = [];

  protected onSend(text: string): void {
    if (this.state.jobs.length > 0) {
      return;
    }
    this.viewModel.say({ kind: 'sent', text });
    const { stage } = this.viewModel;
    const y = this.mother.top - 150;
    const job = (name: string, x: number, dy: number, asksAt?: number): Job =>
      ({ id: this.nextId++, name, phase: 'inside', done: 0, asksAt, x: stage.width * x, y: y + dy });
    this.finished = [];
    this.put({ jobs: [job('查资料', 0.2, 10), job('写稿', 0.5, -40, 0.6), job('配图', 0.8, 0)] });
    this.play(this.story, [
      [40, () => this.phaseAll('bud')],
      [420, () => this.phaseAll('working')],
    ]);
    this.tick();
  }

  private phaseAll(phase: JobPhase): void {
    this.flow({ jobs: this.state.jobs.map(job => ({ ...job, phase })) }, GlassMotion.bouncy);
  }

  private tick(): void {
    this.clock.after(TICK_MS * this.viewModel.slowness, () => {
      const jobs = this.state.jobs
        .filter(job => job.phase !== 'returning')
        .map((job, index): Job => {
          if (job.phase !== 'working' || job.id === this.state.held) {
            return job;
          }
          const done = Math.min(1, job.done + 0.07 + index * 0.02);
          if (job.asksAt !== undefined && done >= job.asksAt) {
            return { ...job, done, phase: 'asking' };
          }
          if (done >= 1) {
            this.finished.push(job.name);
            return { ...job, done, phase: 'returning' };
          }
          return { ...job, done };
        });
      this.flow({ jobs }, GlassMotion.bouncy);
      if (jobs.length > 0) {
        this.tick();
      } else {
        this.viewModel.say(this.report());
      }
    });
  }

  private report(): ChatEntry {
    return {
      kind: 'card',
      icon: 'layers',
      title: '几滴都流回来了',
      blocks: [{ kind: 'text', text: `完成：${this.finished.join('、')}。这是演示，没有真的去做。` }],
    };
  }

  private approve(id: number): void {
    this.flow(
      { jobs: this.state.jobs.map(job => (job.id === id ? { ...job, phase: 'working', asksAt: undefined } : job)) },
      GlassMotion.bouncy,
    );
  }

  /** Let go of on another drop, the two become one piece of work. */
  private letGo(id: number): void {
    const { jobs, dx, dy } = this.state;
    const job = jobs.find(candidate => candidate.id === id);
    if (job === undefined) {
      this.put({ held: undefined, dx: 0, dy: 0 });
      return;
    }
    const rect = moved(this.placeOf(job), dx, dy);
    const other = jobs.find(c => c.id !== id && c.phase === 'working' && gapBetween(rect, this.placeOf(c)) < 10);
    if (other === undefined) {
      this.put({ jobs: jobs.map(c => (c.id === id ? { ...c, x: c.x + dx, y: c.y + dy } : c)), held: undefined, dx: 0, dy: 0 });
      return;
    }
    const joined: Job = {
      ...other,
      name: `${other.name}＋${job.name}`,
      done: (other.done + job.done) / 2,
      asksAt: other.asksAt ?? job.asksAt,
    };
    this.flow(
      { jobs: jobs.filter(c => c.id !== id).map(c => (c.id === other.id ? joined : c)), held: undefined, dx: 0, dy: 0 },
      GlassMotion.bouncy,
    );
  }

  private dragOf(id: number): DragGesture {
    let drag = this.drags.get(id);
    if (drag === undefined) {
      drag = new DragGesture(this, {
        begins: 'move',
        onBegin: () => this.put({ held: id, dx: 0, dy: 0 }),
        onMove: sample => this.put({ dx: sample.deltaX, dy: sample.deltaY }),
        onEnd: () => this.letGo(id),
      });
      this.drags.set(id, drag);
    }
    return drag;
  }

  private labelOf(job: Job): string {
    return `${job.name} ${Math.round(job.done * 100)}%`;
  }

  private placeOf(job: Job): Rect {
    const mother = this.mother;
    const { width } = this.viewModel.stage;
    switch (job.phase) {
      case 'inside':
      case 'returning':
        return insideOf(mother, job.x);
      case 'bud':
        return bumpOn(mother, job.x, 66, 32, 44);
      case 'asking':
        // It comes down and touches the composer, which is the person's own.
        return bumpOn(mother, width / 2, dropWidth(ASK), 38, 44);
      case 'working': {
        // A drop fills out as its work does.
        const wide = Math.max(76, dropWidth(this.labelOf(job), 26 + job.done * 14));
        const x = Math.min(width - wide / 2 - 6, Math.max(wide / 2 + 6, job.x));
        return rectAt(x, job.y, wide, HEIGHT + job.done * 12);
      }
    }
  }

  onRender(): void {
    const { jobs, held, dx, dy } = this.state;
    const { palette } = this.viewModel;
    this.renderMother(this.mother, jobs.length > 0 ? `${jobs.length} 滴在外面忙` : '派个大活，看它分身');
    jobs.forEach(job => {
      const rect = this.placeOf(job);
      const asking = job.phase === 'asking';
      const working = job.phase === 'working';
      this.renderDrop(`job-${job.id}`, job.id === held ? moved(rect, dx, dy) : rect, {
        label: asking ? ASK : working ? this.labelOf(job) : undefined,
        fontSize: 14,
        color: asking ? palette.mark : undefined,
        onTap: asking ? () => this.approve(job.id) : undefined,
        handlers: working ? this.dragOf(job.id).handlers : undefined,
        accessibilityLabel: asking ? '同意发出' : `任务 ${job.name}`,
      });
    });
  }
}
