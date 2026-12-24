import { claimKeysWhileEditing, observeKeys } from 'glass_kit/src/GlassHostBridge';

/**
 * The keys a host reports. `Text` is a key that types something while no text field is being
 * edited, with what it types in the press's `text`: what finds an option of an open list by its
 * first letters. The text of a field is not among them: it goes through the platform's input
 * method.
 */
export type GlassKey =
  | 'Tab'
  | 'Enter'
  | 'Space'
  | 'Escape'
  | 'ArrowLeft'
  | 'ArrowRight'
  | 'ArrowUp'
  | 'ArrowDown'
  | 'Home'
  | 'End'
  | 'Text';

export interface GlassKeyPress {
  key: GlassKey;
  shift: boolean;
  /** Control, Alt or the platform's command key is held: a shortcut. */
  modified: boolean;
  /**
   * The element that has keyboard focus, as the `id` of its rendered element; undefined while
   * nothing has. A control acts on the keys that are its own only while this is its element.
   */
  focus?: number;
  /** Whether the focused element is laid out right to left, as its `direction` and the device's language make it. */
  rightToLeft?: boolean;
  /** What a `Text` key types. */
  text?: string;
  /** The press came while a text field is edited: only handlers added with `whileEditing` are asked. */
  editing?: boolean;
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
 * Before the stack, a press is offered to the control that has keyboard focus, when that
 * control handles keys of its own (`handleFocused`, which a control does through a
 * `GlassFocusKeys`): the arrows on a focused slider move the slider, whatever shortcut the page
 * has on them.
 *
 * `GlassOverlay` handles Escape for every modal surface of the kit. An app adds its own
 * shortcuts with `glassKeys.handle`, and removes them with what that returns.
 */
export class GlassKeys {
  private readonly handlers: Array<{ handler: GlassKeyHandler; whileEditing: boolean }> = [];
  private readonly focusHandlers: Array<{ owns: (element: number) => boolean; handler: GlassKeyHandler }> = [];
  private connected = false;
  private claiming = false;

  /**
   * `connect` is called once, when the first handler is added, with the function presses are
   * to be given to. Without one, the keys get only the presses handed to `dispatch`. The host
   * has one observer of its keys, which `glassKeys` is connected to. `claimWhileEditing` is told
   * whether any handler asks for the keys of an edited field.
   */
  constructor(
    private readonly connect?: (dispatch: (press: GlassKeyPress) => void) => void,
    private readonly claimWhileEditing?: (claimed: boolean) => void,
  ) {}

  /**
   * Adds `handler` on top of the stack. Returns the function that takes it out again.
   *
   * With `whileEditing` the handler is also asked about the up and down arrows while a text
   * field is edited, which the field then does not get: for a list worked from the field that
   * narrows it. Without, the keys of an edited field never reach it.
   */
  handle(handler: GlassKeyHandler, options?: { whileEditing?: boolean }): () => void {
    const entry = { handler, whileEditing: options?.whileEditing === true };
    this.handlers.push(entry);
    this.listen();
    this.updateClaim();
    return () => {
      const index = this.handlers.indexOf(entry);
      if (index >= 0) {
        this.handlers.splice(index, 1);
        this.updateClaim();
      }
    };
  }

  private updateClaim(): void {
    const claimed = this.handlers.some(entry => entry.whileEditing);
    if (claimed !== this.claiming) {
      this.claiming = claimed;
      this.claimWhileEditing?.(claimed);
    }
  }

  /**
   * Adds a handler for the presses that come while one of a control's own elements has keyboard
   * focus: `owns` says whether an element, by the `id` of its rendered element, is one. Such a
   * handler is asked before the stack. Returns the function that takes it out again.
   */
  handleFocused(owns: (element: number) => boolean, handler: GlassKeyHandler): () => void {
    const entry = { owns, handler };
    this.focusHandlers.push(entry);
    this.listen();
    return () => {
      const index = this.focusHandlers.indexOf(entry);
      if (index >= 0) {
        this.focusHandlers.splice(index, 1);
      }
    };
  }

  private listen(): void {
    if (!this.connected) {
      this.connected = true;
      this.connect?.(press => {
        this.dispatch(press);
      });
    }
  }

  /**
   * Gives `press` to the control that has focus, then to the handlers, the last added first,
   * until one acts. Returns whether one did.
   */
  dispatch(press: GlassKeyPress): boolean {
    const editing = press.editing === true;
    const focus = press.focus;
    if (focus !== undefined && !editing) {
      for (const entry of this.focusHandlers.slice()) {
        if (entry.owns(focus) && entry.handler(press)) {
          return true;
        }
      }
    }
    // A handler may add or remove handlers as it acts, so the stack is copied first.
    const handlers = this.handlers.slice();
    for (let index = handlers.length - 1; index >= 0; index--) {
      if ((!editing || handlers[index].whileEditing) && handlers[index].handler(press)) {
        return true;
      }
    }
    return false;
  }

  /** How many handlers there are on the stack; those of focused controls are not counted. */
  get depth(): number {
    return this.handlers.length;
  }
}

function connectToHost(dispatch: (press: GlassKeyPress) => void): void {
  observeKeys?.((key, shift, modified, focus, rightToLeft, text, editing) =>
    dispatch({
      key: key as GlassKey,
      shift,
      modified,
      focus: focus ?? undefined,
      rightToLeft: rightToLeft === true,
      text: text ?? undefined,
      editing: editing === true,
    }),
  );
}

/** The keys of this app: one, since there is one keyboard. */
export const glassKeys = new GlassKeys(connectToHost, claimed => claimKeysWhileEditing?.(claimed));
