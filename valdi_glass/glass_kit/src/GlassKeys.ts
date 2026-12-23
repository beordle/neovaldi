import { observeKeys } from 'glass_kit/src/GlassHostBridge';

/** The keys a host reports. Text is not among them: it goes through the platform's input method. */
export type GlassKey = 'Tab' | 'Enter' | 'Space' | 'Escape' | 'ArrowLeft' | 'ArrowRight' | 'ArrowUp' | 'ArrowDown';

export interface GlassKeyPress {
  key: GlassKey;
  shift: boolean;
  /** Control, Alt or the platform's command key is held: a shortcut. */
  modified: boolean;
}

/** Returns whether it acted on the press. One that did not leaves it to the handlers under it. */
export type GlassKeyHandler = (press: GlassKeyPress) => boolean;

/**
 * The key presses that are the app's to act on, and who acts on them.
 *
 * The host moves focus on Tab and presses the focused control on Enter and Space by itself
 * (see `GlassHostBridge`); every other press, and those two when nothing is focused, comes
 * here. Handlers form a stack: whatever was added last is asked first, and a press goes down
 * the stack until a handler says it acted. So the surface on top, which registered last, is the
 * one Escape closes, and a shortcut of the page under it is not run through it.
 *
 * `GlassOverlay` handles Escape for every modal surface of the kit. An app adds its own
 * shortcuts with `glassKeys.handle`, and removes them with what that returns.
 */
export class GlassKeys {
  private readonly handlers: GlassKeyHandler[] = [];
  private connected = false;

  /**
   * `connect` is called once, when the first handler is added, with the function presses are
   * to be given to. Without one, the keys get only the presses handed to `dispatch`. The host
   * has one observer of its keys, which `glassKeys` is connected to.
   */
  constructor(private readonly connect?: (dispatch: (press: GlassKeyPress) => void) => void) {}

  /** Adds `handler` on top of the stack. Returns the function that takes it out again. */
  handle(handler: GlassKeyHandler): () => void {
    this.handlers.push(handler);
    if (!this.connected) {
      this.connected = true;
      this.connect?.(press => {
        this.dispatch(press);
      });
    }
    let handling = true;
    return () => {
      // Once only, so that a handler that is in twice is not taken out twice by one of its removers.
      const index = handling ? this.handlers.lastIndexOf(handler) : -1;
      handling = false;
      if (index >= 0) {
        this.handlers.splice(index, 1);
      }
    };
  }

  /** Gives `press` to the handlers, the last added first, until one acts. Returns whether one did. */
  dispatch(press: GlassKeyPress): boolean {
    // A handler may add or remove handlers as it acts, so the stack is copied first.
    const handlers = this.handlers.slice();
    for (let index = handlers.length - 1; index >= 0; index--) {
      if (handlers[index](press)) {
        return true;
      }
    }
    return false;
  }

  /** How many handlers there are. */
  get depth(): number {
    return this.handlers.length;
  }
}

function connectToHost(dispatch: (press: GlassKeyPress) => void): void {
  observeKeys?.((key, shift, modified) => dispatch({ key: key as GlassKey, shift, modified }));
}

/** The keys of this app: one, since there is one keyboard. */
export const glassKeys = new GlassKeys(connectToHost);
