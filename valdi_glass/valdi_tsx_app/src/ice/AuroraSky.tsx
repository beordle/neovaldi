import { animateChange } from 'glass_kit/src/GlassAnimatedChange';
import { DragGesture } from 'glass_kit/src/GlassDrag';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { Aurora } from 'glass_kit/src/GlassSurface';
import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';

export interface AuroraSkyViewModel {
  left: number;
  width: number;
  height: number;
  /** Time passes this many times as slowly. */
  slowness: number;
}

interface AuroraSkyState {
  time: number;
  x: number;
  y: number;
  pull: number;
}

/** How long the curtain goes on drifting once it was touched, in seconds. Then it stands, and nothing is drawn any more. */
const AWAKE = 24;
/** How quickly a curtain drifts, against the real one. */
const PACE = 2.4;

/** A night with northern lights that are drawn to a finger, for the back of a page. */
export class AuroraSky extends StatefulComponent<AuroraSkyViewModel, AuroraSkyState> {
  state: AuroraSkyState = { time: 0, x: 0, y: 0, pull: 0 };

  private readonly sleep = new GlassTask(this);
  private awake = false;

  private readonly drag = new DragGesture(this, {
    onBegin: ({ x, y }) => {
      this.setState({ x, y });
      animateChange(this, { duration: 0.5 }, () => this.setState({ pull: 1 }));
      this.wake();
    },
    onMove: ({ x, y }) => this.setState({ x, y }),
    onEnd: () => {
      animateChange(this, { duration: 1.6 }, () => this.setState({ pull: 0 }));
      this.wake();
    },
  });

  onCreate(): void {
    this.wake();
  }

  private wake(): void {
    if (this.awake) {
      return;
    }
    this.awake = true;
    // The curtain as it is now has to be there before it can drift from there.
    this.sleep.after(32, () => {
      const seconds = AWAKE * this.viewModel.slowness;
      animateChange(this, { duration: seconds, curve: AnimationCurve.Linear }, () => this.setState({ time: this.state.time + AWAKE * PACE }));
      this.sleep.after(seconds * 1000, () => {
        this.awake = false;
      });
    });
  }

  onRender(): void {
    const { left, width, height } = this.viewModel;
    const { time, x, y, pull } = this.state;
    <Aurora
      compositorLayer="background"
      position="absolute"
      left={left}
      top={0}
      width={width}
      height={height * 0.86}
      auroraTime={time}
      auroraEnergy={0.62}
      auroraTouchX={x}
      auroraTouchY={y}
      auroraPull={pull}
    />;
    <view position="absolute" left={left} top={0} width={width} height={height} accessibilityLabel="极光" {...this.drag.handlers} />;
  }
}
