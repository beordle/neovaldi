// The edges of the page, where a finger that comes in is the browser's: it goes back to the page before, or forward.
//
//   new Edges(target = window)
//     hold({ sides }, call)    for as long as the call goes on, a finger that comes from one of these sides ('top', 'bottom', 'left', 'right')
//                              is the app's. It still reaches the app as every other one does

/** How far from its side a finger may come down, in points, for the browser to take it as one from outside. */
export const EDGE = 30;

export class Edges {
  constructor(target = window) {
    this._target = target;
    this._held = new Set();
    this._touched = (event) => {
      if (event.cancelable && [...event.changedTouches].some((touch) => this._isHeld(touch))) event.preventDefault();
    };
  }

  hold({ sides }, call) {
    if (this._held.size === 0) this._target.addEventListener('touchstart', this._touched, { passive: false });
    this._held.add(sides);
    return new Promise((ended) => {
      call.signal.addEventListener('abort', () => {
        this._held.delete(sides);
        // The browser waits for the page at each touch only while it has to.
        if (this._held.size === 0) this._target.removeEventListener('touchstart', this._touched, { passive: false });
        ended();
      });
    });
  }

  _isHeld({ clientX, clientY }) {
    const { innerWidth, innerHeight } = this._target;
    const near = { top: clientY < EDGE, bottom: clientY > innerHeight - EDGE, left: clientX < EDGE, right: clientX > innerWidth - EDGE };
    return [...this._held].some((sides) => sides.some((side) => near[side]));
  }
}
