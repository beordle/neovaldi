import { GlassKey, GlassKeyPress, GlassKeys } from 'glass_kit/src/GlassKeys';
import { GlassTypeAhead, TYPE_AHEAD_PAUSE_MS, listMoveOf, movedHighlight, scrollShowing } from 'glass_kit/src/GlassListKeys';
import { GlassSelectOption, GlassSelectStore, selectListHeight } from 'glass_kit/src/GlassSelectStore';
import 'jasmine/src/jasmine';

function press(key: GlassKey, more: Partial<GlassKeyPress> = {}): GlassKeyPress {
  return { key, shift: false, modified: false, ...more };
}

const FRUIT: GlassSelectOption[] = [
  { id: 'apple', title: 'Apple' },
  { id: 'apricot', title: 'Apricot', enabled: false },
  { id: 'avocado', title: 'Avocado' },
  { id: 'banana', title: 'Banana' },
  { id: 'blueberry', title: 'Blueberry' },
];
const TITLES = FRUIT.map(option => option.title);
const usable = (index: number): boolean => FRUIT[index].enabled !== false;
const ANCHOR = { x: 20, y: 100, width: 200, height: 44 };

describe('the highlight of a list', () => {
  it('is moved by the arrows, Home and End, and by no shortcut', () => {
    expect(listMoveOf(press('ArrowDown'))).toBe(1);
    expect(listMoveOf(press('ArrowUp'))).toBe(-1);
    expect(listMoveOf(press('Home'))).toBe('first');
    expect(listMoveOf(press('End'))).toBe('last');
    expect(listMoveOf(press('ArrowDown', { modified: true }))).toBeUndefined();
    expect(listMoveOf(press('Enter'))).toBeUndefined();
  });

  it('passes over items out of use and stops at the ends', () => {
    expect(movedHighlight(0, 1, 5, usable)).toBe(2);
    expect(movedHighlight(2, -1, 5, usable)).toBe(0);
    expect(movedHighlight(0, -1, 5, usable)).toBe(0);
    expect(movedHighlight(4, 1, 5, usable)).toBe(4);
    expect(movedHighlight(0, 3, 5, usable)).toBe(4);
    expect(movedHighlight(0, 10, 5, usable)).toBe(4);
  });

  it('goes to the first and the last item that can be used', () => {
    const middle = (index: number): boolean => index === 1 || index === 2;
    expect(movedHighlight(2, 'first', 4, middle)).toBe(1);
    expect(movedHighlight(1, 'last', 4, middle)).toBe(2);
  });

  it('starts at the end the move comes from when nothing is highlighted', () => {
    expect(movedHighlight(-1, 1, 5, usable)).toBe(0);
    expect(movedHighlight(-1, -1, 5, usable)).toBe(4);
  });

  it('is nowhere in a list without a usable item', () => {
    expect(movedHighlight(-1, 1, 0, () => true)).toBe(-1);
    expect(movedHighlight(0, 1, 3, () => false)).toBe(-1);
    expect(movedHighlight(-1, 'first', 3, () => false)).toBe(-1);
  });

  it('is scrolled into view by the least that shows it whole', () => {
    expect(scrollShowing(0, 100, 20, 40)).toBe(0);
    expect(scrollShowing(0, 100, 80, 40)).toBe(20);
    expect(scrollShowing(90, 100, 40, 40)).toBe(40);
    expect(scrollShowing(0, 30, 80, 40)).toBe(80);
  });
});

describe('type-ahead', () => {
  let time = 0;
  let typing: GlassTypeAhead;
  beforeEach(() => {
    time = 5000;
    typing = new GlassTypeAhead(() => time);
  });

  it('finds the item that begins with the word typed, whatever the case', () => {
    expect(typing.find('B', TITLES, 0, usable)).toBe(3);
    expect(typing.find('l', TITLES, 3, usable)).toBe(4);
  });

  it('stays on an item that still begins with the longer word', () => {
    expect(typing.find('b', TITLES, 0, usable)).toBe(3);
    expect(typing.find('a', TITLES, 3, usable)).toBe(3);
  });

  it('goes through the items of a letter typed again and again, and around', () => {
    expect(typing.find('a', TITLES, 0, usable)).toBe(2);
    expect(typing.find('a', TITLES, 2, usable)).toBe(0);
  });

  it('begins a new word after a pause', () => {
    typing.find('b', TITLES, 0, usable);
    time += TYPE_AHEAD_PAUSE_MS + 1;
    expect(typing.find('a', TITLES, 3, usable)).toBe(0);
  });

  it('finds nothing where no usable item begins so', () => {
    expect(typing.find('z', TITLES, 0, usable)).toBeUndefined();
    typing.reset();
    'apri'.split('').forEach(letter => typing.find(letter, TITLES, 0, usable));
    expect(typing.find('c', TITLES, 0, usable)).toBeUndefined();
  });
});

describe('GlassSelectStore', () => {
  let keys: GlassKeys;
  let store: GlassSelectStore;
  let chosen: string[];
  const source = { onChoose: (id: string) => chosen.push(id) };
  const other = { onChoose: () => fail('the wrong select was told') };

  beforeEach(() => {
    keys = new GlassKeys();
    store = new GlassSelectStore(keys, () => 0);
    chosen = [];
  });

  const highlighted = (): number | undefined => store.current?.highlighted;

  it('opens on the chosen option, or on the first that can be chosen', () => {
    store.present(source, ANCHOR, FRUIT, 'banana');
    expect(store.isOpenFor(source)).toBe(true);
    expect(highlighted()).toBe(3);
    store.present(source, ANCHOR, FRUIT, undefined);
    expect(highlighted()).toBe(0);
    store.present(source, ANCHOR, FRUIT, 'apricot');
    expect(highlighted()).toBe(0);
  });

  it('is in place before it opens, so it does not travel from where the last one hung', () => {
    const seen: Array<boolean | undefined> = [];
    store.subscribe(() => seen.push(store.current?.open));
    store.present(source, ANCHOR, FRUIT, undefined);
    expect(seen).toEqual([false, true]);
  });

  it('is worked by the keys while it is open and leaves them alone otherwise', () => {
    expect(keys.dispatch(press('ArrowDown'))).toBe(false);
    store.present(source, ANCHOR, FRUIT, 'apple');
    expect(keys.dispatch(press('ArrowDown'))).toBe(true);
    expect(highlighted()).toBe(2);
    expect(keys.dispatch(press('End'))).toBe(true);
    expect(highlighted()).toBe(4);
    expect(keys.dispatch(press('Escape'))).toBe(false);
    expect(keys.dispatch(press('ArrowDown', { modified: true }))).toBe(false);
    keys.dispatch(press('Text', { text: 'b' }));
    expect(highlighted()).toBe(3);
    expect(keys.dispatch(press('Enter'))).toBe(true);
    expect(chosen).toEqual(['banana']);
    expect(store.isOpenFor(source)).toBe(false);
    expect(keys.depth).toBe(0);
    expect(keys.dispatch(press('Enter'))).toBe(false);
  });

  it('does not choose an option out of use', () => {
    store.present(source, ANCHOR, FRUIT, undefined);
    store.choose(1);
    expect(chosen).toEqual([]);
    expect(store.isOpenFor(source)).toBe(true);
  });

  it('keeps the list as it leaves, and is closed only by its own select', () => {
    store.present(source, ANCHOR, FRUIT, undefined);
    store.dismiss(other);
    expect(store.isOpenFor(source)).toBe(true);
    store.dismiss(source);
    expect(store.current?.options).toBe(FRUIT);
    expect(store.current?.open).toBe(false);
  });

  it('keeps the highlight on its option when the options change under it', () => {
    store.present(source, ANCHOR, FRUIT, 'banana');
    store.update(other, [], undefined);
    expect(store.current?.options).toBe(FRUIT);
    store.update(source, FRUIT.slice(2), 'banana');
    expect(highlighted()).toBe(1);
    store.update(source, [], undefined);
    expect(store.isOpenFor(source)).toBe(false);
  });

  it('opens nothing for a select without options', () => {
    store.present(source, ANCHOR, [], undefined);
    expect(store.current).toBeUndefined();
    expect(keys.depth).toBe(0);
  });
});

describe('the height of a list', () => {
  const bounds = { width: 400, height: 800, top: 40, bottom: 60, side: 16 };

  it('is its content where there is room on either side of the field', () => {
    expect(selectListHeight(300, ANCHOR, bounds, 8)).toBe(300);
    expect(selectListHeight(300, { ...ANCHOR, y: 690 }, bounds, 8)).toBe(300);
  });

  it('is the room of the roomier side where there is not', () => {
    expect(selectListHeight(900, ANCHOR, bounds, 8)).toBe(800 - 60 - 152);
    expect(selectListHeight(900, { ...ANCHOR, y: 600 }, bounds, 8)).toBe(600 - 8 - 40);
  });
});
