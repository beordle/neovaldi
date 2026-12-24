import { GlassFocusRing } from 'glass_kit/src/GlassFocusRing';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { LiquidGlass, MeshGradient, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont } from 'valdi_core/src/SystemFont';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { CHAT_TABS, ChatEntry } from '../chat/ChatContent';
import { chatPalette } from '../chat/ChatPalette';
import { Conversation, CONVERSATION_START, ConversationHandle, ConversationPosition } from '../liquid/Conversation';
import { LiquidStage, MARGIN, motherRect } from '../liquid/LiquidGeometry';
import { liquidSurfaces, SurfaceKind } from '../liquid/LiquidSurface';
import { CONSOLE_TALK, MINE } from './ConsoleContent';
import { PassageStyle } from './RowPassage';
import { ConsoleDock, ConsoleTab } from './ConsoleDock';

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
  position: ConversationPosition;
  said: readonly ChatEntry[];
}

const TABS: readonly ConsoleTab[] = [
  ...CHAT_TABS.map(({ label, icon }) => ({ label, icon })),
  { label: '我的', icon: 'smile' },
];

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
const HEADER_HEIGHT = 40;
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
    dark: false,
    slow: false,
    surface: 'mixed',
    passage: 'draw',
    position: CONVERSATION_START,
    said: CONSOLE_TALK,
  };

  private readonly themeStore = new GlassThemeStore(chatPalette(false).theme);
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
    const { width, height, tab, dark, slow, surface, said, position, keyboardInset } = this.state;
    const palette = chatPalette(dark);
    const top = Math.max(12, (this.viewModel?.safeAreaTop ?? 0) + 6);
    const headerEnd = top + HEADER_HEIGHT * 2 + 8;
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
            entries={tab === 0 ? said : tab < CHAT_TABS.length ? CHAT_TABS[tab].entries : MINE}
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
                tabs={TABS}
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
    const { dark, slow, surface, passage } = this.state;
    const palette = chatPalette(dark);
    const button = {
      ...GlassMaterials.chrome,
      glassTint: palette.theme.chromeTint,
      width: 46,
      height: HEADER_HEIGHT,
      borderRadius: pillRadius(HEADER_HEIGHT),
      justifyContent: 'center' as const,
      alignItems: 'center' as const,
    };
    <layout
      position="absolute"
      left={MARGIN}
      right={MARGIN}
      top={top}
      flexDirection="row"
      alignItems="center"
      justifyContent="space-between"
    >
      <LiquidGlass {...button} accessibilityLabel={slow ? '恢复原速' : '慢放动画'} onTap={this.onToggleSlow}>
        <label value={slow ? '¼×' : '1×'} font={systemBoldFont(13)} color={slow ? palette.mark : palette.ink} />
      </LiquidGlass>
      <layout width={224}>
        <GlassSegmentedControl
          labels={SURFACES.map(({ label }) => label)}
          selectedIndex={SURFACES.findIndex(({ kind }) => kind === surface)}
          onChange={this.onSurface}
          accessibilityLabel="表面"
        />
      </layout>
      <LiquidGlass {...button} accessibilityLabel={dark ? '切换到浅色' : '切换到深色'} onTap={this.onToggleDark}>
        <label value={dark ? '亮' : '暗'} font={systemBoldFont(13)} color={palette.ink} />
      </LiquidGlass>
    </layout>;
    <layout position="absolute" left={0} right={0} top={top + HEADER_HEIGHT + 8} alignItems="center">
      <layout width={224}>
        <GlassSegmentedControl
          labels={PASSAGES.map(({ label }) => label)}
          selectedIndex={PASSAGES.findIndex(({ style }) => style === passage)}
          onChange={this.onPassage}
          accessibilityLabel="一行和两行的切换"
        />
      </layout>
    </layout>;
  }
}
