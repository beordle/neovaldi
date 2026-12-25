import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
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
