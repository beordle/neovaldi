/**
 * What the kit asks of the host that runs it, beyond what Valdi's own elements carry. A native
 * module, as `valdi_core/src/DeviceBridge` is: the host core (`valdi_glass/host`, EngineSession)
 * provides it on every platform it runs on. Each function is optional, so the kit still runs on
 * a host without one: there is then no key to observe and no focus ring to draw.
 *
 * Keyboard focus itself is the host's. It moves over the accessibility tree the controls
 * already declare (`accessibilityCategory`, `accessibilityLabel`, `accessibilityStateDisabled`),
 * and Enter or Space presses the focused control as a tap in its middle does, so a control
 * needs no code for either. Among `radio` elements that share a parent, the arrows, Home and
 * End move focus to another of them and press it. An `input` that edits no text holds a value:
 * nothing presses it, and its keys come through here with the rest, each with the element that
 * has focus, so that the control whose element it is can act on it.
 */

/**
 * A key press the host did not act on itself. `key` is a `GlassKey`. `focus` is the element
 * that has keyboard focus, as the `id` of its rendered element, and `rightToLeft` whether that
 * element is laid out right to left; both are left out while nothing has focus. `text` comes with
 * the key `Text`: the character typed while no text field is edited. `editing` says the press came
 * while one is, which only the keys of `claimKeysWhileEditing` do.
 */
export type HostKeyObserver = (
  key: string,
  shift: boolean,
  modified: boolean,
  focus?: number,
  rightToLeft?: boolean,
  text?: string,
  editing?: boolean,
) => void;

/**
 * Where the focus ring goes: the frame of the control that has keyboard focus, in points from
 * the top left of the app's root, with the control's own corner radius. `visible` is false
 * while nothing shows focus, and the other values then mean nothing.
 */
export type HostFocusIndicatorObserver = (
  visible: boolean,
  x: number,
  y: number,
  width: number,
  height: number,
  cornerRadius: number,
) => void;

/**
 * Says whether something in the app acts on the up and down arrows while a text field is edited.
 * While it does they come to the observer, with `editing`, and the field does not act on them;
 * otherwise every key of an edited field but Tab and Escape is the field's.
 */
export const claimKeysWhileEditing: ((claimed: boolean) => void) | undefined;

/**
 * Moves keyboard focus to a control, by the `id` of its rendered element, and scrolls it into
 * sight. Focus goes there with the host's next step, or before the next key is acted on, and shows
 * a ring if a key was what the person last used. Does nothing for an element that is no control in use.
 */
export const moveFocus: ((element: number) => void) | undefined;

/** Sets the one observer of key presses, or with `undefined` removes it. */
export const observeKeys: ((observer: HostKeyObserver | undefined) => void) | undefined;

/**
 * Sets the one observer of the focus ring's place, or with `undefined` removes it. An observer
 * set while something shows focus is told of it at once.
 */
export const observeFocusIndicator: ((observer: HostFocusIndicatorObserver | undefined) => void) | undefined;

/**
 * Sets the one observer of whether the system is set to show less motion, or with `undefined`
 * removes it. An observer is told at once if it is.
 */
export const observeReducedMotion: ((observer: ((reduced: boolean) => void) | undefined) => void) | undefined;

/**
 * Tells the host which of its screens the app shows, by a name the app can be started with, for a
 * platform that has an address to keep it in.
 */
export const announcePlace: ((place: string) => void) | undefined;

/**
 * Reads a loaded image, as an asset load observer is given it, squeezed into `side` by `side`
 * pixels: `done` is called once, later, with four bytes a pixel (red, green, blue and alpha, not
 * premultiplied, sRGB), or with nothing when the image has no pixels to read. The work is done
 * where images are loaded, not on the thread the app runs on.
 */
export const sampleImage: ((image: unknown, side: number, done: (rgba: Uint8Array | undefined) => void) => void) | undefined;

/**
 * Lets the person choose an image, in the platform's own way. `done` is called later with a URL an
 * `<image>` can show, or with nothing when they chose none; where the platform cannot tell that
 * they gave up, it is not called. Not there on a platform with no way to choose.
 */
export const pickImage: ((done: (url: string | undefined) => void) => void) | undefined;
