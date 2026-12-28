import 'jasmine/src/jasmine';
import { ReadingMap } from 'valdi_tsx_app/src/chat/ReadingMap';

describe('the map of what is read', () => {
  let map: ReadingMap;

  beforeEach(() => {
    map = new ReadingMap();
    map.place({ key: 'b', title: 'second', y: 900 });
    map.place({ key: 'a', title: 'first', y: 100 });
  });

  it('keeps the passages in the order of the page', () => {
    expect(map.all.map(passage => passage.key)).toEqual(['a', 'b']);
  });

  it('finds the passage under the eye, and the first above it', () => {
    expect(map.readAt(0, 100)?.key).toBe('a');
    expect(map.readAt(500, 800)?.key).toBe('a');
    expect(map.readAt(600, 800)?.key).toBe('b');
  });

  it('follows a passage that moves, and has none when empty', () => {
    map.place({ key: 'b', title: 'second', y: 2000 });
    expect(map.readAt(600, 800)?.key).toBe('a');
    expect(new ReadingMap().readAt(0, 800)).toBeUndefined();
  });
});
