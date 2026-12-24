import { GlassCommand, commandScore, placeCommands, rankCommands } from 'glass_kit/src/GlassCommands';
import { GlassListScroll } from 'glass_kit/src/GlassListScroll';
import 'jasmine/src/jasmine';

function command(title: string, more: Partial<GlassCommand> = {}): GlassCommand {
  return { id: title, title, onRun: () => undefined, ...more };
}

function titles(commands: GlassCommand[], query: string, limit?: number): string[] {
  return ([] as string[]).concat(...rankCommands(commands, query, limit).map(group => group.commands.map(({ title }) => title)));
}

function score(title: string, query: string): number {
  const found = commandScore(command(title), query);
  expect(found).withContext(`${query} in ${title}`).toBeDefined();
  return found ?? -1;
}

describe('how well a command answers a query', () => {
  it('ranks the whole title, then its beginning, a word, a part, and scattered letters', () => {
    const fits = [score('Open', 'open'), score('Open File', 'open'), score('Reopen… Open', 'open'), score('Reopened', 'open'), score('Only Pencils', 'open')];
    expect(fits.slice().sort((a, b) => b - a)).toEqual(fits);
    expect(new Set(fits).size).toBe(fits.length);
  });

  it('prefers the shorter of two titles that begin alike', () => {
    expect(score('Go Back', 'go')).toBeGreaterThan(score('Go to the next page', 'go'));
  });

  it('finds the initials of a title, but no letters from inside its words', () => {
    expect(commandScore(command('Toggle Left Dock'), 'tld')).toBeDefined();
    expect(commandScore(command('toggleLeftDock'), 'tld')).toBeDefined();
    expect(commandScore(command('Toggle Left Dock'), 'gld')).toBeUndefined();
    expect(commandScore(command('Copy'), 'yp')).toBeUndefined();
  });

  it('wants every word of the query, in any order and whatever the case', () => {
    expect(commandScore(command('Open Recent File'), 'FILE open')).toBeDefined();
    expect(commandScore(command('Open Recent File'), 'open folder')).toBeUndefined();
  });

  it('looks in the keywords and the heading, for less', () => {
    const theme = command('切换至暗夜主题', { keywords: ['dark', 'theme'], group: '主题' });
    expect(commandScore(theme, 'dark')).toBeDefined();
    expect(commandScore(theme, '暗夜')).toBeDefined();
    expect(commandScore(theme, '切主')).toBeDefined();
    expect(commandScore(theme, 'light')).toBeUndefined();
    const inTitle = commandScore(command('Dark'), 'dark') ?? 0;
    const inKeyword = commandScore(command('Night', { keywords: ['dark'] }), 'dark') ?? 0;
    const inGroup = commandScore(command('Night', { group: 'Dark' }), 'dark') ?? 0;
    expect(inTitle).toBeGreaterThan(inKeyword);
    expect(inKeyword).toBeGreaterThan(inGroup);
    expect(inGroup).toBeGreaterThan(0);
  });

  it('is the same for every command when nothing is asked', () => {
    expect(commandScore(command('Open'), '  ')).toBe(0);
  });
});

describe('the ranked list', () => {
  const file = [command('Open File', { group: 'File' }), command('Close File', { group: 'File' }), command('Save', { group: 'File' })];
  const view = [command('Zoom In', { group: 'View' }), command('Close', { group: 'View' })];
  const all = [...file, ...view];

  it('is as given while nothing is typed', () => {
    expect(titles(all, '')).toEqual(['Open File', 'Close File', 'Save', 'Zoom In', 'Close']);
    expect(rankCommands(all, '').map(group => group.title)).toEqual(['File', 'View']);
  });

  it('puts the heading of the best command first, and the best first under it', () => {
    const groups = rankCommands(all, 'close');
    expect(groups.map(group => group.title)).toEqual(['View', 'File']);
    expect(titles(all, 'close')).toEqual(['Close', 'Close File']);
    // The last is found by its heading alone.
    expect(titles(all, 'file')).toEqual(['Open File', 'Close File', 'Save']);
  });

  it('brings a heading together though its commands were given apart', () => {
    const apart = [command('A', { group: 'One' }), command('B', { group: 'Two' }), command('C', { group: 'One' })];
    expect(titles(apart, '')).toEqual(['A', 'C', 'B']);
  });

  it('holds no more than the limit, and those are the best', () => {
    const many = Array.from({ length: 500 }, (_, index) => command(`Item ${index}`));
    expect(titles(many, '').length).toBe(50);
    expect(titles([...many, command('It')], 'it', 3)[0]).toBe('It');
    expect(titles(many, 'item', 3)).toEqual(['Item 0', 'Item 1', 'Item 2']);
    expect(titles(many, 'nothing')).toEqual([]);
  });

  it('knows where each row is, under the headings', () => {
    const groups = [{ commands: [command('A')] }, { title: 'T', commands: [command('B'), command('C')] }];
    expect(placeCommands(groups, 28, 44).map(place => place.top)).toEqual([0, 72, 116]);
  });
});

describe('GlassListScroll', () => {
  function list(): { scroll: GlassListScroll; set: number[]; moves: () => number } {
    let moves = 0;
    const owner = { registerDisposable: () => true, isDestroyed: () => false };
    const scroll = new GlassListScroll(owner, () => moves++);
    const set: number[] = [];
    const attributes: { [name: string]: unknown } = {};
    const element = {
      id: 1,
      key: 'scroll',
      parentIndex: 0,
      getAttribute: (name: string) => attributes[name],
      setAttributes: (next: { [name: string]: unknown }) => {
        Object.assign(attributes, next);
        set.push(next.contentOffsetY as number);
      },
      getAttributeNames: () => [],
    };
    scroll.ref.onElementCreated(element as any);
    return { scroll, set, moves: () => moves };
  }
  const frame = (height: number) => ({ x: 0, y: 0, width: 100, height });

  it('waits for the layout to show an item asked for before it', () => {
    const { scroll, set } = list();
    scroll.show(200, 40);
    expect(set).toEqual([]);
    scroll.handlers.onLayout(frame(100));
    expect(set).toEqual([140]);
    expect(scroll.offset).toBe(140);
  });

  it('moves only for an item that does not show', () => {
    const { scroll, set } = list();
    scroll.handlers.onLayout(frame(100));
    scroll.show(20, 40);
    expect(set).toEqual([]);
    scroll.show(100, 40);
    scroll.show(20, 40);
    expect(set).toEqual([40, 20]);
  });

  it('goes back to an offset it was given before the person scrolled away', () => {
    const { scroll, set } = list();
    scroll.handlers.onLayout(frame(100));
    scroll.show(100, 40);
    scroll.handlers.onScroll({ y: 0 });
    scroll.show(100, 40);
    expect(set.length).toBe(2);
    expect(set[0]).toBe(40);
    expect(set[1]).not.toBe(40);
    expect(set[1]).toBeCloseTo(40, 1);
  });

  it('says when it moves or changes size', () => {
    const { scroll, moves } = list();
    scroll.handlers.onLayout(frame(100));
    scroll.handlers.onLayout(frame(100));
    scroll.handlers.onScroll({ y: 10 });
    scroll.handlers.onScrollEnd({ y: 10 });
    expect(moves()).toBe(2);
  });
});
