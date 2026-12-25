import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { demoReply } from '../chat/ChatContent';
import { PassagePulls } from '../chat/ChatPassage';
import { Passage } from '../chat/ReadingMap';
import { ConversationPosition } from './Conversation';
import { insideOf, MARGIN, Rect, shortened } from './LiquidGeometry';
import { LiquidIdea, LiquidIdeaState } from './LiquidIdea';

interface PointState extends LiquidIdeaState {
  /** Where the reader is, which the tentacles are drawn from. */
  at?: ConversationPosition;
  /** What the left tentacle points at. */
  target?: string;
  /** A second passage, tapped to be compared with the first. */
  second?: string;
  /** What the agent is reading, which its own tentacle points at. */
  agentAt?: string;
  /** Cut off: the talk is about nothing on the page. */
  cut: boolean;
}

const THICKNESS = 9;

/** F: the composer reaches for the passage being read, and the agent for the one it reads. */
export class PointIdea extends LiquidIdea<PointState> {
  state: PointState = { draft: '', editing: false, cut: false };
  protected readonly sample = '这里说的是什么意思？';

  private readonly agent = new GlassTask(this);

  private readonly pulls: PassagePulls = {
    onPick: key => {
      const { target, second } = this.state;
      this.flow({ cut: false, second: key === second || key === target ? undefined : key }, GlassMotion.bouncy);
    },
    onPullBegin: () => undefined,
    onPullMove: () => undefined,
    onPullEnd: () => undefined,
  };

  onCreate(): void {
    super.onCreate();
    this.viewModel.takePulls(this.pulls);
  }

  onDestroy(): void {
    this.viewModel.takePulls(undefined);
  }

  protected onRead(at: ConversationPosition, before?: ConversationPosition): void {
    const key = at.read?.key;
    if (before === undefined) {
      this.put({ at, target: key });
      return;
    }
    this.put({ at });
    if (key !== undefined && key !== this.state.target) {
      this.flow({ target: key });
    }
  }

  protected onSend(text: string): void {
    const { cut, target, second } = this.state;
    const about = cut ? undefined : [target, second].map(key => this.passage(key)?.title).filter(title => title !== undefined).join(' 和 ');
    // The agent reads what is on the screen, one passage after another, and shows where it is.
    const visible = this.viewModel.place.current.passages.filter(passage => this.isVisible(passage));
    this.play(this.agent, [
      ...visible.map((passage): readonly [number, () => void] => [
        800,
        () => this.flow({ agentAt: passage.key }, GlassMotion.bouncy),
      ]),
      [900, () => {
        this.flow({ agentAt: undefined, second: undefined });
        this.viewModel.say({ kind: 'sent', text, about });
        this.viewModel.say(demoReply(about));
      }],
    ]);
  }

  private onCut = (): void => this.flow({ cut: !this.state.cut, second: undefined }, GlassMotion.bouncy);

  private passage(key: string | undefined): Passage | undefined {
    return key === undefined ? undefined : this.state.at?.passages.find(passage => passage.key === key);
  }

  private isVisible(passage: Passage): boolean {
    const y = passage.y - this.viewModel.place.current.offset;
    return y > this.viewModel.stage.top && y < this.mother.top - 30;
  }

  /** From inside the composer up to the passage, or inside it if there is none to point at. */
  private tentacle(left: number, key: string | undefined): Rect {
    const { stage } = this.viewModel;
    const offset = this.state.at?.offset ?? 0;
    const mother = this.mother;
    const passage = this.passage(key);
    const foot = mother.top + mother.height / 2;
    if (passage === undefined) {
      return { left, top: foot - THICKNESS, width: THICKNESS, height: THICKNESS * 2 };
    }
    const top = Math.min(foot - THICKNESS, Math.max(stage.top, passage.y - offset + 2));
    return { left, top, width: THICKNESS, height: foot + THICKNESS - top };
  }

  onRender(): void {
    const { target, second, agentAt, cut } = this.state;
    const { stage, palette } = this.viewModel;
    const mother = this.mother;
    const right = stage.width - MARGIN - THICKNESS - 4;
    const title = this.passage(target)?.title;
    const compared = this.passage(second)?.title;
    this.renderMother(
      mother,
      agentAt !== undefined
        ? '它读到哪，就指到哪'
        : cut || title === undefined
          ? '随便聊聊'
          : compared !== undefined
            ? `比较：${shortened(title, 5)} / ${shortened(compared, 5)}`
            : `追问：${shortened(title, 9)}`,
      { lead: 62 },
    );
    this.renderDrop('reader', this.tentacle(MARGIN + 4, cut || agentAt !== undefined ? undefined : target));
    this.renderDrop('second', this.tentacle(right, agentAt ?? (cut ? undefined : second)));
    // Cuts the tentacle, or lets it grow again.
    this.renderDrop('cut', { ...insideOf(mother, mother.left + 40, 36) }, {
      label: cut ? '＋' : '×',
      fontSize: 16,
      color: cut ? palette.mark : palette.dimInk,
      onTap: this.onCut,
      accessibilityLabel: cut ? '重新指向正在读的段落' : '不带上下文',
    });
  }
}
