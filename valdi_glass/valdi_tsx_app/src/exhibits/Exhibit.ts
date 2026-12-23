import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { GalleryOpticsSource } from '../theme/GalleryOptics';

/** Takes values put back into an exhibit from outside it. */
type ExhibitRestorer = (partial: object, motion: SpringAnimationOptions) => void;

/**
 * Keeps each exhibit's state while the exhibit is not alive. A tab's page stays alive while
 * another tab shows, but an exhibit is unmounted when its page swaps it for another or the layout
 * changes between phone and desktop; it hands its state over on the way out and picks it up again
 * when it comes back. It also knows which exhibits are alive, so a change addressed to an exhibit
 * by name reaches whichever instance of it there is.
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
 * Base for an exhibit that owns its state. A drag goes through a `DragGesture`: a finger move
 * calls plain `setState`, which re-renders this exhibit alone, and the release is animated by
 * the gesture. A tap goes through `animateSpring`. Its colours come from the
 * theme around it and its glass from the page's optics, both resolved while rendering.
 */
export abstract class Exhibit<ViewModel extends ExhibitViewModel, State extends object> extends StatefulComponent<
  ViewModel,
  State
> {
  abstract state: State;

  protected readonly themeSource = new GlassThemeSource(this);
  protected readonly opticsSource = new GalleryOpticsSource(this);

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
    // Taken off the memory again when the exhibit is destroyed.
    this.registerDisposable(
      this.viewModel.memory.attach(this.memoryKey(), (partial, motion) =>
        this.animateSpring(partial as Partial<State>, motion),
      ),
    );
  }

  /** Hands the state over. What the exhibit started ends by itself: timers are `GlassTask`s, subscriptions are registered. */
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
   * outlive this instance: the values go through the memory, which hands them to the instance
   * of this exhibit now on screen, or keeps them for the next one.
   */
  protected restoreState(partial: Partial<State>, motion: SpringAnimationOptions = GlassMotion.dismiss): void {
    this.viewModel.memory.restore(this.memoryKey(), partial, motion);
  }
}
