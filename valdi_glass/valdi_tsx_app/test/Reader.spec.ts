import 'jasmine/src/jasmine';
import { readerTurnedBack } from 'valdi_tsx_app/src/liquid/Reader';

describe('readerTurnedBack', () => {
  it('is so for any way back from the end, however it was made', () => {
    expect(readerTurnedBack(1000, 800, 1000)).toBe(true);
    expect(readerTurnedBack(700, 699, 1000)).toBe(true);
  });

  it('is not so while they are taken along to the end', () => {
    expect(readerTurnedBack(700, 800, 1000)).toBe(false);
    expect(readerTurnedBack(1000, 1000, 1200)).toBe(false);
  });

  it('is not so when the page became shorter, or springs back to its end', () => {
    expect(readerTurnedBack(1000, 900, 900)).toBe(false);
    expect(readerTurnedBack(1040, 1010, 1000)).toBe(false);
  });
});
