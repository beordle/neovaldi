import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { GlassIcon } from './GlassIcon';
import { GlassTask } from './GlassLifetime';
import { GlassTheme } from './GlassTheme';

/** How long one turn takes, in seconds. */
const TURN_SECONDS = 0.9;
/** How many turns one animation runs. The next takes over from it, so the seam comes this seldom. */
const TURNS_PER_RUN = 12;
const FULL_TURN = Math.PI * 2;

export interface GlassSpinnerViewModel {
  /** The side of the square the ring is drawn in. Defaults to 20. */
  size?: number;
  /** Defaults to the primary text colour of the surrounding theme. */
  color?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  marginLeft?: number;
  marginRight?: number;
}

interface GlassSpinnerState {
  turns: number;
}

/**
 * An open ring that turns for as long as it is shown: work of unknown length is under way. Work
 * whose progress is known shows a `GlassGauge`. It keeps the screen drawing, so render it only
 * while the work runs, and say what is being waited for in a label beside it: a screen reader
 * gets nothing from the ring.
 */
export class GlassSpinner extends StatefulComponent<GlassSpinnerViewModel, GlassSpinnerState> {
  state: GlassSpinnerState = { turns: 0 };

  private readonly running = new GlassTask(this);

  private turning = false;

  onCreate(): void {
    this.start();
  }

  private start(): void {
    this.turning = true;
    // The ring has to be on screen before there is anything to turn.
    this.running.after(0, this.run);
  }

  // Out of sight the ring is taken down, and its turn with it; back in sight it starts another.
  private onVisibilityChanged = (visible: boolean): void => {
    if (visible === this.turning || this.isDestroyed()) {
      return;
    }
    if (visible) {
      this.start();
    } else {
      this.turning = false;
      this.running.cancel();
    }
  };

  // Timed rather than chained to the animation's end: one that is skipped, as an element out of
  // view has its animations skipped, ends at once and would start the next without a pause.
  private run = (): void => {
    this.animate({ duration: TURN_SECONDS * TURNS_PER_RUN, curve: AnimationCurve.Linear, beginFromCurrentState: true }, () => {
      this.setState({ turns: this.state.turns + TURNS_PER_RUN });
    });
    this.running.after(TURN_SECONDS * TURNS_PER_RUN * 1000, this.run);
  };

  onRender(): void {
    const { marginLeft, marginRight, ...icon } = this.viewModel;
    <layout marginLeft={marginLeft} marginRight={marginRight} onVisibilityChanged={this.onVisibilityChanged}>
      <GlassIcon name="spinner" {...icon} rotation={this.state.turns * FULL_TURN} />
    </layout>;
  }
}
