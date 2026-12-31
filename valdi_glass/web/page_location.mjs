// Where the device is and which way it points, as a service of the page (page_services.mjs). The browser asks the user before it says where.
//
//   known() -> { state, hasHeading }        at once; `state` as in page_permission.mjs
//   changes({}, call)                       tells each time that the user allows it, or no longer
//   ask() -> state                          has the browser ask the user, if they have not said yet
//   watch({ once, isPrecise }, call)        tells { latitude, longitude, accuracy, altitude, altitudeAccuracy, heading, speed, time } in degrees, meters,
//                                           meters a second and milliseconds, or null for as long as it is not known; fails if the user says no
//   headings({}, call)                      tells { degrees, accuracy } of the top of the device to the right of magnetic north; `accuracy` is missing
//                                           where the browser does not say

import { Permission, isAllowed } from './page_permission.mjs';

/** A device that has a compass says something within this time. */
const PATIENCE_MS = 3000;
const DENIED = 1;

export class Locations {
  constructor(turns) {
    // Where the device was last, while someone listens.
    Object.assign(this, { _turns: turns, _last: undefined, _watches: 0 });
    this._permission = new Permission('geolocation', () => Boolean(navigator.geolocation) && isAllowed('geolocation'));
  }

  prepare() { return this._permission.prepare(); }
  known() { return { state: this._permission.state(), hasHeading: this._turns.isAble() && this._hasCompass !== false }; }
  changes(values, call) { return this._permission.changes(call); }

  async ask() {
    if (this._permission.state() === 'prompt') {
      // Any answer will do, however old: it is only opened to be allowed.
      const isAllowed = await new Promise((said) => {
        navigator.geolocation.getCurrentPosition(() => said(true), ({ code }) => said(code !== DENIED), { maximumAge: Infinity, timeout: 1000 });
      });
      if (isAllowed) this._permission.settle('granted');
      else await this._permission.refuse();
    }
    return this._permission.state();
  }

  watch({ once = false, isPrecise = true }, call) {
    if (this._permission.state() === 'unable') throw new DOMException('This page may not know where it is: it must be served by https, and by itself', 'NotAllowedError');
    // A browser tells a second listener nothing until the device moves.
    if (this._last) {
      call.tell(this._last);
      if (once) return undefined;
    }
    this._watches += 1;
    return new Promise((ended, fail) => {
      let stop = () => {};
      const over = (end, value) => {
        stop();
        end(value);
      };
      const id = navigator.geolocation.watchPosition(({ coords, timestamp }) => {
        this._permission.settle('granted');
        const { latitude, longitude, accuracy, altitude, altitudeAccuracy, heading, speed } = coords;
        // One that stands still has no direction, which some say as a number that is none.
        this._last = { latitude, longitude, accuracy, altitude, altitudeAccuracy, heading: Number.isFinite(heading) ? heading : null, speed, time: timestamp };
        call.tell(this._last);
        if (once) over(ended);
      }, ({ code, message }) => {
        if (code === DENIED) {
          stop();
          this._permission.refuse().then(() => fail(new DOMException(message, 'NotAllowedError')));
          return;
        }
        call.tell(null);
        if (once) over(ended);
      }, { enableHighAccuracy: isPrecise, maximumAge: 0 });
      stop = () => navigator.geolocation.clearWatch(id);
      call.signal.addEventListener('abort', () => over(ended));
    }).finally(() => {
      this._watches -= 1;
      if (this._watches === 0) this._last = undefined;
    });
  }

  async headings(values, call) {
    await this._turns.open(call.signal);
    if (call.signal.aborted) return;
    const name = 'ondeviceorientationabsolute' in window ? 'deviceorientationabsolute' : 'deviceorientation';
    await new Promise((ended, fail) => {
      const stop = () => {
        clearTimeout(none);
        window.removeEventListener(name, turned);
      };
      const hasNone = () => {
        stop();
        this._hasCompass = false;
        fail(new DOMException('This device has no compass that the browser knows of', 'NotSupportedError'));
      };
      const none = setTimeout(hasNone, PATIENCE_MS);
      const turned = (event) => {
        const heading = headingOf(event);
        // A computer without the sensor says so once.
        if (heading === undefined) {
          if (event.alpha === null) hasNone();
          return;
        }
        clearTimeout(none);
        call.tell(heading);
      };
      window.addEventListener(name, turned);
      call.signal.addEventListener('abort', () => {
        stop();
        ended();
      });
    });
  }
}

/** Which way the top of the device points, if an event of the sensor says so. */
export function headingOf({ alpha, beta, absolute, webkitCompassHeading, webkitCompassAccuracy }) {
  if (typeof webkitCompassHeading === 'number') return webkitCompassAccuracy < 0 ? undefined : { degrees: webkitCompassHeading, accuracy: webkitCompassAccuracy };
  if (alpha === null || alpha === undefined || !absolute) return undefined;
  // `alpha` goes to the left, and one that hangs over backwards points the other way.
  return { degrees: (360 - alpha + (Math.abs(beta) > 90 ? 180 : 0)) % 360 };
}
