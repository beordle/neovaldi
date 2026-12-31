// The page's half of valdi_swiftui's system modules, with a browser that is told what to say.
//   node --test valdi_glass/tools/page_services_test.mjs

import assert from 'node:assert/strict';
import { test } from 'node:test';

globalThis.matchMedia ??= () => ({ matches: false });
globalThis.screen ??= {};
globalThis.document ??= {};
const { Cameras } = await import('../web/page_camera.mjs');
const { CaptureAccess } = await import('../web/page_capture_access.mjs');
const { Photos } = await import('../web/page_photos.mjs');
const { Pictures } = await import('../web/page_pictures.mjs');
const { ANSWER, Services } = await import('../web/page_services.mjs');
const { Videos } = await import('../web/page_video.mjs');

const later = () => new Promise((done) => { setTimeout(done, 5); });
const browser = (parts) => Object.defineProperty(globalThis, 'navigator', { configurable: true, value: parts });

function start(services, pictures = new Pictures()) {
  const answers = [];
  return { answers, pictures, services: new Services((...answer) => answers.push(answer), pictures, services) };
}

test('a call is answered at once, later, or many times, and never after its end', async () => {
  let go;
  const { answers, services } = start({
    a: { now: ({ x }) => x + 1, soon: async () => 'soon', fails: () => { throw new DOMException('no', 'NotAllowedError'); },
      many: (values, call) => new Promise((end) => { call.tell(1); call.tell(2); go = { end, call }; }) },
  });
  services.call(1, 'a.now', { x: 1 });
  assert.deepEqual(answers, [[1, ANSWER.last, 2, undefined, 0]]);
  services.call(2, 'a.soon', {});
  services.call(3, 'a.many', {});
  services.call(4, 'a.fails', {});
  go.end(3);
  await later();
  go.call.tell(4);
  assert.deepEqual(answers.filter(([call]) => call === 2), [[2, ANSWER.last, 'soon', undefined, 0]]);
  assert.deepEqual(answers.filter(([call]) => call === 3).map(([, kind, value]) => [kind, value]), [[0, 1], [0, 2], [1, 3]]);
  assert.deepEqual(answers.find(([call]) => call === 4), [4, ANSWER.failure, { name: 'NotAllowedError', message: 'no' }, undefined, 0]);
});

test('what a call holds is given back when it is over, however it ended', async () => {
  const over = [];
  const hold = (name, run) => (values, call) => {
    call.signal.addEventListener('abort', () => over.push(name));
    return run(call);
  };
  const { answers, services } = start({ a: {
    ends: hold('ends', () => 1), later: hold('later', async () => 2), fails: hold('fails', () => { throw new Error('no'); }), rejects: hold('rejects', async () => { throw new Error('no'); }),
    goes: hold('goes', () => new Promise(() => {})), untold: hold('untold', () => 3),
  } });
  ['ends', 'later', 'fails', 'rejects', 'goes'].forEach((name, i) => services.call(i + 1, `a.${name}`, {}));
  services.call(0, 'a.untold', {});
  await later();
  assert.deepEqual(over.sort(), ['ends', 'fails', 'later', 'rejects', 'untold']);
  assert.equal(answers.length, 4);
  services.cancel(5);
  assert.equal(over.at(-1), 'goes');
});

test('what is missing or private fails, and what wants no answer has none', () => {
  const told = [];
  const { answers, services } = start({ a: { _own: () => 1, take: (values) => { told.push(values); } } });
  for (const name of ['a._own', 'a.constructorX', 'b.any']) services.call(1, name, {});
  assert.deepEqual(answers.map(([, kind, { name }]) => [kind, name]), Array(3).fill([ANSWER.failure, 'NotSupportedError']));
  services.call(0, 'a.take', { y: 1 });
  assert.equal(answers.length, 3);
  assert.deepEqual(told, [{ y: 1 }]);
});

test('a picture for a call that is over is given back', () => {
  let tell;
  let closed = 0;
  let stopped = false;
  const { answers, services, pictures } = start({ a: { open: (values, call) => new Promise(() => {
    tell = call.tell;
    call.signal.addEventListener('abort', () => { stopped = true; });
  }) } });
  const hold = () => pictures.hold({ width: 4, height: 2, close: () => { closed += 1; } });
  services.call(1, 'a.open', {});
  const first = hold();
  tell(null, { picture: first });
  assert.equal(answers[0][4], first);
  assert.deepEqual(pictures.size(first), [4, 2]);
  services.cancel(1);
  assert.ok(stopped);
  tell(null, { picture: hold() });
  assert.equal(answers.length, 1);
  assert.equal(closed, 1);
  pictures.drop(first);
  assert.equal(closed, 2);
  assert.equal(pictures.get(first), undefined);
});

test('a page without cameras says so, and one that must ask does not name them', async () => {
  browser({});
  let cameras = new Cameras(new Pictures(), new CaptureAccess());
  await cameras.prepare();
  assert.deepEqual([cameras.known().camera, cameras.known().cameras], ['unable', []]);
  await assert.doesNotReject(cameras.ask({}).then((isAllowed) => assert.equal(isAllowed, false)));
  const states = { camera: { state: 'prompt' }, microphone: { state: 'denied' } };
  const devices = [{ kind: 'videoinput', deviceId: '', label: '' }];
  let answer = async () => {
    states.camera.state = 'denied';
    throw new DOMException('no', 'NotAllowedError');
  };
  browser({
    maxTouchPoints: 0, permissions: { query: async ({ name }) => states[name] },
    mediaDevices: { getUserMedia: () => answer(), enumerateDevices: async () => devices, addEventListener() {} },
  });
  cameras = new Cameras(new Pictures(), new CaptureAccess());
  await cameras.prepare();
  let known = cameras.known();
  assert.deepEqual([known.camera, known.microphone, known.codes, known.angle], ['prompt', 'denied', [], 0]);
  assert.deepEqual(known.cameras.map(({ id, name, facing }) => [id, name, facing]), [['user', '', 'user']]);
  assert.equal(await cameras.ask({}), false);
  assert.equal(cameras.known().camera, 'denied');
  let stopped = 0;
  answer = async () => {
    devices.splice(0, 1, { kind: 'videoinput', deviceId: 'f', label: 'Front Camera' }, { kind: 'videoinput', deviceId: 'b', label: 'Back Camera' }, { kind: 'videoinput', deviceId: 'u', label: 'USB Back Camera' });
    return { getTracks: () => [{ stop: () => { stopped += 1; } }] };
  };
  assert.equal(await cameras.ask({}), true);
  // It was opened only to be allowed.
  assert.equal(stopped, 1);
  known = cameras.known();
  assert.equal(known.camera, 'granted');
  assert.deepEqual(known.cameras.map(({ id, facing, isBuiltIn }) => [id, facing, isBuiltIn]), [['b', 'environment', true], ['u', 'environment', false], ['f', 'user', true]]);
});

test('photos are written whole, and told of on the way', async () => {
  const written = new Map();
  const photos = new Photos({ write: (path, content) => written.set(path, content) }, new Pictures());
  photos._given.set(7, new File([new Uint8Array(100000).fill(5)], 'a/b.png', { type: 'image/png' }));
  const told = [];
  const { path } = await photos.load({ number: 7 }, { signal: new AbortController().signal, tell: ({ done }) => told.push(done) });
  assert.match(path, /^\/tmp\/photos\/7-\d+\/[^/]+$/);
  assert.equal(written.get(path).length, 100000);
  assert.equal(written.get(path)[99999], 5);
  assert.equal(told.at(-1), 1);
  photos.release({ number: 7 });
  await assert.rejects(photos.load({ number: 7 }, {}), { name: 'NotFoundError' });
});

test('a photo that is converted for nobody is not written', async () => {
  const control = new AbortController();
  globalThis.createImageBitmap = async () => ({ width: 1, height: 1, close() {} });
  globalThis.OffscreenCanvas = class {
    getContext() { return { drawImage() {} }; }
    async convertToBlob() { control.abort(); return new Blob(['x']); }
  };
  const written = [];
  const photos = new Photos({ write: (path) => written.push(path) }, new Pictures());
  photos._given.set(1, new File(['y'], 'a.heic', { type: 'image/heic' }));
  assert.equal(await photos.load({ number: 1, type: 'image/jpeg' }, { signal: control.signal }), undefined);
  assert.deepEqual(written, []);
  assert.match((await photos.load({ number: 1, type: 'image/jpeg' }, { signal: new AbortController().signal })).path, /a\.jpeg$/);
});

test('a video ends with its call, and a picture in it goes to the app', async () => {
  const made = [];
  globalThis.VideoDecoder = class {
    constructor(callbacks) { Object.assign(this, { callbacks, state: 'unconfigured', decoded: [] }); made.push(this); }
    configure() { this.state = 'configured'; }
    decode(chunk) { this.decoded.push(chunk); }
    close() { this.state = 'closed'; }
  };
  globalThis.EncodedVideoChunk = class { constructor(init) { Object.assign(this, init); } };
  const pictures = new Pictures();
  const { answers, services } = start({ video: new Videos(pictures) }, pictures);
  services.call(1, 'video.start', { codec: 'avc1.42E01E' }, new Uint8Array([1]));
  await later();
  services.call(0, 'video.decode', { decoder: 1, isKey: true }, new Uint8Array([2]));
  assert.equal(made[0].decoded[0].type, 'key');
  made[0].callbacks.output({ displayWidth: 8, displayHeight: 6, close() {} });
  assert.equal(answers[0][1], ANSWER.one);
  assert.deepEqual(pictures.size(answers[0][4]), [8, 6]);
  services.cancel(1);
  await later();
  assert.equal(made[0].state, 'closed');
});
