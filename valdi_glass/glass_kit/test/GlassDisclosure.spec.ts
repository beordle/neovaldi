import 'jasmine/src/jasmine';
import {
  GlassDisclosurePhase,
  transitionDisclosureOnToggle,
} from 'glass_kit/src/GlassDisclosurePhase';
import { resolveEdgeFadeScrim } from 'glass_kit/src/GlassEdgeFade';

describe('transitionDisclosureOnToggle', () => {
  it('enters measuring from closed on first open so onLayout delivers natural height', () => {
    const step = transitionDisclosureOnToggle({ _tag: 'closed' }, true, 0);
    expect(step.nextPhase).toEqual({ _tag: 'measuring' });
    expect(step.springAfterLayout).toBeUndefined();
  });

  it('re-enters measuring from closed even when a prior height was cached', () => {
    const step = transitionDisclosureOnToggle({ _tag: 'closed' }, true, 128);
    expect(step.nextPhase).toEqual({ _tag: 'measuring' });
    expect(step.springAfterLayout).toBeUndefined();
  });

  it('anchors explicit numeric height before springing open -> closed', () => {
    const step = transitionDisclosureOnToggle({ _tag: 'open' }, false, 180);
    expect(step.nextPhase).toEqual({ _tag: 'anchoring', height: 180 });
    expect(step.springAfterLayout).toEqual({ open: false, height: 180 });
  });

  it('closes immediately when open has no measured height', () => {
    const step = transitionDisclosureOnToggle({ _tag: 'open' }, false, 0);
    expect(step.nextPhase).toEqual({ _tag: 'closed' });
    expect(step.springAfterLayout).toBeUndefined();
  });

  it('reverses an in-flight close directly without re-measuring', () => {
    const closing: GlassDisclosurePhase = { _tag: 'animating', targetOpen: false, height: 140 };
    const step = transitionDisclosureOnToggle(closing, true, 140);
    expect(step.nextPhase).toBeUndefined();
    expect(step.springAfterLayout).toEqual({ open: true, height: 140 });
  });

  it('reverses an in-flight open directly without re-anchoring', () => {
    const opening: GlassDisclosurePhase = { _tag: 'animating', targetOpen: true, height: 140 };
    const step = transitionDisclosureOnToggle(opening, false, 140);
    expect(step.nextPhase).toBeUndefined();
    expect(step.springAfterLayout).toEqual({ open: false, height: 140 });
  });

  it('cancels measuring back to closed when toggled off before first layout arrives', () => {
    const step = transitionDisclosureOnToggle({ _tag: 'measuring' }, false, 0);
    expect(step.nextPhase).toEqual({ _tag: 'closed' });
    expect(step.springAfterLayout).toBeUndefined();
  });
});

describe('resolveEdgeFadeScrim', () => {
  it('produces monotonic top ramp and soft light veil by default', () => {
    const top = resolveEdgeFadeScrim({ edge: 'top', height: 72 });
    expect(top.top).toBe(0);
    expect(top.bottom).toBeUndefined();
    expect(top.varBlurGradY0).toBe(0.04);
    expect(top.varBlurGradY1).toBe(1.0);
    expect(top.varBlurMaxLod).toBe(2.6);
    expect(top.glassTint).toBe('rgba(245, 247, 253, 0.32)');
  });

  it('produces inverted bottom ramp and dark veil with custom offset', () => {
    const bottom = resolveEdgeFadeScrim({ edge: 'bottom', height: 84, offset: 16, dark: true });
    expect(bottom.top).toBeUndefined();
    expect(bottom.bottom).toBe(16);
    expect(bottom.varBlurGradY0).toBe(0.92);
    expect(bottom.varBlurGradY1).toBe(0.0);
    expect(bottom.glassTint).toBe('rgba(14, 17, 23, 0.28)');
  });

  it('respects explicit rgba tintColor override', () => {
    const custom = resolveEdgeFadeScrim({
      edge: 'top',
      height: 60,
      tintColor: 'rgba(20, 30, 40, 0.5)',
      maxLod: 3.0,
    });
    expect(custom.glassTint).toBe('rgba(20, 30, 40, 0.5)');
    expect(custom.varBlurMaxLod).toBe(3.0);
  });
});
