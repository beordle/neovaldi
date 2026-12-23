import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { GalleryOpticsSource } from '../theme/GalleryOptics';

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

/** Takes values put back into an exhibit from outside it. */
type ExhibitRestorer = (partial: object, motion: SpringAnimationOptions) => void;

/**
 * Keeps each exhibit's state while its page is not on screen. A page is unmounted when the
 * visitor switches tabs; an exhibit hands its state over on the way out and picks it up again
 * when the page comes back. It also knows which exhibits are on screen, so a change addressed
 * to an exhibit by name reaches whichever instance of it is alive.
 */
export class ExhibitMemory {
  private readonly remembered: { [key: string]: object | undefined } = {};
  private readonly onScreen: { [key: string]: ExhibitRestorer | undefined } = {};

  recall<State>(key: string): Partial<State> | undefined {
    return this.remembered[key] as Partial<State> | undefined;
  }

  remember(key: string, state: object): void {
    this.remembered[key] = state;
  }

  /** Names the exhibit on screen under `key`. Returns the function that takes it off again. */
  attach(key: string, restorer: ExhibitRestorer): () => void {
    this.onScreen[key] = restorer;
    return () => {
      if (this.onScreen[key] === restorer) {
        this.onScreen[key] = undefined;
      }
    };
  }

  /**
   * Puts `partial` back into the exhibit named `key`: into the instance on screen, animated by
   * `motion`, or into what is remembered for it while it is away.
   */
  restore(key: string, partial: object, motion: SpringAnimationOptions): void {
    const restorer = this.onScreen[key];
    if (restorer !== undefined) {
      restorer(partial, motion);
    } else {
      this.remembered[key] = { ...this.remembered[key], ...partial };
    }
  }
}

export interface ExhibitViewModel {
  memory: ExhibitMemory;
}

/**
 * Base for an exhibit that owns its state. A finger move calls plain `setState`, which re-renders
 * this exhibit alone; a release or a tap goes through `animateSpring`. Its colours come from the
 * theme around it and its glass from the page's optics, both resolved while rendering.
 */
export abstract class Exhibit<ViewModel extends ExhibitViewModel, State extends object> extends StatefulComponent<
  ViewModel,
  State
> {
  abstract state: State;

  protected readonly themeSource = new GlassThemeSource(this);
  protected readonly opticsSource = new GalleryOpticsSource(this);

  private detachFromMemory?: () => void;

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
    this.detachFromMemory = this.viewModel.memory.attach(this.memoryKey(), (partial, motion) =>
      this.animateSpring(partial as Partial<State>, motion),
    );
  }

  onDestroy(): void {
    this.detachFromMemory?.();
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
   * outlive this instance: the values go through the memory, which hands them to the instance
   * of this exhibit now on screen, or keeps them for the next one.
   */
  protected restoreState(partial: Partial<State>, motion: SpringAnimationOptions = GlassMotion.dismiss): void {
    this.viewModel.memory.restore(this.memoryKey(), partial, motion);
  }
}
