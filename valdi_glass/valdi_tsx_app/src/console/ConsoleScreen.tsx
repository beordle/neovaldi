import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { ChatEntry } from '../chat/ChatContent';
import { Conversation, ConversationHandle, ConversationPlace } from '../liquid/Conversation';
import { dockHeightOf, motherRect } from '../liquid/LiquidGeometry';
import { LIQUID_PAGE_START, LiquidPage, LiquidPageFrame, LiquidPageHeader, LiquidPageState } from '../liquid/LiquidPage';
import { liquidSurfaces, SurfaceKind } from '../liquid/LiquidSurface';
import { CONSOLE_TABS } from './ConsoleContent';
import { PassageStyle, twoRows } from './RowPassage';
import { ConsoleDock } from './ConsoleDock';

interface ConsoleScreenState extends LiquidPageState {
  tab: number;
  surface: SurfaceKind;
  passage: PassageStyle;
  /** The header shows what can be tried out. */
  trying: boolean;
  /** The tab bar and the composer are two rows while the talk shows. */
  twoRows: boolean;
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

/** The two rows of what is tried out. */
const TRIALS_HEIGHT = 98;

/**
 * An agent's console on a phone: a conversation, a tab bar as an app has one, and every control
 * of the agent on the glass of the composer.
 *
 * @Component
 */
export class ConsoleScreen extends LiquidPage<ConsoleScreenState> {
  state: ConsoleScreenState = {
    ...LIQUID_PAGE_START,
    tab: 0,
    surface: 'mixed',
    passage: 'draw',
    trying: true,
    twoRows: true,
    said: CONSOLE_TABS[0].entries,
  };

  private readonly handle: ConversationHandle = {};

  private readonly place = new ConversationPlace();
  private say = (entry: ChatEntry): void => this.setState({ said: [...this.state.said, entry] });
  private jumpToEnd = (): void => this.handle.jumpToEnd?.();
  private takePulls = (): void => undefined;
  private onRows = (two: boolean): void => this.setState({ twoRows: two });
  private onTab = (tab: number): void => {
    if (tab !== this.state.tab) {
      this.animate(GlassMotion.settle, () => this.setState({ tab }));
    }
  };
  private onSurface = (index: number): void =>
    this.animate(GlassMotion.settle, () => this.setState({ surface: SURFACES[index].kind }));
  private onPassage = (index: number): void => this.setState({ passage: PASSAGES[index].style });
  private onToggleTrying = (): void =>
    this.animate(GlassMotion.settle, () => this.setState({ trying: !this.state.trying }));

  protected header(): LiquidPageHeader {
    return {
      title: '控制台',
      bodyHeight: TRIALS_HEIGHT,
      closing: { open: this.state.trying, onToggle: this.onToggleTrying },
    };
  }

  protected renderPage({ stage, palette, slowness }: LiquidPageFrame): void {
    const { tab, surface, passage, said } = this.state;
    // Room for both rows, whichever are out, so the page's length never depends on them.
    const contentEnd = stage.height - motherRect({ ...stage, keyboardInset: 0 }).top + 92;
    const row = motherRect(stage);
    const dockTop = tab === 0 && this.state.twoRows ? twoRows(row).composer.top : row.top;
    <Conversation
      key={`tab-${tab}`}
      entries={tab === 0 ? said : CONSOLE_TABS[tab].entries}
      palette={palette}
      height={stage.height}
      top={stage.top}
      contentEnd={contentEnd}
      headerEnd={this.state.trying ? stage.top : stage.top - TRIALS_HEIGHT}
      dockHeight={dockHeightOf(stage, dockTop)}
      dockOffset={stage.keyboardInset}
      outset={stage.outset ?? 0}
      fromTop={tab !== 0}
      handle={this.handle}
      place={this.place}
    />;
    <OpticalView compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
      <ConsoleDock
        stage={stage}
        palette={palette}
        surfaces={liquidSurfaces(surface, palette)}
        slowness={slowness}
        place={this.place}
        say={this.say}
        jumpToEnd={this.jumpToEnd}
        takePulls={this.takePulls}
        tabs={CONSOLE_TABS}
        tab={tab}
        onTab={this.onTab}
        onRows={this.onRows}
        passage={passage}
      />
      {this.renderHeader()}
    </OpticalView>;
  }

  protected renderTrials(): void {
    const { surface, passage } = this.state;
    <GlassSegmentedControl
      labels={PASSAGES.map(({ label }) => label)}
      selectedIndex={PASSAGES.findIndex(({ style }) => style === passage)}
      onChange={this.onPassage}
      accessibilityLabel="一行和两行的切换"
    />;
    <layout height={8} />;
    <GlassSegmentedControl
      labels={SURFACES.map(({ label }) => label)}
      selectedIndex={SURFACES.findIndex(({ kind }) => kind === surface)}
      onChange={this.onSurface}
      accessibilityLabel="表面"
    />;
  }
}
