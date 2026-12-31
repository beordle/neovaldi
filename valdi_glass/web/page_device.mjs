// What the browser knows of the device and of its way to the network, and other sites, as services of the page (page_services.mjs).
//
//   Device
//     known() -> { battery: { level, isCharging } | null, turn }         at once. `turn` is how a device that is held upright was turned, 0, 90, 180 or 270 degrees to
//                                                 the left; null for one that is not held, and `battery` is null in browsers that say nothing of it
//     changes({}, call)                           tells each time that `known()` says something else
//     stayAwake({}, call)                         keeps the screen on for as long as the call goes on and the page is seen, in browsers that do so
//   Connection
//     known() -> { isOnline, type, savesData }    at once; `type` is 'wifi', 'cellular', 'ethernet' and so on, or null where the browser does not say
//     changes({}, call)
//   Site
//     open({ url }) -> isOpen                     in a tab of its own, which has no hold on the app; false if the browser did not let the page do so

/** Listens to things for as long as a call goes on. */
function listen(call, places, tell) {
  return new Promise((ended) => {
    for (const [target, name] of places) target?.addEventListener?.(name, tell, { signal: call.signal });
    call.signal.addEventListener('abort', ended);
  });
}

export class Device {
  async prepare() { this._battery = await navigator.getBattery?.().catch(() => undefined); }

  known() {
    const battery = this._battery;
    return { battery: battery ? { level: battery.level, isCharging: battery.charging } : null, turn: turnOf(globalThis.screen?.orientation) };
  }

  changes(values, call) {
    return listen(call, [[this._battery, 'levelchange'], [this._battery, 'chargingchange'], [globalThis.screen?.orientation, 'change']], () => call.tell(null));
  }

  stayAwake(values, call) { return keepAwake(call.signal); }
}

/** Keeps the screen on until the signal, while the page is seen, in browsers that do so. */
export async function keepAwake(signal) {
  let lock;
  let isAsking = false;
  const hold = async () => {
    if (document.visibilityState !== 'visible' || signal.aborted || isAsking || (lock && !lock.released)) return;
    isAsking = true;
    lock = await navigator.wakeLock?.request('screen').catch(() => undefined);
    isAsking = false;
    if (signal.aborted) lock?.release();
  };
  hold();
  // The browser lets go of it each time that the page is not seen.
  await listen({ signal }, [[document, 'visibilitychange']], hold);
  lock?.release();
}

/** How far a device that is upright by itself was turned to the left. One that lies by itself, such as a computer, is not turned. */
export function turnOf(orientation) {
  if (!orientation?.type) return null;
  const isAcross = orientation.angle % 180 !== 0;
  return orientation.type.startsWith('landscape') === isAcross ? orientation.angle : null;
}

export class Connection {
  known() {
    const { type, saveData = false } = navigator.connection ?? {};
    return { isOnline: navigator.onLine !== false, type: type && type !== 'unknown' ? type : null, savesData: saveData };
  }
  changes(values, call) { return listen(call, [[globalThis, 'online'], [globalThis, 'offline'], [navigator.connection, 'change']], () => call.tell(null)); }
}

export class Site {
  open({ url }) {
    // Opened empty first: with `noopener` a browser does not say whether it was opened at all.
    const tab = window.open('', '_blank');
    if (!tab) return false;
    tab.opener = null;
    tab.location.replace(url);
    return true;
  }
}
