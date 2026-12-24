import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { demoReply } from '../chat/ChatContent';
import { bumpOn, dropWidth, hangingOver, insideOf, MARGIN, moved, Rect, rectAt, shortened } from './LiquidGeometry';
import { LiquidIdea, LiquidIdeaState } from './LiquidIdea';

/** The way of a message out of the composer, and of the answer out of the agent. */
type Phase = 'none' | 'inside' | 'bulge' | 'neck' | 'free' | 'answerInside' | 'answerNeck' | 'answerFall';

interface DripState extends LiquidIdeaState {
  phase: Phase;
  text: string;
  /** Travel of the finger that pulls the message back. */
  pull: number;
  saved: readonly string[];
}

const DROP_HEIGHT = 42;
const FREE_RISE = 74;
/** Pulled down by this much, the message goes back into the composer. */
const TAKE_BACK = 34;

/** B: what is said drips off the composer, what is answered drips off the agent. */
export class DripIdea extends LiquidIdea<DripState> {
  state: DripState = { draft: '', editing: false, phase: 'none', text: '', pull: 0, saved: [] };
  protected readonly sample = '你好呀';

  private readonly story = new GlassTask(this);
  private readonly back = new DragGesture(this, {
    begins: 'move',
    axis: 'vertical',
    onMove: sample => this.put({ pull: sample.deltaY }),
    onEnd: release => (release.deltaY > TAKE_BACK ? this.takeBack() : this.put({ pull: 0 })),
    onPress: pressed => (pressed ? this.story.cancel() : this.state.phase === 'free' && this.goOn()),
  });

  protected onSend(text: string): void {
    const all = [...this.state.saved, text];
    this.put({ phase: 'inside', text: all.join(' · '), pull: 0, saved: [] });
    this.play(this.story, [
      [40, () => this.flow({ phase: 'bulge' }, GlassMotion.bouncy)],
      [260, () => this.flow({ phase: 'neck' }, GlassMotion.settle)],
      [280, () => this.flow({ phase: 'free' }, GlassMotion.bouncy)],
      [60, () => this.goOn()],
    ]);
  }

  /** The message hangs a while, to be taken back; then it is said, and answered. */
  private goOn(): void {
    this.play(this.story, [
      [2200, () => {
        this.viewModel.say({ kind: 'sent', text: this.state.text });
        this.put({ phase: 'answerInside' });
      }],
      [500, () => this.flow({ phase: 'answerNeck' }, GlassMotion.settle)],
      [420, () => this.flow({ phase: 'answerFall' }, GlassMotion.settle)],
      [520, () => {
        this.viewModel.say(demoReply());
        this.put({ phase: 'none' });
      }],
    ]);
  }

  private takeBack(): void {
    this.story.cancel();
    this.flow({ phase: 'inside', pull: 0, draft: this.state.text }, GlassMotion.settle);
    this.play(this.story, [[400, () => this.put({ phase: 'none' })]]);
  }

  private onSave = (): void => {
    const text = this.state.draft.trim() || `第 ${this.state.saved.length + 1} 句`;
    if (this.state.saved.length < 3) {
      this.put({ draft: '', saved: [...this.state.saved, text] });
    }
  };

  onRender(): void {
    const { phase, text, pull, saved } = this.state;
    const { stage, palette } = this.viewModel;
    const mother = this.mother;
    const agent = rectAt(stage.width / 2, stage.top + 34, 52, 52);
    this.renderMother(mother, saved.length > 0 ? '还想说…' : '说点什么，它会滴出去', { lead: 56 });
    // The button that puts a drop aside is a bump's worth of glass inside the composer.
    this.renderDrop('save', { left: mother.left + 6, top: mother.top + 6, width: 40, height: 40 }, {
      label: '＋',
      fontSize: 19,
      onTap: this.onSave,
      accessibilityLabel: '攒一滴',
    });
    saved.forEach((line, index) => {
      const width = 84;
      this.renderDrop(`saved-drop-${index}`, { left: MARGIN + index * (width + 6), top: mother.top - 50, width, height: 40 }, {
        label: shortened(line, 5),
      });
    });
    this.renderDrop('agent', agent, { label: 'AI', color: palette.mark });
    if (phase !== 'none') {
      const width = Math.min(stage.width - MARGIN * 2 - 20, dropWidth(shortened(text, 16)));
      const x = mother.left + mother.width - width / 2 - 6;
      const answering = phase === 'answerInside' || phase === 'answerNeck' || phase === 'answerFall';
      const place: Record<Phase, Rect> = {
        none: insideOf(mother, x),
        inside: insideOf(mother, x, 36),
        bulge: bumpOn(mother, x, width, 26, DROP_HEIGHT),
        neck: hangingOver(mother, x, width, DROP_HEIGHT),
        free: moved(hangingOver(mother, x, width, DROP_HEIGHT), 0, -FREE_RISE),
        answerInside: insideOf(agent),
        answerNeck: rectAt(stage.width / 2, agent.top + agent.height + 24, 46, 42),
        answerFall: { left: MARGIN, top: mother.top - 90, width: 150, height: 48 },
      };
      this.renderDrop('message', phase === 'free' ? moved(place.free, 0, Math.min(FREE_RISE, pull)) : place[phase], {
        label: phase === 'inside' || phase === 'answerInside' ? undefined : answering ? '嗯…' : shortened(text, 16),
        handlers: phase === 'free' ? this.back.handlers : undefined,
        accessibilityLabel: '刚发出的消息',
      });
    }
  }
}
