import { createProviderComponentWithKeyName } from 'valdi_core/src/provider/createProvider';
import { GlassStore } from './GlassStore';

/**
 * Where the on-screen keyboard's top edge is, measured down from the top of the app's root, or
 * undefined while the keyboard is hidden. The app keeps it current from what its host reports;
 * a control being edited reads it to stay clear of the keyboard.
 */
export class GlassKeyboardStore extends GlassStore<number | undefined> {
  constructor() {
    super(undefined);
  }
}

/** `<GlassKeyboardProvider value={store}>...</GlassKeyboardProvider>`, once, around the app. */
export const GlassKeyboardProvider = createProviderComponentWithKeyName<GlassKeyboardStore>('GlassKeyboard');
