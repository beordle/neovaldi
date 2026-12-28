import 'jasmine/src/jasmine';
import {
  GLASS_FLUID_SHELL_PALETTES,
  GLASS_FLUID_SHELL_TOKENS_DARK,
  GLASS_FLUID_SHELL_TOKENS_LIGHT,
  computeFluidShellGridLayout,
  fluidShellCellRect,
  fluidShellIndexAt,
  fluidShellPaletteFor,
  fluidShellRectAround,
  fluidShellTailRect,
  fluidShellTokens,
} from '../src/GlassFluidShellTokens';

describe('GlassFluidShellTokens', () => {
  it('resolves distinct light and dark token presets and applies partial overrides', () => {
    const dark = fluidShellTokens(true);
    const light = fluidShellTokens(false);
    expect(dark.inactiveScrim).toBe(GLASS_FLUID_SHELL_TOKENS_DARK.inactiveScrim);
    expect(light.inactiveScrim).toBe(GLASS_FLUID_SHELL_TOKENS_LIGHT.inactiveScrim);
    expect(light.shellOptics.glassTint).not.toBe(dark.shellOptics.glassTint);

    const custom = fluidShellTokens(false, {
      columns: 2,
      shellOptics: { ...light.shellOptics, refractStrength: 14 },
    });
    expect(custom.columns).toBe(2);
    expect(custom.shellOptics.refractStrength).toBe(14);
    expect(custom.shellOptics.glassMaterial).toBe('crystal');
  });

  it('computes responsive 3-column compact and 4-column wide layouts with accurate cell rects', () => {
    const tokens = fluidShellTokens(false);
    const compact = computeFluidShellGridLayout(390, 7, tokens);
    expect(compact.columns).toBe(3);
    expect(compact.rows).toBe(3);
    expect(compact.cellWidth).toBeGreaterThan(90);
    expect(compact.cellHeight).toBe(Math.round(compact.cellWidth * tokens.aspectRatio));

    const wide = computeFluidShellGridLayout(720, 7, tokens);
    expect(wide.columns).toBe(4);
    expect(wide.rows).toBe(2);

    const c0 = fluidShellCellRect(compact, 0);
    const c4 = fluidShellCellRect(compact, 4);
    expect(c0.left).toBe(tokens.margin);
    expect(c4.left).toBeCloseTo(c0.left + compact.cellWidth + tokens.gap, 4);
    expect(c4.top).toBeCloseTo(c0.top + compact.cellHeight + tokens.gap, 4);
  });

  it('hit-tests coordinates back to the owning card and clamps out-of-bounds indices', () => {
    const tokens = fluidShellTokens(true);
    const layout = computeFluidShellGridLayout(390, 5, tokens);
    for (let i = 0; i < 5; i++) {
      const r = fluidShellCellRect(layout, i);
      expect(fluidShellIndexAt(layout, 5, r.left + r.width / 2, r.top + r.height / 2)).toBe(i);
    }
    expect(fluidShellIndexAt(layout, 5, -100, -100)).toBe(0);
    expect(fluidShellIndexAt(layout, 5, 9999, 9999)).toBe(4);
  });

  it('wraps active cards concentrically and keeps the resting tail strictly inside the shell', () => {
    const tokens = fluidShellTokens(false);
    const cell = { left: 100, top: 200, width: 110, height: 165 };
    const shell = fluidShellRectAround(cell, tokens);
    expect(shell.left).toBeLessThan(cell.left - tokens.rimWidth);
    expect(shell.top).toBeLessThan(cell.top - tokens.rimWidth);
    expect(shell.width).toBeGreaterThan(cell.width + tokens.rimWidth * 2);
    expect(shell.height).toBeGreaterThan(cell.height + tokens.rimWidth * 2);

    const tail = fluidShellTailRect(shell, tokens);
    expect(tail.left).toBe(shell.left + tokens.tailInset);
    expect(tail.top).toBe(shell.top + tokens.tailInset);
    expect(tail.width).toBe(shell.width - tokens.tailInset * 2);
    expect(tail.height).toBe(shell.height - tokens.tailInset * 2);
  });

  it('maps stable item seeds deterministically to curated editorial palettes', () => {
    const a = fluidShellPaletteFor('site-alpha');
    const b = fluidShellPaletteFor('site-alpha');
    expect(a).toBe(b);
    expect(GLASS_FLUID_SHELL_PALETTES).toContain(a);
  });
});
