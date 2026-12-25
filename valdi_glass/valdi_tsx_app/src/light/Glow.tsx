import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { LightBeamViewModel } from 'glass_kit/src/GlassAttributes';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { LightBeam } from 'glass_kit/src/GlassSurface';
import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { Point } from '../liquid/LiquidGeometry';

/** Where a beam starts, for the box of a `LightBeam`: its light comes out of the middle. */
export const lampAt = ({ x, y }: Point): { position: 'absolute'; left: number; top: number; width: number; height: number } => ({
  position: 'absolute',
  left: x - 1,
  top: y - 1,
  width: 2,
  height: 2,
});

export interface PulsesViewModel {
  /** The beam, but for how far it has come. */
  beam: LightBeamViewModel;
  /** The optical path a pulse runs, in points, and how long it takes. */
  path: number;
  milliseconds: number;
  count: number;
}

interface PulsesState {
  reach: number;
}

/** A few pulses of light, one after another, and then none: a screen where nothing goes on is to draw no frames. */
export class Pulses extends StatefulComponent<PulsesViewModel, PulsesState> {
  state: PulsesState = { reach: 0 };

  private readonly next = new GlassTask(this);

  onCreate(): void {
    this.run();
  }

  private sent = 0;

  private run = (): void => {
    const { path, milliseconds, count } = this.viewModel;
    this.setState({ reach: 0 });
    if (this.sent++ >= count) {
      return;
    }
    // The start is drawn first, or the light would run back to it from where the last pulse ended.
    this.next.after(16, () => {
      animateChange(this, { duration: milliseconds / 1000, curve: AnimationCurve.Linear }, () => this.setState({ reach: path }));
      this.next.after(milliseconds, this.run);
    });
  };

  onRender(): void {
    <LightBeam {...this.viewModel.beam} lightReach={this.state.reach} />;
  }
}

export interface HeatViewModel {
  from: Point;
  /** In degrees, 0 to the right and 90 down. */
  angle: number;
  length: number;
  waist?: number;
  /** Time passes this many times as slowly. */
  slowness: number;
}

interface HeatState {
  age: number;
}

/** What white heat is left of when it is drawn no more, in seconds. */
export const COOLING = 3.2;
const WHITE_HOT = 3400;

/** An edge the laser has just gone along: it glows as a hot body does, and cools down as one. */
export class Heat extends StatefulComponent<HeatViewModel, HeatState> {
  state: HeatState = { age: 0 };

  onCreate(): void {
    const { slowness } = this.viewModel;
    animateChange(this, { duration: COOLING * slowness, curve: AnimationCurve.Linear }, () => this.setState({ age: COOLING }));
  }

  onRender(): void {
    const { from, angle, length, waist = 2 } = this.viewModel;
    <LightBeam
      {...lampAt(from)}
      lightTemperature={WHITE_HOT}
      lightAge={this.state.age}
      lightPower={2.2}
      lightAngle={angle}
      lightReach={length}
      lightWaist={waist}
      lightThroughGlass={false}
    />;
  }
}
