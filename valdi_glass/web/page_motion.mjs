// How the device is held and moved, as a service of the page (page_services.mjs).
//
//   const turns = new MotionAccess(sound)
//     isAble()               whether this is a device that is held, in a browser that says how
//     open(signal)           resolves once the sensors may be heard. Some browsers ask the user, and only while they touch the page: so it asks when they next
//                            do. Fails if they say no
//   known() -> { isAble }
//   watch({ interval }, call)      tells no more often than every `interval` seconds
//       { angles: [alpha, beta, gamma], gravity, acceleration, total, rotation }     degrees as DeviceOrientationEvent has them; then, with x to the
//       right, y to the top and z out of the screen of the device as it is made: which way things fall, how it is moved, and both together, in g; and
//       the rates of turning around each, in radians a second. What the device does not measure is null

const G = 9.80665;
const RADIANS = Math.PI / 180;
/** A device that has the sensors says something within this time. */
const PATIENCE_MS = 3000;

export class MotionAccess {
  constructor(sound) { this._sound = sound; }

  isAble() { return 'DeviceMotionEvent' in globalThis && globalThis.isSecureContext !== false && matchMedia('(pointer: coarse)').matches && this._hasNone !== true; }

  async open(signal) {
    if (!this.isAble()) throw new DOMException('This device does not say how it is held', 'NotSupportedError');
    const Event = globalThis.DeviceMotionEvent;
    if (this._isOpen || typeof Event.requestPermission !== 'function') return;
    while (!signal.aborted) {
      let answer;
      try { answer = await Event.requestPermission(); } catch (error) { if (error.name !== 'NotAllowedError') throw error; }
      if (answer === 'granted') {
        this._isOpen = true;
        return;
      }
      if (answer === 'denied') throw new DOMException('The user does not let this page know how the device is moved', 'NotAllowedError');
      await Promise.race([this._sound.touched(signal), new Promise((over) => { signal.addEventListener('abort', over); })]);
    }
  }
}

/** The way that things fall, in the axes of the device, for the angles of DeviceOrientationEvent. */
export function gravityIn([, beta, gamma]) {
  const b = beta * RADIANS, g = gamma * RADIANS;
  return [Math.cos(b) * Math.sin(g), -Math.sin(b), -Math.cos(b) * Math.cos(g)];
}

export class Motion {
  constructor(access) { this._access = access; }

  known() { return { isAble: this._access.isAble() }; }

  async watch({ interval = 0 }, call) {
    await this._access.open(call.signal);
    if (call.signal.aborted) return;
    await new Promise((ended, fail) => {
      let angles = null;
      let last = -Infinity;
      const stop = () => {
        clearTimeout(none);
        window.removeEventListener('devicemotion', moved);
        window.removeEventListener('deviceorientation', turned);
      };
      const hasNone = () => {
        stop();
        this._access._hasNone = true;
        fail(new DOMException('This device does not say how it is moved', 'NotSupportedError'));
      };
      const none = setTimeout(hasNone, PATIENCE_MS);
      const turned = ({ alpha, beta, gamma }) => { angles = beta === null || gamma === null ? null : [alpha ?? 0, beta, gamma]; };
      const moved = (event) => {
        const sample = readMotion(event, angles);
        // A computer without the sensors says so once.
        if (!sample) return hasNone();
        clearTimeout(none);
        const now = event.timeStamp;
        // An event that is a little early is not left out for that.
        if (now - last < interval * 900) return undefined;
        last = now;
        return call.tell(sample);
      };
      window.addEventListener('deviceorientation', turned);
      window.addEventListener('devicemotion', moved);
      call.signal.addEventListener('abort', () => {
        stop();
        ended();
      });
    });
  }
}

export function readMotion({ acceleration, accelerationIncludingGravity, rotationRate }, angles) {
  const read = (vector) => (vector && Number.isFinite(vector.x) ? [vector.x / G, vector.y / G, vector.z / G] : null);
  let all = read(accelerationIncludingGravity);
  let own = read(acceleration);
  const rotation = rotationRate && Number.isFinite(rotationRate.alpha) ? [rotationRate.alpha, rotationRate.beta, rotationRate.gamma].map((rate) => rate * RADIANS) : null;
  if (!all && !rotation) return null;
  const falls = angles && gravityIn(angles);
  if (all) {
    // By the standard a device at rest is pushed up; Safari says that it falls, as is meant here. How it is held tells the two apart.
    const isPushedUp = falls ? all[0] * falls[0] + all[1] * falls[1] + all[2] * falls[2] < 0 : !('webkitCompassHeading' in (globalThis.DeviceOrientationEvent?.prototype ?? {}));
    if (isPushedUp) [all, own] = [all, own].map((vector) => vector && vector.map((part) => -part));
  }
  const gravity = all && own ? all.map((part, i) => part - own[i]) : falls;
  return { angles, gravity, acceleration: own ?? (all && gravity ? all.map((part, i) => part - gravity[i]) : null), total: all, rotation };
}
