import { GlassKeyPress } from './GlassKeys';

/**
 * Calendar dates: a year, a month and a day, with no time and no time zone. A day a person
 * picks is the same day wherever it is looked at, which an instant (`Date`) is not: midnight in
 * one zone is the day before in another, and a day is not always 24 hours long. So everything
 * here is arithmetic on the Gregorian calendar, extended to every year, and only `localDate`
 * and `dateAt` know of instants.
 */
export interface GlassDate {
  readonly year: number;
  /** 1 to 12. */
  readonly month: number;
  /** 1 to 31. */
  readonly day: number;
}

export interface GlassMonth {
  readonly year: number;
  /** 1 to 12. */
  readonly month: number;
}

/** A day of the week: 0 is Sunday, 6 Saturday. */
export type GlassWeekday = 0 | 1 | 2 | 3 | 4 | 5 | 6;

const DAYS_IN_WEEK = 7;
const MONTHS_IN_YEAR = 12;
const MS_IN_MINUTE = 60 * 1000;
const MS_IN_DAY = 24 * 60 * MS_IN_MINUTE;
/** The Gregorian calendar repeats after 400 years, which are this many days. */
const DAYS_IN_ERA = 146097;
/** Days from 1 March of the year 0 to 1 January 1970. */
const EPOCH_FROM_MARCH_0 = 719468;

/** The remainder of `value` by `by` with the sign of `by`, so days before the epoch count on. */
function modulo(value: number, by: number): number {
  return ((value % by) + by) % by;
}

export function isLeapYear(year: number): boolean {
  return year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0);
}

/** How many days the month has; `month` is 1 to 12. */
export function daysInMonth(year: number, month: number): number {
  if (month === 2) {
    return isLeapYear(year) ? 29 : 28;
  }
  return month === 4 || month === 6 || month === 9 || month === 11 ? 30 : 31;
}

/** Days from 1 January 1970 to `date`; negative before it. */
export function dayNumberOf(date: GlassDate): number {
  // Years begin in March here, so that a leap day is the last day of its year.
  const year = date.month <= 2 ? date.year - 1 : date.year;
  const era = Math.floor(year / 400);
  const yearOfEra = year - era * 400;
  const monthFromMarch = (date.month + 9) % MONTHS_IN_YEAR;
  const dayOfYear = Math.floor((153 * monthFromMarch + 2) / 5) + date.day - 1;
  const dayOfEra = yearOfEra * 365 + Math.floor(yearOfEra / 4) - Math.floor(yearOfEra / 100) + dayOfYear;
  return era * DAYS_IN_ERA + dayOfEra - EPOCH_FROM_MARCH_0;
}

/** The date `dayNumber` days from 1 January 1970. */
export function dateOfDayNumber(dayNumber: number): GlassDate {
  const days = dayNumber + EPOCH_FROM_MARCH_0;
  const era = Math.floor(days / DAYS_IN_ERA);
  const dayOfEra = days - era * DAYS_IN_ERA;
  const yearOfEra = Math.floor(
    (dayOfEra - Math.floor(dayOfEra / 1460) + Math.floor(dayOfEra / 36524) - Math.floor(dayOfEra / 146096)) / 365,
  );
  const dayOfYear = dayOfEra - (365 * yearOfEra + Math.floor(yearOfEra / 4) - Math.floor(yearOfEra / 100));
  const monthFromMarch = Math.floor((5 * dayOfYear + 2) / 153);
  const month = monthFromMarch < 10 ? monthFromMarch + 3 : monthFromMarch - 9;
  return {
    year: yearOfEra + era * 400 + (month <= 2 ? 1 : 0),
    month,
    day: dayOfYear - Math.floor((153 * monthFromMarch + 2) / 5) + 1,
  };
}

/** The day `ms` after 1 January 1970 UTC in a zone `offsetMinutes` ahead of UTC (480 for UTC+8). */
export function dateAt(ms: number, offsetMinutes: number): GlassDate {
  return dateOfDayNumber(Math.floor((ms + offsetMinutes * MS_IN_MINUTE) / MS_IN_DAY));
}

/** The day `instant` falls on where the device is: `localDate(new Date())` is today. */
export function localDate(instant: Pick<Date, 'getTime' | 'getTimezoneOffset'>): GlassDate {
  return dateAt(instant.getTime(), -instant.getTimezoneOffset());
}

/** Negative when `a` is before `b`, positive when it is after, 0 for the same day. */
export function compareDates(a: GlassDate, b: GlassDate): number {
  return a.year - b.year || a.month - b.month || a.day - b.day;
}

/** Whether both are the same day, or neither is any. */
export function sameDate(a: GlassDate | undefined, b: GlassDate | undefined): boolean {
  return a === undefined || b === undefined ? a === b : compareDates(a, b) === 0;
}

export function addDays(date: GlassDate, days: number): GlassDate {
  return dateOfDayNumber(dayNumberOf(date) + days);
}

/** The month `months` after `month`, or before it when negative. */
export function addToMonth(month: GlassMonth, months: number): GlassMonth {
  const count = month.year * MONTHS_IN_YEAR + month.month - 1 + months;
  return { year: Math.floor(count / MONTHS_IN_YEAR), month: modulo(count, MONTHS_IN_YEAR) + 1 };
}

/** The same day `months` later, or the last of that month where it has no such day: 31 January and a month is 28 or 29 February. */
export function addMonths(date: GlassDate, months: number): GlassDate {
  const { year, month } = addToMonth(date, months);
  return { year, month, day: Math.min(date.day, daysInMonth(year, month)) };
}

export function weekdayOf(date: GlassDate): GlassWeekday {
  // 1 January 1970 was a Thursday.
  return modulo(dayNumberOf(date) + 4, DAYS_IN_WEEK) as GlassWeekday;
}

/**
 * The weeks a month is drawn in, the first day of each being `weekStart`: seven places a week,
 * those outside the month undefined.
 */
export function weeksOfMonth({ year, month }: GlassMonth, weekStart: GlassWeekday = 0): Array<Array<GlassDate | undefined>> {
  const count = daysInMonth(year, month);
  const lead = modulo(weekdayOf({ year, month, day: 1 }) - weekStart, DAYS_IN_WEEK);
  return Array.from({ length: Math.ceil((lead + count) / DAYS_IN_WEEK) }, (_, week) =>
    Array.from({ length: DAYS_IN_WEEK }, (__, column) => {
      const day = week * DAYS_IN_WEEK + column - lead + 1;
      return day >= 1 && day <= count ? { year, month, day } : undefined;
    }),
  );
}

/** Which days can be picked. */
export interface GlassDateLimits {
  /** The first and the last day that can be, themselves included. */
  min?: GlassDate;
  max?: GlassDate;
  /** Takes single days out of use between them: weekends, holidays, what is booked. */
  isDisabled?: (date: GlassDate) => boolean;
}

export function isDateUsable(date: GlassDate, { min, max, isDisabled }: GlassDateLimits): boolean {
  return (
    (min === undefined || compareDates(date, min) >= 0) &&
    (max === undefined || compareDates(date, max) <= 0) &&
    isDisabled?.(date) !== true
  );
}

/** Whether a day of the month lies between `min` and `max`. */
export function isMonthInLimits(month: GlassMonth, { min, max }: GlassDateLimits): boolean {
  return (
    (max === undefined || compareDates({ ...month, day: 1 }, max) <= 0) &&
    (min === undefined || compareDates({ ...month, day: daysInMonth(month.year, month.month) }, min) >= 0)
  );
}

/** How far past days out of use a key looks for one it can stop at: a year and a day. */
const SEARCH_DAYS = 366;

/** The first usable day from `from` on in steps of `step` days, at most `count` of them. */
function seekDate(from: GlassDate, step: number, count: number, limits: GlassDateLimits): GlassDate | undefined {
  let date = from;
  for (let tried = 0; tried < count; tried++) {
    if (isDateUsable(date, limits)) {
      return date;
    }
    date = addDays(date, step);
  }
  return undefined;
}

/**
 * The day a key moves a calendar from `date` to, or undefined for a key that is not the
 * calendar's:
 *
 * - left and right: a day, in the direction the layout runs;
 * - up and down: a week;
 * - Shift with up and down: a month, for hosts that report no Page Up and Page Down;
 * - Home and End: the first and the last day of the week.
 *
 * A day out of use is passed over, going on the way the key went. Where nothing further on can be
 * picked, the date stays.
 */
export function dateAfterKey(
  press: GlassKeyPress,
  date: GlassDate,
  limits: GlassDateLimits = {},
  weekStart: GlassWeekday = 0,
): GlassDate | undefined {
  if (press.modified) {
    return undefined;
  }
  const along = press.rightToLeft ? -1 : 1;
  switch (press.key) {
    case 'ArrowRight':
      return seekDate(addDays(date, along), along, SEARCH_DAYS, limits) ?? date;
    case 'ArrowLeft':
      return seekDate(addDays(date, -along), -along, SEARCH_DAYS, limits) ?? date;
    case 'ArrowDown':
    case 'ArrowUp': {
      const way = press.key === 'ArrowDown' ? 1 : -1;
      if (!press.shift) {
        const step = way * DAYS_IN_WEEK;
        return seekDate(addDays(date, step), step, Math.ceil(SEARCH_DAYS / DAYS_IN_WEEK), limits) ?? date;
      }
      // A month further that is past an end goes to that end.
      let target = addMonths(date, way);
      const { min, max } = limits;
      if (max !== undefined && compareDates(target, max) > 0) {
        target = max;
      } else if (min !== undefined && compareDates(target, min) < 0) {
        target = min;
      }
      const further = seekDate(target, way, SEARCH_DAYS, limits);
      if (further !== undefined) {
        return further;
      }
      // Nothing that way: back toward where the key was pressed, but not past it.
      const back = seekDate(target, -way, SEARCH_DAYS, limits);
      return back !== undefined && compareDates(back, date) * way > 0 ? back : date;
    }
    case 'Home':
    case 'End': {
      const first = addDays(date, -modulo(weekdayOf(date) - weekStart, DAYS_IN_WEEK));
      return press.key === 'Home'
        ? seekDate(first, 1, DAYS_IN_WEEK, limits) ?? date
        : seekDate(addDays(first, DAYS_IN_WEEK - 1), -1, DAYS_IN_WEEK, limits) ?? date;
    }
    default:
      return undefined;
  }
}
