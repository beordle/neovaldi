import 'jasmine/src/jasmine';
import {
  COLOR_GRID,
  COLOR_GRID_COLUMNS,
  COLOR_GRID_ROWS,
  acrossGradient,
  colorGridPlace,
  hsvKept,
  hsvOf,
  hsvToHex,
  parseHex,
} from 'glass_kit/src/GlassHsv';
import { planePointAfter } from 'glass_kit/src/GlassPlanePoint';

describe('GlassHsv', () => {
  it('goes from a colour to hue, saturation and brightness and back', () => {
    for (const hex of ['#FF0000', '#00FF00', '#0000FF', '#0A84FF', '#7F3311', '#FFFFFF', '#000000', '#808080']) {
      expect(hsvToHex(hsvOf(hex))).toBe(hex);
    }
  });

  it('keeps the hue of a colour that has none of its own', () => {
    const kept = hsvKept({ hue: 0.6, saturation: 0.8, brightness: 0 }, '#000000');
    expect(kept.hue).toBe(0.6);
    expect(hsvKept({ hue: 0.6, saturation: 0, brightness: 0.5 }, hsvToHex({ hue: 0.6, saturation: 0, brightness: 0.5 })).hue).toBe(0.6);
  });

  it('follows a colour that was changed from outside', () => {
    expect(hsvToHex(hsvKept({ hue: 0.6, saturation: 0.8, brightness: 1 }, '#30D158'))).toBe('#30D158');
  });

  it('reads a colour as it is typed', () => {
    expect(parseHex('#0a84ff')).toBe('#0A84FF');
    expect(parseHex(' 0A84FF ')).toBe('#0A84FF');
    expect(parseHex('fa0')).toBe('#FFAA00');
    expect(parseHex('#12345')).toBeUndefined();
    expect(parseHex('#GG0000')).toBeUndefined();
    expect(parseHex('')).toBeUndefined();
  });

  it('has a grid of distinct places, each found by its colour', () => {
    expect(COLOR_GRID.length).toBe(COLOR_GRID_ROWS);
    COLOR_GRID.forEach(row => {
      expect(row.length).toBe(COLOR_GRID_COLUMNS);
      row.forEach(color => {
        const place = colorGridPlace(color);
        expect(place).toBeDefined();
        expect(parseHex(color)).toBe(color);
      });
    });
    expect(colorGridPlace('#123457')).toBeUndefined();
  });

  it('gives a gradient from the left its colours from the right, the way Valdi counts 90 degrees', () => {
    expect(acrossGradient('#111111', '#222222', '#333333')).toBe('linear-gradient(90deg, #333333, #222222, #111111)');
  });
});

describe('planePointAfter', () => {
  const step = { x: 0.1, y: 0.25 };

  it('moves by a step and stops at the edges', () => {
    expect(planePointAfter({ key: 'ArrowRight', shift: false, modified: false }, { x: 0.5, y: 0.5 }, step)).toEqual({ x: 0.6, y: 0.5 });
    expect(planePointAfter({ key: 'ArrowUp', shift: false, modified: false }, { x: 0.5, y: 0.1 }, step)).toEqual({ x: 0.5, y: 0 });
  });

  it('leaves other keys alone', () => {
    expect(planePointAfter({ key: 'Enter', shift: false, modified: false }, { x: 0.5, y: 0.5 }, step)).toBeUndefined();
    expect(planePointAfter({ key: 'ArrowRight', shift: false, modified: true }, { x: 0.5, y: 0.5 }, step)).toBeUndefined();
  });
});
