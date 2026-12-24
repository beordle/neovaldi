import {
  GlassDate,
  GlassWeekday,
  addDays,
  addMonths,
  addToMonth,
  compareDates,
  dateAfterKey,
  dateAt,
  dateOfDayNumber,
  dayNumberOf,
  daysInMonth,
  isDateUsable,
  isLeapYear,
  isMonthInLimits,
  localDate,
  sameDate,
  weekdayOf,
  weeksOfMonth,
} from 'glass_kit/src/GlassDate';
import { GlassKey, GlassKeyPress } from 'glass_kit/src/GlassKeys';
import 'jasmine/src/jasmine';

function on(year: number, month: number, day: number): GlassDate {
  return { year, month, day };
}

function press(key: GlassKey, more: Partial<GlassKeyPress> = {}): GlassKeyPress {
  return { key, shift: false, modified: false, ...more };
}

const MS_IN_DAY = 86400000;

describe('calendar dates', () => {
  it('know the leap years of the Gregorian calendar', () => {
    expect([1900, 2000, 2023, 2024, 2100, 2400].map(isLeapYear)).toEqual([false, true, false, true, false, true]);
    expect(daysInMonth(2024, 2)).toBe(29);
    expect(daysInMonth(2026, 2)).toBe(28);
    expect([1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12].map(month => daysInMonth(2026, month))).toEqual([31, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]);
  });

  it('agree with the runtime on every day of four centuries, both ways', () => {
    const first = dayNumberOf(on(1800, 1, 1));
    const wrong: number[] = [];
    for (let number = first; number < first + 146097 + 366; number++) {
      const instant = new Date(number * MS_IN_DAY);
      const date = dateOfDayNumber(number);
      if (
        date.year !== instant.getUTCFullYear() ||
        date.month !== instant.getUTCMonth() + 1 ||
        date.day !== instant.getUTCDate() ||
        weekdayOf(date) !== instant.getUTCDay() ||
        dayNumberOf(date) !== number
      ) {
        wrong.push(number);
      }
    }
    expect(wrong).toEqual([]);
    expect(dayNumberOf(on(1970, 1, 1))).toBe(0);
  });

  it('are counted over month ends, leap days and new years', () => {
    expect(addDays(on(2024, 2, 28), 1)).toEqual(on(2024, 2, 29));
    expect(addDays(on(2026, 2, 28), 1)).toEqual(on(2026, 3, 1));
    expect(addDays(on(2026, 12, 31), 1)).toEqual(on(2027, 1, 1));
    expect(addDays(on(2024, 3, 1), -1)).toEqual(on(2024, 2, 29));
    expect(addDays(on(2026, 1, 1), -366)).toEqual(on(2024, 12, 31));
  });

  it('keep the day of the month a month on, or take the last there is', () => {
    expect(addMonths(on(2026, 1, 31), 1)).toEqual(on(2026, 2, 28));
    expect(addMonths(on(2024, 1, 31), 1)).toEqual(on(2024, 2, 29));
    expect(addMonths(on(2024, 2, 29), 12)).toEqual(on(2025, 2, 28));
    expect(addMonths(on(2026, 12, 15), 1)).toEqual(on(2027, 1, 15));
    expect(addMonths(on(2026, 1, 15), -1)).toEqual(on(2025, 12, 15));
    expect(addToMonth({ year: 2026, month: 3 }, -15)).toEqual({ year: 2024, month: 12 });
  });

  it('compare by the day', () => {
    expect(compareDates(on(2026, 12, 1), on(2026, 2, 28))).toBeGreaterThan(0);
    expect(compareDates(on(2025, 12, 31), on(2026, 1, 1))).toBeLessThan(0);
    expect(sameDate(on(2026, 1, 1), on(2026, 1, 1))).toBe(true);
    expect(sameDate(undefined, on(2026, 1, 1))).toBe(false);
    expect(sameDate(undefined, undefined)).toBe(true);
  });
});

describe('the day an instant falls on', () => {
  const justAfterMidnightUtc = Date.UTC(2026, 0, 1, 0, 30);

  it('is the day of the zone it is asked in', () => {
    expect(dateAt(justAfterMidnightUtc, 0)).toEqual(on(2026, 1, 1));
    expect(dateAt(justAfterMidnightUtc, -300)).toEqual(on(2025, 12, 31));
    expect(dateAt(Date.UTC(2026, 1, 28, 23, 0), 480)).toEqual(on(2026, 3, 1));
    expect(dateAt(Date.UTC(2024, 1, 29, 11, 0), 765)).toEqual(on(2024, 2, 29));
    expect(dateAt(Date.UTC(1969, 11, 31, 23, 59), 0)).toEqual(on(1969, 12, 31));
  });

  it('is the one the device shows, whose offset counts the other way', () => {
    const zoned = (offset: number): GlassDate => localDate({ getTime: () => justAfterMidnightUtc, getTimezoneOffset: () => offset });
    expect(zoned(300)).toEqual(on(2025, 12, 31));
    expect(zoned(-480)).toEqual(on(2026, 1, 1));
    const now = new Date(2026, 5, 15, 0, 5);
    expect(localDate(now)).toEqual(on(2026, 6, 15));
  });
});

describe('the weeks of a month', () => {
  const daysOf = (year: number, month: number, start?: GlassWeekday): number[][] =>
    weeksOfMonth({ year, month }, start).map(week => week.map(date => date?.day ?? 0));

  it('are the ones the gallery drew by hand for December 2026', () => {
    expect(daysOf(2026, 12)).toEqual([
      [0, 0, 1, 2, 3, 4, 5],
      [6, 7, 8, 9, 10, 11, 12],
      [13, 14, 15, 16, 17, 18, 19],
      [20, 21, 22, 23, 24, 25, 26],
      [27, 28, 29, 30, 31, 0, 0],
    ]);
  });

  it('begin with the day asked for', () => {
    expect(daysOf(2026, 12, 1)[0]).toEqual([0, 1, 2, 3, 4, 5, 6]);
    expect(daysOf(2026, 12, 6)[0]).toEqual([0, 0, 0, 1, 2, 3, 4]);
  });

  it('are four to six', () => {
    expect(daysOf(2026, 2).length).toBe(4);
    expect(daysOf(2026, 8).length).toBe(6);
    expect(daysOf(2026, 2, 1).length).toBe(5);
  });

  it('hold each day of the month once, whatever the start', () => {
    for (let start = 0; start < 7; start++) {
      for (let month = 1; month <= 12; month++) {
        const days = ([] as number[]).concat(...daysOf(2024, month, start as GlassWeekday)).filter(day => day > 0);
        expect(days).toEqual(Array.from({ length: daysInMonth(2024, month) }, (_, index) => index + 1));
      }
    }
  });
});

describe('the limits of a calendar', () => {
  const limits = { min: on(2026, 3, 10), max: on(2026, 5, 5) };

  it('hold the first and the last day themselves', () => {
    expect(isDateUsable(on(2026, 3, 10), limits)).toBe(true);
    expect(isDateUsable(on(2026, 3, 9), limits)).toBe(false);
    expect(isDateUsable(on(2026, 5, 5), limits)).toBe(true);
    expect(isDateUsable(on(2026, 5, 6), limits)).toBe(false);
    expect(isDateUsable(on(2026, 4, 1), { ...limits, isDisabled: date => date.day === 1 })).toBe(false);
  });

  it('hold a month that has a day in them', () => {
    expect([2, 3, 4, 5, 6].map(month => isMonthInLimits({ year: 2026, month }, limits))).toEqual([false, true, true, true, false]);
  });
});

describe('the keys of a calendar', () => {
  // A Tuesday.
  const date = on(2026, 12, 22);

  it('move by a day the way the layout runs', () => {
    expect(dateAfterKey(press('ArrowRight'), date)).toEqual(on(2026, 12, 23));
    expect(dateAfterKey(press('ArrowLeft'), date)).toEqual(on(2026, 12, 21));
    expect(dateAfterKey(press('ArrowRight', { rightToLeft: true }), date)).toEqual(on(2026, 12, 21));
    expect(dateAfterKey(press('ArrowRight'), on(2026, 12, 31))).toEqual(on(2027, 1, 1));
  });

  it('move by a week, and with Shift by a month', () => {
    expect(dateAfterKey(press('ArrowDown'), date)).toEqual(on(2026, 12, 29));
    expect(dateAfterKey(press('ArrowUp'), date)).toEqual(on(2026, 12, 15));
    expect(dateAfterKey(press('ArrowDown', { shift: true }), on(2027, 1, 31))).toEqual(on(2027, 2, 28));
    expect(dateAfterKey(press('ArrowUp', { shift: true }), date)).toEqual(on(2026, 11, 22));
  });

  it('go to the ends of the week, wherever it begins', () => {
    expect(dateAfterKey(press('Home'), date)).toEqual(on(2026, 12, 20));
    expect(dateAfterKey(press('End'), date)).toEqual(on(2026, 12, 26));
    expect(dateAfterKey(press('Home'), date, {}, 1)).toEqual(on(2026, 12, 21));
    expect(dateAfterKey(press('End'), date, {}, 1)).toEqual(on(2026, 12, 27));
  });

  it('pass over days out of use, on in the same way', () => {
    const weekdaysOnly = { isDisabled: (day: GlassDate) => weekdayOf(day) === 0 || weekdayOf(day) === 6 };
    expect(dateAfterKey(press('ArrowRight'), on(2026, 12, 25), weekdaysOnly)).toEqual(on(2026, 12, 28));
    expect(dateAfterKey(press('End'), date, weekdaysOnly)).toEqual(on(2026, 12, 25));
    expect(dateAfterKey(press('ArrowDown'), date, { isDisabled: day => day.day === 29 })).toEqual(on(2027, 1, 5));
  });

  it('stay where nothing further on can be picked', () => {
    const december = { min: on(2026, 12, 1), max: on(2026, 12, 31) };
    expect(dateAfterKey(press('ArrowRight'), on(2026, 12, 31), december)).toEqual(on(2026, 12, 31));
    expect(dateAfterKey(press('ArrowDown'), on(2026, 12, 28), december)).toEqual(on(2026, 12, 28));
    expect(dateAfterKey(press('ArrowDown', { shift: true }), on(2026, 12, 10), december)).toEqual(on(2026, 12, 31));
    expect(dateAfterKey(press('ArrowDown', { shift: true }), on(2026, 12, 31), december)).toEqual(on(2026, 12, 31));
    expect(dateAfterKey(press('ArrowRight'), date, { isDisabled: () => true })).toEqual(date);
  });

  it('come back from an end out of use, but not past where they began', () => {
    const limits = { max: on(2026, 12, 31), isDisabled: (day: GlassDate) => day.day > 25 };
    expect(dateAfterKey(press('ArrowDown', { shift: true }), date, limits)).toEqual(on(2026, 12, 25));
    expect(dateAfterKey(press('ArrowDown', { shift: true }), on(2026, 12, 25), limits)).toEqual(on(2026, 12, 25));
  });

  it('are no others', () => {
    expect(dateAfterKey(press('Enter'), date)).toBeUndefined();
    expect(dateAfterKey(press('ArrowRight', { modified: true }), date)).toBeUndefined();
  });
});
