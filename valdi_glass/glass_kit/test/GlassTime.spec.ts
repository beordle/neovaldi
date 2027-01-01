import 'jasmine/src/jasmine';
import { clockRowsOf, clockText, compareTimes, hourTitles, minuteTitles, sameTime, timeAfterTurn } from 'glass_kit/src/GlassTime';

describe('GlassTime', () => {
  it('writes and orders times', () => {
    expect(clockText({ hour: 9, minute: 5 })).toBe('09:05');
    expect(compareTimes({ hour: 9, minute: 59 }, { hour: 10, minute: 0 })).toBeLessThan(0);
    expect(sameTime({ hour: 1, minute: 2 }, { hour: 1, minute: 2 })).toBe(true);
    expect(sameTime(undefined, { hour: 0, minute: 0 })).toBe(false);
  });

  it('counts hours to 24 from 00, and to 12 from 12', () => {
    expect(hourTitles(24)[0]).toBe('00');
    expect(hourTitles(24).length).toBe(24);
    expect(hourTitles(12).slice(0, 2)).toEqual(['12', '1']);
    expect(minuteTitles(15)).toEqual(['00', '15', '30', '45']);
  });

  it('gives back every time of the day from its rows', () => {
    for (const cycle of [12, 24] as const) {
      for (let hour = 0; hour < 24; hour++) {
        const time = { hour, minute: 30 };
        expect(timeAfterTurn(time, clockRowsOf(time, cycle, 5), cycle, 5)).toEqual(time);
      }
    }
  });

  it('keeps the half of the day as the hour is turned, and the hour as the half is', () => {
    expect(timeAfterTurn({ hour: 20, minute: 0 }, { hour: 0 }, 12, 1)).toEqual({ hour: 12, minute: 0 });
    expect(timeAfterTurn({ hour: 0, minute: 0 }, { period: 1 }, 12, 1)).toEqual({ hour: 12, minute: 0 });
  });

  it('shows a minute between two rows on the nearer, and leaves it until the minutes are turned', () => {
    expect(clockRowsOf({ hour: 9, minute: 41 }, 24, 15).minute).toBe(3);
    expect(clockRowsOf({ hour: 9, minute: 59 }, 24, 15).minute).toBe(3);
    expect(timeAfterTurn({ hour: 9, minute: 41 }, { hour: 10 }, 24, 15)).toEqual({ hour: 10, minute: 41 });
    expect(timeAfterTurn({ hour: 9, minute: 41 }, { minute: 2 }, 24, 15)).toEqual({ hour: 9, minute: 30 });
  });
});
