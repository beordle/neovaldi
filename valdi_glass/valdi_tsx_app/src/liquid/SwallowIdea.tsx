import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { CHAT_TABS, demoReply } from '../chat/ChatContent';
import { DockScrollLatch } from '../chat/DockForm';
import { bumpOn, insideOf, moved, Rect } from './LiquidGeometry';
import { LiquidIdea, LiquidIdeaState, LiquidIdeaViewModel } from './LiquidIdea';

/** How much has been swallowed: nothing, the tab bar, or everything but the button. */
type Depth = 0 | 1 | 2;

interface SwallowState extends LiquidIdeaState {
  depth: Depth;
  tab: number;
  /** Where along the composer the thought bulges, 0 to 1; undefined while nothing is thought. */
  thought?: number;
  unseen: number;
}

const BAR_HEIGHT = 56;
const BAR_GAP = 14;
/** Reading on for this long after the tab bar went, the composer goes too. */
const DEEP_READING = 420;
const AWAY = 80;

/** A: whatever is not needed is swallowed by the composer, and comes back out of it. */
export class SwallowIdea extends LiquidIdea<SwallowState> {
  state: SwallowState = { draft: '', editing: false, depth: 0, tab: 0, unseen: 0 };
  protected readonly sample = '帮我想一想';

  private readonly latch = new DockScrollLatch();
  private quietFrom = 0;
  private readonly thinking = new GlassTask(this);
  private readonly answer = new GlassTask(this);

  onViewModelUpdate(previous?: LiquidIdeaViewModel): void {
    const { offset, maxOffset } = this.viewModel;
    if (previous === undefined || previous.offset === offset) {
      return;
    }
    const quiet = this.latch.moved(offset, maxOffset) === 'merged';
    if (!quiet || this.state.depth === 0) {
      this.quietFrom = offset;
    }
    this.sink(!quiet || this.state.editing ? 0 : this.quietFrom - offset > DEEP_READING ? 2 : Math.max(1, this.state.depth) as Depth);
    if (this.state.unseen > 0 && maxOffset - offset < AWAY) {
      this.flow({ unseen: 0 });
    }
  }

  private sink(depth: Depth): void {
    if (depth !== this.state.depth) {
      this.flow({ depth }, depth === 0 ? GlassMotion.bouncy : GlassMotion.settle);
    }
  }

  private onOpen = (): void => {
    this.latch.settle(false);
    this.sink(0);
  };

  protected onSend(text: string): void {
    this.viewModel.say({ kind: 'sent', text });
    this.flow({ thought: 0.1 }, GlassMotion.bouncy);
    this.wander();
    this.answer.after(4200 * this.viewModel.slowness, () => {
      this.thinking.cancel();
      const away = this.viewModel.maxOffset - this.viewModel.offset > AWAY;
      this.flow({ thought: undefined, unseen: away ? this.state.unseen + 1 : 0 }, GlassMotion.bouncy);
      this.viewModel.say(demoReply());
    });
  }

  private wander(): void {
    this.thinking.after(620 * this.viewModel.slowness, () => {
      const { thought } = this.state;
      this.flow({ thought: thought !== undefined && thought > 0.5 ? 0.15 : 0.85 });
      this.wander();
    });
  }

  private onUnseen = (): void => {
    this.flow({ unseen: 0 }, GlassMotion.bouncy);
    this.viewModel.jumpToEnd();
  };

  onRender(): void {
    const { depth, tab, thought, unseen, editing } = this.state;
    const { palette } = this.viewModel;
    const rest = this.mother;
    const shown: Depth = editing ? 1 : depth;
    const end = rest.left + rest.width;
    const mother: Rect =
      shown === 0
        ? moved(rest, 0, -BAR_HEIGHT - BAR_GAP)
        : shown === 1
          ? rest
          : { ...rest, left: end - rest.height, width: rest.height };
    const bar: Rect =
      shown === 0
        ? { left: rest.left, top: rest.top + rest.height - BAR_HEIGHT, width: rest.width, height: BAR_HEIGHT }
        : { ...insideOf(mother, shown === 1 ? rest.left : undefined, 44) };
    this.renderMother(mother, shown === 0 ? '给 NeoValdi 发消息' : '消息', {
      lead: shown === 1 && !editing ? 56 : 18,
      open: shown !== 2,
      onTap: shown === 2 ? this.onOpen : undefined,
      icon: shown === 2 ? 'plus' : undefined,
    });
    this.renderBar(bar, shown, tab);
    this.renderDrop('thought', thought === undefined ? insideOf(mother) : bumpOn(mother, mother.left + mother.width * thought, 74, 18));
    this.renderDrop('unseen', unseen === 0 ? insideOf(mother, end) : bumpOn(mother, end - 40, 40, 30, 40), {
      label: unseen === 0 ? undefined : `${unseen}`,
      color: palette.mark,
      onTap: unseen === 0 ? undefined : this.onUnseen,
      accessibilityLabel: '看新回复',
    });
  }

  private renderBar(bar: Rect, shown: Depth, chosen: number): void {
    const { palette } = this.viewModel;
    const step = bar.width / CHAT_TABS.length;
    <LiquidGlass
      key="bar"
      {...GlassMaterials.chrome}
      mergeGroup={1}
      position="absolute"
      {...bar}
      borderRadius={pillRadius(bar.height)}
      glassTint={palette.theme.chromeTint}
      touchEnabled={shown !== 2}
    >
      {CHAT_TABS.forEach((tab, index) => {
        const visible = shown === 0 || (shown === 1 && index === chosen && !this.state.editing);
        <GlassPressable
          key={`tab-${index}`}
          position="absolute"
          left={shown === 0 ? index * step : 0}
          top={0}
          width={shown === 0 ? step : bar.width}
          height={bar.height}
          borderRadius={pillRadius(bar.height)}
          justifyContent="center"
          alignItems="center"
          opacity={visible ? 1 : 0}
          touchEnabled={visible}
          accessibilityLabel={tab.label}
          onTap={() => (shown === 0 ? this.flow({ tab: index }) : this.onOpen())}
        >
          <GlassIcon name={tab.icon} size={22} color={index === chosen ? palette.mark : palette.ink} />
        </GlassPressable>;
      })}
    </LiquidGlass>;
  }
}
