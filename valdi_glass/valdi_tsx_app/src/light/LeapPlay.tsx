import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LightBeam } from 'glass_kit/src/GlassSurface';
import { MARGIN, Rect } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { lampAt } from './Glow';

interface LeapState {
  /** The air between the two, in points. */
  gap: number;
  pull: number;
}

const HEIGHT = 58;
const FAR = 90;
/** Light still gets over, with nothing touching. */
const NEAR = 2;
/** From here on some of the light is seen to cross. */
const CROSSES = 9;

/** Two glasses that never touch: near enough, the light in one gets over into the other. */
export class LeapPlay extends LiquidPlay<LeapState> {
  state: LeapState = { gap: FAR, pull: 0 };

  private readonly drag = new DragGesture(this, {
    // The glass goes with the finger, so its travel is measured on the screen.
    begins: 'move',
    axis: 'vertical',
    settle: GlassMotion.settle,
    onMove: ({ deltaY }) => this.put({ pull: deltaY }),
    onEnd: () => this.setState({ gap: this.air, pull: 0 }),
  });

  private get air(): number {
    return clamp(this.state.gap - this.state.pull, NEAR, FAR + 40);
  }

  private get lower(): Rect {
    const { stage } = this.viewModel;
    return { left: MARGIN, top: stage.top + 250, width: stage.width - MARGIN * 2, height: HEIGHT };
  }

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const near = this.air < CROSSES;
    this.renderCard(
      'how',
      { left: MARGIN, top: stage.height - Math.max(24, stage.bottomInset) - 76, width: stage.width - MARGIN * 2, height: 76 },
      near ? '没碰到，活儿已经交过去了' : '各忙各的',
      near ? '贴得越近，过去的光越多。' : '把上面那块往下拖，停在快要碰到的地方。',
    );
  }

  protected renderGlass(): void {
    const { palette } = this.viewModel;
    const { lower } = this;
    this.renderDrop('lower', lower, { borderRadius: HEIGHT / 2 });
    // Not of one group: they are to stay two, however near.
    this.renderDrop('upper', { ...lower, top: lower.top - HEIGHT - this.air }, {
      group: 2,
      borderRadius: HEIGHT / 2,
      handlers: this.drag.handlers,
      accessibilityLabel: '上面那块玻璃',
    });
    <LightBeam
      key="light"
      {...lampAt({ x: lower.left + 24, y: lower.top + HEIGHT / 2 })}
      lightColor={palette.mark}
      lightAngle={32}
      lightAperture={4}
      lightRays={3}
      lightPower={3}
      lightWaist={1.3}
      lightAbsorption={0.12}
      lightReach={3200}
      lightCover={palette.dark ? 0 : 0.8}
    />;
  }
}
