import { GlassThemeController } from 'glass_kit/src/GlassAppearance';
import { GlassStore } from 'glass_kit/src/GlassStore';
import { DARK_GLASS_SEED, GLASS_THEME_PAIR, GlassThemePair, LIGHT_GLASS_SEED, glassThemeOf } from 'glass_kit/src/GlassTheme';
import { DEFAULT_THEME_RECIPE, generateGlassThemePair } from 'glass_kit/src/GlassThemeGenerator';
import 'jasmine/src/jasmine';

describe('GlassThemeController', () => {
  const OTHER: GlassThemePair = generateGlassThemePair({ ...DEFAULT_THEME_RECIPE, seed: 3 });

  it('starts on the side of the theme the system is set to', () => {
    const themes = (dark: boolean) => new GlassThemeController(GLASS_THEME_PAIR, 'system', new GlassStore<boolean>(dark));
    expect(themes(true).store.current).toBe(glassThemeOf(DARK_GLASS_SEED));
    expect(themes(false).store.current).toBe(glassThemeOf(LIGHT_GLASS_SEED));
  });

  it('follows the system, through a change of theme', () => {
    const system = new GlassStore<boolean>(false);
    const themes = new GlassThemeController(GLASS_THEME_PAIR, 'system', system);
    themes.follow();
    system.set(true);
    expect(themes.store.current).toBe(glassThemeOf(DARK_GLASS_SEED));
    themes.setPair(OTHER);
    expect(themes.store.current).toBe(glassThemeOf(OTHER.dark));
    system.set(false);
    expect(themes.store.current).toBe(glassThemeOf(OTHER.light));
  });

  it('keeps a chosen appearance whatever the system does, and catches up when it follows again', () => {
    const system = new GlassStore<boolean>(false);
    const themes = new GlassThemeController(GLASS_THEME_PAIR, 'light', system);
    themes.follow();
    let told = 0;
    themes.store.subscribe(() => told++);
    system.set(true);
    expect(told).toBe(0);
    expect(themes.seed).toBe(LIGHT_GLASS_SEED);
    themes.setAppearance('system');
    expect(told).toBe(1);
    expect(themes.store.current).toBe(glassThemeOf(DARK_GLASS_SEED));
    // Asking for what is already shown is no change.
    themes.setAppearance('dark');
    expect(told).toBe(1);
  });

  it('shows what the system changed to before it followed', () => {
    const system = new GlassStore<boolean>(false);
    const themes = new GlassThemeController(GLASS_THEME_PAIR, 'system', system);
    system.set(true);
    themes.follow();
    expect(themes.store.current).toBe(glassThemeOf(DARK_GLASS_SEED));
  });

  it('follows no more once stopped', () => {
    const system = new GlassStore<boolean>(false);
    const themes = new GlassThemeController(GLASS_THEME_PAIR, 'system', system);
    const stop = themes.follow();
    stop();
    system.set(true);
    expect(themes.store.current).toBe(glassThemeOf(LIGHT_GLASS_SEED));
  });
});
