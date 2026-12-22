export const periods = [
  { id: 'day', title: 'Daylight', heading: 'Open sky', time: '13:30', temperature: '23°', clouds: '35%' },
  { id: 'dusk', title: 'Dusk', heading: 'Afterglow', time: '18:42', temperature: '18°', clouds: '54%' },
  { id: 'night', title: 'Night', heading: 'Quiet night', time: '22:15', temperature: '12°', clouds: '28%' },
] as const;

export type Period = typeof periods[number]['id'];
export type Rect = readonly [x: number, y: number, width: number, height: number];

export interface Scene {
  size: readonly [width: number, height: number];
  phase: number;
  wind: number;
  playing: boolean;
  refraction: boolean;
  panes: readonly [Rect, Rect, Rect];
  effect: Effect;
  pulse: number;
  immediatePhase: boolean;
  reduceMotion: boolean;
}

export function layout(width: number, height: number, safeTop: number, safeBottom: number) {
  const top = safeTop + 8;
  const bottom = height - safeBottom - 12;
  const landscape = width >= 580 && bottom - top < 550;
  const inset = Math.min(24, width * 0.06);
  const contentWidth = Math.min(480, width - 2 * inset);
  const left = (width - contentWidth) / 2;
  const cardWidth = landscape ? Math.min(420, width * 0.52) : contentWidth;
  const cardLeft = landscape ? width - inset - cardWidth : left;
  const conditionsY = landscape ? top + 48 : Math.max(top + 166, Math.min(height * 0.504, bottom - 278));
  const conditions: Rect = [cardLeft, conditionsY, cardWidth, 132];
  const time: Rect = [cardLeft, conditionsY + 148, cardWidth, 51];
  const wind: Rect = [cardLeft, Math.max(time[1] + 64, bottom - 58), cardWidth, 58];
  return {
    header: [left, top, contentWidth, 48] as Rect,
    title: [landscape ? inset : left, landscape ? top + 100 : Math.max(top + 63, conditionsY - 145),
      landscape ? cardLeft - 2 * inset : contentWidth, 88] as Rect,
    panes: [conditions, time, wind] as const,
  };
}

export const labModes = [
  { id: 'lens', title: 'Lens', heading: 'Cloud lens', hint: 'Drag the glass across the clouds.' },
  { id: 'ripple', title: 'Ripple', heading: 'Sky ripple', hint: 'Tap the sky to send a wave through it.' },
  { id: 'time', title: 'Time', heading: 'Light scrubber', hint: 'Slide from daylight to dusk to night.' },
  { id: 'split', title: 'Split', heading: 'Glass comparison', hint: 'Drag the divider across the same sky.' },
] as const;

export type LabMode = typeof labModes[number]['id'];
export type Point = readonly [x: number, y: number];
export type Effect = readonly [kind: number, x: number, y: number, amount: number];

export const emptyPane: Rect = [0, 0, 0, 0];
export const noEffect: Effect = [0, 0, 0, 0];
export const stageCenter: Point = [0.5, 0.62];

export function labLayout(width: number, height: number, safeTop: number, safeBottom: number) {
  const { header } = layout(width, height, safeTop, safeBottom);
  const [left, top, contentWidth] = header;
  const bottom = Math.max(top, height - safeBottom - 12);
  const isLandscape = width >= 580 && bottom - top < 520;
  const controlY = bottom - 119;
  const title: Rect = isLandscape ? [20, top + 52, width * 0.37, 103] : [left, top + 62, contentWidth, 93];
  const stageY = isLandscape ? top + 53 : top + 156;
  const stageLeft = isLandscape ? width * 0.41 : left;
  const stageWidth = isLandscape ? width * 0.55 : contentWidth;
  const stage: Rect = [stageLeft, stageY, stageWidth, Math.max(1, controlY - stageY - 13)];
  const comparisonHeight = Math.min(116, stage[3] * 0.56);
  const comparison: Rect = [stageLeft + 8, stageY + (stage[3] - comparisonHeight) * 0.65, stageWidth - 16, comparisonHeight];
  return {
    header, title, stage, comparison,
    modes: [left, controlY, contentWidth, 50] as Rect,
    controls: [left, controlY + 61, contentWidth, 58] as Rect,
  };
}

export function fraction(value: number): number {
  return Math.max(0, Math.min(1, value));
}

export function lightClock(phase: number): string {
  const day = 13 * 60 + 30;
  const dusk = 18 * 60 + 42;
  const night = 22 * 60 + 15;
  const minutes = Math.round(phase <= 1 ? day + phase * (dusk - day) : dusk + (phase - 1) * (night - dusk));
  return `${Math.floor(minutes / 60)}:${String(minutes % 60).padStart(2, '0')}`;
}
