import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DragHandlers } from 'glass_kit/src/GlassDrag';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { systemFont } from 'valdi_core/src/SystemFont';
import { EditTextEvent, TextFieldInteractive } from 'valdi_tsx/src/NativeTemplateElements';
import { ChatEntry } from '../chat/ChatContent';
import { PassagePulls } from '../chat/ChatPassage';
import { ChatPalette } from '../chat/ChatPalette';
import { Passage } from '../chat/ReadingMap';
import { LiquidStage, motherRect, Rect } from './LiquidGeometry';
import { DropRole, LiquidSurfaces } from './LiquidSurface';

/** What an idea is given: the page it floats over, and what it can do to it. */
export interface LiquidIdeaViewModel {
  stage: LiquidStage;
  palette: ChatPalette;
  /** What the drops are made of. */
  surfaces: LiquidSurfaces;
  /** Animations run this many times as slow. */
  slowness: number;
  /** How far the page is scrolled, and how far it can be. */
  offset: number;
  maxOffset: number;
  /** The passages of the page, from the top of the conversation. */
  passages: readonly Passage[];
  /** The passage under the eye. */
  read?: Passage;
  say: (entry: ChatEntry) => void;
  jumpToEnd: () => void;
  /** Takes what is pulled out of the page, for as long as the idea is shown. */
  takePulls: (pulls: PassagePulls | undefined) => void;
}

export interface LiquidIdeaState {
  draft: string;
  editing: boolean;
}

/** One drop: a glass that fuses with every other drop that comes near. */
export interface DropOptions {
  label?: string;
  color?: string;
  fontSize?: number;
  /** What it is for, which its surface goes by. A drop hidden in the mother is `read`, as she is. */
  role?: DropRole;
  /**
   * Tapped or dragged; a drop with neither lets the touch through. Giving or taking one away ends
   * the touch that is on the drop, so a drop that changes while it is dragged keeps both.
   */
  onTap?: () => void;
  handlers?: DragHandlers;
  accessibilityLabel?: string;
  /** Drawn on the drop in place of a label. */
  content?: () => void;
  /** Half the shorter side unless given. */
  borderRadius?: number;
}

/** The drops are one merge group, so any two of them fuse. */
const DROPS = 1;
const ACTION_SIZE = 36;

/** `spring` run `slowness` times as slow along the same path. */
function slowed(spring: SpringAnimationOptions, slowness: number): SpringAnimationOptions {
  return { ...spring, stiffness: spring.stiffness / (slowness * slowness), damping: spring.damping / slowness };
}

/**
 * An idea of what the fusing of glass can say in a chat with an agent. All of them have one
 * composer, the mother, at the bottom of the page; they differ in what comes out of it and
 * what goes back in.
 *
 * A drop is hidden by putting it inside the mother, never by fading: glass has no part-way
 * transparency, and a drop inside another adds nothing to the outline.
 */
export abstract class LiquidIdea<
  State extends LiquidIdeaState,
  ViewModel extends LiquidIdeaViewModel = LiquidIdeaViewModel,
> extends StatefulComponent<ViewModel, State> {
  abstract state: State;

  private readonly input = new ElementRef<TextFieldInteractive>();

  protected get mother(): Rect {
    return motherRect(this.viewModel.stage);
  }

  /** Changes the state so that the drops flow to where it puts them. */
  protected flow(change: Partial<State>, spring: SpringAnimationOptions = GlassMotion.settle): void {
    const { slowness } = this.viewModel;
    animateChange(this, slowness === 1 ? spring : slowed(spring, slowness), () => this.setState(change as State));
  }

  /** Changes the state at once, as following a finger wants. */
  protected put(change: Partial<State>): void {
    this.setState(change as State);
  }

  /** Runs `steps` one after another, each its milliseconds after the one before. */
  protected play(task: GlassTask, steps: readonly (readonly [number, () => void])[]): void {
    const [first, ...rest] = steps;
    if (first !== undefined) {
      task.after(first[0] * this.viewModel.slowness, () => {
        // The rest is waited for first, so that the step may call the whole thing off.
        this.play(task, rest);
        first[1]();
      });
    }
  }

  /** What is sent with the button while nothing is written, so an idea can be tried with a tap. */
  protected abstract readonly sample: string;
  protected abstract onSend(text: string): void;

  private onDraftChange = (event: EditTextEvent): void => this.setState({ draft: event.text } as State);
  private onEditBegin = (): void => this.flow({ editing: true } as Partial<State>);
  private onEditEnd = (): void => this.flow({ editing: false } as Partial<State>);

  protected send = (): void => {
    const text = this.state.draft.trim() || this.sample;
    // The keyboard goes, as it would cover what happens next.
    this.input.setAttribute('focused', false);
    this.setState({ draft: '', editing: false } as State);
    this.onSend(text);
  };

  protected focus = (): void => this.input.setAttribute('focused', true);

  /**
   * The composer. `lead` is room kept before its text; `open` false leaves its round button alone.
   * Given `whole`, the composer is one button of that name, with no text and no round button.
   */
  protected renderMother(rect: Rect, placeholder: string, { lead = 18, whole, open = whole === undefined, onTap = this.send, icon, role = 'read' }: {
    lead?: number;
    whole?: string;
    open?: boolean;
    onTap?: () => void;
    icon?: GlassIconName;
    role?: DropRole;
  } = {}): void {
    const { palette, surfaces } = this.viewModel;
    const written = this.state.draft.trim().length > 0;
    const action = whole === undefined ? { width: ACTION_SIZE, height: ACTION_SIZE } : rect;
    <LiquidGlass
      key="mother"
      {...surfaces[role]}
      mergeGroup={DROPS}
      position="absolute"
      {...rect}
      borderRadius={pillRadius(rect.height)}
    >
      <textfield
        ref={this.input}
        position="absolute"
        left={lead}
        top={rect.height - 52}
        width={Math.max(0, rect.width - lead - ACTION_SIZE - 16)}
        height={52}
        opacity={open ? 1 : 0}
        touchEnabled={open}
        value={this.state.draft}
        placeholder={placeholder}
        placeholderColor={palette.dimInk}
        tintColor={palette.theme.accent}
        color={palette.ink}
        font={systemFont(17)}
        accessibilityLabel="要说的话"
        onChange={this.onDraftChange}
        onEditBegin={this.onEditBegin}
        onEditEnd={this.onEditEnd}
        onReturn={this.send}
      />
      <GlassPressable
        key={whole === undefined ? 'action' : 'whole'}
        position="absolute"
        right={whole === undefined ? 8 : 0}
        bottom={whole === undefined ? 8 : 0}
        width={action.width}
        height={action.height}
        borderRadius={pillRadius(Math.min(action.width, action.height))}
        {...touchArea(action.width, action.height)}
        backgroundColor={whole === undefined ? palette.action : undefined}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={whole ?? (!open ? '展开' : written ? '发送' : '试一下')}
        onTap={onTap}
      >
        <GlassIcon name={icon ?? (written ? 'arrowUp' : 'play')} size={whole === undefined ? 20 : 24} color={whole === undefined ? palette.onAction : palette.ink} />
      </GlassPressable>
    </LiquidGlass>;
  }

  protected renderDrop(key: string, rect: Rect, options: DropOptions = {}): void {
    const { palette, surfaces } = this.viewModel;
    const { role = 'read', label, color, fontSize = 15, onTap, handlers, accessibilityLabel, content } = options;
    const active = onTap !== undefined || handlers !== undefined || content !== undefined;
    <LiquidGlass
      key={key}
      {...surfaces[role]}
      mergeGroup={DROPS}
      position="absolute"
      {...rect}
      borderRadius={options.borderRadius ?? pillRadius(Math.min(rect.height, rect.width))}
      justifyContent="center"
      alignItems="center"
      touchEnabled={active}
      onTap={onTap}
      accessibilityLabel={active && content === undefined ? accessibilityLabel ?? label : undefined}
      {...handlers}
    >
      {label !== undefined && label.length > 0 ? (
        <label value={label} font={systemFont(fontSize)} color={color ?? palette.ink} />
      ) : undefined}
      {content?.()}
    </LiquidGlass>;
  }
}
