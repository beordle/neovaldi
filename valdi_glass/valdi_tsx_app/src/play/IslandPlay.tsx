import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { MARGIN, Rect } from '../liquid/LiquidGeometry';
import { LiquidPlay } from './LiquidPlay';
import { hiddenIn, islandLayout } from './PlayGeometry';

interface Going {
  id: string;
  icon: GlassIconName;
  name: string;
  detail: string;
}

interface IslandState {
  /** What is going on. The first has the island. */
  going: readonly string[];
  open: boolean;
  done: Readonly<Record<string, number>>;
}

const THINGS: readonly Going[] = [
  { id: 'agent', icon: 'sparkle', name: '写周报', detail: '正在找上周的数据' },
  { id: 'music', icon: 'music', name: '海边的雨', detail: '还有两分钟' },
  { id: 'timer', icon: 'record', name: '煮面', detail: '好了叫你' },
];
const TICK_MS = 700;

/** One piece of glass at the top for everything that goes on. Each thing more parts a drop from it. */
export class IslandPlay extends LiquidPlay<IslandState> {
  state: IslandState = { going: ['agent'], open: false, done: { agent: 0.2, music: 0.4, timer: 0.1 } };

  private readonly clock = new GlassTask(this);

  onCreate(): void {
    this.tick();
  }

  private tick(): void {
    this.clock.after(TICK_MS, () => {
      const done = { ...this.state.done };
      this.state.going.forEach(id => (done[id] = done[id] >= 1 ? 0 : Math.min(1, done[id] + 0.02)));
      this.flow({ done });
      this.tick();
    });
  }

  /** Starts a thing, which takes the island, or ends it. */
  private toggle(id: string): void {
    const { going } = this.state;
    const next = going.includes(id) ? going.filter(other => other !== id) : [id, ...going];
    this.flow({ going: next, open: this.state.open && next.length > 0 }, GlassMotion.bouncy);
  }

  private bringForward(id: string): void {
    this.flow({ going: [id, ...this.state.going.filter(other => other !== id)] }, GlassMotion.bouncy);
  }

  private onIsland = (): void => {
    if (this.state.going.length > 0) {
      // As wide as the screen: a bounce would carry it out of the sides.
      this.flow({ open: !this.state.open });
    }
  };

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const width = stage.width - MARGIN * 2;
    this.renderCard('one', { left: MARGIN, top: stage.top + 216, width, height: 112 }, '几件事，一座岛', '下面点一件，岛上就分出一滴。点那一滴，它和岛换位置；点岛，它长大，把细节给你看。');
    this.renderCard('two', { left: MARGIN, top: stage.top + 340, width, height: 76 }, '做完就流回去', '再点一下结束它，那一滴会被岛收回去。');
  }

  protected renderGlass(): void {
    const { stage, palette } = this.viewModel;
    const { going, open } = this.state;
    const { island, drops } = islandLayout(stage.width, stage.top + 16, Math.max(0, going.length - 1), open);
    const first = THINGS.find(({ id }) => id === going[0]);
    // Every thing keeps its drop: beside the island, or inside it.
    THINGS.forEach(({ id, icon, name }) => {
      const place = going.indexOf(id) - 1;
      const out = place >= 0;
      this.renderDrop(`thing-${id}`, out ? drops[place] : hiddenIn(island), {
        accessibilityLabel: `换到${name}`,
        onTap: out ? () => this.bringForward(id) : undefined,
        content: out ? () => <GlassIcon name={icon} size={20} color={palette.ink} /> : undefined,
      });
    });
    this.renderDrop('island', island, {
      borderRadius: open ? 34 : island.height / 2,
      onTap: this.onIsland,
      accessibilityLabel: '岛',
      content: () => this.renderIsland(first, island),
    });
    this.renderButtons();
  }

  private renderIsland(thing: Going | undefined, { width, height }: Rect): void {
    const { palette } = this.viewModel;
    const { open, done } = this.state;
    if (thing === undefined) {
      <label key="idle" value="闲着" font={systemFont(14)} color={palette.dimInk} />;
      return;
    }
    const part = done[thing.id];
    <view key={thing.id} position="absolute" left={0} top={0} width={width} height={height} touchEnabled={false}>
      <layout position="absolute" left={16} right={16} top={open ? 18 : 0} height={44} flexDirection="row" alignItems="center">
        <GlassIcon name={thing.icon} size={open ? 28 : 20} color={palette.mark} />
        <label value={thing.name} font={systemBoldFont(open ? 19 : 15)} color={palette.ink} marginLeft={10} flexGrow={1} />
        <label value={`${Math.round(part * 100)}%`} font={systemFont(14)} color={palette.dimInk} />
      </layout>
      <view position="absolute" left={18} top={66} width={Math.max(0, width - 36)} height={48} opacity={open ? 1 : 0}>
        <label value={thing.detail} font={systemFont(14)} color={palette.dimInk} />
        <view marginTop={12} height={6} borderRadius={3} width="100%" backgroundColor={palette.chosen}>
          <view height={6} borderRadius={3} width={Math.max(6, (width - 36) * part)} backgroundColor={palette.action} />
        </view>
      </view>
    </view>;
  }

  private renderButtons(): void {
    const { stage, palette } = this.viewModel;
    const width = (stage.width - MARGIN * 2 - 20) / 3;
    THINGS.forEach(({ id, icon, name }, i) => {
      const on = this.state.going.includes(id);
      <GlassPressable
        key={`button-${id}`}
        position="absolute"
        left={MARGIN + i * (width + 10)}
        top={stage.height - Math.max(24, stage.bottomInset) - 56}
        width={width}
        height={52}
        borderRadius={26}
        backgroundColor={on ? palette.action : palette.ground}
        flexDirection="row"
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={`${on ? '结束' : '开始'}${name}`}
        onTap={() => this.toggle(id)}
      >
        <GlassIcon name={icon} size={18} color={on ? palette.onAction : palette.ink} />
        <label value={name} font={systemFont(14)} color={on ? palette.onAction : palette.ink} marginLeft={6} />
      </GlassPressable>;
    });
  }
}
