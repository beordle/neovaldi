import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { systemFont } from 'valdi_core/src/SystemFont';
import { CHAT_TABS, ChatEntry } from '../chat/ChatContent';
import { PassagePulls } from '../chat/ChatPassage';
import { ChatPalette } from '../chat/ChatPalette';
import { Conversation, CONVERSATION_START, ConversationHandle, ConversationPosition } from './Conversation';
import { liquidSurfaces } from './LiquidSurface';
import { DripIdea } from './DripIdea';
import { FeedIdea } from './FeedIdea';
import { motherRect } from './LiquidGeometry';
import { LiquidIdeaViewModel } from './LiquidIdea';
import { LIQUID_PAGE_START, LiquidPage, LiquidPageFrame, LiquidPageHeader, LiquidPageState } from './LiquidPage';
import { PointIdea } from './PointIdea';
import { SplitIdea } from './SplitIdea';
import { SwallowIdea } from './SwallowIdea';
import { TetherIdea } from './TetherIdea';

interface LiquidScreenState extends LiquidPageState {
  idea: number;
  position: ConversationPosition;
  said: readonly ChatEntry[];
}

/** The ideas, in the order they are shown, and what to try in each. */
const IDEAS: readonly { label: string; hint: string }[] = [
  { label: '吞并', hint: '往上翻：吞掉标签栏，再翻只剩一颗。点播放钮看它想' },
  { label: '滴落', hint: '点播放钮发送；趁它挂着，往下拽回来重写。＋ 能攒几滴' },
  { label: '喂它', hint: '把一段话横着拖出来，喂给输入框；两滴碰一起会揉成一滴' },
  { label: '分身', hint: '点播放钮派活；把一滴拖到另一滴上，合成一件事' },
  { label: '连断', hint: '点播放钮派活，往外扯断就停，按回去继续，推到边上去后台' },
  { label: '牵着', hint: '滚动看触角换段；点另一段做比较；点播放钮看它读到哪' },
];

/** The choice of an idea, and two lines on what to try in it. */
const BODY_HEIGHT = 84;

/**
 * Six ideas for what the fusing of glass can say in a chat with an agent, over the same page, to
 * be tried against each other. The screen owns the page and how it is scrolled; each idea owns
 * its drops.
 *
 * @Component
 */
export class LiquidScreen extends LiquidPage<LiquidScreenState> {
  state: LiquidScreenState = {
    ...LIQUID_PAGE_START,
    idea: 0,
    position: CONVERSATION_START,
    said: CHAT_TABS[0].entries,
  };

  /** Who takes what is pulled out of the page now. The page always has the same handlers. */
  private taker?: PassagePulls;
  private readonly pulls: PassagePulls = {
    onPick: key => this.taker?.onPick(key),
    onPullBegin: key => this.taker?.onPullBegin(key),
    onPullMove: (key, sample) => this.taker?.onPullMove(key, sample),
    onPullEnd: (key, release) => this.taker?.onPullEnd(key, release),
  };
  private takePulls = (pulls: PassagePulls | undefined): void => {
    this.taker = pulls;
  };

  private readonly handle: ConversationHandle = {};
  private jumpToEnd = (): void => this.handle.jumpToEnd?.();
  private onMoved = (position: ConversationPosition): void => this.setState({ position });

  private say = (entry: ChatEntry): void => this.setState({ said: [...this.state.said, entry] });
  private onIdea = (idea: number): void => this.setState({ idea });

  protected header(): LiquidPageHeader {
    return { title: '六种液态', bodyHeight: BODY_HEIGHT };
  }

  protected renderPage({ stage, headerEnd, height, palette, slowness }: LiquidPageFrame): void {
    const { idea, said, position } = this.state;
    // Room for the composer and the row of drops over it, the same for every idea.
    const contentEnd = stage === undefined ? 0 : height - motherRect({ ...stage, keyboardInset: 0 }).top + 96;
    <Conversation
      entries={said}
      palette={palette}
      height={height}
      top={headerEnd}
      contentEnd={contentEnd}
      pulls={this.pulls}
      handle={this.handle}
      onMoved={this.onMoved}
    />;
    <OpticalView compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
      {stage !== undefined
        ? this.renderIdea(idea, {
            stage,
            palette,
            surfaces: liquidSurfaces('glass', palette),
            slowness,
            ...position,
            say: this.say,
            jumpToEnd: this.jumpToEnd,
            takePulls: this.takePulls,
          })
        : undefined}
      {this.renderHeader()}
    </OpticalView>;
  }

  private renderIdea(idea: number, viewModel: LiquidIdeaViewModel): void {
    switch (idea) {
      case 0:
        <SwallowIdea key="swallow" {...viewModel} />;
        return;
      case 1:
        <DripIdea key="drip" {...viewModel} />;
        return;
      case 2:
        <FeedIdea key="feed" {...viewModel} />;
        return;
      case 3:
        <SplitIdea key="split" {...viewModel} />;
        return;
      case 4:
        <TetherIdea key="tether" {...viewModel} />;
        return;
      default:
        <PointIdea key="point" {...viewModel} />;
    }
  }

  protected renderTrials(palette: ChatPalette): void {
    const { idea } = this.state;
    <GlassSegmentedControl
      labels={IDEAS.map(({ label }) => label)}
      selectedIndex={idea}
      onChange={this.onIdea}
      accessibilityLabel="方案"
    />;
    <label
      value={IDEAS[idea].hint}
      font={systemFont(12)}
      color={palette.ink}
      numberOfLines={2}
      marginTop={7}
      marginLeft={6}
      marginRight={6}
      textAlign="center"
    />;
  }
}
