import { auditGlassTheme } from 'glass_kit/src/GlassThemeAudit';
import 'jasmine/src/jasmine';
import { GALLERY_THEMES } from '../src/theme/themes';

// Every theme of the catalog, measured as the renderer draws it. The module's build does not
// compile this folder; it runs in node against the kit, as the kit's own specs can.
describe('the gallery themes', () => {
  GALLERY_THEMES.forEach(entry => {
    it(`holds every pair for ${entry.label}`, () => {
      const failing = auditGlassTheme(entry.theme, entry.seed)
        .filter(check => !check.passes)
        .map(check => `${check.pair} over ${check.backdrop}: ${check.contrast} against ${check.floor}`);
      expect(failing).toEqual([]);
    });
  });
});
