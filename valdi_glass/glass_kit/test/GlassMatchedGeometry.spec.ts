import {
  GlassGeometryNamespace,
  MATCHED_SPRING_LIQUID,
  createRectSpring,
  rectSpringSettled,
  stepRectSpring,
} from 'glass_kit/src/GlassMatchedGeometry';
import 'jasmine/src/jasmine';

describe('GlassMatchedGeometry', () => {
  it('converges a 5-DOF rect spring onto a moving live target anchor', () => {
    const start = { x: 240, y: 740, width: 120, height: 42, radius: 21 };
    let state = createRectSpring(start, { vy: -320 });
    let target = { x: 180, y: 620, width: 180, height: 44, radius: 22 };

    for (let frame = 0; frame < 90; frame++) {
      // Simulate the target scrolling upward mid-flight
      if (frame < 15) {
        target = { ...target, y: target.y - 3 };
      }
      state = stepRectSpring(state, target, 1 / 60, MATCHED_SPRING_LIQUID);
    }

    expect(rectSpringSettled(state, target, MATCHED_SPRING_LIQUID)).toBe(true);
    expect(state.x).toBeCloseTo(target.x, 0);
    expect(state.y).toBeCloseTo(target.y, 0);
    expect(state.width).toBeCloseTo(target.width, 0);
    expect(state.height).toBeCloseTo(target.height, 0);
  });

  it('tracks live anchors and guards flight completion by token', () => {
    const ns = new GlassGeometryNamespace();
    ns.reportAnchor('msg-1', { x: 100, y: 500, width: 200, height: 46, radius: 20 });
    expect(ns.anchorOf('msg-1')?.y).toBe(500);

    const token1 = ns.launch({
      id: 'msg-1',
      from: { x: 200, y: 760, width: 80, height: 40, radius: 20 },
      payload: { text: 'hello' },
    }, 1000);
    expect(ns.isInFlight('msg-1')).toBe(true);

    // Re-launch supersedes old token
    const token2 = ns.launch({
      id: 'msg-1',
      from: { x: 200, y: 760, width: 90, height: 40, radius: 20 },
      payload: { text: 'world' },
    }, 1050);
    ns.complete('msg-1', token1);
    expect(ns.isInFlight('msg-1')).toBe(true);

    ns.complete('msg-1', token2);
    expect(ns.isInFlight('msg-1')).toBe(false);
  });
});
