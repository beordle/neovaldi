import 'jasmine/src/jasmine';
import { oneRow, PassageStyle, rowPassage, RowPose, twoRows } from '../src/console/RowPassage';
import { gapBetween, NECK_REACH, Rect } from '../src/liquid/LiquidGeometry';
import { runWithoutHostBridge } from './runWithoutHostBridge';

runWithoutHostBridge();

const ROW: Rect = { left: 16, top: 760, width: 361, height: 56 };
const STYLES: PassageStyle[] = ['draw', 'drip', 'press', 'beads'];
const FRAME_MS = 1000 / 60;

const numbers = (rect: Rect): number[] => [rect.left, rect.top, rect.width, rect.height];

interface Moment {
  rect: Rect;
  speed: number;
}

/** Where the glass `of` a pose is in each frame of a passage, as the engine's springs move it. */
function film(style: PassageStyle, gathering: boolean, of: (pose: RowPose) => Rect): Moment[] {
  const [start, end] = gathering ? [twoRows(ROW), oneRow(ROW, style)] : [oneRow(ROW, style), twoRows(ROW)];
  let at = 0;
  const steps = rowPassage(style, gathering, ROW).map(step => ({ ...step, at: (at += step.after) }));
  const values = numbers(of(start));
  const velocities = values.map(() => 0);
  const result: Moment[] = [];
  for (let time = 0; time < 700; time += FRAME_MS) {
    const step = steps.filter(({ at }) => at <= time).pop() ?? steps[0];
    const target = numbers(of(step.pose ?? end));
    const { stiffness = 0, damping = 0 } = step.spring as { stiffness?: number; damping?: number };
    for (let part = 0; part < 20; part++) {
      const dt = FRAME_MS / 1000 / 20;
      values.forEach((value, i) => {
        velocities[i] += (stiffness * (target[i] - value) - damping * velocities[i]) * dt;
        values[i] += velocities[i] * dt;
      });
    }
    const [left, top, width, height] = values;
    result.push({ rect: { left, top, width, height }, speed: Math.hypot(...velocities) });
  }
  return result;
}

const speeds = (...passage: Parameters<typeof film>): number[] => film(...passage).map(({ speed }) => speed);

/** For how many frames some piece of the tab bar is partly out of the composer and within reach of it. */
function framesJoined(style: PassageStyle, gathering: boolean): number {
  const composer = film(style, gathering, pose => pose.composer);
  const pieces = [
    film(style, gathering, pose => pose.bar),
    ...[0, 1, 2].map(index => film(style, gathering, pose => pose.beads[index])),
  ];
  return composer.filter(({ rect }, frame) =>
    pieces.some(piece => {
      const { rect: glass } = piece[frame];
      return glass.top + glass.height > rect.top + rect.height + 6 && gapBetween(glass, rect) < NECK_REACH;
    }),
  ).length;
}

/** The deepest a speed falls between two faster moments, as a part of the slower of the two. */
function deepestLull(speed: number[]): number {
  const most = Math.max(...speed);
  return Math.min(
    ...speed.map((here, i) => {
      const peaks = Math.min(Math.max(...speed.slice(0, i + 1)), Math.max(...speed.slice(i)));
      // The last swing of a spring about its target is no second start.
      return peaks < most * 0.2 ? 1 : here / peaks;
    }),
  );
}

describe('RowPassage', () => {
  for (const style of STYLES) {
    for (const gathering of [true, false]) {
      const way = `${style}, ${gathering ? 'two rows to one' : 'one row to two'}`;
      it(`moves the composer once: ${way}`, () => {
        expect(deepestLull(speeds(style, gathering, pose => pose.composer))).toBeGreaterThan(0.95);
      });
      it(`has the rows joined by glass long enough to see: ${way}`, () => {
        expect(framesJoined(style, gathering)).toBeGreaterThanOrEqual(5);
      });
      if (style !== 'beads') {
        it(`leaves no bead behind: ${way}`, () => {
          const bar = film(style, gathering, pose => pose.bar);
          const composer = film(style, gathering, pose => pose.composer);
          [0, 1, 2].forEach(index =>
            film(style, gathering, pose => pose.beads[index]).forEach(({ rect }, frame) => {
              const holds = ({ rect: host }: Moment): boolean =>
                Math.abs(rect.left + rect.width / 2 - host.left - host.width / 2) <= host.width / 2 &&
                Math.abs(rect.top + rect.height / 2 - host.top - host.height / 2) <= host.height / 2;
              expect(holds(bar[frame]) || holds(composer[frame])).toBe(true);
            }),
          );
        });
        it(`does not halt the bar on its way: ${way}`, () => {
          expect(deepestLull(speeds(style, gathering, pose => pose.bar))).toBeGreaterThan(0.6);
        });
      }
    }
  }
});
