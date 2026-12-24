import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { MARGIN, Rect } from '../liquid/LiquidGeometry';
import { LiquidPlay } from './LiquidPlay';
import { dropAt, hiddenIn, tether } from './PlayGeometry';

interface PullState {
  pull: number;
  /** The drop has come off the bar: letting go now fetches. */
  loose: boolean;
  fetching: boolean;
  /** The fetching drop swells and shrinks by this beat. */
  beat: number;
  fetched: number;
}

const NEWS: readonly { title: string; text: string }[] = [
  { title: '刚刚：测试跑完了', text: '十二项全过，慢网络那项也过了。' },
  { title: '刚刚：有人回了你', text: '“头图这版可以，就用它。”' },
  { title: '刚刚：周报写好了', text: '一页，三个要点，等你看一眼。' },
];
const OLDER = [
  { title: '拽一滴下来，就是刷新', text: '按住这一页往下拉。顶上那块玻璃会垂下一滴，脖子越拉越细。' },
  { title: '没扯断，就不算数', text: '脖子断开之前松手，那一滴会缩回去，什么也不发生。' },
  { title: '断了，它就去拿', text: '拿回来以后，那一滴流回顶上，新内容出现在最前面。' },
];
const BAR = 46;
const DROP = 46;
/** Pulled this far the neck gives. */
const LOOSE = 96;
const CARD = 96;

/** A page pulled down draws a drop out of the bar over it; only once the neck breaks is anything fetched. */
export class PullPlay extends LiquidPlay<PullState> {
  state: PullState = { pull: 0, loose: false, fetching: false, beat: 0, fetched: 0 };

  private readonly story = new GlassTask(this);
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'vertical',
    enabled: () => !this.state.fetching,
    settle: GlassMotion.bouncy,
    onMove: ({ deltaY }) => {
      // The further it is pulled, the harder it goes.
      const pull = deltaY <= 0 ? 0 : 190 * (1 - Math.exp(-deltaY / 230));
      this.put({ pull, loose: pull > LOOSE || (this.state.loose && pull > LOOSE * 0.6) });
    },
    onEnd: () => {
      if (this.state.loose) {
        this.setState({ pull: 0, fetching: true });
        this.fetch(0);
      } else {
        this.setState({ pull: 0 });
      }
    },
  });

  private fetch(beat: number): void {
    this.story.after(260 * this.viewModel.slowness, () => {
      if (beat < 5) {
        this.flow({ beat: beat + 1 });
        this.fetch(beat + 1);
      } else {
        // Without a bounce, which would push the drop out of the top of the bar.
        this.flow({ fetching: false, loose: false, beat: 0, fetched: this.state.fetched + 1 });
      }
    });
  }

  private get bar(): Rect {
    const { stage } = this.viewModel;
    return { left: MARGIN, top: stage.top + 12, width: stage.width - MARGIN * 2, height: BAR };
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { pull, fetching, fetched } = this.state;
    const down = this.bar.top + BAR + 14 + (fetching ? 74 : pull);
    const width = stage.width - MARGIN * 2;
    const news = Array.from({ length: fetched }, (_, i) => ({ key: `news-${i}`, ...NEWS[i % NEWS.length] })).reverse();
    const older = OLDER.map((item, i) => ({ key: `older-${i}`, ...item }));
    [...news, ...older].slice(0, 6).forEach(({ key, title, text }, i) =>
      this.renderCard(key, { left: MARGIN, top: down + i * (CARD + 12), width, height: CARD }, title, text),
    );
    <view key="pull" position="absolute" left={0} top={0} width="100%" height="100%" accessibilityLabel="往下拉" {...this.drag.handlers} />;
  }

  protected renderGlass(): void {
    const { palette } = this.viewModel;
    const { pull, loose, fetching, beat, fetched } = this.state;
    const { bar } = this;
    const x = bar.left + bar.width / 2;
    const under = bar.top + bar.height;
    const out = fetching || pull > 0;
    const size = fetching ? DROP + (beat % 2 === 0 ? -5 : 7) : DROP - 10 + Math.min(10, pull / 8);
    const drop = out ? dropAt({ x, y: fetching ? under + 42 : under - 24 + pull }, size) : hiddenIn(bar);
    tether({ x, y: under - 6 }, drop, loose || !out || pull < 30).forEach((bead, i) => this.renderDrop(`bead-${i}`, bead));
    this.renderDrop('drop', drop, {
      content: loose ? () => <GlassIcon name={fetching ? 'refresh' : 'arrowUp'} size={20} color={palette.mark} /> : undefined,
    });
    this.renderDrop('bar', bar, {
      label: fetching ? '去拿了…' : loose ? '松手就去拿' : fetched > 0 ? `拿回来 ${fetched} 次` : '今天',
    });
  }
}
