import { clamp } from './GlassGeometry';

/** A time of day, without a date or a time zone: `hour` from 0 to 23, `minute` from 0 to 59. */
export interface GlassTime {
  hour: number;
  minute: number;
}

/** Whether hours are counted once through the day or twice, from 12 to 11. */
export type GlassHourCycle = 12 | 24;

export function sameTime(a: GlassTime | undefined, b: GlassTime | undefined): boolean {
  return a === undefined || b === undefined ? a === b : a.hour === b.hour && a.minute === b.minute;
}

/** Below 0 when `a` is earlier than `b`, above 0 when it is later. */
export function compareTimes(a: GlassTime, b: GlassTime): number {
  return a.hour * 60 + a.minute - (b.hour * 60 + b.minute);
}

/** What time it is at `moment` where the device is. */
export function localTime(moment: Date): GlassTime {
  return { hour: moment.getHours(), minute: moment.getMinutes() };
}

export function twoDigits(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

/** `time` as `09:05`, on a clock that counts to 24. */
export function clockText({ hour, minute }: GlassTime): string {
  return `${twoDigits(hour)}:${twoDigits(minute)}`;
}

/** The row each wheel of a clock is on. `period` is 0 before noon and 1 after it. */
export interface ClockRows {
  hour: number;
  minute: number;
  period: number;
}

/** What the wheel of the hours says, from its first row. Twice through the day begins with 12. */
export function hourTitles(cycle: GlassHourCycle): string[] {
  return Array.from({ length: cycle }, (_, row) => (cycle === 24 ? twoDigits(row) : `${row === 0 ? 12 : row}`));
}

export function minuteTitles(step: number): string[] {
  return Array.from({ length: Math.ceil(60 / step) }, (_, row) => twoDigits(row * step));
}

/** The rows that show `time`; a minute between two steps is on the nearer one, but not past the hour. */
export function clockRowsOf(time: GlassTime, cycle: GlassHourCycle, step: number): ClockRows {
  return {
    hour: time.hour % cycle,
    minute: clamp(Math.round(time.minute / step), 0, Math.ceil(60 / step) - 1),
    period: time.hour < 12 ? 0 : 1,
  };
}

/** `time` once the wheels `turned` names are on other rows. A wheel that was not turned leaves its part as it is. */
export function timeAfterTurn(time: GlassTime, turned: Partial<ClockRows>, cycle: GlassHourCycle, step: number): GlassTime {
  const rows = clockRowsOf(time, cycle, step);
  const hourRow = turned.hour ?? rows.hour;
  const period = turned.period ?? rows.period;
  return {
    hour: cycle === 24 ? hourRow : hourRow + period * 12,
    minute: turned.minute === undefined ? time.minute : turned.minute * step,
  };
}
