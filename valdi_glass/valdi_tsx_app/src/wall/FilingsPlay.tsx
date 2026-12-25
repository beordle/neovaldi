import { DragGesture } from 'glass_kit/src/GlassDrag';
import { clamp } from 'glass_kit/src/GlassGeometry';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { MARGIN, Point } from '../liquid/LiquidGeometry';
import { LiquidPlay } from '../play/LiquidPlay';
import { dropAt } from '../play/PlayGeometry';
import { fieldAt, Pole } from './WallGeometry';

interface FilingsState {
  /** Where the two are, as shares of the field, and which way round. */
  poles: readonly Pole[];
  held?: number;
  pull: Point;
}

const COLUMNS = 13;
const POLE = 62;
const NEEDLE = 19;
const STILL: Point = { x: 0, y: 0 };

/** Iron filings around two magnets of glass: every needle lies along the field. A tap turns a magnet round. */
export class FilingsPlay extends LiquidPlay<FilingsState> {
  state: FilingsState = {
    poles: [{ x: 0.27, y: 0.36, north: true }, { x: 0.73, y: 0.62, north: false }],
    pull: STILL,
  };

  private readonly drags = [0, 1].map(
    i =>
      new DragGesture(this, {
        begins: 'move',
        settle: GlassMotion.settle,
        onBegin: () => this.put({ held: i, pull: STILL }),
        onMove: ({ deltaX, deltaY }) => this.put({ held: i, pull: { x: deltaX, y: deltaY } }),
        onEnd: () => {
          const { width, height } = this.field;
          this.put({ poles: this.placed().map(({ x, y, north }) => ({ x: x / width, y: y / height, north })), held: undefined, pull: STILL });
        },
      }),
  );
  private readonly turns = [0, 1].map(i => (): void => {
    this.flow({ poles: this.state.poles.map((pole, at) => (at === i ? { ...pole, north: !pole.north } : pole)) });
  });

  private get field(): { top: number; width: number; height: number } {
    const { stage } = this.viewModel;
    const top = stage.top + 14;
    return { top, width: stage.width, height: stage.height - top - Math.max(16, stage.bottomInset) };
  }
  /** The magnets in points of the field, the held one where the finger has it. */
  private placed(): Pole[] {
    const { poles, held, pull } = this.state;
    const { width, height } = this.field;
    const edge = MARGIN + POLE / 2;
    return poles.map(({ x, y, north }, i) => {
      const { x: dx, y: dy } = i === held ? pull : STILL;
      return { x: clamp(x * width + dx, edge, width - edge), y: clamp(y * height + dy, edge, height - edge), north };
    });
  }

  protected renderPage(): void {
    const { palette } = this.viewModel;
    const { top, width, height } = this.field;
    const step = width / COLUMNS;
    const rows = Math.floor(height / step);
    const poles = this.placed();
    <view position="absolute" left={0} top={top} width={width} height={height} touchEnabled={false}>
      {Array.from({ length: COLUMNS * rows }, (_, i) => i).forEach(i => {
        const at = { x: ((i % COLUMNS) + 0.5) * step, y: (Math.floor(i / COLUMNS) + 0.5) * step };
        const { x, y } = fieldAt(at, poles);
        // The strongest are drawn out and bright; the fall is too steep to show as it is.
        const strength = clamp(Math.sqrt(Math.hypot(x, y)) * 95, 0.16, 1);
        <view
          key={`needle-${i}`}
          position="absolute"
          left={at.x - NEEDLE / 2}
          top={at.y - 1.25}
          width={NEEDLE}
          height={2.5}
          borderRadius={1.25}
          backgroundColor={strength > 0.75 ? palette.mark : palette.ink}
          opacity={0.25 + strength * 0.75}
          scaleX={0.55 + strength * 0.5}
          rotation={Math.atan2(y, x)}
        />;
      })}
    </view>;
  }

  protected renderGlass(): void {
    const { palette } = this.viewModel;
    const { top } = this.field;
    this.placed().forEach(({ x, y, north }, i) => {
      this.renderDrop(`pole-${i}`, dropAt({ x, y: y + top }, POLE), {
        role: 'handled',
        label: north ? 'N' : 'S',
        fontSize: 24,
        color: north ? palette.danger : palette.mark,
        accessibilityLabel: `${i === 0 ? '第一' : '第二'}块磁铁，${north ? 'N' : 'S'} 极`,
        onTap: this.turns[i],
        handlers: this.drags[i].handlers,
      });
    });
  }
}
