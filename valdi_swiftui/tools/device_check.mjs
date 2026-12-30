// Asks the browser where the device is, how it is held and whether there is a network, copies, pastes, notifies and hands files over, as apps do. The page is
// the demo's `--gallery device`.
//
//   node valdi_swiftui/tools/device_check.mjs <baseUrl> [folder for pictures]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
import { Checks } from './gallery_checks.mjs';

const checks = new Checks('device_check.mjs', 'device');
const { open, step, shot, shows } = checks;
const tap = async (name) => {
  // What stands over the page does not scroll.
  const [place] = await checks.session.all(name);
  if (!place || place.y + place.h > checks.session.viewport.height) await checks.session.reveal(name);
  await checks.session.tap(name);
};
const wait = (is, what) => checks.session.waitFor(is, 15000, 100, what);
const context = () => checks.session.page.context();
const inPage = (run, given) => checks.session.page.evaluate(run, given);

await open([], ['geolocation', 'notifications', 'clipboard-read', 'clipboard-write', 'accelerometer', 'gyroscope', 'magnetometer'], 'chromium');
await context().setGeolocation({ latitude: 48.85, longitude: 2.35, accuracy: 20 });
await step('an app learns where the device is, and that it moves', async () => {
  await shows('Place authorized');
  await tap('Start place');
  await shows(/48.85 2.35, 8\d\d km from home/);
  await context().setGeolocation({ latitude: 52.5, longitude: 13.4, accuracy: 20 });
  await shows('52.50 13.40, 0 km from home');
  await tap('Follow');
  await shows('live 52.50');
  await tap('Stop place');
  await shows('Start place');
  await shot('1 place');
});
await step('the network goes and comes', async () => {
  await shows('Around online');
  await context().setOffline(true);
  await shows('Around offline');
  await context().setOffline(false);
  await shows('Around online');
});
await step('how the device is held is known in angles', async () => {
  // As a phone says it that is held upright, by the standard.
  await inPage(() => {
    const G = 9.80665;
    const b = Math.PI / 3;
    const event = () => new DeviceMotionEvent('devicemotion', { acceleration: { x: 0, y: 0, z: 0 }, accelerationIncludingGravity: { x: 0, y: G * Math.sin(b), z: G * Math.cos(b) }, rotationRate: { alpha: 0, beta: 0, gamma: 0 }, interval: 16 });
    // This browser has no sensors, and says so.
    for (const name of ['devicemotion', 'deviceorientation']) window.addEventListener(name, (said) => { if ((said.acceleration?.x ?? said.beta ?? null) === null) said.stopImmediatePropagation(); }, true);
    globalThis.moves = setInterval(() => {
      window.dispatchEvent(new DeviceOrientationEvent('deviceorientation', { alpha: 0, beta: 60, gamma: 0 }));
      window.dispatchEvent(event());
    }, 50);
  });
  await tap('Feel how it is held');
  await shows(/pitch 60, roll -?0/);
  await inPage(() => clearInterval(globalThis.moves));
});
await step('the screen is kept on', async () => {
  const turn = async () => checks.session.tap((await checks.session.all('Keep awake')).find((node) => node.role === 'checkbox'));
  await inPage(() => {
    const request = navigator.wakeLock.request.bind(navigator.wakeLock);
    globalThis.locks = [];
    navigator.wakeLock.request = async (kind) => {
      const lock = await request(kind).catch(() => Object.assign(new EventTarget(), { released: false, async release() { this.released = true; } }));
      globalThis.locks.push(lock);
      return lock;
    };
  });
  await turn();
  await wait(() => inPage(() => globalThis.locks.length === 1 && !globalThis.locks[0].released), 'a lock');
  await turn();
  await wait(() => inPage(() => globalThis.locks[0].released), 'the lock to go');
});
await step('what is copied is there for others, and theirs is pasted', async () => {
  await tap('Copy');
  await wait(() => inPage(async () => (await navigator.clipboard.readText()) === 'from the app'), 'the text');
  await tap('Paste');
  await shows('pasted from the app');
  // Another app copies: the window is left for that.
  await inPage(async () => {
    await navigator.clipboard.writeText('from elsewhere');
    window.dispatchEvent(new Event('blur'));
  });
  await tap('Paste');
  await shows('pasted from elsewhere');
  await shot('2 paste');
});
await step('a notification comes when it is time, and answers', async () => {
  await shows('Notifications authorized, 0 to come');
  await tap('In an hour');
  await shows('authorized, 1 to come');
  await tap('Remove all');
  await shows('authorized, 0 to come');
  await tap('In a second');
  await shows('came Tea');
  const there = () => inPage(async () => (await (await navigator.serviceWorker.getRegistration()).getNotifications()).map(({ title, body, silent, actions }) => ({ title, body, silent, actions: actions.map((one) => one.title) })));
  await wait(async () => (await there()).length === 1, 'the notification');
  const [one] = await there();
  if (JSON.stringify(one) !== '{"title":"Tea","body":"It is ready","silent":true,"actions":["Later"]}') throw new Error(JSON.stringify(one));
  // The browser has no hand that touches it.
  const answer = (action) => context().serviceWorkers()[0].evaluate(async (chosen) => {
    const [notification] = await self.registration.getNotifications();
    self.dispatchEvent(new NotificationEvent('notificationclick', { notification, action: chosen }));
  }, action);
  await answer('later');
  await shows('chose later');
  await tap('In a second');
  await wait(async () => (await there()).length === 1, 'another');
  await tap('Remove all');
  await wait(async () => (await there()).length === 0, 'it to go');
});
await step('a file is moved where the user says', async () => {
  await inPage(() => {
    globalThis.saved = [];
    globalThis.showSaveFilePicker = async ({ suggestedName }) => ({ createWritable: async () => ({ write: async (file) => globalThis.saved.push(suggestedName, await file.text()), close: async () => {} }) });
  });
  await tap('Move a file');
  await shows('moved note.txt true');
  const saved = await inPage(() => globalThis.saved.join(' '));
  if (saved !== 'note.txt moved') throw new Error(saved);
});
await step('a link is shared as one', async () => {
  await inPage(() => {
    navigator.canShare = () => true;
    navigator.share = async (shared) => { globalThis.shared = shared; };
  });
  await tap('Share');
  await wait(() => inPage(() => globalThis.shared?.url === 'https://example.com/' || globalThis.shared?.url === 'https://example.com'), 'the link');
});
await step('a site opens in a tab, and the app waits', async () => {
  await context().route('https://example.com/**', (route) => route.fulfill({ contentType: 'text/html', body: '<title>A site</title>' }));
  await tap('Review');
  const other = context().waitForEvent('page');
  await tap('Site');
  const tab = await other;
  await tab.waitForURL('https://example.com/page');
  if (await tab.evaluate(() => window.opener !== null)) throw new Error('the site has a hold on the app');
  await tab.close();
  await shows('Opened in a new tab');
  await shot('3 site');
  await checks.session.tap('Done');
});

await open([], []);
await step('a user who does not allow it is heard', async () => {
  await tap('Start place');
  await shows('Place denied');
  await shows('not allowed');
  await tap('Ask');
  await shows('Notifications denied');
  await tap('In a second');
  await shows('not allowed');
  await shot('4 denied');
});
await checks.end();
