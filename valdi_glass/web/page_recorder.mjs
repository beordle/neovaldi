// Records what the microphone hears into a file of the app's, as a service of the page (page_services.mjs). What is recorded stays in the page.
//
//   can({ kind, format, … }) -> { can }        at once: whether that is written. `kind` is that of the file: 'wav', 'caf' and 'aiff' take samples
//                             (`format` 'lpcm', with rate, channels, bits, isFloat, isBigEndian), 'caf' and 'mp4' take 'alac' (with rate, channels, bits),
//                             and 'mp4' takes what the browser encodes of 'aac ' and 'opus' (with rate, channels, bitrate)
//   record({ path, kind, format, …, seconds, delay }, call) -> { duration }     asks the user, if they have not said yet, and records until `finish`, or until it
//                             has `seconds`. Without a path nothing is kept: the app only wants to know how loud it is. Tells
//                             { what: 'running', rate, channels } when it hears something. The file grows from then on, and is whole when the call ends, also if
//                             that is because nobody wants it any more. Samples are whole at once with `finish`; what a browser encodes is a moment later
//   pause({ recorder }), resume({ recorder }), finish({ recorder })      `recorder` is the number of the call; also before it hears anything
//   time({ recorder }) -> seconds,   level({ recorder }) -> { average, peak }       at once

import { levelOf, SILENCE } from './page_sound.mjs';
import { SoundWriter } from './page_sound_files.mjs';

const ENCODED = { 'aac ': 'audio/mp4;codecs=mp4a.40.2', opus: 'audio/mp4;codecs=opus' };
const SAMPLED = { lpcm: ['wav', 'caf', 'aiff'], alac: ['caf', 'mp4'] };

/** Hands the page what it hears, some hundredths of a second at a time. */
const LISTENER = `registerProcessor('listener', class extends AudioWorkletProcessor {
  constructor() { super(); this.kept = []; this.count = 0; }
  process([input]) {
    if (input.length > 0) {
      this.kept.push(input.map((channel) => channel.slice()));
      this.count += input[0].length;
      if (this.count >= 1024) {
        const chunk = input.map((_, channel) => {
          const all = new Float32Array(this.count);
          let at = 0;
          for (const part of this.kept) { all.set(part[Math.min(channel, part.length - 1)], at); at += part[0].length; }
          return all;
        });
        this.port.postMessage(chunk, chunk.map((channel) => channel.buffer));
        this.kept = [];
        this.count = 0;
      }
    }
    return true;
  }
});`;

export class Recorders {
  constructor(files, access) {
    this._files = files;
    this._access = access;
    this._open = new Map();
  }

  can({ kind, format }) {
    if (!globalThis.AudioWorkletNode) return { can: false };
    return { can: SAMPLED[format] ? SAMPLED[format].includes(kind) : kind === 'mp4' && ENCODED[format] !== undefined && globalThis.MediaRecorder?.isTypeSupported(ENCODED[format]) === true };
  }

  async record(values, call) {
    const recorder = new Recorder(this._files, values, call);
    // At once: it may be paused or finished while the user is still asked.
    this._open.set(call.number, recorder);
    try { return await recorder.run(this._access); } finally {
      this._open.delete(call.number);
      recorder.close();
    }
  }

  _recorder(number) {
    const recorder = this._open.get(number);
    if (!recorder) throw new DOMException('Nothing is recorded', 'InvalidStateError');
    return recorder;
  }
  pause({ recorder }) { this._recorder(recorder).pause(); }
  resume({ recorder }) { this._recorder(recorder).resume(); }
  finish({ recorder }) { this._recorder(recorder).finish(); }
  time({ recorder }) { return this._recorder(recorder).time(); }
  level({ recorder }) { return this._recorder(recorder).level(); }
}

class Recorder {
  constructor(files, values, call) {
    Object.assign(this, { _files: files, _values: values, _call: call, _frames: 0, _isPaused: false, _isDone: false, _isClosed: false, _latest: [] });
    this._isSampled = SAMPLED[values.format] !== undefined || values.path === undefined;
    this._over = new Promise((ended, fail) => { Object.assign(this, { _end: ended, _fail: fail }); });
    call.signal.addEventListener('abort', () => {
      this.close();
      this._end();
    });
  }

  /** Until it is over, whatever it waits for by then: the user, a touch, or its time. */
  async run(access) {
    return Promise.race([this._over, this._run(access).then(() => this._over)]);
  }
  async _run(access) {
    const { _values: values, _call: call } = this;
    const { rate, channels = 1, delay = 0 } = values;
    const begin = performance.now() + delay * 1000;
    // As it is heard: an app that records measures, or changes it itself.
    const audio = { channelCount: { ideal: channels }, sampleRate: rate && { ideal: rate }, echoCancellation: false, noiseSuppression: false, autoGainControl: false };
    this._stream = await access.open('microphone', { audio });
    if (this._isClosed) {
      this._silence();
      return;
    }
    const [track] = this._stream.getAudioTracks();
    track.onended = () => { if (!this._isDone) this._fail(new DOMException('The microphone was taken away', 'NotReadableError')); };
    // Some browsers take a microphone only at its own rate; then that is the rate of the file.
    try { [this._context, this._source] = this._open(rate); } catch { [this._context, this._source] = this._open(track.getSettings().sampleRate); }
    const code = URL.createObjectURL(new Blob([LISTENER], { type: 'text/javascript' }));
    try { await this._context.audioWorklet.addModule(code); } finally { URL.revokeObjectURL(code); }
    if (this._isClosed) return;
    await this._context.resume();
    await new Promise((now) => { setTimeout(now, begin - performance.now()); });
    if (this._isClosed) return;
    this._listener = new AudioWorkletNode(this._context, 'listener', { numberOfInputs: 1, numberOfOutputs: 1, channelCount: channels, channelCountMode: 'explicit' });
    // It gives nothing, but is only asked while something wants what it gives.
    this._source.connect(this._listener).connect(this._context.destination);
    this._listener.port.onmessage = ({ data }) => this._hear(data);
    if (values.path !== undefined) {
      this._file = this._files.create(values.path);
      if (this._isSampled) this._writer = new SoundWriter({ ...values, rate: this._context.sampleRate, channels }, this._file);
      else this._encode();
    }
    call.tell({ what: 'running', rate: this._context.sampleRate, channels });
  }
  _open(rate) {
    const context = new AudioContext(rate ? { sampleRate: rate } : {});
    try { return [context, context.createMediaStreamSource(this._stream)]; } catch (error) {
      context.close();
      throw error;
    }
  }

  _hear(chunk) {
    if (this._isPaused || this._isDone) return;
    const { sampleRate } = this._context;
    const most = this._values.seconds === undefined ? Infinity : Math.round(this._values.seconds * sampleRate);
    const left = most - this._frames;
    const kept = chunk[0].length > left ? chunk.map((channel) => channel.subarray(0, left)) : chunk;
    this._frames += kept[0].length;
    this._writer?.add(kept);
    // A tenth of a second is what is loud now.
    this._latest.push(chunk);
    while (this._latest.length > 1 && this._latest.reduce((sum, part) => sum + part[0].length, 0) - this._latest[0][0].length > sampleRate / 10) this._latest.shift();
    if (this._frames >= most) this.finish();
  }
  _encode() {
    const { bitrate, format } = this._values;
    this._encoder = new MediaRecorder(this._stream, { mimeType: ENCODED[format], audioBitsPerSecond: bitrate });
    // Each part comes to the file in its order.
    let parts = Promise.resolve();
    this._encoder.ondataavailable = ({ data }) => { parts = parts.then(async () => { this._file.write(new Uint8Array(await data.arrayBuffer()), this._file.size); }); };
    this._encoder.onerror = ({ error }) => this._fail(error ?? new DOMException('The sound cannot be written', 'EncodingError'));
    this._encoder.onstop = async () => {
      if (!this._isDone || this._call.signal.aborted) return;
      try {
        await parts;
        this._end({ duration: this.time() });
      } catch (error) { this._fail(error); }
    };
    this._encoder.start(200);
    if (this._isPaused) this._encoder.pause();
  }

  pause() {
    this._isPaused = true;
    if (this._encoder?.state === 'recording') this._encoder.pause();
  }
  resume() {
    this._isPaused = false;
    if (this._encoder?.state === 'paused') this._encoder.resume();
  }
  finish() {
    if (this._isDone) return;
    this._isDone = true;
    try {
      this._writer?.end();
      if (this._encoder) this._encoder.stop();
      else this._end({ duration: this.time() });
    } catch (error) { this._fail(error); }
  }
  /** What was heard until then is in its file. */
  close() {
    if (this._isClosed) return;
    this.finish();
    this._isClosed = true;
    this._silence();
    this._listener?.disconnect();
    this._context?.close();
  }
  _silence() { for (const track of this._stream?.getTracks() ?? []) track.stop(); }

  time() { return this._context ? this._frames / this._context.sampleRate : 0; }
  level() {
    const channels = this._values.channels ?? 1;
    if (this._isPaused || this._latest.length === 0) return { average: Array(channels).fill(SILENCE), peak: Array(channels).fill(SILENCE) };
    const levels = this._latest[0].map((_, channel) => levelOf(this._latest.map((chunk) => chunk[channel])));
    return { average: levels.map(({ average }) => average), peak: levels.map(({ peak }) => peak) };
  }
}
