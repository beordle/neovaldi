/**
 * What the kit asks of the host that runs it, beyond what Valdi's own elements carry. A native
 * module, as `valdi_core/src/DeviceBridge` is: the host core (`valdi_glass/host`, EngineSession)
 * provides it on every platform it runs on. Each function is optional, so the kit still runs on
 * a host without one: there is then no key to observe and no focus ring to draw.
 *
 * Keyboard focus itself is the host's. It moves over the accessibility tree the controls
 * already declare (`accessibilityCategory`, `accessibilityLabel`, `accessibilityStateDisabled`),
 * and Enter or Space presses the focused control as a tap in its middle does, so a control
 * needs no code for either. What comes through here is the rest.
 */

/** A key press the host did not act on itself. `key` is a `GlassKey`. */
export type HostKeyObserver = (key: string, shift: boolean, modified: boolean) => void;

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

/** Sets the one observer of key presses, or with `undefined` removes it. */
export const observeKeys: ((observer: HostKeyObserver | undefined) => void) | undefined;

/**
 * Sets the one observer of the focus ring's place, or with `undefined` removes it. An observer
 * set while something shows focus is told of it at once.
 */
export const observeFocusIndicator: ((observer: HostFocusIndicatorObserver | undefined) => void) | undefined;
