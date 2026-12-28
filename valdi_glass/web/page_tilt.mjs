// How the device is held, for the effects that go by it.
//
//   createTiltInput({ mod, canvas }) -> { follow() }
//     The frame loop calls follow() once per frame, after the engine's step. The sensor runs while
//     the engine says that an effect which goes by it can be seen, and at no other time.
//
//     Safari hands out the sensor only when asked from a tap, and then asks the person. So it is
//     asked once, from a tap on such an effect: a question about motion comes when something that
//     moves was touched, and never out of nowhere.

// What neovaldi_wants_gravity returns.
const WANTED = 1, WANTED_AND_TOUCHED = 2;
const RADIANS = Math.PI / 180;
/** A tap's click comes this soon after the frame that saw the finger, in milliseconds. */
const TAP_MS = 1000;

/**
 * Gravity in the axes of the screen as it is shown: x right, y down, z into it. `beta` and `gamma`
 * are DeviceOrientationEvent's, `angle` how far the screen is turned from how the device is made
 * (screen.orientation.angle), all in degrees.
 */
export function gravityOf(beta, gamma, angle) {
  const b = beta * RADIANS, g = gamma * RADIANS, a = angle * RADIANS;
  // In the axes of the device: x right, y up, z out of the screen.
  const x = Math.cos(b) * Math.sin(g), y = -Math.sin(b), z = -Math.cos(b) * Math.cos(g);
  const right = x * Math.cos(a) - y * Math.sin(a), up = x * Math.sin(a) + y * Math.cos(a);
  return [right, -up, -z];
}

export function createTiltInput({ mod, canvas }) {
  const Orientation = window.DeviceOrientationEvent;
  if (Orientation === undefined) return { follow() {} };
  const mustAsk = typeof Orientation.requestPermission === 'function';
  let allowed = !mustAsk;
  let asked = false;
  let listening = false;
  let touchedAt = -Infinity;

  const onOrientation = ({ beta, gamma }) => {
    if (beta === null || gamma === null) return; // A computer without the sensor says so once.
    mod._neovaldi_gravity(...gravityOf(beta, gamma, window.screen.orientation?.angle ?? window.orientation ?? 0));
  };
  if (mustAsk) {
    canvas.addEventListener('click', () => {
      if (asked || performance.now() - touchedAt > TAP_MS) return;
      asked = true;
      Orientation.requestPermission().then((answer) => { allowed = answer === 'granted'; mod.requestFrame(); }, () => {});
    });
  }

  return {
    follow() {
      const wanted = mod._neovaldi_wants_gravity();
      if (wanted === WANTED_AND_TOUCHED) touchedAt = performance.now();
      const listen = allowed && wanted >= WANTED && !document.hidden;
      if (listen === listening) return;
      listening = listen;
      if (listen) {
        window.addEventListener('deviceorientation', onOrientation);
      } else {
        window.removeEventListener('deviceorientation', onOrientation);
        mod._neovaldi_gravity_stopped();
      }
    },
  };
}
