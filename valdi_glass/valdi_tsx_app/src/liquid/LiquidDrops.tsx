import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { DragHandlers } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemFont } from 'valdi_core/src/SystemFont';
import { ChatPalette } from '../chat/ChatPalette';
import { LiquidStage, Rect } from './LiquidGeometry';
import { DropRole, LiquidSurfaces } from './LiquidSurface';

export interface LiquidDropsViewModel {
  stage: LiquidStage;
  palette: ChatPalette;
  /** What the drops are made of. */
  surfaces: LiquidSurfaces;
  /** Animations run this many times as slow. */
  slowness: number;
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
  /** The drops it fuses with, if not with all the others. */
  group?: number;
  /** Half the shorter side unless given. */
  borderRadius?: number;
}

/** The drops are one merge group, so any two of them fuse. */
export const DROPS = 1;

/** `spring` run `slowness` times as slow along the same path. */
function slowed(spring: SpringAnimationOptions, slowness: number): SpringAnimationOptions {
  return { ...spring, stiffness: spring.stiffness / (slowness * slowness), damping: spring.damping / slowness };
}

/**
 * Glass that flows: drops that move by springs, fuse where they meet and part where they are pulled.
 *
 * A drop is hidden by putting it inside another, never by fading: glass has no part-way
 * transparency, and a drop inside another adds nothing to the outline.
 */
export abstract class LiquidDrops<State extends object, ViewModel extends LiquidDropsViewModel = LiquidDropsViewModel> extends StatefulComponent<
  ViewModel,
  State
> {
  abstract state: State;

  /**
   * Changes the state so that the drops flow to where it puts them. The change waits for a render
   * that is due, so `state` may still be the old one when this returns: what goes on from the new
   * state is told it, and does not read it back.
   */
  protected flow(change: Partial<State>, spring: SpringAnimationOptions = GlassMotion.settle): void {
    animateChange(this, this.paced(spring), () => this.setState(change as State));
  }

  /** `spring` at the pace of the page. */
  protected paced(spring: SpringAnimationOptions): SpringAnimationOptions {
    const { slowness } = this.viewModel;
    return slowness === 1 ? spring : slowed(spring, slowness);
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

  protected renderDrop(key: string, rect: Rect, options: DropOptions = {}): void {
    const { palette, surfaces } = this.viewModel;
    const { role = 'read', label, color, fontSize = 15, onTap, handlers, accessibilityLabel, content } = options;
    const active = onTap !== undefined || handlers !== undefined || content !== undefined;
    <LiquidGlass
      key={key}
      {...surfaces[role]}
      mergeGroup={options.group ?? DROPS}
      position="absolute"
      {...rect}
      borderRadius={options.borderRadius ?? pillRadius(Math.min(rect.height, rect.width))}
      justifyContent="center"
      alignItems="center"
      touchEnabled={active}
      onTap={onTap}
      accessibilityLabel={active ? accessibilityLabel ?? (content === undefined ? label : undefined) : undefined}
      {...handlers}
    >
      {label !== undefined && label.length > 0 ? (
        <label value={label} font={systemFont(fontSize)} color={color ?? palette.ink} />
      ) : undefined}
      {content?.()}
    </LiquidGlass>;
  }
}
