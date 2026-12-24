import { GlassFocusRing } from 'glass_kit/src/GlassFocusRing';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass, MeshGradient, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { CHAT_TABS, ChatEntry } from '../chat/ChatContent';
import { PassagePulls } from '../chat/ChatPassage';
import { chatPalette } from '../chat/ChatPalette';
import { Conversation, CONVERSATION_START, ConversationHandle, ConversationPosition } from './Conversation';
import { liquidSurfaces } from './LiquidSurface';
import { DripIdea } from './DripIdea';
import { FeedIdea } from './FeedIdea';
import { LiquidStage, motherRect } from './LiquidGeometry';
import { LiquidIdeaViewModel } from './LiquidIdea';
import { PointIdea } from './PointIdea';
import { SplitIdea } from './SplitIdea';
import { SwallowIdea } from './SwallowIdea';
import { TetherIdea } from './TetherIdea';

export interface LiquidScreenViewModel {
  safeAreaTop?: number;
  safeAreaBottom?: number;
  keyboardInset?: number;
}

interface LiquidScreenState {
  width: number;
  height: number;
  keyboardInset: number;
  idea: number;
  dark: boolean;
  slow: boolean;
  position: ConversationPosition;
  said: readonly ChatEntry[];
}

/** The ideas, in the order they are shown, and what to try in each. */
const IDEAS: readonly { label: string; hint: string }[] = [
  { label: '吞并', hint: '往上翻：吞掉标签栏，再翻只剩一颗。点黑钮看它想' },
  { label: '滴落', hint: '点黑钮发送；趁它挂着，往下拽回来重写。＋ 能攒几滴' },
  { label: '喂它', hint: '把一段话横着拖出来，喂给输入框；两滴碰一起会揉成一滴' },
  { label: '分身', hint: '点黑钮派活；把一滴拖到另一滴上，合成一件事' },
  { label: '连断', hint: '点黑钮派活，往外扯断就停，按回去继续，推到边上去后台' },
  { label: '牵着', hint: '滚动看触角换段；点另一段做比较；点黑钮看它读到哪' },
];

const COLUMN_WIDTH = 430;
const HEADER_HEIGHT = 40;
const HINT_HEIGHT = 26;
const SLOWNESS = 4;

/**
 * Six ideas for what the fusing of glass can say in a chat with an agent, over the same page, to
 * be tried against each other. The screen owns the page and how it is scrolled; each idea owns
 * its drops.
 *
 * @Component
 */
export class LiquidScreen extends StatefulComponent<LiquidScreenViewModel, LiquidScreenState> {
  state: LiquidScreenState = {
    width: 0,
    height: 0,
    keyboardInset: 0,
    idea: 0,
    dark: false,
    slow: false,
    position: CONVERSATION_START,
    said: CHAT_TABS[0].entries,
  };

  private readonly themeStore = new GlassThemeStore(chatPalette(false).theme);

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

  private onRootLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setState({ width: frame.width, height: frame.height });
    }
  };

  private say = (entry: ChatEntry): void => this.setState({ said: [...this.state.said, entry] });
  private onIdea = (idea: number): void => this.setState({ idea });
  private onToggleSlow = (): void => this.setState({ slow: !this.state.slow });
  private onToggleDark = (): void => {
    const dark = !this.state.dark;
    this.setState({ dark });
    this.themeStore.set(chatPalette(dark).theme);
  };

  onViewModelUpdate(): void {
    const keyboardInset = this.viewModel?.keyboardInset ?? 0;
    if (keyboardInset !== this.state.keyboardInset) {
      this.animate(GlassMotion.settle, () => this.setState({ keyboardInset }));
    }
  }

  onRender(): void {
    const { width, height, idea, dark, slow, said, position, keyboardInset } = this.state;
    const palette = chatPalette(dark);
    const top = Math.max(12, (this.viewModel?.safeAreaTop ?? 0) + 6);
    const headerEnd = top + HEADER_HEIGHT + HINT_HEIGHT;
    const stage: LiquidStage = {
      width: Math.min(width, COLUMN_WIDTH),
      height,
      bottomInset: this.viewModel?.safeAreaBottom ?? 0,
      keyboardInset,
      top: headerEnd,
    };
    const resting = motherRect({ ...stage, keyboardInset: 0 });
    // Room for the composer and the row of drops over it, the same for every idea.
    const contentEnd = height - resting.top + 96;
    <GlassThemeProvider value={this.themeStore}>
      <view width="100%" height="100%" alignItems="center" onLayout={this.onRootLayout}>
        <MeshGradient
          compositorLayer="background"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          meshColors={palette.theme.wallpaper}
        />
        <layout width="100%" maxWidth={COLUMN_WIDTH} height="100%">
          <Conversation
            entries={said}
            palette={palette}
            height={height}
            top={headerEnd}
            contentEnd={contentEnd}
            pulls={this.pulls}
            handle={this.handle}
            onMoved={this.onMoved}
          />
          <OpticalView compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
            {width > 0 && height > 0
              ? this.renderIdea(idea, {
                  stage,
                  palette,
                  surfaces: liquidSurfaces('glass', palette),
                  slowness: slow ? SLOWNESS : 1,
                  ...position,
                  say: this.say,
                  jumpToEnd: this.jumpToEnd,
                  takePulls: this.takePulls,
                })
              : undefined}
            {this.renderHeader(top)}
          </OpticalView>
        </layout>
        <GlassFocusRing />
      </view>
    </GlassThemeProvider>;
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

  private renderHeader(top: number): void {
    const { idea, dark, slow } = this.state;
    const palette = chatPalette(dark);
    const button = {
      ...GlassMaterials.chrome,
      glassTint: palette.theme.chromeTint,
      width: 38,
      height: HEADER_HEIGHT,
      borderRadius: pillRadius(HEADER_HEIGHT),
      justifyContent: 'center' as const,
      alignItems: 'center' as const,
    };
    <layout position="absolute" left={8} right={8} top={top} flexDirection="row" alignItems="center">
      <LiquidGlass {...button} marginRight={6} accessibilityLabel={slow ? '恢复原速' : '慢放动画'} onTap={this.onToggleSlow}>
        <label value={slow ? '¼×' : '1×'} font={systemBoldFont(13)} color={slow ? palette.mark : palette.ink} />
      </LiquidGlass>
      <layout flexGrow={1} flexShrink={1} flexBasis={0}>
        <GlassSegmentedControl
          labels={IDEAS.map(({ label }) => label)}
          selectedIndex={idea}
          onChange={this.onIdea}
          accessibilityLabel="方案"
        />
      </layout>
      <LiquidGlass {...button} marginLeft={6} accessibilityLabel={dark ? '切换到浅色' : '切换到深色'} onTap={this.onToggleDark}>
        <label value={dark ? '亮' : '暗'} font={systemBoldFont(13)} color={palette.ink} />
      </LiquidGlass>
    </layout>;
    <label
      position="absolute"
      left={8}
      right={8}
      top={top + HEADER_HEIGHT + 7}
      value={IDEAS[idea].hint}
      font={systemFont(12)}
      color={palette.dimInk}
      textAlign="center"
    />;
  }
}
