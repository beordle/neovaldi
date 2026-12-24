import 'jasmine/src/jasmine';
import { DockScrollLatch } from 'valdi_tsx_app/src/chat/DockScrollLatch';

describe('the scroll latch of the chat dock', () => {
  it('merges once the conversation is moved far enough toward older messages', () => {
    const latch = new DockScrollLatch(20);
    expect(latch.moved(500, 1000)).toBe('stacked');
    expect(latch.moved(485, 1000)).toBe('stacked');
    expect(latch.moved(479, 1000)).toBe('merged');
  });

  it('stacks again when moved back, counted from the furthest point', () => {
    const latch = new DockScrollLatch(20);
    [500, 470, 300].forEach(y => latch.moved(y, 1000));
    expect(latch.moved(318, 1000)).toBe('merged');
    expect(latch.moved(321, 1000)).toBe('stacked');
  });

  it('does not answer a tremble', () => {
    const latch = new DockScrollLatch(20);
    for (let i = 0; i < 50; i++) {
      expect(latch.moved(500 + (i % 2) * 15, 1000)).toBe('stacked');
    }
  });

  it('is stacked at the newest message and ignores the stretch past either end', () => {
    const latch = new DockScrollLatch(20);
    [1000, 1060, 1000].forEach(y => expect(latch.moved(y, 1000)).toBe('stacked'));
    [400, 0, -60].forEach(y => latch.moved(y, 1000));
    expect(latch.moved(0, 1000)).toBe('merged');
    latch.moved(990, 1000);
    expect(latch.moved(1000, 1000)).toBe('stacked');
  });

  it('counts from where the form was set by hand', () => {
    const latch = new DockScrollLatch(20);
    [500, 400].forEach(y => latch.moved(y, 1000));
    latch.settle(false);
    expect(latch.moved(390, 1000)).toBe('stacked');
    expect(latch.moved(379, 1000)).toBe('merged');
  });
});
