import 'jasmine/src/jasmine';
import { chatPalette } from 'valdi_tsx_app/src/chat/ChatPalette';
import { liquidSurface } from 'valdi_tsx_app/src/liquid/LiquidSurface';

describe('the surface of the drops', () => {
  it('sets the same attributes in both kinds, so that changing back leaves nothing behind', () => {
    const palette = chatPalette(false);
    const attributes = (kind: 'glass' | 'solid') => Object.keys(liquidSurface(kind, palette)).sort();
    expect(attributes('solid')).toEqual(attributes('glass'));
  });

  it('is opaque when solid, in light and dark', () => {
    [false, true].forEach(dark =>
      expect(liquidSurface('solid', chatPalette(dark)).glassTint).toMatch(/^#[0-9A-F]{6}$/),
    );
  });
});
