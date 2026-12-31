// Plays, records, reads aloud and looks at files in a browser, as apps do. The page is the demo's `--gallery media`.
//
//   node valdi_swiftui/tools/media_check.mjs <baseUrl> [folder for pictures]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
import { createServer } from 'node:http';
import { fileURLToPath } from 'node:url';
import { sleep } from '../../valdi_glass/tools/visual/smoke_lib.mjs';
import { Checks } from './gallery_checks.mjs';

const checks = new Checks('media_check.mjs', 'media');
const { open, step, shot, shows, names, give } = checks;
/** Twelve seconds, red, green, blue and white, with a tone. */
const FILM = fileURLToPath(new URL('./media/film.webm', import.meta.url));
const tap = async (name) => {
  // What stands over the page does not scroll.
  const [place] = await checks.session.all(name);
  if (!place || place.y + place.h > checks.session.viewport.height) await checks.session.reveal(name);
  await checks.session.tap(name);
};
const note = async (pattern) => (await names()).map((name) => pattern.exec(name)).find(Boolean) ?? [];
const COLORS = { red: [1, 0, 0], green: [0, 1, 0], blue: [0, 0, 1], white: [1, 1, 1] };
/** Which of the film's colors is in the middle of it, between the controls. */
async function color() {
  const { x, y, w, h } = await checks.session.find('Video');
  const [pixel] = await checks.pixels([[x + w * 0.12, y + h * 0.5]]);
  return Object.keys(COLORS).find((name) => COLORS[name].every((wanted, i) => (wanted ? pixel[i] > 150 : pixel[i] < 110))) ?? String(pixel);
}
const seen = (...wanted) => checks.session.waitFor(async () => wanted.includes(await color()), 15000, 20, `${wanted.join(' or ')} to be seen`);
const drag = async (name, from, to) => {
  const { x, y, w, h } = await checks.session.find(name);
  await checks.session.drag(x + w * from, y + h / 2, x + w * to, y + h / 2, { steps: 12 });
};

await open(['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream']);
await step('a film shows its first picture', async () => {
  await shows('film unknown');
  await give('Choose film', [FILM]);
  await shows('film ready 320x180 paused');
  await seen('red');
  await shows('Still 96x54');
  await sleep(300);
  await shot('1 film');
});
await step('it plays to its end', async () => {
  await tap('Play');
  await shows('playing');
  await seen('green', 'blue');
  await shows('paused ends 1');
  await seen('white');
  await shows('Remaining 0:00');
  await shot('2 end');
});
await step('it goes where the user drags it', async () => {
  await drag('Position', 0.9, 0.4);
  await seen('green');
  await drag('Position', 0.4, 0.6);
  await seen('blue');
  await tap('Skip Back 10 Seconds');
  await seen('red');
  await tap('Mute');
  await shows('Unmute');
});
await step('it fills the screen and comes back', async () => {
  await tap('Full Screen');
  await shows('Close');
  await sleep(700);
  await seen('red');
  await shot('3 full');
  await tap('Close');
  await sleep(700);
  await shows('Full Screen');
  await seen('red');
});
await step('a part of it is played again and again', async () => {
  await tap('Loop');
  await shows(/playing ends ([4-9]|\d\d) loops/, 25000);
  const [, before] = await note(/ends (\d+) loops/);
  if ((await color()) !== 'green') throw new Error(`it is ${await color()}`);
  // The controls go by themselves, maybe just before the finger comes.
  await checks.session.waitFor(async () => {
    const there = await names();
    if (there.some((name) => name.includes('paused'))) return true;
    await tap(there.includes('Pause') ? 'Pause' : 'Video');
    await sleep(700);
    return false;
  }, 40000, 100, 'it to stand still');
  if (before === undefined) throw new Error('it does not count');
});
await step('a sound is heard, measured, and ends', async () => {
  await checks.session.reveal('Play tone');
  await shows('sound 2.0 s, 2 channels finished 0');
  await tap('Play tone');
  await shows(/finished 1 loudest -(8|9|1\d)$/);
});
await step('what the microphone hears is written', async () => {
  await checks.session.reveal('Record samples');
  await tap('Record');
  await shows(/microphone granted ([1-9]|\d\d)\.\d s/);
  await shot('4 recorder');
  await tap('Stop recording');
  await shows(/still wrote m4a ([1-9]|\d\d)\.\d s heard/);
  for (const [button, kind] of [['Record samples', 'wav'], ['Record lossless', 'caf']]) {
    await tap(button);
    await shows(/microphone granted ([1-9]|\d\d)\.\d s/);
    await tap('Stop recording');
    await shows(new RegExp(`still wrote ${kind} ([1-9]|\\d\\d)\\.\\d s heard`));
  }
});
await step('a text is read, or the app hears that there is no voice', async () => {
  await checks.session.reveal('Speak');
  const [, voices] = await note(/speech silent, (\d+) voices/);
  await tap('Speak');
  await shows(Number(voices) > 0 ? /speech (speaking|finished)/ : 'speech cancelled');
});
await step('files are looked at', async () => {
  await tap('notes.txt');
  await shows('第三行');
  await sleep(500);
  await shot('5 text');
  await tap('Next');
  const frame = () => checks.session.page.locator('iframe').first();
  await frame().waitFor();
  const page = await (await frame().elementHandle()).contentFrame();
  if ((await page.locator('h1').innerText()) !== 'A page') throw new Error('the page is not there');
  // What is written in a file does not run.
  if ((await frame().getAttribute('sandbox')).includes('allow-scripts')) throw new Error('its scripts would run');
  await sleep(500);
  await shot('6 page');
  await tap('Next');
  await shows('Remaining 0:02');
  if ((await checks.session.page.locator('iframe').count()) !== 0) throw new Error('the page is still there');
  await tap('Next');
  await shows('picture');
  await sleep(500);
  await shot('7 picture');
  await tap('Next');
  await shows('This kind of file cannot be shown here.');
  await tap('Done');
  await shows('looks at nothing');
});
await step('a page from anyone reaches nobody', async () => {
  const { page } = checks.session;
  const asked = [];
  // The site of whoever wrote it.
  const site = createServer((request, response) => {
    asked.push(request.url);
    response.end();
  });
  await new Promise((ready) => { site.listen(0, '127.0.0.1', ready); });
  const from = `http://127.0.0.1:${site.address().port}`;
  await page.evaluate((address) => fetch(`${address}/hears`, { mode: 'no-cors' }).catch(() => {}), from);
  await page.evaluate(async (from) => {
    const { Documents } = await import(new URL('page_documents.mjs', document.baseURI).href);
    const text = `<!DOCTYPE html><html><head><meta charset="windows-1252"><meta http-equiv="refresh" content="0;url=${from}/refresh"><base href="${from}/">
      <link rel="stylesheet" href="${from}/style.css"><link rel="preload" as="image" href="${from}/early.png"><style>@import url(${from}/import.css); body { background: url(${from}/back.png); color: rgb(1, 2, 3) }</style></head>
      <body onload="fetch('${from}/run')"><h1>Gr\u00fc\u00dfe</h1><img src="${from}/seen.png"><img id="own" src="data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7">
      <video src="${from}/film.mp4" poster="${from}/poster.png"></video><iframe src="${from}/frame"></iframe><object data="${from}/object"></object><script>fetch('${from}/script')</scr` + `ipt>
      <a id="out" href="${from}/link" ping="${from}/ping">out</a><a id="in" href="#own">in</a><form action="${from}/form"><button>send</button></form></body></html>`;
    const bytes = Uint8Array.from(text, (letter) => letter.charCodeAt(0));
    globalThis.reading = new AbortController();
    new Documents({ read: () => bytes }).show({ path: '/mail.html', type: 'text/html', title: 'From anyone', place: [0, 0, 300, 300] }, { signal: globalThis.reading.signal });
  }, from);
  const frame = await (await page.locator('iframe[title="From anyone"]').elementHandle()).contentFrame();
  await frame.waitForSelector('h1');
  await sleep(1500);
  const seen = await frame.evaluate(() => ({ text: document.querySelector('h1').innerText, color: getComputedStyle(document.body).color, own: document.querySelector('#own').naturalWidth, mode: document.compatMode,
    links: ['#out', '#in'].map((name) => document.querySelector(name).target), url: location.protocol }));
  await page.evaluate(() => globalThis.reading.abort());
  site.close();
  if (asked.join() !== '/hears') throw new Error(`it asked for ${asked}`);
  if (JSON.stringify(seen) !== JSON.stringify({ text: 'Gr\u00fc\u00dfe', color: 'rgb(1, 2, 3)', own: 1, mode: 'CSS1Compat', links: ['_blank', ''], url: 'blob:' })) throw new Error(`it is ${JSON.stringify(seen)}`);
  // This one is the check's own. The browser says in the log what it kept the page from.
  checks.session.logs = checks.session.logs.filter(({ text }) => !text.includes(from) && !/Content Security Policy|sandboxed/.test(text));
});
await step('a browser says whether a video has a sound', async () => {
  const known = await checks.session.page.evaluate(async () => {
    const at = (name) => import(new URL(name, document.baseURI).href);
    const [{ Players }, { Sound }, { Pictures }] = await Promise.all([at('page_player.mjs'), at('page_sound.mjs'), at('page_pictures.mjs')]);
    const film = async (hasSound) => {
      const canvas = Object.assign(document.createElement('canvas'), { width: 64, height: 48 });
      const drawing = canvas.getContext('2d');
      const stream = canvas.captureStream(20);
      const context = new AudioContext();
      if (hasSound) {
        const sound = context.createMediaStreamDestination();
        const tone = context.createOscillator();
        tone.connect(sound);
        tone.start();
        stream.addTrack(sound.stream.getAudioTracks()[0]);
      }
      const recorder = new MediaRecorder(stream, { mimeType: 'video/webm' });
      const parts = [];
      recorder.ondataavailable = ({ data }) => parts.push(data);
      recorder.start(100);
      // A slow machine takes a while to give anything.
      const size = () => parts.reduce((sum, part) => sum + part.size, 0);
      for (let i = 0; i < 10 || (size() < 1000 && i < 400); i += 1) {
        drawing.fillStyle = i % 2 ? 'red' : 'blue';
        drawing.fillRect(0, 0, 64, 48);
        await new Promise((next) => { setTimeout(next, 50); });
      }
      await new Promise((over) => { recorder.onstop = over; recorder.stop(); });
      context.close();
      return new Uint8Array(await new Blob(parts).arrayBuffer());
    };
    const all = [];
    for (const hasSound of [true, false]) {
      const bytes = await film(hasSound);
      const players = new Players({ read: () => bytes }, new Pictures(), new Sound());
      const { width, height, hasSound: said } = await players.look({ path: '/a.webm' }, { signal: new AbortController().signal, tell() {} });
      all.push([width, height, said]);
    }
    return all;
  });
  if (JSON.stringify(known) !== '[[64,48,true],[64,48,false]]') throw new Error(`it says ${JSON.stringify(known)}`);
});

await open(['--use-fake-device-for-media-stream'], []);
await step('who said no is not recorded', async () => {
  await checks.session.reveal('Record');
  await tap('Record');
  await shows('microphone denied still refused');
});
await checks.end();
