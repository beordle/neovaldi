import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { GLASS_CONTROL_SIZES, GLASS_METRICS } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassStore } from './GlassStore';

/** The on-screen keyboard and the field it is typing into, as the app's host reports them. */
export interface GlassKeyboard {
  /** The keyboard's top edge, measured down from the top of the app's root. */
  top: number;
  /**
   * The bottom edge of the field being edited where it is laid out, in the same coordinates:
   * scrolled as it is, but not moved by the field's own avoidance. Of a field too tall to show
   * above the keyboard, the bottom of the line its caret is on.
   */
  fieldBottom: number;
  /** How much of the app's root the keyboard covers, up from its bottom edge. */
  cover: number;
}

/** The space kept between the keyboard and what stays clear of it. */
export const KEYBOARD_GAP = GLASS_METRICS.space(3);

/**
 * How far above the bottom edge something that floats there has to be to show while the keyboard
 * is up: over the keyboard, and over a field of one line that floats there itself. 0 without one.
 */
export function clearOfKeyboard(keyboard: GlassKeyboard | undefined): number {
  return keyboard === undefined ? 0 : keyboard.cover + GLASS_CONTROL_SIZES.textField.height + 2 * KEYBOARD_GAP;
}

/**
 * The keyboard while it is up, undefined while it is hidden. The app keeps it current from what
 * its host reports; the field being edited reads it to stay clear of the keyboard.
 */
export class GlassKeyboardStore extends GlassStore<GlassKeyboard | undefined> {
  constructor() {
    super(undefined);
  }

  /**
   * Sets the keyboard, keeping the current value when nothing in it changed. The field being
   * edited moves clear of it, and back, on `GlassMotion.settle`, wherever this is called from.
   */
  report(keyboard: GlassKeyboard | undefined): void {
    const current = this.current;
    if (
      keyboard !== undefined &&
      current !== undefined &&
      keyboard.top === current.top &&
      keyboard.cover === current.cover &&
      keyboard.fieldBottom === current.fieldBottom
    ) {
      return;
    }
    this.set(keyboard, GlassMotion.settle);
  }
}

/** `<GlassKeyboardProvider value={store}>...</GlassKeyboardProvider>`, once, around the app. */
export const GlassKeyboardProvider = createProviderComponentWithKeyName<GlassKeyboardStore>('GlassKeyboard');
