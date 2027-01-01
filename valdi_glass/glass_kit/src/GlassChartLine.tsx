import { Component } from 'valdi_core/src/Component';
import { GeometricPath, GeometricPathBuilder, GeometricPathScaleType } from 'valdi_core/src/GeometricPath';
import { GlassPoint, chartCurve, linePieces } from './GlassChart';
import { withAlpha } from './GlassColor';

/** How thick a line of a chart is, in points. */
export const CHART_LINE_WIDTH = 2;
/** The largest one piece of a line is, in points: at three pixels to a point, what the engine draws a path at. */
const PIECE = 160;
/** How opaque the area under a line is at its top. It fades to nothing at the baseline. */
const AREA_ALPHA = 0.26;

export interface GlassChartLineViewModel {
  /** From left to right, in points of the chart. A component is given another array when they change. */
  points: readonly GlassPoint[];
  color: string;
  smooth: boolean;
  /** Where the area under the line ends. Left out, there is none. */
  baseline?: number;
}

interface Shape {
  left: number;
  top: number;
  width: number;
  height: number;
  path: GeometricPath;
}

/**
 * `points` as a path in a box around them with `room` to spare on each side for the stroke. The
 * box lies on whole points: a box is drawn from the nearest pixel, and two pieces moved by
 * different fractions of one would show a step where they meet.
 */
function shapeOf(points: readonly GlassPoint[], room: number, closed: boolean): Shape {
  const left = Math.floor(Math.min(...points.map(({ x }) => x)) - room);
  const top = Math.floor(Math.min(...points.map(({ y }) => y)) - room);
  const width = Math.ceil(Math.max(...points.map(({ x }) => x)) + room) - left;
  const height = Math.ceil(Math.max(...points.map(({ y }) => y)) + room) - top;
  const builder = new GeometricPathBuilder(width, height, GeometricPathScaleType.Fill);
  points.forEach(({ x, y }, index) => {
    if (index === 0) {
      builder.moveTo(x - left, y - top);
    } else {
      builder.lineTo(x - left, y - top);
    }
  });
  if (closed) {
    builder.close();
  }
  return { left, top, width, height, path: builder.build() };
}

/** One unbroken line of a chart, with the area under it if it has one. For the charts of the kit: it takes no touches. */
export class GlassChartLine extends Component<GlassChartLineViewModel> {
  private area?: Shape;
  private pieces: Shape[] = [];

  onViewModelUpdate(previous?: GlassChartLineViewModel): void {
    const { points, smooth, baseline } = this.viewModel;
    if (previous?.points === points && previous.smooth === smooth && previous.baseline === baseline) {
      return;
    }
    if (points.length < 2) {
      this.pieces = [];
      this.area = undefined;
      return;
    }
    const line = chartCurve(points, smooth);
    this.pieces = linePieces(line, PIECE).map(piece => shapeOf(piece, CHART_LINE_WIDTH, false));
    // In one piece, whatever its size: two translucent pieces would show where they meet, and the
    // edge that matters is under the line.
    this.area =
      baseline === undefined
        ? undefined
        : shapeOf([{ x: line[0].x, y: baseline }, ...line, { x: line[line.length - 1].x, y: baseline }], 0, true);
  }

  onRender(): void {
    const { color } = this.viewModel;
    if (this.area !== undefined && this.area.width > 0 && this.area.height > 0) {
      <shape
        key="area"
        {...placeOf(this.area)}
        fillGradient={`linear-gradient(${withAlpha(color, AREA_ALPHA)}, ${withAlpha(color, 0)})`}
      />;
    }
    this.pieces.forEach((piece, index) => {
      <shape
        key={`piece${index}`}
        {...placeOf(piece)}
        strokeColor={color}
        strokeWidth={CHART_LINE_WIDTH}
        strokeCap="round"
        strokeJoin="round"
      />;
    });
  }
}

function placeOf({ left, top, width, height, path }: Shape) {
  return { position: 'absolute' as const, left, top, width, height, path };
}
