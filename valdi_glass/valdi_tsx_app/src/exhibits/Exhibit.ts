import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ThemeTokens } from '../theme/tokens';

/** The fields of a touch or drag event the exhibits read. */
export interface TouchPointEvent {
  x: number;
  y: number;
  state?: number;
  deltaX?: number;
  deltaY?: number;
  velocityX?: number;
  velocityY?: number;
}

/** `TouchPointEvent.state` of the event that ends a drag. */
export const DRAG_ENDED = 2;

/**
 * Keeps each exhibit's state while its page is not on screen. A page is unmounted when the
 * visitor switches tabs; an exhibit hands its state over on the way out and picks it up again
 * when the page comes back.
 */
export class ExhibitMemory {
  private readonly remembered: { [key: string]: object | undefined } = {};

  recall<State>(key: string): Partial<State> | undefined {
    return this.remembered[key] as Partial<State> | undefined;
  }

  remember(key: string, state: object): void {
    this.remembered[key] = state;
  }

  /** Merges `partial` into what is remembered for `key`, for a change that arrives while the exhibit is away. */
  amend(key: string, partial: object): void {
    this.remembered[key] = { ...this.remembered[key], ...partial };
  }
}

export interface ExhibitViewModel {
  t: ThemeTokens;
  memory: ExhibitMemory;
}

/**
 * Base for an exhibit that owns its state. A finger move calls plain `setState`, which re-renders
 * this exhibit alone; a release or a tap goes through `animateSpring`.
 */
export abstract class Exhibit<ViewModel extends ExhibitViewModel, State extends object> extends StatefulComponent<
  ViewModel,
  State
> {
  abstract state: State;

  /** The name this exhibit's state is remembered under; unique among the exhibits on screen together. */
  protected abstract memoryKey(): string;

  /**
   * The state to remember when the exhibit leaves the screen. Override to drop what only makes
   * sense while a finger is down or a timer is running.
   */
  protected restingState(): Partial<State> {
    return this.state;
  }

  onCreate(): void {
    const remembered = this.viewModel.memory.recall<State>(this.memoryKey());
    if (remembered) {
      this.state = { ...this.state, ...remembered };
    }
  }

  onDestroy(): void {
    this.viewModel.memory.remember(this.memoryKey(), { ...this.state, ...this.restingState() });
  }

  /** Applies a state change as a spring animation. `motion` is one of the `GlassMotion` tokens. */
  protected animateSpring(partial: Partial<State>, motion: SpringAnimationOptions = GlassMotion.settle): void {
    this.animate(motion, () => {
      this.setState(partial);
    });
  }

  /**
   * Puts earlier values back from outside a gesture, such as from the undo toast, which can
   * outlive the page: if the exhibit has left the screen the values go to its memory instead.
   */
  protected restoreState(partial: Partial<State>, motion: SpringAnimationOptions = GlassMotion.dismiss): void {
    if (this.isDestroyed()) {
      this.viewModel.memory.amend(this.memoryKey(), partial);
    } else {
      this.animateSpring(partial, motion);
    }
  }
}
