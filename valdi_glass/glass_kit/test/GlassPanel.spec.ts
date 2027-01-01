import 'jasmine/src/jasmine';
import { KEYBOARD_GAP } from 'glass_kit/src/GlassKeyboard';
import { GlassPanelSource, GlassPanelStore, panelLift } from 'glass_kit/src/GlassPanelStore';

function source(): GlassPanelSource {
  return { panelSize: () => ({ width: 10, height: 10 }), renderPanel: () => {} };
}
const ANCHOR = { x: 0, y: 0, width: 44, height: 44 };

describe('GlassPanelStore', () => {
  it('has one panel open, whoever opened it last', () => {
    const store = new GlassPanelStore();
    const [first, second] = [source(), source()];
    store.present(first, ANCHOR);
    store.present(second, ANCHOR);
    expect(store.isOpenFor(first)).toBe(false);
    expect(store.isOpenFor(second)).toBe(true);
  });

  it('is closed by its own control and not by another', () => {
    const store = new GlassPanelStore();
    const [first, second] = [source(), source()];
    store.present(first, ANCHOR);
    store.dismiss(second);
    expect(store.isOpenFor(first)).toBe(true);
    store.dismiss(first);
    expect(store.isOpenFor(first)).toBe(false);
    // Kept while it leaves the screen.
    expect(store.current?.source).toBe(first);
  });

  it('tells its readers of a change only while it shows it', () => {
    const store = new GlassPanelStore();
    const [first, second] = [source(), source()];
    store.present(first, ANCHOR);
    let told = 0;
    store.subscribe(() => told++);
    store.update(second);
    expect(told).toBe(0);
    store.update(first);
    expect(told).toBe(1);
    store.dismiss();
    told = 0;
    store.update(first);
    expect(told).toBe(0);
  });
});

describe('panelLift', () => {
  const bounds = { width: 400, height: 800, top: 50, bottom: 0, side: 12 };
  const keyboard = { top: 500, cover: 300, fieldBottom: 0 };

  it('moves a panel over the keyboard, and one clear of it not at all', () => {
    expect(panelLift(300, 600, keyboard, bounds)).toBe(100 + KEYBOARD_GAP);
    expect(panelLift(100, 400, keyboard, bounds)).toBe(0);
    expect(panelLift(300, 600, undefined, bounds)).toBe(0);
  });

  it('does not move it past the top', () => {
    expect(panelLift(100, 790, keyboard, bounds)).toBe(50);
  });
});
