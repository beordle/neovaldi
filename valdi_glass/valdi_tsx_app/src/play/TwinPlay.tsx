import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { MARGIN, moved, Rect } from '../liquid/LiquidGeometry';
import { LiquidPlay } from './LiquidPlay';

interface TwinState {
  /** Whether the second answer rests outside the first. */
  apart: boolean;
  pull: number;
  /** They have been apart and were put together again. */
  joined: boolean;
}

interface Answer {
  title: string;
  text: string;
}

const FIRST: Answer = { title: '稳一点的做法', text: '先等会话建好，再发请求。只动一个文件，今天就能上。慢网络下会多等半秒。' };
const SECOND: Answer = { title: '快一点的做法', text: '请求先排队，会话一到就发出去。用户不用等，但要多写一个队列和它的测试。' };
const BOTH: Answer = { title: '两份合成一份', text: '今天先等会话，马上能上；队列放到下周，写完再换。先稳，后快。' };
const HEIGHT = 150;
/** Between the two when they are apart: out of the reach of a neck. */
const GAP = 20;
const APART = HEIGHT + GAP;
/** How much smaller the second answer is on every side while it is inside the first. */
const INSET = 22;

/** One answer that is pulled in two, to be read beside another, and pressed together into one that has both. */
export class TwinPlay extends LiquidPlay<TwinState> {
  state: TwinState = { apart: false, pull: 0, joined: false };

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'vertical',
    settle: GlassMotion.bouncy,
    onMove: ({ deltaY }) => this.put({ pull: deltaY }),
    onEnd: ({ flickY }) => {
      const apart = this.distance + flickY > APART * 0.5;
      this.setState({ apart, pull: 0, joined: !apart && (this.state.joined || this.state.apart) });
    },
  });

  /** How far the second answer has come out of the first. */
  private get distance(): number {
    const { apart, pull } = this.state;
    return clamp((apart ? APART : 0) + pull, 0, APART + 40);
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    this.renderCard(
      'how',
      { left: MARGIN, top: stage.height - Math.max(24, stage.bottomInset) - 76, width: stage.width - MARGIN * 2, height: 76 },
      '往下扯，往上推',
      '扯开对着看，推回去合成一份。',
    );
  }

  protected renderGlass(): void {
    const { stage, palette } = this.viewModel;
    const { apart, joined } = this.state;
    const { distance } = this;
    const first: Rect = { left: MARGIN, top: stage.top + 16, width: stage.width - MARGIN * 2, height: HEIGHT };
    // It is smaller until it is free: two glasses of one size in one place would swell each other.
    const inset = INSET * (1 - clamp(distance / APART, 0, 1));
    const second = moved(
      { left: first.left + inset, top: first.top + inset, width: first.width - inset * 2, height: HEIGHT - inset * 2 },
      0,
      distance,
    );
    this.renderDrop('second', second, {
      borderRadius: 26,
      accessibilityLabel: apart ? '推回去' : '扯开',
      handlers: this.drag.handlers,
      content: () => {
        this.renderAnswer(SECOND, second.width, clamp((distance - HEIGHT * 0.72) / (HEIGHT * 0.25), 0, 1));
        <view position="absolute" left={second.width / 2 - 20} bottom={5} width={40} height={5} borderRadius={2.5} backgroundColor={palette.dimInk} touchEnabled={false} />;
      },
    });
    this.renderDrop('first', first, { borderRadius: 26 });
    // Over both, so that the second is not read through the first.
    <view key="first-text" position="absolute" {...first} touchEnabled={false}>
      {this.renderAnswer(joined && distance < HEIGHT / 2 ? BOTH : FIRST, first.width, 1)}
    </view>;
  }

  private renderAnswer({ title, text }: Answer, width: number, opacity: number): void {
    const { palette } = this.viewModel;
    <view position="absolute" left={18} top={16} width={Math.max(0, width - 36)} opacity={opacity} touchEnabled={false}>
      <label value={title} font={systemBoldFont(18)} color={palette.ink} />
      <label value={text} font={systemFont(16)} color={palette.ink} numberOfLines={0} marginTop={8} />
    </view>;
  }
}
