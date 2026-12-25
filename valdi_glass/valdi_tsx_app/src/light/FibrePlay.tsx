import { LightBeamViewModel } from 'glass_kit/src/GlassAttributes';
import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LightBeam } from 'glass_kit/src/GlassSurface';
import { MARGIN, Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { dropAt, hiddenIn } from '../play/PlayGeometry';
import { lampAt, Pulses } from './Glow';
import { distanceTo, fibre, FIBRE_BREAK } from './LightGeometry';

interface FibreState {
  /** From where the far drop is at first. */
  x: number;
  y: number;
  dragX: number;
  dragY: number;
  broken: boolean;
  /** Counts the times something was sent. */
  sent: number;
}

const LAMP = 64;
const DROP = 84;

/** Light in a rod of liquid glass: it cannot get out, so it follows every bend, until the bend is too sharp or the rod breaks. */
export class FibrePlay extends LiquidPlay<FibreState> {
  state: FibreState = { x: 0, y: 0, dragX: 0, dragY: 0, broken: false, sent: 0 };

  private readonly drag = new DragGesture(this, {
    settle: GlassMotion.settle,
    onMove: ({ deltaX, deltaY }) => {
      const length = distanceTo(this.lamp, this.dropFrom(deltaX, deltaY));
      // Once broken it has to come near before it takes hold again.
      const { broken: was, sent } = this.state;
      const broken = length > FIBRE_BREAK * (was ? 0.55 : 1);
      this.put({ dragX: deltaX, dragY: deltaY, broken, sent: was && !broken ? sent + 1 : sent });
    },
    onEnd: ({ deltaX, deltaY }) => {
      const { stage } = this.viewModel;
      const { x, y } = this.dropFrom(deltaX, deltaY);
      const start = this.start;
      this.setState({
        x: clamp(x, MARGIN + DROP / 2, stage.width - MARGIN - DROP / 2) - start.x,
        y: clamp(y, stage.top + DROP / 2, this.lamp.y - 110) - start.y,
        dragX: 0,
        dragY: 0,
      });
    },
  });

  private get lamp(): Point {
    const { stage } = this.viewModel;
    return { x: stage.width / 2, y: stage.height - Math.max(24, stage.bottomInset) - 76 - 24 - LAMP / 2 };
  }

  private get start(): Point {
    const { stage } = this.viewModel;
    return { x: stage.width / 2 + 90, y: this.lamp.y - 220 };
  }

  private dropFrom(dragX: number, dragY: number): Point {
    const { x, y } = this.state;
    const start = this.start;
    return { x: start.x + x + dragX, y: start.y + y + dragY };
  }

  private onSend = (): void => this.setState({ sent: this.state.sent + 1 });

  protected renderPage(): void {
    const { stage } = this.viewModel;
    this.renderCard(
      'how',
      { left: MARGIN, top: stage.height - Math.max(24, stage.bottomInset) - 76, width: stage.width - MARGIN * 2, height: 76 },
      this.state.broken ? '断了，活儿传不过去' : '连着，活儿正从下面传上去',
      this.state.broken ? '拿回来靠近一点，它会自己接上。' : '光在玻璃里撞着边走，弯得越急漏得越多。',
    );
  }

  protected renderGlass(): void {
    const { palette, slowness } = this.viewModel;
    const { dragX, dragY, broken, sent } = this.state;
    const { lamp } = this;
    const at = this.dropFrom(dragX, dragY);
    const lampRect = dropAt(lamp, LAMP);
    const dropRect = dropAt(at, DROP);
    fibre(lamp, at).forEach((bead, i) => this.renderDrop(`bead-${i}`, broken ? hiddenIn(lampRect) : bead));
    this.renderDrop('lamp', lampRect, { label: '传', onTap: this.onSend, accessibilityLabel: '光源' });
    this.renderDrop('drop', dropRect, {
      label: broken ? '断了' : '弯一弯',
      handlers: this.drag.handlers,
      accessibilityLabel: '光纤另一头',
    });
    const beam: LightBeamViewModel = {
      ...lampAt(lamp),
      lightColor: palette.mark,
      lightAngle: -90,
      lightAperture: 9,
      lightRays: 7,
      lightWaist: 1.1,
      lightIndex: 1.6,
      lightAbsorption: 0.05,
      lightCover: palette.dark ? 0 : 0.8,
    };
    <LightBeam key="steady" {...beam} lightPower={2.2} />;
    <Pulses key={`pulses-${sent}-${slowness}`} beam={{ ...beam, lightPower: 6, lightLength: 420 }} path={1500} milliseconds={2200 * slowness} count={sent === 0 ? 1 : 2} />;
  }
}
