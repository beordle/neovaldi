import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { GlassFocusRing } from 'glass_kit/src/GlassFocusRing';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { MeshGradient, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { ChatEntry } from '../chat/ChatContent';
import { chatPalette } from '../chat/ChatPalette';
import { Conversation, CONVERSATION_START, ConversationHandle, ConversationPosition } from '../liquid/Conversation';
import { HEADER_HEIGHT, LiquidHeader } from '../liquid/LiquidHeader';
import { LiquidStage, motherRect } from '../liquid/LiquidGeometry';
import { liquidSurfaces, SurfaceKind } from '../liquid/LiquidSurface';
import { CONSOLE_TABS } from './ConsoleContent';
import { PassageStyle } from './RowPassage';
import { ConsoleDock } from './ConsoleDock';

export interface ConsoleScreenViewModel {
  safeAreaTop?: number;
  safeAreaBottom?: number;
  keyboardInset?: number;
}

interface ConsoleScreenState {
  width: number;
  height: number;
  keyboardInset: number;
  tab: number;
  dark: boolean;
  slow: boolean;
  surface: SurfaceKind;
  passage: PassageStyle;
  /** The header shows what can be tried out. */
  trying: boolean;
  position: ConversationPosition;
  said: readonly ChatEntry[];
}

const SURFACES: readonly { kind: SurfaceKind; label: string }[] = [
  { kind: 'mixed', label: '混搭' },
  { kind: 'ground', label: '磨砂' },
  { kind: 'glass', label: '玻璃' },
  { kind: 'solid', label: '实底' },
];

const PASSAGES: readonly { style: PassageStyle; label: string }[] = [
  { style: 'draw', label: '吸入' },
  { style: 'drip', label: '垂滴' },
  { style: 'press', label: '合流' },
  { style: 'beads', label: '珠串' },
];

const COLUMN_WIDTH = 430;
/** The two rows of what is tried out. */
const TRIALS_HEIGHT = 98;
const SLOWNESS = 4;

/**
 * An agent's console on a phone: a conversation, a tab bar as an app has one, and every control
 * of the agent on the glass of the composer.
 *
 * @Component
 */
export class ConsoleScreen extends StatefulComponent<ConsoleScreenViewModel, ConsoleScreenState> {
  state: ConsoleScreenState = {
    width: 0,
    height: 0,
    keyboardInset: 0,
    tab: 0,
    dark: true,
    slow: false,
    surface: 'mixed',
    passage: 'draw',
    position: CONVERSATION_START,
    trying: true,
    said: CONSOLE_TABS[0].entries,
  };

  private readonly themeStore = new GlassThemeStore(chatPalette(true).theme);
  private readonly handle: ConversationHandle = {};

  private onRootLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setState({ width: frame.width, height: frame.height });
    }
  };
  private onMoved = (position: ConversationPosition): void => this.setState({ position });
  private say = (entry: ChatEntry): void => this.setState({ said: [...this.state.said, entry] });
  private jumpToEnd = (): void => this.handle.jumpToEnd?.();
  private takePulls = (): void => undefined;
  private onTab = (tab: number): void => {
    if (tab !== this.state.tab) {
      this.animate(GlassMotion.settle, () => this.setState({ tab }));
    }
  };
  private onToggleSlow = (): void => this.setState({ slow: !this.state.slow });
  private onSurface = (index: number): void =>
    this.animate(GlassMotion.settle, () => this.setState({ surface: SURFACES[index].kind }));
  private onPassage = (index: number): void => this.setState({ passage: PASSAGES[index].style });
  private onToggleTrying = (): void =>
    this.animate(GlassMotion.settle, () => this.setState({ trying: !this.state.trying }));
  private onToggleDark = (): void => {
    const dark = !this.state.dark;
    this.setState({ dark });
    this.themeStore.set(chatPalette(dark).theme);
  };

  onViewModelUpdate(): void {
    const keyboardInset = this.viewModel?.keyboardInset ?? 0;
    if (keyboardInset !== this.state.keyboardInset) {
      animateChange(this, GlassMotion.settle, () => this.setState({ keyboardInset }));
    }
  }

  onRender(): void {
    const { width, height, tab, dark, slow, surface, said, position, keyboardInset } = this.state;
    const palette = chatPalette(dark);
    const top = Math.max(12, (this.viewModel?.safeAreaTop ?? 0) + 6);
    const headerEnd = top + HEADER_HEIGHT + TRIALS_HEIGHT;
    const stage: LiquidStage = {
      width: Math.min(width, COLUMN_WIDTH),
      height,
      bottomInset: this.viewModel?.safeAreaBottom ?? 0,
      keyboardInset,
      top: headerEnd,
    };
    // Room for both rows, whichever are out, so the page's length never depends on them.
    const contentEnd = height - motherRect({ ...stage, keyboardInset: 0 }).top + 92;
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
            key={`tab-${tab}`}
            entries={tab === 0 ? said : CONSOLE_TABS[tab].entries}
            palette={palette}
            height={height}
            top={headerEnd}
            contentEnd={contentEnd}
            fromTop={tab !== 0}
            handle={this.handle}
            onMoved={this.onMoved}
          />
          <OpticalView compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
            {width > 0 && height > 0 ? (
              <ConsoleDock
                stage={stage}
                palette={palette}
                surfaces={liquidSurfaces(surface, palette)}
                slowness={slow ? SLOWNESS : 1}
                {...position}
                say={this.say}
                jumpToEnd={this.jumpToEnd}
                takePulls={this.takePulls}
                tabs={CONSOLE_TABS}
                tab={tab}
                onTab={this.onTab}
                passage={this.state.passage}
              />
            ) : undefined}
            {this.renderHeader(top)}
          </OpticalView>
        </layout>
        <GlassFocusRing />
      </view>
    </GlassThemeProvider>;
  }

  private renderHeader(top: number): void {
    const { dark, slow, surface, passage, trying } = this.state;
    const palette = chatPalette(dark);
    <LiquidHeader
      title="控制台"
      top={top}
      palette={palette}
      dark={dark}
      slow={slow}
      onToggleDark={this.onToggleDark}
      onToggleSlow={this.onToggleSlow}
      open={trying}
      onToggleOpen={this.onToggleTrying}
      bodyHeight={TRIALS_HEIGHT}
    >
      <GlassSegmentedControl
        labels={PASSAGES.map(({ label }) => label)}
        selectedIndex={PASSAGES.findIndex(({ style }) => style === passage)}
        onChange={this.onPassage}
        accessibilityLabel="一行和两行的切换"
      />
      <layout height={8} />
      <GlassSegmentedControl
        labels={SURFACES.map(({ label }) => label)}
        selectedIndex={SURFACES.findIndex(({ kind }) => kind === surface)}
        onChange={this.onSurface}
        accessibilityLabel="表面"
      />
    </LiquidHeader>;
  }
}
