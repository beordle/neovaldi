import { glassChipLook } from 'glass_kit/src/GlassChipLook';
import { gaugeFill, sheetPresence, steppedValue, uprightOverdrag, uprightValueAt } from 'glass_kit/src/GlassGeometry';
import { darkGlassTheme, lightGlassTheme } from 'glass_kit/src/GlassTheme';
import 'jasmine/src/jasmine';

describe('a stepped value', () => {
  it('moves by one step either way', () => {
    expect(steppedValue(7, 1, 0, 10)).toBe(8);
    expect(steppedValue(7, -1, 0, 10)).toBe(6);
    expect(steppedValue(4, 2, 0, 10, 2)).toBe(8);
  });

  it('stops at either end, where a step leaves it as it is', () => {
    expect(steppedValue(10, 1, 0, 10)).toBe(10);
    expect(steppedValue(0, -1, 0, 10)).toBe(0);
    expect(steppedValue(9, 5, 0, 10)).toBe(10);
  });

  it('does not step past an end the steps do not land on', () => {
    // From 0 in threes: 0, 3, 6, 9. 10 is not on the grid.
    expect(steppedValue(9, 1, 0, 10, 3)).toBe(9);
  });

  it('arrives at 1 after ten tenths, and not beside it', () => {
    let value = 0;
    for (let i = 0; i < 10; i++) {
      value = steppedValue(value, 1, 0, 1, 0.1);
    }
    expect(value).toBe(1);
    expect(steppedValue(0.3, -1, 0, 1, 0.1)).toBe(0.2);
  });

  it('brings a value that is off the grid or out of range onto it', () => {
    expect(steppedValue(4.4, 0, 0, 10)).toBe(4);
    expect(steppedValue(40, 0, 0, 10)).toBe(10);
    expect(steppedValue(-3, 1, 2, 8)).toBe(2);
  });

  it('counts its steps from the least value', () => {
    expect(steppedValue(5, 1, 5, 20, 5)).toBe(10);
    expect(steppedValue(1.5, 1, 1.5, 3, 0.5)).toBe(2);
  });

  it('only clamps when there is no step to take', () => {
    expect(steppedValue(4.4, 1, 0, 10, 0)).toBe(4.4);
    expect(steppedValue(12, 1, 0, 10, 0)).toBe(10);
  });
});

describe('the fill of a gauge', () => {
  it('is the value in whole percent', () => {
    expect(gaugeFill(0.45)).toBe(45);
    expect(gaugeFill(0.456)).toBe(46);
    expect(gaugeFill(1)).toBe(100);
  });

  it('never quite empties', () => {
    expect(gaugeFill(0)).toBe(4);
    expect(gaugeFill(0.02)).toBe(4);
    expect(gaugeFill(0, 0)).toBe(0);
  });

  it('stays inside the bar', () => {
    expect(gaugeFill(1.4)).toBe(100);
    expect(gaugeFill(-1)).toBe(4);
  });

  it('is what the gallery drew for each level of its stepper and each quarter of its progress', () => {
    for (let level = 0; level <= 10; level++) {
      expect(gaugeFill(level / 10)).toBe(Math.max(4, level * 10));
    }
    for (const progress of [0.2, 0.45, 0.7, 0.95, 1]) {
      expect(gaugeFill(progress)).toBe(Math.max(4, Math.round(progress * 100)));
    }
  });
});

describe('an upright bar under a finger', () => {
  it('is full at its top and empty at its bottom', () => {
    expect(uprightValueAt(0, 160)).toBe(1);
    expect(uprightValueAt(160, 160)).toBe(0);
    expect(uprightValueAt(40, 160)).toBe(0.75);
  });

  it('keeps its value inside the bar when the finger leaves it', () => {
    expect(uprightValueAt(-30, 160)).toBe(1);
    expect(uprightValueAt(200, 160)).toBe(0);
    expect(uprightValueAt(10, 0)).toBe(0);
  });

  it('is overdragged by how far the finger is past an end, with the sign of the end', () => {
    expect(uprightOverdrag(-30, 160)).toBe(30);
    expect(uprightOverdrag(200, 160)).toBe(-40);
    expect(uprightOverdrag(80, 160)).toBe(0);
    expect(uprightOverdrag(0, 160)).toBe(0);
    expect(uprightOverdrag(160, 160)).toBe(0);
  });
});

describe('how much of itself a dragged sheet shows', () => {
  it('is all of it at rest and when stretched upward', () => {
    expect(sheetPresence(true, 0, 236)).toBe(1);
    expect(sheetPresence(true, -40, 236)).toBe(1);
  });

  it('falls with the drag and is nothing once the sheet is dragged its own height, or closed', () => {
    expect(sheetPresence(true, 59, 236)).toBe(0.75);
    expect(sheetPresence(true, 400, 236)).toBe(0);
    expect(sheetPresence(false, 0, 236)).toBe(0);
    expect(sheetPresence(true, 0, 0)).toBe(0);
  });
});

describe('the look of a chip', () => {
  for (const theme of [darkGlassTheme(), lightGlassTheme()]) {
    it(`carries the accent as glass when chosen (${theme.accent})`, () => {
      const chosen = glassChipLook(theme, true, true);
      expect(chosen.glassTint).toBe(theme.accentTint);
      expect(chosen.content).toBe(theme.onAccentTint);
      expect(chosen.marked).toBe(true);
      expect(chosen.contentOpacity).toBeUndefined();
      const resting = glassChipLook(theme, false, true);
      expect(resting.glassTint).toBe(theme.surfaceTint);
      expect(resting.content).toBe(theme.primaryText);
      expect(resting.marked).toBe(false);
      expect(chosen.refractStrength).toBeGreaterThan(resting.refractStrength);
      expect(chosen.rimIntensity).toBeGreaterThan(resting.rimIntensity);
    });

    it(`keeps its mark and loses the accent when it is out of use (${theme.accent})`, () => {
      const chosen = glassChipLook(theme, true, false);
      expect(chosen.marked).toBe(true);
      expect(chosen.glassTint).toBe(theme.surfaceTint);
      expect(chosen.content).toBe(theme.primaryText);
      expect(chosen.contentOpacity).toBe(theme.disabledOpacity);
      // But for its mark, a chip out of use looks the same chosen or not.
      expect({ ...chosen, marked: false }).toEqual(glassChipLook(theme, false, false));
    });
  }
});
