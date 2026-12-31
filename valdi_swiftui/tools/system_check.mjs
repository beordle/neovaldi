// Uses the modules of the system in a browser: the camera, which is one that the browser makes up, the user's photos, and UIKit's
// picker. The page is the demo's `--gallery system`.
//
//   node valdi_swiftui/tools/system_check.mjs <baseUrl> [folder for pictures]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
import { sleep } from '../../valdi_glass/tools/visual/smoke_lib.mjs';
import { Checks } from './gallery_checks.mjs';

const checks = new Checks('system_check.mjs', 'system');
const { open, step, shot, shows, names, give, middle } = checks;
/** Files of pictures, made by the browser itself. */
const pictures = (sizes) => checks.session.page.evaluate((wanted) => Promise.all(wanted.map(async ([width, height, type, color]) => {
  const canvas = new OffscreenCanvas(width, height);
  const context = canvas.getContext('2d');
  context.fillStyle = color;
  context.fillRect(0, 0, width, height);
  context.fillStyle = 'white';
  context.fillRect(width / 4, height / 4, width / 2, height / 2);
  return Array.from(new Uint8Array(await (await canvas.convertToBlob({ type })).arrayBuffer()));
})), sizes).then((all) => all.map((bytes, i) => ({ name: `${i + 1}.${sizes[i][2].split('/')[1]}`, mimeType: sizes[i][2], buffer: Buffer.from(bytes) })));

await open(['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream']);
await step('the user is asked when the app asks', async () => {
  await shows('camera notDetermined stopped');
  await checks.session.page.evaluate(() => {
    const { mediaDevices } = navigator;
    const ask = mediaDevices.getUserMedia.bind(mediaDevices);
    globalThis.cameras = [];
    mediaDevices.getUserMedia = async (wanted) => {
      const stream = await ask(wanted);
      globalThis.cameras.push(...stream.getVideoTracks());
      return stream;
    };
  });
  await checks.session.tap('Start camera');
  await shows('camera authorized running');
});
await step('the preview shows the camera', async () => {
  await sleep(1500);
  // The browser's camera sees something green.
  const [red, green, blue] = await middle('Preview');
  if (green < 100 || red > green || blue > green) throw new Error(`it is ${[red, green, blue]}`);
  await shot('1 camera');
});
await step('a photo is taken', async () => {
  await checks.session.tap('Shoot');
  await shows(/photo \d{3,}x\d{3,}/);
  await shows('Taken photo');
  await sleep(500);
  await shot('2 photo');
});
await step('the camera is closed while nobody sees the page', async () => {
  // A browser without a window has no page in the background, so the page is told what it would be told.
  const see = (state) => checks.session.page.evaluate((now) => {
    Object.defineProperty(document, 'visibilityState', { value: now, configurable: true });
    document.dispatchEvent(new Event('visibilitychange'));
  }, state);
  const live = () => checks.session.page.evaluate(() => globalThis.cameras.map((track) => track.readyState === 'live'));
  await see('hidden');
  await checks.session.waitFor(async () => !(await live()).includes(true), 5000, 100, 'the camera to be closed');
  await see('visible');
  await checks.session.waitFor(async () => (await live()).filter(Boolean).length === 1, 10000, 100, 'the camera to be opened again');
  await sleep(1500);
  const [red, green, blue] = await middle('Preview');
  if (green < 100 || red > green || blue > green) throw new Error(`it is ${[red, green, blue]}`);
});
await step('the camera is closed', async () => {
  await checks.session.tap('Stop camera');
  await shows('camera authorized stopped');
});
await step('one photo is picked, and written as a JPEG', async () => {
  await give('Pick one', await pictures([[300, 200, 'image/png', 'teal']]));
  await shows('photos png 300x200 jpeg 300x200');
  await shows('Picked 1');
});
await step('of more than there may be, the user selects in order', async () => {
  await give('Pick two', await pictures([[90, 60, 'image/jpeg', 'crimson'], [80, 80, 'image/webp', 'gold'], [70, 110, 'image/png', 'indigo']]));
  await shows('0 selected, up to 2');
  await sleep(800);
  await checks.session.tap('3.png');
  await checks.session.tap('1.jpeg');
  await shows('2 selected, up to 2');
  await sleep(500);
  await shot('3 selection');
  await checks.session.tap('Add');
  await shows('photos png 70x110 jpeg 70x110, jpeg 90x60 jpeg 90x60');
});
await step('a square is cut out of a chosen photo', async () => {
  await give('Choose and cut', await pictures([[400, 300, 'image/png', 'seagreen']]));
  await shows('Move and Scale');
  await sleep(800);
  await shot('4 cut');
  await checks.session.tap('Choose');
  await shows('picker 300x300');
});
await step('UIKit takes a photo', async () => {
  await sleep(800);
  await checks.session.tap('Take');
  await shows('Take Picture');
  await sleep(1800);
  await shot('5 picker');
  await checks.session.tap('Take Picture');
  await shows('Use Photo');
  await checks.session.tap('Use Photo');
  await shows(/picker \d{3,}x\d{3,}/);
  await sleep(800);
  await shot('6 taken');
});

await open(['--use-fake-device-for-media-stream'], []);
await step('who said no is not asked again', async () => {
  await checks.session.tap('Start camera');
  await shows('camera denied stopped');
  await shot('7 denied');
});
await step('photos need no permission', async () => {
  await give('Pick one', await pictures([[30, 20, 'image/png', 'teal']]));
  await shows('photos png 30x20');
});

await open([], ['camera']);
await step('a device without a camera has none', async () => {
  await shows('camera authorized stopped');
  await checks.session.tap('Start camera');
  await sleep(500);
  if (!(await names()).some((name) => name.includes('camera authorized stopped'))) throw new Error('it has one');
});

// The same page as another device would open it from a computer in the same network: over plain http.
const address = new URL(checks.baseUrl);
const name = address.hostname;
address.hostname = 'another.test';
await open([`--host-resolver-rules=MAP another.test ${name}`], undefined, undefined, address.href);
await step('a page that is not safe starts, and has no camera', async () => {
  if (await checks.session.page.evaluate(() => isSecureContext)) throw new Error('it is safe');
  await shows('camera restricted stopped');
  // The browser says of the server's header that it does nothing here.
  checks.session.logs = checks.session.logs.filter(({ text }) => !text.includes('Cross-Origin-Opener-Policy'));
  await give('Pick one', await pictures([[30, 20, 'image/png', 'teal']]));
  await shows('photos png 30x20');
});
await checks.end();
