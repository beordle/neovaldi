// The camera and the microphone are open for no longer than they are wanted, whatever the page waits for by then.
//   node --test valdi_glass/tools/page_capture_test.mjs

import assert from 'node:assert/strict';
import { test } from 'node:test';

const page = Object.assign(new EventTarget(), { visibilityState: 'visible' });
page.createElement = () => new Video();
Object.assign(globalThis, { document: page, isSecureContext: true, screen: {}, matchMedia: () => ({ matches: false }) });

const soon = (time = 5) => new Promise((go) => { setTimeout(go, time); });
/** One that goes on when the test says so. */
function gate() {
  let open;
  const wait = new Promise((go) => { open = go; });
  return Object.assign(wait, { open });
}
const tracks = [];
class Track {
  constructor(kind) { Object.assign(this, { kind, isLive: true, constraints: [] }); tracks.push(this); }
  stop() { this.isLive = false; }
  getSettings() { return this.kind === 'audio' ? { sampleRate: 48000 } : { deviceId: 'front' }; }
  getConstraints() { return {}; }
  async applyConstraints(all) { this.constraints.push(all.advanced); }
}
let playing;
class Video extends EventTarget {
  constructor() { super(); Object.assign(this, { videoWidth: 4, videoHeight: 3, readyState: 0 }); }
  async play() { await playing; }
  requestVideoFrameCallback() {}
}
let asking;
const asked = [];
const browser = {
  permissions: { query: async ({ name }) => statuses[name] },
  mediaDevices: { addEventListener() {}, enumerateDevices: async () => [], getUserMedia: async (wanted) => {
    asked.push(wanted);
    await asking;
    const track = new Track(wanted.video ? 'video' : 'audio');
    return { getTracks: () => [track], getVideoTracks: () => [track], getAudioTracks: () => [track] };
  } },
};
const statuses = { camera: { state: 'granted' }, microphone: { state: 'granted' } };
Object.defineProperty(globalThis, 'navigator', { configurable: true, value: browser });
let resuming;
let heard;
globalThis.AudioContext = class {
  constructor({ sampleRate = 48000 } = {}) { Object.assign(this, { sampleRate, destination: {}, audioWorklet: { addModule: async () => {} } }); }
  createMediaStreamSource() { return { connect: (to) => to }; }
  async resume() { await resuming; }
  async close() {}
};
globalThis.AudioWorkletNode = class {
  constructor() { this.port = {}; heard = (samples) => this.port.onmessage({ data: [Float32Array.from(samples)] }); }
  connect() {}
  disconnect() {}
};

const { Cameras } = await import('../web/page_camera.mjs');
const { CaptureAccess } = await import('../web/page_capture_access.mjs');
const { MemoryFiles } = await import('../web/page_files.mjs');
const { Pictures } = await import('../web/page_pictures.mjs');
const { Recorders } = await import('../web/page_recorder.mjs');
const { readSound } = await import('../web/page_sound_files.mjs');

function start() {
  const access = new CaptureAccess();
  const files = new MemoryFiles();
  tracks.length = 0;
  asked.length = 0;
  [asking, playing, resuming] = [];
  const control = new AbortController();
  const told = [];
  return { access, files, cameras: new Cameras(new Pictures(), access), recorders: new Recorders(files, access), control, told, call: { number: 1, signal: control.signal, tell: (values) => values && told.push(values) } };
}
const wave = { path: '/a.wav', kind: 'wav', format: 'lpcm', rate: 8000, bits: 16 };

test('a camera is closed at whatever moment nobody wants it any more', async () => {
  for (const moment of ['asking', 'playing', 'running']) {
    const { cameras, control, call } = start();
    if (moment === 'asking') asking = gate();
    if (moment === 'playing') playing = gate();
    const over = cameras.open({ id: 'user' }, call);
    await soon();
    control.abort();
    const isStillThere = () => tracks.some((track) => track.isLive);
    if (moment !== 'asking') assert.equal(isStillThere(), false, moment);
    asking?.open?.();
    // Even if the browser never says that it plays.
    if (moment !== 'playing') await over;
    await soon();
    assert.equal(tracks.length, 1, moment);
    assert.equal(isStillThere(), false, moment);
  }
});

test('a camera is closed while the page is not seen, and is the same one after that', async () => {
  const { cameras, control, call, told } = start();
  const over = cameras.open({ id: 'user' }, call);
  await soon();
  await cameras.set({ camera: 1, zoom: 2 });
  const see = async (state) => {
    page.visibilityState = state;
    page.dispatchEvent(new Event('visibilitychange'));
    await soon();
  };
  await see('hidden');
  assert.deepEqual([tracks.length, tracks[0].isLive, told.at(-1)], [1, false, { isInterrupted: true, why: 'hidden' }]);
  await assert.rejects(cameras.photo({ camera: 1 }, call), { name: 'InvalidStateError' });
  await cameras.set({ camera: 1, torch: true });
  await see('visible');
  assert.deepEqual([tracks.length, tracks[1].isLive, told.at(-1)], [2, true, { isInterrupted: false }]);
  assert.deepEqual([asked[1].video.deviceId, tracks[1].constraints], [{ exact: 'front' }, [[{ zoom: 2 }, { torch: true }]]]);
  // Another app has it for a while.
  tracks[1].onmute();
  assert.deepEqual(told.at(-1), { isInterrupted: true, why: 'taken' });
  tracks[1].onunmute();
  await see('hidden');
  control.abort();
  await over;
  await see('visible');
  assert.deepEqual([tracks.length, tracks[1].isLive], [2, false]);
  // It is taken away for good.
  const other = start();
  const taken = other.cameras.open({ id: 'user' }, other.call);
  await soon();
  tracks[0].onended();
  await assert.rejects(taken, { name: 'NotReadableError' });
});

test('one that is started while the page is not seen waits for that', async () => {
  const { cameras, control, call, told } = start();
  page.visibilityState = 'hidden';
  const over = cameras.open({ id: 'user' }, call);
  await soon();
  assert.deepEqual([asked.length, told], [0, [{ isInterrupted: true, why: 'hidden' }]]);
  page.visibilityState = 'visible';
  page.dispatchEvent(new Event('visibilitychange'));
  await soon();
  assert.deepEqual([asked.length, told.slice(1)], [1, [{ width: 4, height: 3, camera: 'front' }, { isInterrupted: false }]]);
  control.abort();
  await over;
});

test('a microphone is closed at whatever moment nobody wants it any more', async () => {
  for (const moment of ['asking', 'resuming', 'delay', 'running']) {
    for (const way of ['cancel', 'finish']) {
      const { recorders, control, call, told } = start();
      if (moment === 'asking') asking = gate();
      if (moment === 'resuming') resuming = gate();
      const over = recorders.record({ ...wave, delay: moment === 'delay' ? 0.05 : 0 }, call);
      await soon();
      // However busy the machine is, it runs once it says so.
      for (let tries = 0; moment === 'running' && told.length === 0 && tries < 1000; tries += 1) await soon();
      if (way === 'cancel') control.abort();
      else recorders.finish({ recorder: 1 });
      await over;
      asking?.open?.();
      resuming?.open?.();
      await soon(moment === 'delay' ? 100 : 5);
      assert.deepEqual([tracks.length, tracks[0].isLive, told.length], [1, false, moment === 'running' ? 1 : 0], `${way} while ${moment}`);
    }
  }
});

test('one that is paused while the user is asked hears nothing until it goes on', async () => {
  const { recorders, files, call } = start();
  asking = gate();
  const over = recorders.record(wave, call);
  recorders.pause({ recorder: 1 });
  asking.open();
  await soon();
  heard([1, 1, 1]);
  assert.equal(recorders.time({ recorder: 1 }), 0);
  recorders.resume({ recorder: 1 });
  heard([0.5, 0.5]);
  // It is in the file already.
  assert.equal(files.read('/a.wav').length, 48);
  recorders.finish({ recorder: 1 });
  assert.equal(readSound(files.read('/a.wav')).duration, 2 / 8000);
  assert.deepEqual(await over, { duration: 2 / 8000 });
});

test('what was heard is in the file when nobody wants more', async () => {
  const { recorders, files, control, call } = start();
  const over = recorders.record(wave, call);
  await soon();
  heard([0.5, 0.5, 0.5]);
  control.abort();
  await over;
  assert.equal(readSound(files.read('/a.wav')).duration, 3 / 8000);
});

test('a question that the user only closed may be asked again', async () => {
  const answers = ['prompt', 'denied'];
  statuses.camera = { state: 'prompt' };
  browser.mediaDevices.getUserMedia = async () => {
    statuses.camera.state = answers.shift();
    throw new DOMException('no', 'NotAllowedError');
  };
  const { access, cameras } = start();
  await cameras.prepare();
  assert.deepEqual([await cameras.ask({}), access.state('camera')], [false, 'prompt']);
  assert.deepEqual([await cameras.ask({}), access.state('camera')], [false, 'denied']);
  assert.equal(access.state('microphone'), 'granted');
  globalThis.isSecureContext = false;
  assert.equal(access.state('camera'), 'unable');
  globalThis.isSecureContext = true;
});
