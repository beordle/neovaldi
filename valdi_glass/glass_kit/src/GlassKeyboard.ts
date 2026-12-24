import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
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
      keyboard.fieldBottom === current.fieldBottom
    ) {
      return;
    }
    this.set(keyboard, GlassMotion.settle);
  }
}

/** `<GlassKeyboardProvider value={store}>...</GlassKeyboardProvider>`, once, around the app. */
export const GlassKeyboardProvider = createProviderComponentWithKeyName<GlassKeyboardStore>('GlassKeyboard');
