// What the page's services say of the device, its place and its movement, and how they ask, with a browser that a test moves.
//   node --test valdi_glass/tools/page_device_test.mjs

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { runInNewContext } from 'node:vm';

const permissions = {};
class Status extends EventTarget {
  constructor(state) { super(); this.state = state; }
  become(state) { this.state = state; this.onchange?.(); }
}
const page = Object.assign(new EventTarget(), { visibilityState: 'visible' });
const windowTarget = new EventTarget();
const locks = [];
const browser = {
  onLine: true,
  permissions: { query: async ({ name }) => { if (!permissions[name]) throw new TypeError(name); return permissions[name]; } },
  geolocation: {
    asked: 0, watches: new Map(),
    getCurrentPosition(found, failed) { this.asked += 1; Object.assign(this, { found, failed }); },
    watchPosition(found, failed, options) { this.watches.set(this.watches.size + 1, { found, failed, options }); return this.watches.size; },
    clearWatch(id) { this.watches.delete(id); },
  },
  wakeLock: { request: async () => { const lock = { released: false, release() { this.released = true; } }; locks.push(lock); return lock; } },
};
Object.defineProperty(globalThis, 'navigator', { value: browser, configurable: true });
for (const name of ['addEventListener', 'removeEventListener', 'dispatchEvent']) windowTarget[name] = windowTarget[name].bind(windowTarget);
Object.assign(globalThis, { document: page, window: windowTarget, isSecureContext: true, matchMedia: () => ({ matches: true }), DeviceMotionEvent: class {},
  addEventListener: windowTarget.addEventListener, dispatchEvent: windowTarget.dispatchEvent });

const { Locations, headingOf } = await import('../web/page_location.mjs');
const { MotionAccess, Motion, gravityIn, readMotion } = await import('../web/page_motion.mjs');
const { Connection, Device, turnOf } = await import('../web/page_device.mjs');
const { Identity } = await import('../web/page_identity.mjs');
const { Notifications } = await import('../web/page_notifications.mjs');
const { Clipboard } = await import('../web/page_clipboard.mjs');

const soon = () => new Promise((next) => { setImmediate(next); });
function listener(content) {
  const control = new AbortController();
  const told = [];
  return { control, told, signal: control.signal, content, tell: (values, extra) => told.push(extra?.content ? [values, new TextDecoder().decode(extra.content)] : values) };
}

test('nobody is asked where they are before the app asks, and what they say is heard', async () => {
  permissions.geolocation = new Status('prompt');
  const access = new MotionAccess({});
  const service = new Locations(access);
  await service.prepare();
  const heard = listener();
  const changes = service.changes({}, heard);
  assert.deepEqual([service.known(), browser.geolocation.asked], [{ state: 'prompt', hasHeading: true }, 0]);
  const asked = service.ask();
  assert.equal(browser.geolocation.asked, 1);
  // The user closes the question: the browser may be asked again.
  browser.geolocation.failed({ code: 1 });
  assert.equal(await asked, 'prompt');
  const again = service.ask();
  permissions.geolocation.become('granted');
  // Allowed, though where the device is cannot be found out.
  browser.geolocation.failed({ code: 2 });
  assert.equal(await again, 'granted');
  assert.deepEqual(heard.told, ['granted']);
  heard.control.abort();
  await changes;
  globalThis.isSecureContext = false;
  assert.equal(service.known().state, 'unable');
  assert.throws(() => service.watch({}, listener()), { name: 'NotAllowedError' });
  globalThis.isSecureContext = true;
});

test('a place is told until nobody wants it, and an end of the permission ends it', async () => {
  const service = new Locations(new MotionAccess({}));
  await service.prepare();
  const one = listener();
  const watching = service.watch({ isPrecise: false }, one);
  const coords = { latitude: 1, longitude: 2, accuracy: 3, altitude: null, altitudeAccuracy: null, heading: NaN, speed: 0 };
  const watch = browser.geolocation.watches.get(1);
  watch.found({ coords, timestamp: 5 });
  watch.failed({ code: 3 });
  assert.deepEqual(one.told, [{ ...coords, heading: null, time: 5 }, null]);
  assert.equal(watch.options.enableHighAccuracy, false);
  // Another hears at once what is known.
  const once = listener();
  await service.watch({ once: true }, once);
  assert.equal(once.told[0].latitude, 1);
  one.control.abort();
  await watching;
  assert.equal(browser.geolocation.watches.size, 0);
  const other = service.watch({}, listener());
  permissions.geolocation.become('denied');
  browser.geolocation.watches.get(1).failed({ code: 1, message: 'no' });
  await assert.rejects(other, { name: 'NotAllowedError' });
  assert.equal(service.known().state, 'denied');
});

test('the top of the device points where the compass says', () => {
  assert.deepEqual(headingOf({ alpha: 90, beta: 0, absolute: true }), { degrees: 270 });
  assert.deepEqual(headingOf({ alpha: 90, beta: 120, absolute: true }), { degrees: 90 });
  assert.equal(headingOf({ alpha: 90, beta: 0, absolute: false }), undefined);
  assert.deepEqual(headingOf({ webkitCompassHeading: 12, webkitCompassAccuracy: 5 }), { degrees: 12, accuracy: 5 });
  assert.equal(headingOf({ webkitCompassHeading: 12, webkitCompassAccuracy: -1 }), undefined);
});

test('gravity points down whichever way a browser counts', () => {
  const near = (a, b) => a.forEach((part, i) => assert.ok(Math.abs(part - b[i]) < 1e-9, `${a} is not ${b}`));
  near(gravityIn([0, 90, 0]), [0, -1, 0]);
  const G = 9.80665;
  const upright = [0, 90, 0];
  // By the standard: pushed up by what holds it, and moved to the right.
  const standard = readMotion({ accelerationIncludingGravity: { x: G / 10, y: G, z: 0 }, acceleration: { x: G / 10, y: 0, z: 0 }, rotationRate: { alpha: 180, beta: 0, gamma: 0 } }, upright);
  near(standard.gravity, [0, -1, 0]);
  near(standard.acceleration, [-0.1, 0, 0]);
  near(standard.rotation, [Math.PI, 0, 0]);
  const safari = readMotion({ accelerationIncludingGravity: { x: -G / 10, y: -G, z: 0 }, acceleration: { x: -G / 10, y: 0, z: 0 } }, upright);
  near(safari.gravity, [0, -1, 0]);
  near(safari.total, [-0.1, -1, 0]);
  assert.equal(safari.rotation, null);
  assert.equal(readMotion({ accelerationIncludingGravity: { x: null }, rotationRate: { alpha: null } }, null), null);
});

test('Safari is asked for the sensors when the user touches the page', async () => {
  let touch;
  let answers = [Promise.reject(new DOMException('touch first', 'NotAllowedError')), 'granted'];
  answers[0].catch(() => {});
  DeviceMotionEvent.requestPermission = async () => answers.shift();
  const access = new MotionAccess({ touched: () => new Promise((touched) => { touch = touched; }) });
  const heard = listener();
  const watching = new Motion(access).watch({ interval: 0.05 }, heard);
  await soon();
  assert.equal(answers.length, 1);
  touch();
  await soon();
  assert.equal(answers.length, 0);
  const move = (timeStamp) => {
    const event = new Event('devicemotion');
    Object.defineProperty(event, 'timeStamp', { value: timeStamp });
    windowTarget.dispatchEvent(Object.assign(event, { accelerationIncludingGravity: { x: 0, y: 0, z: 9.80665 }, acceleration: null, rotationRate: null }));
  };
  for (const time of [1000, 1016, 1033, 1050]) move(time);
  assert.equal(heard.told.length, 2);
  heard.control.abort();
  await watching;
  answers = ['denied'];
  await assert.rejects(new MotionAccess({}).open(new AbortController().signal), { name: 'NotAllowedError' });
  delete DeviceMotionEvent.requestPermission;
});

test('a device is turned as its screen says', () => {
  assert.equal(turnOf({ type: 'portrait-primary', angle: 0 }), 0);
  assert.equal(turnOf({ type: 'landscape-primary', angle: 90 }), 90);
  assert.equal(turnOf({ type: 'landscape-primary', angle: 0 }), null);
  assert.equal(turnOf(undefined), null);
});

test('the screen stays on while the app wants it and the page is seen', async () => {
  const one = listener();
  const awake = new Device().stayAwake({}, one);
  await soon();
  assert.equal(locks.length, 1);
  locks[0].released = true;
  page.dispatchEvent(new Event('visibilitychange'));
  await soon();
  assert.equal(locks.length, 2);
  one.control.abort();
  await awake;
  await soon();
  assert.ok(locks[1].released);
});

test('the network is there or not', async () => {
  const service = new Connection();
  const one = listener();
  const changes = service.changes({}, one);
  assert.deepEqual(service.known(), { isOnline: true, type: null, savesData: false });
  browser.onLine = false;
  dispatchEvent(new Event('offline'));
  assert.deepEqual([service.known().isOnline, one.told.length], [false, 1]);
  one.control.abort();
  await changes;
  browser.onLine = true;
});

test('a notification is shown when the user allows it, answers, and goes away', async () => {
  const shown = [];
  let answer = 'default';
  globalThis.Notification = class {
    static permission = 'default';
    static requests = 0;
    static async requestPermission() { Notification.requests += 1; Notification.permission = answer; return answer; }
    constructor(title, options) { Object.assign(this, { title, options, isClosed: false }); shown.push(this); }
    close() { this.isClosed = true; this.onclose?.(); }
  };
  windowTarget.focus = () => {};
  let touch;
  const service = new Notifications({ read: () => undefined }, { touched: () => new Promise((touched) => { touch = touched; }) });
  await service.prepare();
  assert.equal(service.known().state, 'prompt');
  await assert.rejects(service.show({ title: 'a' }, listener()), { name: 'NotAllowedError' });
  // A browser that wants a touch says nothing at once; then the user is asked with their next.
  const asked = service.ask();
  await soon();
  assert.equal(Notification.requests, 1);
  answer = 'granted';
  touch();
  assert.equal(await asked, 'granted');
  const one = listener();
  const showing = service.show({ title: 'a', body: 'b', isSilent: true, stays: false }, one);
  await soon();
  assert.deepEqual([shown[0].title, shown[0].options.silent], ['a', true]);
  shown[0].onclick();
  await showing;
  assert.deepEqual([one.told, shown[0].isClosed], [[{ what: 'opened' }], true]);
  const other = listener();
  const going = service.show({ title: 'c' }, other);
  await soon();
  other.control.abort();
  await going;
  assert.ok(shown[1].isClosed);
});

test('a page that is not safe starts all the same', async () => {
  const { randomUUID } = crypto;
  // As browsers have it there.
  Object.defineProperty(Object.getPrototypeOf(crypto), 'randomUUID', { value: undefined, configurable: true });
  globalThis.isSecureContext = false;
  const [one, other] = [new Notifications({}, {}), new Notifications({}, {})];
  await one.prepare();
  assert.equal(one.known().state, 'unable');
  assert.notEqual(one._page, other._page);
  globalThis.isSecureContext = true;
  Object.defineProperty(Object.getPrototypeOf(crypto), 'randomUUID', { value: randomUUID, configurable: true });
});

test('a button of a notification brings the page to the front only if it is to', async () => {
  const listeners = {};
  let pages = [];
  const opened = [];
  const worker = { location: 'https://app.example/sw.js', clients: { matchAll: async () => pages, openWindow: async (url) => opened.push(url) }, addEventListener: (name, hear) => { listeners[name] = hear; } };
  runInNewContext(readFileSync(new URL('../web/sw.js', import.meta.url), 'utf8'), { self: worker, URL, Set, MessageChannel, setTimeout, Promise });
  const browserWorker = Object.assign(new EventTarget(), { startMessages() {}, getRegistration: async () => ({ active: true, showNotification: async (title, options) => { shown = { ...options, close() {} }; }, getNotifications: async () => [] }) });
  let shown;
  Notification.permission = 'granted';
  browser.serviceWorker = browserWorker;
  const service = new Notifications({}, {});
  await service.prepare();
  const heard = [];
  let focused = 0;
  for (const [action, isSeen] of [['done', 0], ['open', 1], ['', 1]]) {
    const one = listener();
    service.show({ title: 'a', actions: [{ action: 'done', title: 'Done', isQuiet: true }, { action: 'open', title: 'Open', isQuiet: false }] }, one);
    await soon();
    assert.deepEqual(shown.actions, [{ action: 'done', title: 'Done' }, { action: 'open', title: 'Open' }]);
    pages = [{ focus: async () => { focused += 1; }, postMessage: (data, ports) => browserWorker.dispatchEvent(Object.assign(new Event('message'), { data, ports })) }];
    focused = 0;
    let done;
    listeners.notificationclick({ notification: shown, action, waitUntil: (work) => { done = work; } });
    await done;
    heard.push(...one.told);
    assert.equal(focused, isSeen, action);
  }
  assert.deepEqual(heard, [{ what: 'opened', action: 'done' }, { what: 'opened', action: 'open' }, { what: 'opened' }]);
  pages = [];
  let done;
  listeners.notificationclick({ notification: shown, action: 'done', waitUntil: (work) => { done = work; } });
  await done;
  assert.deepEqual(opened, ['./']);
  delete browser.serviceWorker;
});

test('the clipboard is read when it is asked for, and what the user pastes is told', async () => {
  const service = new Clipboard();
  await assert.rejects(service.read({ types: ['text/plain'] }, listener()), { name: 'NotSupportedError' });
  browser.clipboard = { readText: async () => 'typed' };
  const text = listener();
  await service.read({ types: ['text/plain', 'image/png'] }, text);
  assert.deepEqual(text.told, [[{ item: 0, type: 'text/plain' }, 'typed']]);
  browser.clipboard.read = async () => [{ types: ['text/plain', 'text/html'], getType: async (type) => new Blob([type]) }];
  const some = listener();
  await service.read({ types: ['text/html'] }, some);
  assert.deepEqual(some.told, [[{ item: 0, type: 'text/html' }, 'text/html']]);
  const one = listener();
  const changes = service.changes({}, one);
  page.dispatchEvent(Object.assign(new Event('paste'), { clipboardData: { getData: () => 'pasted' } }));
  windowTarget.dispatchEvent(new Event('blur'));
  assert.deepEqual(one.told, ['pasted', null]);
  one.control.abort();
  await changes;
});

test('the owner of the device is asked for by a passkey of the app, which is made once', async () => {
  const kept = new Map();
  const asked = [];
  let marks = 5;
  const said = () => { const bytes = new Uint8Array(37); bytes[32] = marks; return bytes.buffer; };
  Object.assign(globalThis, {
    PublicKeyCredential: { isUserVerifyingPlatformAuthenticatorAvailable: async () => true },
    localStorage: { getItem: (key) => kept.get(key) ?? null, setItem: (key, value) => kept.set(key, value), removeItem: (key) => kept.delete(key) },
  });
  browser.credentials = {
    create: async ({ publicKey }) => { asked.push(['create', publicKey.authenticatorSelection.userVerification]); return { rawId: new Uint8Array([1, 2, 250]).buffer, response: { getAuthenticatorData: said } }; },
    get: async ({ publicKey }) => {
      asked.push(['get', [...publicKey.allowCredentials[0].id]]);
      if (marks === undefined) throw new DOMException('no', 'NotAllowedError');
      return { response: { authenticatorData: said() } };
    },
  };
  const identity = new Identity('app');
  assert.deepEqual(identity.known(), { canAsk: false });
  await identity.prepare();
  assert.deepEqual(identity.known(), { canAsk: true });
  const call = { signal: new AbortController().signal };
  await identity.ask({ name: 'App' }, call);
  await identity.ask({ name: 'App' }, call);
  assert.deepEqual(asked, [['create', 'required'], ['get', [1, 2, 250]]]);
  // A device that only says that somebody is there has not asked who.
  marks = 1;
  await assert.rejects(identity.ask({ name: 'App' }, call), { name: 'NotAllowedError' });
  marks = undefined;
  await assert.rejects(identity.ask({ name: 'App' }, call), { name: 'NotAllowedError' });
  assert.equal(kept.size, 0, 'The passkey may be gone: there will be another');
});
