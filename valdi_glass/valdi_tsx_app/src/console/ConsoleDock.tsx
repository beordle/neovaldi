import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { systemFont } from 'valdi_core/src/SystemFont';
import { DockScrollLatch } from '../chat/DockScrollLatch';
import { insideOf, motherRect, Rect } from '../liquid/LiquidGeometry';
import { ConversationPosition } from '../liquid/Conversation';
import { LiquidIdea, LiquidIdeaState, LiquidIdeaViewModel } from '../liquid/LiquidIdea';
import { Access, planRun, RunStep } from './AgentRun';
import { consoleLayout, ConsolePanel, ConsoleRows, effortKnob } from './ConsoleLayout';
import { PassageStyle, rowPassage, RowPose, TAB_SLOT, TabFace } from './RowPassage';
import { AccessSwitch, AskPanel, ConsoleTool, ContextTank, DangerPanel, EffortSlider, PanelContent, ToolRow } from './ConsolePanels';

export interface ConsoleTab {
  label: string;
  icon: GlassIconName;
}

export interface ConsoleDockViewModel extends LiquidIdeaViewModel {
  tabs: readonly ConsoleTab[];
  /** The first tab is the talk with the agent, which the composer belongs to. */
  tab: number;
  onTab: (tab: number) => void;
  /** The talk's composer and tab bar became two rows, or one; called in the animation that takes them there. They begin as two. */
  onRows: (two: boolean) => void;
  /** How the tab bar goes into the composer and comes out. Changed, the new way is shown once. */
  passage: PassageStyle;
}

interface ConsoleDockState extends LiquidIdeaState {
  /** The conversation is being read back through. */
  quiet: boolean;
  /** The tab bar was opened from its disc, whatever else is going on. */
  tabsOpen: boolean;
  /** Where the rows are on the way from one to two or back. */
  pose?: RowPose;
  /** A tool the person has out. What the agent asks takes its place. */
  tool: 'none' | 'tools' | ConsoleTool;
  plan: readonly RunStep[];
  step: number;
  access: Access;
  effort: number;
  effortHeld: boolean;
  /** How full the context is, 0 to 1. */
  level: number;
  /** How far the voice pushes the sides of its drop, in points. */
  loudness: number;
}

const WORK_MS = 2400;
const PANEL_RADIUS = 26;
/** Around the patch under the chosen tab. */
const PATCH_INSET = 4;

/** Panels whose words are only names of what is pressed; the others ask something to be read. */
const HANDLED_PANELS: ReadonlySet<ConsolePanel> = new Set<ConsolePanel>(['tools', 'access', 'effort', 'context']);

/**
 * The person's side of an agent, on one piece of glass. Everything that has to be decided grows
 * out of the composer and goes back into it, and the tab bar keeps its corner throughout.
 */
export class ConsoleDock extends LiquidIdea<ConsoleDockState, ConsoleDockViewModel> {
  state: ConsoleDockState = {
    draft: '',
    editing: false,
    quiet: false,
    tabsOpen: false,
    tool: 'none',
    plan: [],
    step: 0,
    access: 'ask',
    effort: 0.6,
    effortHeld: false,
    level: 0.42,
    loudness: 0,
  };
  protected readonly sample = '把登录页的旧代码清一清';

  private toldTwo = true;
  private readonly latch = new DockScrollLatch();
  private readonly clock = new GlassTask(this);
  private readonly voice = new GlassTask(this);
  private readonly passing = new GlassTask(this);
  private readonly showing = new GlassTask(this);

  // --- What the agent does ---

  private get running(): RunStep | undefined {
    return this.runningIn(this.state);
  }

  private runningIn(state: ConsoleDockState): RunStep | undefined {
    return state.plan[state.step];
  }

  protected onSend(text: string): void {
    this.viewModel.say({ kind: 'sent', text });
    if (this.running !== undefined) {
      // Said while it works: it hears it, and goes on.
      return;
    }
    const plan = planRun(this.state.access);
    this.flow({ tool: 'none', tabsOpen: false, plan, step: 0 }, GlassMotion.bouncy);
    this.goOn(plan[0]);
  }

  /** Waits out a step of work. A step that asks waits for the person instead. */
  private goOn(step: RunStep): void {
    if (step.kind === 'work') {
      // Deeper thought takes longer.
      this.clock.after(WORK_MS * (0.7 + this.state.effort * 0.6) * this.viewModel.slowness, this.next);
    }
  }

  private next = (): void => {
    const { plan, step, level, access } = this.state;
    if (step + 1 >= plan.length) {
      this.finish(access === 'read' ? '看完了，只读模式下没有改动任何文件。' : '改动已经收下。');
      return;
    }
    this.flow({ step: step + 1, level: Math.min(0.97, level + 0.07), tool: 'none' }, GlassMotion.bouncy);
    this.goOn(plan[step + 1]);
  };

  private finish(text: string): void {
    this.clock.cancel();
    this.flow({ plan: [], step: 0 }, GlassMotion.bouncy);
    this.viewModel.say({
      kind: 'card',
      icon: 'check',
      title: '做完了',
      blocks: [{ kind: 'text', text: `${text}这是演示，没有连接真正的智能体。` }],
    });
  }

  private onStop = (): void => {
    this.clock.cancel();
    this.flow({ plan: [], step: 0 }, GlassMotion.bouncy);
    this.viewModel.say({ kind: 'time', text: '已停止' });
  };

  private onAnswer = (allowed: boolean): void => {
    const step = this.running;
    if (step?.kind === 'ask') {
      this.viewModel.say({ kind: 'time', text: `${allowed ? '已允许' : '已拒绝'}：${step.text.replace('？', '')}` });
      this.next();
    }
  };

  // --- What the person has out ---

  onViewModelUpdate(previous?: ConsoleDockViewModel): void {
    if (previous !== undefined && this.viewModel.tab === 0 && previous.passage !== this.viewModel.passage) {
      this.showPassage();
    }
  }

  protected onRead({ offset, maxOffset }: ConversationPosition, before?: ConversationPosition): void {
    if (this.viewModel.tab !== 0 || before?.offset === offset) {
      return;
    }
    const quiet = this.latch.moved(offset, maxOffset) === 'merged';
    if (quiet !== this.state.quiet) {
      this.flow({ quiet, tabsOpen: false });
    }
  }

  private onPlus = (): void => this.flow({ tool: this.state.tool === 'none' ? 'tools' : 'none' }, GlassMotion.bouncy);

  private onTool = (tool: ConsoleTool): void => {
    this.flow({ tool }, GlassMotion.bouncy);
    if (tool === 'voice') {
      this.listen(0);
    }
  };

  /** The page has no microphone: the drop moves as it would to a voice. */
  private listen(beat: number): void {
    this.voice.after(170 * this.viewModel.slowness, () => {
      if (this.state.tool === 'voice') {
        this.flow({ loudness: 4 + 9 * Math.abs(Math.sin(beat * 1.7) * Math.cos(beat * 0.6)) }, GlassMotion.settle);
        this.listen(beat + 1);
      }
    });
  }

  private onHeard = (): void => {
    this.voice.cancel();
    this.flow({ tool: 'none', loudness: 0, draft: '把测试也补上' }, GlassMotion.bouncy);
  };

  private onSqueeze = (): void => {
    this.flow({ level: 0.18 }, GlassMotion.bouncy);
    this.viewModel.say({ kind: 'time', text: '前面的内容已收紧' });
  };

  private onEffort = (effort: number, effortHeld: boolean): void => {
    if (effortHeld !== this.state.effortHeld) {
      this.flow({ effort, effortHeld }, GlassMotion.bouncy);
    } else {
      this.put({ effort });
    }
  };

  private onComposerDisc = (): void => {
    this.latch.settle(false);
    this.flow({ quiet: false, tabsOpen: false }, GlassMotion.bouncy);
    this.viewModel.onTab(0);
  };

  private onTabTap(index: number, whole: boolean): void {
    if (!whole) {
      this.latch.settle(false);
      this.flow({ quiet: false, tabsOpen: true, tool: 'none' }, GlassMotion.bouncy);
      return;
    }
    this.flow({ tabsOpen: false, tool: 'none' }, GlassMotion.bouncy);
    this.viewModel.onTab(index);
  }

  // --- The picture ---

  private panelIn(state: ConsoleDockState): ConsolePanel {
    const step = this.runningIn(state);
    if (step?.kind === 'ask') {
      return step.danger ? 'danger' : 'ask';
    }
    return step?.kind === 'changes' ? 'changes' : state.tool;
  }

  private rowsIn(state: ConsoleDockState): ConsoleRows {
    return this.viewModel.tab !== 0 ? 'tabs' : this.talkRowsIn(state);
  }

  /** The rows as they are while the talk shows, whichever tab does. */
  private talkRowsIn(state: ConsoleDockState): 'both' | 'composer' {
    const { quiet, editing, tabsOpen } = state;
    if (tabsOpen && !editing) {
      return 'both';
    }
    return quiet || editing || this.panelIn(state) !== 'none' || this.runningIn(state) !== undefined ? 'composer' : 'both';
  }

  /** A change that makes one row of two, or two of one, takes the rows there by way of the passage. */
  protected flow(change: Partial<ConsoleDockState>, spring?: SpringAnimationOptions): void {
    const next = { ...this.state, ...change };
    const two = this.talkRowsIn(next) === 'both';
    if (two !== this.toldTwo) {
      this.toldTwo = two;
      animateChange(this, this.paced(spring ?? GlassMotion.settle), () => this.viewModel.onRows(two));
    }
    const from = this.rowsIn(this.state);
    const to = this.rowsIn(next);
    if (from === to || from === 'tabs' || to === 'tabs') {
      super.flow(change, spring);
      return;
    }
    const [first, ...rest] = rowPassage(this.viewModel.passage, to === 'composer', motherRect(this.viewModel.stage));
    this.passing.cancel();
    super.flow({ ...change, pose: first.pose }, first.spring);
    this.play(this.passing, rest.map(step => [step.after, () => super.flow({ pose: step.pose }, step.spring)] as const));
  }

  /** Goes the new way once, there and back. */
  private showPassage(): void {
    if (this.panelIn(this.state) !== 'none' || this.running !== undefined || this.state.editing) {
      return;
    }
    const asIs = { quiet: this.state.quiet, tabsOpen: this.state.tabsOpen };
    const two = this.rowsIn(this.state) === 'both';
    this.play(this.showing, [
      [120, () => this.flow({ quiet: two, tabsOpen: !two })],
      [1300, () => this.flow(asIs)],
    ]);
  }

  private get placeholder(): string {
    const step = this.running;
    switch (step?.kind) {
      case 'work':
        return step.text;
      case 'ask':
        return '不行？换个做法';
      case 'changes':
        return '还差哪里？';
      default:
        return this.state.quiet ? '接着派' : '派件活给它';
    }
  }

  onRender(): void {
    const { stage, tab, palette } = this.viewModel;
    const { editing, loudness, effortHeld, effort } = this.state;
    const rows = this.rowsIn(this.state);
    // On another tab what the agent asks waits, told by the mark on the composer's disc.
    const panel = rows === 'tabs' ? 'none' : this.panelIn(this.state);
    const step = this.running;
    const working = step?.kind === 'work' && panel !== 'voice';
    const layout = consoleLayout({ rows, panel, working, editing, style: this.viewModel.passage, pose: this.state.pose }, stage);
    const voice = panel === 'voice';
    const disc = rows === 'tabs';
    // The chosen tab's icon is at the start of the composer.
    const tucked = rows === 'composer' && !editing;

    // Under the composer: what goes into it must not cover what is written on it.
    const barRole = rows === 'composer' ? 'read' : 'handled';
    this.renderDrop('tabs', layout.tabs, { role: barRole });
    layout.beads.forEach((bead, index) => this.renderDrop(`bead-${index}`, bead, { role: barRole }));
    this.renderMother(layout.composer, voice || disc ? '' : this.placeholder, {
      lead: tucked ? 50 + TAB_SLOT - 6 : 50,
      whole: voice ? '说完了' : disc ? '回去派活' : undefined,
      onTap: voice ? this.onHeard : disc ? this.onComposerDisc : undefined,
      icon: voice ? 'waveform' : disc ? 'sparkle' : undefined,
      role: disc ? 'handled' : 'read',
    });
    this.renderDrop('panel', layout.panel, {
      role: HANDLED_PANELS.has(panel) ? 'handled' : 'read',
      borderRadius: Math.min(PANEL_RADIUS, layout.panel.height / 2, layout.panel.width / 2),
      content: panel === 'none' || voice ? undefined : () => this.renderPanel(panel, layout.panel),
    });
    this.renderDrop('second', this.swollen(layout.second, voice ? -loudness : 0), {
      label: panel === 'changes' ? '收下' : undefined,
      onTap: panel === 'changes' ? this.next : undefined,
    });
    this.renderDrop('third', this.swollen(layout.third, voice ? loudness : 0));
    this.renderDrop('knob', panel === 'effort' && effortHeld ? effortKnob(layout.panel, effort) : insideOf(layout.composer));
    this.renderDrop('stop', layout.stop, {
      role: working ? 'handled' : 'read',
      content: working
        ? () => {
            <view width={14} height={14} borderRadius={3} backgroundColor={palette.ink} touchEnabled={false} />;
            <GlassPressable
              position="absolute"
              left={0}
              top={0}
              width={layout.stop.width}
              height={layout.stop.height}
              accessibilityLabel="停止"
              onTap={this.onStop}
            />;
          }
        : undefined,
    });
    if (!voice && !disc) {
      this.renderPlus(layout.composer, tucked ? TAB_SLOT - 6 : 0);
    }
    if (disc && step !== undefined && step.kind !== 'work') {
      <view
        key="waiting"
        position="absolute"
        left={layout.composer.left + layout.composer.width - 14}
        top={layout.composer.top - 2}
        width={14}
        height={14}
        borderRadius={7}
        backgroundColor={palette.mark}
        touchEnabled={false}
      />;
    }
    this.renderTabs(layout.face, tab);
  }

  private swollen(rect: Rect, by: number): Rect {
    const more = Math.abs(by);
    return { left: rect.left + by - more / 2, top: rect.top - more / 2, width: rect.width + more, height: rect.height + more };
  }

  private renderPlus(composer: Rect, after: number): void {
    const { palette } = this.viewModel;
    const open = this.state.tool !== 'none';
    <GlassPressable
      key="plus"
      position="absolute"
      left={composer.left + 4 + after}
      top={composer.top + 4}
      width={44}
      height={44}
      borderRadius={22}
      justifyContent="center"
      alignItems="center"
      accessibilityLabel={open ? '收起工具' : '工具'}
      onTap={this.onPlus}
    >
      <GlassIcon name={open ? 'chevronDown' : 'chevronUp'} size={22} color={palette.ink} />
    </GlassPressable>;
  }

  private renderPanel(panel: ConsolePanel, { width, height }: Rect): void {
    const { palette } = this.viewModel;
    const { access, effort, level } = this.state;
    const step = this.running;
    const shared = { width, height, palette };
    <PanelContent key={panel} width={width} height={height}>
      {panel === 'tools' ? <ToolRow {...shared} onTool={this.onTool} /> : undefined}
      {panel === 'access' ? <AccessSwitch {...shared} access={access} onAccess={chosen => this.put({ access: chosen })} /> : undefined}
      {panel === 'effort' ? <EffortSlider {...shared} value={effort} onValue={this.onEffort} /> : undefined}
      {panel === 'context' ? <ContextTank {...shared} level={level} onSqueeze={this.onSqueeze} /> : undefined}
      {panel === 'ask' && step?.kind === 'ask' ? <AskPanel {...shared} text={step.text} onAnswer={this.onAnswer} /> : undefined}
      {panel === 'danger' && step?.kind === 'ask' ? <DangerPanel {...shared} text={step.text} onAnswer={this.onAnswer} /> : undefined}
      {panel === 'changes' && step?.kind === 'changes' ? (
        <layout width="100%" height="100%" flexDirection="row" justifyContent="center" alignItems="center">
          <label value={`${step.files} 个文件  `} font={systemFont(15)} color={palette.ink} />
          <label value={`+${step.added}`} font={systemFont(14)} color={palette.mark} />
        </layout>
      ) : undefined}
    </PanelContent>;
  }

  /** The icons, apart from the glass under them, which is in pieces or in the composer at times. */
  private renderTabs({ rect, whole, shown: faceShown }: TabFace, chosen: number): void {
    const { palette, tabs } = this.viewModel;
    const step = rect.width / tabs.length;
    <view key="tab-face" position="absolute" {...rect} opacity={faceShown ? 1 : 0} touchEnabled={faceShown}>
      <view
        position="absolute"
        left={whole ? chosen * step + PATCH_INSET : 0}
        top={PATCH_INSET}
        width={whole ? step - PATCH_INSET * 2 : rect.width}
        height={rect.height - PATCH_INSET * 2}
        borderRadius={pillRadius(rect.height - PATCH_INSET * 2)}
        backgroundColor={palette.action}
        opacity={whole ? 1 : 0}
        touchEnabled={false}
      />
      {tabs.forEach((tab, index) => {
        const shown = whole || index === chosen;
        const color = index !== chosen ? palette.ink : whole ? palette.onAction : palette.mark;
        <GlassPressable
          key={tab.label}
          position="absolute"
          left={whole ? index * step : 0}
          top={0}
          width={whole ? step : rect.width}
          height={rect.height}
          borderRadius={pillRadius(rect.height)}
          justifyContent="center"
          alignItems="center"
          opacity={shown ? 1 : 0}
          touchEnabled={shown}
          accessibilityLabel={whole ? tab.label : '展开标签栏'}
          accessibilityStateSelected={index === chosen}
          onTap={() => this.onTabTap(index, whole)}
        >
          <GlassIcon name={tab.icon} size={21} color={color} />
          {whole ? <label value={tab.label} font={systemFont(10)} color={color} marginTop={2} /> : undefined}
        </GlassPressable>;
      })}
    </view>;
  }
}
