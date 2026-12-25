import {
  GLASS_COVER_FLOW_PALETTES,
  computeCoverFlowLayout,
  coverFlowCardPose,
  coverFlowMonogram,
  coverFlowNearestIndex,
  coverFlowPaletteFor,
  coverFlowProjectedIndex,
} from 'glass_kit/src/GlassCoverFlowMath';
import 'jasmine/src/jasmine';

describe('GlassCoverFlowMath', () => {
  it('computes centered layout metrics from viewport width', () => {
    const layout = computeCoverFlowLayout(390);
    expect(layout.cardWidth).toBe(242);
    expect(layout.cardHeight).toBe(Math.round(242 * 1.12));
    expect(layout.gap).toBe(16);
    expect(layout.stride).toBe(258);
    expect(layout.sidePadding).toBe(74);
  });

  it('produces symmetric depth poses around the centered card', () => {
    const stride = 250;
    const center = coverFlowCardPose(1, stride, stride, false);
    const left = coverFlowCardPose(0, stride, stride, false);
    const right = coverFlowCardPose(2, stride, stride, false);

    expect(center.focus).toBeCloseTo(1, 5);
    expect(center.scale).toBeCloseTo(1, 5);
    expect(center.rotation).toBeCloseTo(0, 5);
    expect(center.translationY).toBeCloseTo(0, 5);
    expect(center.opacity).toBeCloseTo(1, 5);

    expect(left.scale).toBeCloseTo(right.scale, 5);
    expect(left.translationY).toBeCloseTo(right.translationY, 5);
    expect(left.rotation).toBeCloseTo(-right.rotation, 5);
    expect(left.rotation).toBeLessThan(0);
    expect(right.rotation).toBeGreaterThan(0);
  });

  it('suppresses rotation and vertical drop when reducedMotion is enabled', () => {
    const side = coverFlowCardPose(2, 0, 250, false, { reducedMotion: true });
    expect(side.rotation).toBe(0);
    expect(side.translationY).toBe(0);
    expect(side.scale).toBeLessThan(1);
  });

  it('projects fling velocity to the next snap index within bounds', () => {
    expect(coverFlowNearestIndex(240, 250, 5)).toBe(1);
    expect(coverFlowProjectedIndex(100, 1200, 250, 5)).toBe(1);
    expect(coverFlowProjectedIndex(0, -1500, 250, 5)).toBe(0);
    expect(coverFlowProjectedIndex(1000, 2000, 250, 5)).toBe(4);
  });

  it('selects deterministic palettes and monograms', () => {
    const p1 = coverFlowPaletteFor('album-42');
    const p2 = coverFlowPaletteFor('album-42');
    expect(p1).toBe(p2);
    expect(GLASS_COVER_FLOW_PALETTES).toContain(p1);
    expect(coverFlowMonogram('Vela Music')).toBe('VE');
    expect(coverFlowMonogram('Vela', 'X')).toBe('X');
  });
});
