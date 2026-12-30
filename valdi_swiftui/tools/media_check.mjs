// Plays, records, reads aloud and looks at files in a browser, as apps do. The page is the demo's `--gallery media`.
//
//   node valdi_swiftui/tools/media_check.mjs <baseUrl> [folder for pictures]
//
//   baseUrl   where a folder made by stage_web.sh is served (valdi_glass/tools/serve_webgpu.py)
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
  if ((await frame().getAttribute('sandbox')) !== '') throw new Error('its scripts would run');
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

await open(['--use-fake-device-for-media-stream'], []);
await step('who said no is not recorded', async () => {
  await checks.session.reveal('Record');
  await tap('Record');
  await shows('microphone denied still refused');
});
await checks.end();
