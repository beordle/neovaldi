import { GlassFocusGroup } from 'glass_kit/src/GlassFocusGroup';
import { GlassKeyPress, GlassKeys } from 'glass_kit/src/GlassKeys';
import 'jasmine/src/jasmine';
import { runWithoutHostBridge } from './runWithoutHostBridge';

runWithoutHostBridge();

const element = (id: number): any => ({ id });
const down = (focus?: number): GlassKeyPress => ({ key: 'ArrowDown', shift: false, modified: false, focus });

describe('GlassFocusGroup', () => {
  it('tells which item a press came to, and passes focus to another', () => {
    const keys = new GlassKeys();
    const moved: number[] = [];
    const group: GlassFocusGroup = new GlassFocusGroup(
      index => {
        group.focus(index + 1);
        return true;
      },
      keys,
      id => moved.push(id),
    );
    group.item(0).onElementCreated(element(70));
    group.item(1).onElementCreated(element(71));
    expect(keys.dispatch(down(70))).toBe(true);
    expect(moved).toEqual([71]);
    // The last item has none after it.
    keys.dispatch(down(71));
    expect(moved).toEqual([71]);
  });

  it('leaves the presses of other elements alone', () => {
    const keys = new GlassKeys();
    const group = new GlassFocusGroup(() => true, keys, () => {});
    group.item(0).onElementCreated(element(70));
    expect(keys.dispatch(down(5))).toBe(false);
    expect(keys.dispatch(down())).toBe(false);
  });

  it('gives the same ref for the same place', () => {
    const group = new GlassFocusGroup(() => true, new GlassKeys(), () => {});
    expect(group.item(2)).toBe(group.item(2));
  });

  it('keeps an element that took the place before the old one went', () => {
    const keys = new GlassKeys();
    const group = new GlassFocusGroup(() => true, keys, () => {});
    group.item(0).onElementCreated(element(70));
    group.item(0).onElementCreated(element(80));
    group.item(0).onElementDestroyed(element(70));
    expect(group.indexOf(80)).toBe(0);
    group.item(0).onElementDestroyed(element(80));
    expect(keys.dispatch(down(80))).toBe(false);
  });

  it('runs on a host that cannot move focus', () => {
    const group = new GlassFocusGroup(() => true, new GlassKeys(), undefined);
    group.item(0).onElementCreated(element(70));
    expect(() => group.focus(0)).not.toThrow();
  });
});
