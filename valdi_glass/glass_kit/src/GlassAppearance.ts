import { AnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Device } from 'valdi_core/src/Device';
import { GlassStore } from './GlassStore';
import { GlassThemePair, GlassThemeSeed, glassThemeOf } from './GlassTheme';
import { GlassThemeStore } from './GlassThemeProvider';

/** Which of a theme's two seeds is shown: always one of them, or the one the system is set to. */
export type GlassAppearance = 'system' | 'light' | 'dark';

/** Whether the system is set to dark. The app's own is `glassSystemDark`, which the host keeps current. */
export const glassSystemDark = new GlassStore<boolean>(false);

let followingSystem = false;

/** Has the host report its setting to `glassSystemDark`, and returns it. Harmless when repeated. */
export function followSystemDark(): GlassStore<boolean> {
  if (!followingSystem) {
    followingSystem = true;
    // For as long as the app runs, so what cancels it is not kept.
    Device.observeDarkMode(dark => glassSystemDark.set(dark));
  }
  return glassSystemDark;
}

/**
 * Decides which theme an app shows, and is the only one to set the theme store it gives its
 * `GlassThemeProvider`. The app says what the theme is (a pair of seeds) and which side of it is
 * wanted (an appearance). A root component keeps one as a field, and has it follow the system for
 * as long as the component is in the tree:
 *
 *     private readonly themes = new GlassThemeController(GLASS_THEME_PAIR);
 *     onCreate() { this.registerDisposable(this.themes.follow()); }
 *     // <GlassThemeProvider value={this.themes.store}>
 */
export class GlassThemeController {
  readonly store: GlassThemeStore;
  private shownPair: GlassThemePair;
  private shownAppearance: GlassAppearance;
  private readonly systemDark: GlassStore<boolean>;

  constructor(pair: GlassThemePair, appearance: GlassAppearance = 'system', systemDark = followSystemDark()) {
    this.shownPair = pair;
    this.shownAppearance = appearance;
    this.systemDark = systemDark;
    this.store = new GlassThemeStore(glassThemeOf(this.seed));
  }

  /**
   * Shows what the system is set to from now on, while the appearance is the system's. Returns the
   * function that ends it, which a component registers with itself in `onCreate`: a component that
   * is still being constructed has no lifetime to register anything with.
   */
  follow(): () => void {
    // The system changes as a whole, all its apps at once: this one does not lag behind it.
    const stop = this.systemDark.subscribe(() => this.update());
    // It may have changed since the controller was made.
    this.update();
    return stop;
  }

  get pair(): GlassThemePair {
    return this.shownPair;
  }

  get appearance(): GlassAppearance {
    return this.shownAppearance;
  }

  /** The seed of the theme that is shown. */
  get seed(): GlassThemeSeed {
    const dark = this.shownAppearance === 'system' ? this.systemDark.current : this.shownAppearance === 'dark';
    return dark ? this.shownPair.dark : this.shownPair.light;
  }

  /** Shows another theme, in the appearance there is. */
  setPair(pair: GlassThemePair, animation?: AnimationOptions): void {
    this.shownPair = pair;
    this.update(animation);
  }

  /** Shows the theme light, dark, or as the system is set. */
  setAppearance(appearance: GlassAppearance, animation?: AnimationOptions): void {
    this.shownAppearance = appearance;
    this.update(animation);
  }

  private update(animation?: AnimationOptions): void {
    // The same theme object while the seed is the same, which the store then does not report.
    this.store.set(glassThemeOf(this.seed), animation);
  }
}
