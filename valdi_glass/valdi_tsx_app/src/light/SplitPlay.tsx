import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { LightBeam } from 'glass_kit/src/GlassSurface';
import { MARGIN, Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { dropAt } from '../play/PlayGeometry';
import { lampAt } from './Glow';

interface SplitState {
  x: number;
  y: number;
  dragX: number;
  dragY: number;
  /** Light of one wavelength, which has nothing to be split into. */
  laser: boolean;
}

const DROP = 132;
/** Four times that of flint glass, for the colours to part within a phone's width. */
const DISPERSION = 0.054;

/** White light through a drop: each wavelength is bent by its own refractive index, and comes out by itself. */
export class SplitPlay extends LiquidPlay<SplitState> {
  state: SplitState = { x: 0, y: 0, dragX: 0, dragY: 0, laser: false };

  private readonly drag = new DragGesture(this, {
    // The drop goes with the finger, so its travel is measured on the screen.
    begins: 'move',
    settle: GlassMotion.settle,
    onMove: ({ deltaX, deltaY }) => this.put({ dragX: deltaX, dragY: deltaY }),
    onEnd: ({ deltaX, deltaY }) => {
      const { stage } = this.viewModel;
      const { x, y } = this.dropFrom(deltaX, deltaY);
      const start = this.start;
      this.setState({
        x: clamp(x, DROP / 2, stage.width - DROP / 2) - start.x,
        y: clamp(y, stage.top + 80, stage.height - 220) - start.y,
        dragX: 0,
        dragY: 0,
      });
    },
  });

  private get start(): Point {
    const { stage } = this.viewModel;
    return { x: stage.width * 0.5, y: stage.top + 190 };
  }

  private dropFrom(dragX: number, dragY: number): Point {
    const { x, y } = this.state;
    const start = this.start;
    return { x: start.x + x + dragX, y: start.y + y + dragY };
  }

  private onLight = (): void => this.setState({ laser: !this.state.laser });

  protected renderPage(): void {
    const { stage } = this.viewModel;
    const { laser } = this.state;
    this.renderCard(
      'how',
      { left: MARGIN, top: stage.height - Math.max(24, stage.bottomInset) - 76, width: stage.width - MARGIN * 2, height: 76 },
      laser ? '激光只有一种颜色，拆不开' : '一束白光，拆成一道虹',
      laser ? '一件事就是一件事，进去出来都是它。' : '拖动水滴，擦着边过去，散得最开。',
    );
  }

  protected renderGlass(): void {
    const { stage, palette } = this.viewModel;
    const { dragX, dragY, laser } = this.state;
    this.renderDrop('drop', dropAt(this.dropFrom(dragX, dragY), DROP), { handlers: this.drag.handlers, accessibilityLabel: '水滴' });
    this.renderDrop(
      'light',
      { left: stage.width / 2 - 60, top: stage.height - Math.max(24, stage.bottomInset) - 76 - 64, width: 120, height: 44 },
      { label: laser ? '换成白光' : '换成激光', onTap: this.onLight, group: 2 },
    );
    <LightBeam
      key="light-beam"
      {...lampAt({ x: 1, y: stage.top + 100 })}
      lightColor={laser ? palette.danger : '#ffffff'}
      lightAngle={12}
      lightAperture={5}
      lightRays={laser ? 3 : 2}
      lightBands={laser ? 1 : 22}
      lightPower={laser ? 3 : 7}
      lightWaist={1.3}
      lightIndex={1.52}
      lightDispersion={DISPERSION}
      lightCover={palette.dark ? 0 : 0.5}
    />;
  }
}
