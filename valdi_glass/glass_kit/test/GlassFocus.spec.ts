import { FOCUS_RING_GAP, FOCUS_RING_WIDTH, GlassFocusFrame, GlassFocusStore, focusRingGeometry } from 'glass_kit/src/GlassFocus';
import { GlassKeyPress, GlassKeys } from 'glass_kit/src/GlassKeys';
import 'jasmine/src/jasmine';

const OUTSET = FOCUS_RING_GAP + FOCUS_RING_WIDTH;
const BUTTON: GlassFocusFrame = { x: 100, y: 200, width: 120, height: 44, cornerRadius: 22 };

describe('focusRingGeometry', () => {
  it('stands clear of the control by the gap and the ring width, all round', () => {
    const ring = focusRingGeometry(BUTTON);
    expect(ring.left).toBe(100 - OUTSET);
    expect(ring.top).toBe(200 - OUTSET);
    expect(ring.width).toBe(120 + OUTSET * 2);
    expect(ring.height).toBe(44 + OUTSET * 2);
  });

  it('is concentric with the corners of the control', () => {
    expect(focusRingGeometry({ ...BUTTON, cornerRadius: 12 }).borderRadius).toBe(12 + OUTSET);
  });

  it('draws a capsule around a capsule', () => {
    const ring = focusRingGeometry(BUTTON);
    expect(ring.borderRadius).toBe(ring.height / 2);
  });

  it('is no rounder than a capsule, whatever radius the control was given', () => {
    const ring = focusRingGeometry({ ...BUTTON, cornerRadius: 999 });
    expect(ring.borderRadius).toBe(ring.height / 2);
  });

  it('rounds its corners a little around a square control', () => {
    expect(focusRingGeometry({ ...BUTTON, cornerRadius: 0 }).borderRadius).toBe(OUTSET + 2);
  });

  it('takes the gap and the width it is given', () => {
    const ring = focusRingGeometry({ ...BUTTON, cornerRadius: 8 }, 4, 3);
    expect(ring.left).toBe(93);
    expect(ring.width).toBe(134);
    expect(ring.borderRadius).toBe(15);
  });
});

describe('GlassFocusStore', () => {
  it('tells its readers when the focused control moves, and not when it is reported where it was', () => {
    const store = new GlassFocusStore();
    let told = 0;
    store.subscribe(() => told++);
    store.report(BUTTON);
    store.report({ ...BUTTON });
    expect(told).toBe(1);
    store.report({ ...BUTTON, y: 180 });
    expect(told).toBe(2);
    expect(store.current?.y).toBe(180);
  });

  it('tells its readers once when focus stops being shown', () => {
    const store = new GlassFocusStore();
    store.report(BUTTON);
    let told = 0;
    store.subscribe(() => told++);
    store.report(undefined);
    store.report(undefined);
    expect(told).toBe(1);
    expect(store.current).toBeUndefined();
  });
});

const ESCAPE: GlassKeyPress = { key: 'Escape', shift: false, modified: false };

describe('GlassKeys', () => {
  it('asks the handler added last first, and stops at the one that acts', () => {
    const keys = new GlassKeys();
    const asked: string[] = [];
    keys.handle(() => {
      asked.push('page');
      return true;
    });
    keys.handle(() => {
      asked.push('sheet');
      return true;
    });
    expect(keys.dispatch(ESCAPE)).toBe(true);
    expect(asked).toEqual(['sheet']);
  });

  it('passes a press on to the handlers under one that did not act', () => {
    const keys = new GlassKeys();
    const asked: string[] = [];
    keys.handle(press => {
      asked.push('page');
      return press.key === 'ArrowLeft';
    });
    keys.handle(press => {
      asked.push('sheet');
      return press.key === 'Escape';
    });
    expect(keys.dispatch({ key: 'ArrowLeft', shift: false, modified: false })).toBe(true);
    expect(asked).toEqual(['sheet', 'page']);
  });

  it('says that nobody acted', () => {
    const keys = new GlassKeys();
    expect(keys.dispatch(ESCAPE)).toBe(false);
    keys.handle(() => false);
    expect(keys.dispatch(ESCAPE)).toBe(false);
  });

  it('closes surfaces from the top down: a handler taken out is asked no more', () => {
    const keys = new GlassKeys();
    const closed: string[] = [];
    const closeAlert = keys.handle(() => {
      closed.push('alert');
      return true;
    });
    const closeMenu = keys.handle(() => {
      closed.push('menu');
      closeMenu();
      return true;
    });
    keys.dispatch(ESCAPE);
    keys.dispatch(ESCAPE);
    expect(closed).toEqual(['menu', 'alert']);
    closeAlert();
    expect(keys.depth).toBe(0);
    expect(keys.dispatch(ESCAPE)).toBe(false);
  });

  it('takes out the handler it was asked to when the same one is in twice', () => {
    const keys = new GlassKeys();
    const handler = (): boolean => true;
    const first = keys.handle(handler);
    keys.handle(handler);
    first();
    first();
    expect(keys.depth).toBe(1);
  });

  it('asks only those who asked for it about a press that comes while a field is edited', () => {
    const keys = new GlassKeys();
    const asked: string[] = [];
    keys.handle(() => asked.push('palette') > 0, { whileEditing: true });
    keys.handle(() => asked.push('page') > 0);
    keys.handleFocused(() => true, () => asked.push('focused') > 0);
    const down: GlassKeyPress = { key: 'ArrowDown', shift: false, modified: false, focus: 1 };
    expect(keys.dispatch({ ...down, editing: true })).toBe(true);
    expect(asked).toEqual(['palette']);
    keys.dispatch(down);
    expect(asked).toEqual(['palette', 'focused']);
  });

  it('claims the keys of an edited field while any handler asks for them', () => {
    const claims: boolean[] = [];
    const keys = new GlassKeys(undefined, claimed => claims.push(claimed));
    keys.handle(() => false);
    expect(claims).toEqual([]);
    const first = keys.handle(() => false, { whileEditing: true });
    const second = keys.handle(() => false, { whileEditing: true });
    first();
    first();
    expect(claims).toEqual([true]);
    second();
    expect(claims).toEqual([true, false]);
  });

  it('connects to the host once, when the first handler is added, and is given its presses', () => {
    let connections = 0;
    let fromHost: ((press: GlassKeyPress) => void) | undefined;
    const keys = new GlassKeys(dispatch => {
      connections++;
      fromHost = dispatch;
    });
    expect(connections).toBe(0);
    const seen: string[] = [];
    keys.handle(press => {
      seen.push(press.key);
      return true;
    });
    keys.handle(() => false);
    expect(connections).toBe(1);
    fromHost?.(ESCAPE);
    expect(seen).toEqual(['Escape']);
  });
});
