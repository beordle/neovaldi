// What the page's player, voices and viewer do, with an element and a synthesizer that a test moves.
//   node --test valdi_glass/tools/page_media_test.mjs

import assert from 'node:assert/strict';
import { test } from 'node:test';

const page = new EventTarget();
Object.assign(page, { visibilityState: 'visible', baseURI: 'https://app.example/', body: { append() {} } });
const elements = [];
/** A player that does what it is told at once, and gets nowhere by itself. */
class Element extends EventTarget {
  constructor() {
    super();
    Object.assign(this, { paused: true, ended: false, duration: 4, currentTime: 0, readyState: 0, videoWidth: 320, videoHeight: 180, buffered: ranges([[0, 4]]), seekable: ranges([[0, 4]]), playbackRate: 1, volume: 1, starts: 0 });
    elements.push(this);
  }
  set src(url) { this.url = url; queueMicrotask(() => this.fail?.(this) ?? this.know()); }
  know() { this.readyState = 4; this.tell('loadedmetadata'); }
  tell(name) { this.dispatchEvent(new Event(name)); }
  removeAttribute() { this.url = undefined; }
  load() {}
  requestVideoFrameCallback() {}
  canPlayType() { return 'maybe'; }
  async play() {
    if (refuses && !this.muted) throw new DOMException('touch it first', 'NotAllowedError');
    this.starts += 1;
    [this.paused, this.ended] = [false, false];
    this.tell('playing');
  }
  pause() { if (!this.paused) { this.paused = true; this.tell('pause'); } }
  get currentTime() { return this.at; }
  set currentTime(time) { this.at = time; this.ended = false; if (this.readyState) queueMicrotask(() => this.tell('seeked')); }
  end() { this.at = this.duration; [this.ended, this.paused] = [true, true]; this.tell('pause'); this.tell('ended'); }
}
let refuses = false;
let fails;
const ranges = (list) => ({ length: list.length, start: (i) => list[i][0], end: (i) => list[i][1] });
globalThis.document = page;
page.createElement = (name) => (name === 'iframe' ? { style: {}, remove() { this.isGone = true; } } : Object.assign(new Element(), { fail: fails }));
Object.defineProperty(globalThis, 'navigator', { configurable: true, value: { userActivation: { hasBeenActive: true }, pdfViewerEnabled: false } });

const { Players } = await import('../web/page_player.mjs');
const { Sound } = await import('../web/page_sound.mjs');
const { Speech } = await import('../web/page_speech.mjs');
const { Documents } = await import('../web/page_documents.mjs');
const { Pictures } = await import('../web/page_pictures.mjs');
const { Services } = await import('../web/page_services.mjs');

const later = () => new Promise((go) => { setTimeout(go, 5); });
/** One that is open, what it told, and the way to end it. */
async function open(values = {}) {
  const players = new Players({}, new Pictures(), new Sound());
  const ending = new AbortController();
  const told = [];
  const over = players.open({ url: 'https://films.example/a.mp4', ...values }, { number: 1, signal: ending.signal, content: new Uint8Array(), tell: (state) => told.push(state) });
  const result = over.then(() => 'over', (error) => error.name);
  await later();
  return { players, told, element: elements.at(-1), close: () => ending.abort(), result, said: () => told.map(({ what }) => what).filter((what) => what !== 'changed') };
}

test('it says what it is, plays, and ends', async () => {
  const { players, told, element, said, close, result } = await open({ volume: 0.5 });
  assert.deepEqual([told[0].isReady, told[0].duration, told[0].width, told[0].loaded, element.volume, element.crossOrigin], [true, 4, 320, [[0, 4]], 0.5, 'anonymous']);
  assert.equal(players.play({ player: 1, rate: 40 }), true);
  await later();
  assert.deepEqual([element.playbackRate, told.at(-1).isMoving], [16, true]);
  element.end();
  assert.deepEqual([said(), told.at(-1).isMoving], [['ended'], false]);
  // At its end it stays there until it is sent somewhere else.
  players.play({ player: 1, rate: 1 });
  await later();
  assert.deepEqual([said(), element.starts], [['ended', 'ended'], 1]);
  const there = players.seek({ player: 1, time: 1 });
  players.play({ player: 1, rate: 1 });
  assert.deepEqual(await there, { time: 1 });
  await later();
  assert.deepEqual([said(), element.starts], [['ended', 'ended', 'jumped'], 2]);
  close();
  assert.deepEqual([await result, element.url, element.paused], ['over', undefined, true]);
  assert.throws(() => players.time({ player: 1 }), { name: 'InvalidStateError' });
});

test('what a browser does not let be heard begins with a touch', async () => {
  refuses = true;
  navigator.userActivation.hasBeenActive = false;
  const { players, told, element, said, close } = await open();
  assert.equal(players.play({ player: 1, rate: 1 }), false);
  await later();
  assert.deepEqual([said(), told.at(-1).isRefused, told.at(-1).isMoving], [['refused'], true, false]);
  refuses = false;
  const touch = new Event('pointerup');
  Object.defineProperty(touch, 'isTrusted', { value: true });
  page.dispatchEvent(touch);
  await later();
  assert.deepEqual([told.at(-1).isRefused, told.at(-1).isMoving, element.starts], [false, true, 1]);
  close();
  navigator.userActivation.hasBeenActive = true;
  // One that was stopped meanwhile stays still, and a muted one is not refused.
  refuses = true;
  const other = await open();
  other.players.play({ player: 1, rate: 1 });
  await later();
  other.players.pause({ player: 1 });
  refuses = false;
  page.dispatchEvent(touch);
  await later();
  assert.equal(other.element.starts, 0);
  other.close();
  refuses = true;
  const silent = await open({ isMuted: true });
  silent.players.play({ player: 1, rate: 1 });
  await later();
  assert.equal(silent.element.starts, 1);
  silent.close();
  refuses = false;
});

test('it is played again as often as asked, and to an earlier end', async () => {
  const { players, element, said, close } = await open({ loops: 2 });
  players.play({ player: 1, rate: 1 });
  await later();
  for (let i = 0; i < 2; i += 1) {
    element.end();
    await later();
    assert.deepEqual([said().includes('ended'), element.starts, element.currentTime], [false, i + 2, 0]);
  }
  element.end();
  assert.ok(said().includes('ended'));
  close();

  const part = await open({ end: 1.5 });
  part.players.play({ player: 1, rate: 1 });
  await later();
  part.element.at = 1.5;
  part.players.set({ player: 1, end: 1.5 });
  assert.deepEqual([part.said(), part.element.paused], [['ended'], true]);
  part.close();
});

test('another app, and a page that is not seen, stop it', async () => {
  const { players, element, said, close } = await open();
  players.play({ player: 1, rate: 1 });
  await later();
  element.pause();
  assert.deepEqual(said(), ['stopped']);
  players.play({ player: 1, rate: 1 });
  await later();
  const hide = () => {
    page.visibilityState = 'hidden';
    page.dispatchEvent(new Event('visibilitychange'));
    page.visibilityState = 'visible';
  };
  // Nobody looks at it: it goes on like a sound.
  hide();
  assert.deepEqual(said(), ['stopped']);
  const seen = new AbortController();
  players.pictures({ player: 1 }, { signal: seen.signal, tell() {} });
  await later();
  hide();
  assert.deepEqual([said(), element.paused], [['stopped', 'backgrounded'], true]);
  seen.abort();
  close();
});

test('a server that keeps its videos to itself is said to', async () => {
  const kept = (width) => function fail(element) {
    element.videoWidth = width;
    if (element.crossOrigin) {
      element.error = { code: 4, message: 'not allowed' };
      element.tell('error');
    } else element.know();
    return true;
  };
  fails = kept(320);
  assert.equal(await (await open()).result, 'SecurityError');
  // A sound can still be heard.
  fails = kept(0);
  const { told, close } = await open();
  assert.equal(told[0].width, 0);
  close();
  fails = (element) => {
    element.error = { code: 2, message: 'gone' };
    element.tell('error');
    return true;
  };
  assert.equal(await (await open()).result, 'NetworkError');
  fails = undefined;
});

test('a text is spoken once a voice begins, and by nobody if there is none', async () => {
  const spoken = [];
  globalThis.SpeechSynthesisUtterance = class { constructor(text) { this.text = text; } };
  globalThis.speechSynthesis = Object.assign(new EventTarget(), {
    getVoices: () => [{ voiceURI: 'v', name: 'V', lang: 'de_DE', localService: true, default: true }], speak: (utterance) => spoken.push(utterance), cancel() { spoken.at(-1).onerror({ error: 'canceled' }); }, pause() {}, resume() {},
  });
  const speech = new Speech(new Sound());
  assert.deepEqual(speech.known().voices, [{ id: 'v', name: 'V', language: 'de-DE', isLocal: true, isDefault: true }]);
  const told = [];
  const ending = new AbortController();
  const speak = () => speech.speak({ text: 'Guten Tag', voice: 'v', rate: 2 }, { signal: ending.signal, tell: (said) => told.push(said) });
  let over = speak();
  await later();
  spoken[0].onstart();
  spoken[0].onboundary({ name: 'word', charIndex: 6 });
  spoken[0].onend();
  await over;
  assert.deepEqual([told, spoken[0].rate, spoken[0].lang], [[{ what: 'started' }, { what: 'word', from: 6, length: 3 }], 2, 'de_DE']);
  over = speak();
  await later();
  spoken[1].onerror({ error: 'voice-unavailable' });
  await assert.rejects(over, { name: 'NotSupportedError' });
  over = speak();
  await later();
  ending.abort();
  await over;
});

test('texts of several are spoken one after the other', async (t) => {
  // A queue as browsers have it: one for the page, and `cancel` empties it.
  const queue = [];
  globalThis.speechSynthesis = Object.assign(new EventTarget(), {
    getVoices: () => [], paused: false, cancels: 0, pauses: 0,
    speak(utterance) { queue.push(utterance); if (queue.length === 1) utterance.onstart(); },
    cancel() { this.cancels += 1; for (const utterance of queue.splice(0)) utterance.onerror({ error: 'canceled' }); },
    pause() { this.pauses += 1; }, resume() {},
  });
  const synthesis = globalThis.speechSynthesis;
  const end = () => queue.shift().onend();
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const next = async () => { for (let i = 0; i < 20; i += 1) await null; };
  const speech = new Speech(new Sound());
  const calls = {};
  const speak = (number, text) => {
    const control = new AbortController();
    calls[number] = { control, told: [], isOver: false };
    speech.speak({ text }, { number, signal: control.signal, tell: ({ what }) => calls[number].told.push(what) }).then(() => { calls[number].isOver = true; });
  };
  speak(1, 'a long one');
  speak(2, 'another');
  speak(3, 'the last');
  await next();
  // It is not without a voice for as long as it waits.
  t.mock.timers.tick(10000);
  await next();
  assert.deepEqual([queue.map(({ text }) => text), synthesis.cancels, calls[1].isOver, calls[2].told], [['a long one'], 0, false, []]);
  speech.pause({ speech: 2 });
  assert.equal(synthesis.pauses, 0);
  speech.pause({ speech: 1 });
  assert.equal(synthesis.pauses, 1);
  // One that waits is not wanted any more: nothing is heard of that.
  calls[2].control.abort();
  await next();
  assert.deepEqual([calls[2].isOver, synthesis.cancels, queue.length], [true, 0, 1]);
  calls[1].control.abort();
  await next();
  assert.deepEqual([calls[1].isOver, synthesis.cancels, queue.map(({ text }) => text), calls[3].told], [true, 1, ['the last'], ['started']]);
  end();
  await next();
  assert.ok(calls[3].isOver);
  // The end of a call that is over stops nobody else's.
  speak(4, 'one more');
  await next();
  calls[3].control.abort();
  assert.deepEqual([synthesis.cancels, queue.length], [1, 1]);
});

test('the context runs only while something goes through it', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const node = () => ({ connect: (to) => to, disconnect() {}, gain: {}, pan: {} });
  class Context extends EventTarget {
    state = 'suspended';
    destination = node();
    async resume() { this.become('running'); }
    async suspend() { this.become('suspended'); }
    become(state) { this.state = state; this.dispatchEvent(new Event('statechange')); }
    createMediaElementSource() { return node(); }
    createGain() { return node(); }
    createStereoPanner() { return node(); }
    createChannelSplitter() { return node(); }
    createAnalyser() { return node(); }
  }
  globalThis.AudioContext = Context;
  const next = async () => { for (let i = 0; i < 20; i += 1) await null; };
  const sound = new Sound();
  const players = new Players({}, new Pictures(), sound);
  const ending = new AbortController();
  players.open({ url: 'data:a', pan: 1 }, { number: 1, signal: ending.signal, content: new Uint8Array(), tell() {} });
  await next();
  const state = async () => {
    await next();
    t.mock.timers.tick(1500);
    await next();
    return sound.context.state;
  };
  assert.equal(await state(), 'suspended');
  players.play({ player: 1, rate: 1 });
  assert.equal(await state(), 'running');
  players.pause({ player: 1 });
  await next();
  assert.equal(sound.context.state, 'running');
  assert.equal(await state(), 'suspended');
  players.play({ player: 1, rate: 1 });
  assert.equal(await state(), 'running');
  elements.at(-1).end();
  assert.equal(await state(), 'suspended');
  players.play({ player: 1, rate: 1 });
  ending.abort();
  assert.equal(await state(), 'suspended');
});

test('a file that cannot be played is let go of', async (t) => {
  fails = (element) => {
    element.error = { code: 4, message: 'no' };
    element.tell('error');
    return true;
  };
  const urls = new Set();
  t.mock.method(URL, 'createObjectURL', () => { urls.add('blob:1'); return 'blob:1'; });
  t.mock.method(URL, 'revokeObjectURL', (url) => urls.delete(url));
  const answers = [];
  const services = new Services((...answer) => answers.push(answer), new Pictures(), { player: new Players({ read: () => new Uint8Array(20) }, new Pictures(), new Sound()) });
  for (const [number, name] of ['open', 'look', 'picture'].entries()) services.call(number + 1, `player.${name}`, { path: '/a.mov' });
  await later();
  assert.deepEqual([answers.map(([, kind]) => kind), urls.size], [[2, 2, 2], 0]);
  fails = undefined;
});

test('a file is shown over the page', async () => {
  let frame;
  page.body.append = (made) => { frame = made; };
  // What becomes of a page of HTML only a browser says: media_check.mjs.
  const documents = new Documents({ read: () => new Uint8Array([60]) });
  assert.deepEqual(documents.known(), { showsPDF: false });
  const ending = new AbortController();
  const over = documents.show({ path: '/a.pdf', type: 'application/pdf', title: 'A', place: [1, 2, 30, 40] }, { number: 3, signal: ending.signal });
  assert.deepEqual([frame.title, frame.style.left, frame.style.height], ['A', '1px', '40px']);
  documents.move({ document: 3, place: [5, 2, 30, 40] });
  assert.equal(frame.style.left, '5px');
  ending.abort();
  await over;
  assert.ok(frame.isGone);
  assert.throws(() => documents.show({ path: '/a.exe', type: 'application/x-msdownload', place: [0, 0, 1, 1] }, {}), { name: 'NotSupportedError' });
});
