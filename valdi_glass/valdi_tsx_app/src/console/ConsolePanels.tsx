import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { ChatPalette } from '../chat/ChatPalette';
import { Access } from './AgentRun';
import { EFFORT_INSET } from './ConsoleLayout';

/** What is written on a panel comes up once the glass is on its way out of the composer. */
export class PanelContent extends StatefulComponent<{ width: number; height: number }, { shown: boolean }> {
  state = { shown: false };
  private readonly arrival = new GlassTask(this);

  onCreate(): void {
    this.arrival.after(110, () => this.animate(GlassMotion.settle, () => this.setState({ shown: true })));
  }

  onRender(): void {
    const { width, height } = this.viewModel;
    <view position="absolute" left={0} top={0} width={width} height={height} opacity={this.state.shown ? 1 : 0}>
      <slot />
    </view>;
  }
}

export interface PanelViewModel {
  width: number;
  height: number;
  palette: ChatPalette;
}

export type ConsoleTool = 'access' | 'effort' | 'context' | 'voice';

const TOOLS: readonly { tool: ConsoleTool; icon: GlassIconName; label: string }[] = [
  { tool: 'access', icon: 'shield', label: '权限' },
  { tool: 'effort', icon: 'bolt', label: '力度' },
  { tool: 'context', icon: 'layers', label: '记忆' },
  { tool: 'voice', icon: 'mic', label: '语音' },
];

export class ToolRow extends Component<PanelViewModel & { onTool: (tool: ConsoleTool) => void }> {
  onRender(): void {
    const { width, height, palette, onTool } = this.viewModel;
    const step = (width - 12) / TOOLS.length;
    TOOLS.forEach(({ tool, icon, label }, index) => {
      <GlassPressable
        key={tool}
        position="absolute"
        left={6 + index * step}
        top={0}
        width={step}
        height={height}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={label}
        onTap={() => onTool(tool)}
      >
        <GlassIcon name={icon} size={20} color={palette.ink} />
        <label value={label} font={systemFont(11)} color={palette.dimInk} marginTop={3} />
      </GlassPressable>;
    });
  }
}

const ACCESS: readonly { access: Access; label: string }[] = [
  { access: 'read', label: '只读' },
  { access: 'ask', label: '先问我' },
  { access: 'free', label: '放手' },
];
const ACCESS_INSET = 7;
/** How long the patch spans both places before it lets go of the first. */
const STRETCH_MS = 130;

/** Three degrees of trust. The patch reaches the new one before it leaves the old. */
export class AccessSwitch extends StatefulComponent<
  PanelViewModel & { access: Access; onAccess: (access: Access) => void },
  { from: number; to: number }
> {
  state = { from: this.indexOf(this.viewModel.access), to: this.indexOf(this.viewModel.access) };
  private readonly release = new GlassTask(this);

  private indexOf(access: Access): number {
    return ACCESS.findIndex(option => option.access === access);
  }

  private choose(index: number): void {
    if (index === this.state.to) {
      return;
    }
    this.animate(GlassMotion.select, () => this.setState({ from: this.state.to, to: index }));
    this.release.after(STRETCH_MS, () => {
      this.animate(GlassMotion.bouncy, () => this.setState({ from: index }));
      this.viewModel.onAccess(ACCESS[index].access);
    });
  }

  onRender(): void {
    const { width, height, palette } = this.viewModel;
    const { from, to } = this.state;
    const step = (width - ACCESS_INSET * 2) / ACCESS.length;
    const first = Math.min(from, to);
    const patch = height - ACCESS_INSET * 2;
    <view
      position="absolute"
      left={ACCESS_INSET + first * step}
      top={ACCESS_INSET}
      width={step * (Math.abs(to - from) + 1)}
      height={patch}
      borderRadius={pillRadius(patch)}
      backgroundColor={to === 2 ? palette.care : palette.action}
      touchEnabled={false}
    />;
    ACCESS.forEach(({ label }, index) => {
      <GlassPressable
        key={label}
        position="absolute"
        left={ACCESS_INSET + index * step}
        top={0}
        width={step}
        height={height}
        justifyContent="center"
        alignItems="center"
        accessibilityCategory="radio"
        accessibilityLabel={label}
        accessibilityStateSelected={index === to}
        onTap={() => this.choose(index)}
      >
        <label value={label} font={systemBoldFont(14)} color={index !== to ? palette.ink : to === 2 ? palette.onCare : palette.onAction} />
      </GlassPressable>;
    });
  }
}

/** How hard to think, from quick to deep. The glass swells under the finger, which is the owner's to draw. */
export class EffortSlider extends Component<
  PanelViewModel & { value: number; onValue: (value: number, held: boolean) => void }
> {
  private readonly drag = new DragGesture(this, {
    begins: 'touch',
    onBegin: sample => this.viewModel.onValue(this.valueAt(sample.x), true),
    onMove: sample => this.viewModel.onValue(this.valueAt(sample.x), true),
    onEnd: release => this.viewModel.onValue(this.valueAt(release.x), false),
  });

  private get travel(): number {
    return this.viewModel.width - EFFORT_INSET * 2;
  }

  private valueAt(x: number): number {
    return clamp((x - EFFORT_INSET) / this.travel, 0, 1);
  }

  onRender(): void {
    const { width, height, palette, value } = this.viewModel;
    const middle = height / 2;
    const word = (text: string, left: number): void => {
      <label key={text} position="absolute" left={left} top={middle - 10} value={text} font={systemFont(15)} color={palette.ink} />;
    };
    word('快', 16);
    word('深', width - 32);
    <view
      position="absolute"
      left={EFFORT_INSET}
      top={middle - 3}
      width={this.travel}
      height={6}
      borderRadius={3}
      backgroundColor={palette.chosen}
    />;
    <view
      position="absolute"
      left={EFFORT_INSET}
      top={middle - 3}
      width={this.travel * value}
      height={6}
      borderRadius={3}
      backgroundColor={palette.action}
    />;
    <view
      position="absolute"
      left={EFFORT_INSET + this.travel * value - 15}
      top={middle - 15}
      width={30}
      height={30}
      borderRadius={15}
      backgroundColor={palette.action}
    />;
    <view
      position="absolute"
      left={0}
      top={0}
      width={width}
      height={height}
      accessibilityLabel={`力度 ${Math.round(value * 100)}%`}
      {...this.drag.handlers}
    />;
  }
}

const TANK_INSET = 6;

/** How full the agent's memory of the talk is. Pressing it squeezes the old part together. */
export class ContextTank extends Component<PanelViewModel & { level: number; onSqueeze: () => void }> {
  onRender(): void {
    const { width, height, palette, level, onSqueeze } = this.viewModel;
    const inner = width - TANK_INSET * 2;
    const depth = height - TANK_INSET * 2;
    const water = Math.max(inner * 0.5, depth * level);
    <GlassPressable
      position="absolute"
      left={0}
      top={0}
      width={width}
      height={height}
      accessibilityLabel={`记忆 ${Math.round(level * 100)}%，点按收紧`}
      onTap={onSqueeze}
    >
      <view
        position="absolute"
        left={TANK_INSET}
        top={TANK_INSET + depth - water}
        width={inner}
        height={water}
        borderRadius={pillRadius(Math.min(inner, water))}
        backgroundColor={palette.action}
        opacity={0.35 + level * 0.5}
      />
      <layout position="absolute" left={0} top={14} width={width} alignItems="center">
        <label value={`${Math.round(level * 100)}%`} font={systemBoldFont(13)} color={palette.ink} />
      </layout>
      <layout position="absolute" left={0} top={height - 40} width={width} alignItems="center">
        <label value="收紧" font={systemFont(12)} color={palette.ink} />
      </layout>
    </GlassPressable>;
  }
}

const BUTTON_HEIGHT = 40;

export class AskPanel extends Component<PanelViewModel & { text: string; onAnswer: (allowed: boolean) => void }> {
  onRender(): void {
    const { width, palette, text, onAnswer } = this.viewModel;
    const each = (width - 16 * 2 - 10) / 2;
    const button = (label: string, left: number, fill: string, ink: string, allowed: boolean): void => {
      <GlassPressable
        key={label}
        position="absolute"
        left={left}
        top={48}
        width={each}
        height={BUTTON_HEIGHT}
        borderRadius={pillRadius(BUTTON_HEIGHT)}
        backgroundColor={fill}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={label}
        onTap={() => onAnswer(allowed)}
      >
        <label value={label} font={systemBoldFont(15)} color={ink} />
      </GlassPressable>;
    };
    <label position="absolute" left={20} top={16} value={text} font={systemBoldFont(16)} color={palette.ink} />;
    button('拒绝', 16, palette.chosen, palette.ink, false);
    button('允许', 16 + each + 10, palette.action, palette.onAction, true);
  }
}

/** Something that cannot be undone is allowed by dragging the whole way, never by a tap. */
export class DangerPanel extends StatefulComponent<
  PanelViewModel & { text: string; onAnswer: (allowed: boolean) => void },
  { travel: number }
> {
  state = { travel: 0 };
  private readonly drag = new DragGesture(this, {
    // From where the finger landed: a drag that begins on a move leaves out what a quick one went before it.
    begins: 'touch',
    axis: 'horizontal',
    onMove: sample => this.setState({ travel: clamp(sample.deltaX, 0, this.reach) }),
    // Where the finger was lifted, which a quick one reaches before any move tells of it.
    onEnd: release => {
      if (release.deltaX >= this.reach - 2) {
        this.viewModel.onAnswer(true);
      } else {
        this.setState({ travel: 0 });
      }
    },
  });

  private get reach(): number {
    return this.viewModel.width - 32 - BUTTON_HEIGHT;
  }

  onRender(): void {
    const { width, palette, text, onAnswer } = this.viewModel;
    const { travel } = this.state;
    <label position="absolute" left={20} top={16} value={text} font={systemBoldFont(16)} color={palette.ink} />;
    <GlassPressable
      position="absolute"
      right={12}
      top={6}
      width={52}
      height={40}
      justifyContent="center"
      alignItems="center"
      accessibilityLabel="不删"
      onTap={() => onAnswer(false)}
    >
      <label value="不删" font={systemFont(14)} color={palette.dimInk} />
    </GlassPressable>;
    <view
      position="absolute"
      left={16}
      top={48}
      width={width - 32}
      height={BUTTON_HEIGHT}
      borderRadius={pillRadius(BUTTON_HEIGHT)}
      backgroundColor={palette.chosen}
      justifyContent="center"
      alignItems="center"
      accessibilityLabel="删除滑块，拖到底才删除"
      {...this.drag.handlers}
    >
      <label value="拖到底才删除" font={systemFont(14)} color={palette.dimInk} />
      <view
        position="absolute"
        left={0}
        top={0}
        width={BUTTON_HEIGHT + travel}
        height={BUTTON_HEIGHT}
        borderRadius={pillRadius(BUTTON_HEIGHT)}
        backgroundColor={palette.danger}
        touchEnabled={false}
      />
      <layout position="absolute" left={travel + 10} top={10}>
        <GlassIcon name="chevronRight" size={20} color={palette.onDanger} />
      </layout>
    </view>;
  }
}
