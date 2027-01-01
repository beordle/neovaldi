import 'jasmine/src/jasmine';
import {
  GlassDisclosurePhase,
  transitionDisclosureOnToggle,
} from 'glass_kit/src/GlassDisclosurePhase';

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
