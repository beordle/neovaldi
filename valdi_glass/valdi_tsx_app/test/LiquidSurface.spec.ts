import 'jasmine/src/jasmine';
import { chatPalette } from 'valdi_tsx_app/src/chat/ChatPalette';
import { DropRole, liquidSurfaces, SurfaceKind } from 'valdi_tsx_app/src/liquid/LiquidSurface';

const KINDS: readonly SurfaceKind[] = ['glass', 'ground', 'mixed', 'solid'];
const ROLES: readonly DropRole[] = ['read', 'handled'];

describe('the surface of the drops', () => {
  it('sets the same attributes in every kind and role, so that changing back leaves nothing behind', () => {
    const palette = chatPalette(false);
    const sets = KINDS.flatMap(kind => ROLES.map(role => Object.keys(liquidSurfaces(kind, palette)[role]).sort().join()));
    expect(new Set(sets).size).toBe(1);
  });

  it('is opaque when solid, in light and dark', () => {
    [false, true].forEach(dark =>
      expect(liquidSurfaces('solid', chatPalette(dark)).read.glassTint).toMatch(/^#[0-9A-F]{6}$/),
    );
  });

  it('when mixed, is ground where text is read and clear where it is handled', () => {
    const { read, handled } = liquidSurfaces('mixed', chatPalette(false));
    expect(read.glassRoughness).toBeGreaterThan(0);
    expect(handled.glassRoughness).toBe(0);
  });
});
