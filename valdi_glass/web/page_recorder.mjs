// Records what the microphone hears into a file of the app's, as a service of the page (page_services.mjs). What is recorded stays in the page.
//
//   can({ kind, format, … }) -> { can }        at once: whether that is written. `kind` is that of the file: 'wav', 'caf' and 'aiff' take samples
//                             (`format` 'lpcm', with rate, channels, bits, isFloat, isBigEndian), 'caf' and 'mp4' take 'alac' (with rate, channels, bits),
//                             and 'mp4' takes what the browser encodes of 'aac ' and 'opus' (with rate, channels, bitrate)
//   record({ path, kind, format, …, seconds, delay }, call) -> { duration }     asks the user, if they have not said yet, and records until `finish`, or until it
//                             has `seconds`. Without a path nothing is kept: the app only wants to know how loud it is. Tells { what: 'running', rate, channels } when it hears something; the file is there when it ends. If nobody
//                             wants the call any more, it stops and there is no file.
//                             What a browser encodes is there with all that it had by then, and whole a moment later, when the call ends
//   pause({ recorder }), resume({ recorder }), finish({ recorder })      `recorder` is the number of the call
//   time({ recorder }) -> seconds,   level({ recorder }) -> { average, peak }       at once

import { levelOf, SILENCE } from './page_sound.mjs';
import { writeSound } from './page_sound_files.mjs';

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
    const { rate, channels = 1, delay = 0 } = values;
    const begin = performance.now() + delay * 1000;
    // As it is heard: an app that records measures, or changes it itself.
    const audio = { channelCount: { ideal: channels }, sampleRate: rate && { ideal: rate }, echoCancellation: false, noiseSuppression: false, autoGainControl: false };
    const stream = await this._access.open('microphone', { audio });
    if (call.signal.aborted) {
      for (const track of stream.getTracks()) track.stop();
      return undefined;
    }
    const recorder = new Recorder(this._files, stream, values, call);
    this._open.set(call.number, recorder);
    try { return await recorder.run(begin); } finally {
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
  constructor(files, stream, values, call) {
    Object.assign(this, { _files: files, _stream: stream, _values: values, _call: call, _chunks: [], _frames: 0, _isPaused: false, _latest: [] });
    this._isSampled = SAMPLED[values.format] !== undefined || values.path === undefined;
  }

  async run(begin) {
    const { _stream: stream, _values: values, _call: call } = this;
    const [track] = stream.getAudioTracks();
    const heard = track.getSettings().sampleRate;
    // Some browsers take a microphone only at its own rate; then that is the rate of the file.
    try { [this._context, this._source] = this._open(values.rate); } catch { [this._context, this._source] = this._open(heard); }
    const code = URL.createObjectURL(new Blob([LISTENER], { type: 'text/javascript' }));
    try { await this._context.audioWorklet.addModule(code); } finally { URL.revokeObjectURL(code); }
    await this._context.resume();
    await new Promise((now) => { setTimeout(now, begin - performance.now()); });
    const channels = values.channels ?? 1;
    this._listener = new AudioWorkletNode(this._context, 'listener', { numberOfInputs: 1, numberOfOutputs: 1, channelCount: channels, channelCountMode: 'explicit' });
    // It gives nothing, but is only asked while something wants what it gives.
    this._source.connect(this._listener).connect(this._context.destination);
    return new Promise((ended, fail) => {
      this._end = ended;
      this._fail = fail;
      if (call.signal.aborted) {
        ended();
        return;
      }
      call.signal.addEventListener('abort', ended);
      track.onended = () => { if (!this._isDone) fail(new DOMException('The microphone was taken away', 'NotReadableError')); };
      this._listener.port.onmessage = ({ data }) => this._hear(data);
      if (!this._isSampled) this._encode();
      call.tell({ what: 'running', rate: this._context.sampleRate, channels });
    });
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
    if (this._isSampled && this._values.path !== undefined) this._chunks.push(kept);
    // A tenth of a second is what is loud now.
    this._latest.push(chunk);
    while (this._latest.length > 1 && this._latest.reduce((sum, part) => sum + part[0].length, 0) - this._latest[0][0].length > sampleRate / 10) this._latest.shift();
    if (this._frames >= most) this.finish();
  }
  _encode() {
    const { bitrate, format } = this._values;
    this._encoder = new MediaRecorder(this._stream, { mimeType: ENCODED[format], audioBitsPerSecond: bitrate });
    // The bytes of each part, in their order.
    let parts = Promise.resolve();
    this._encoder.ondataavailable = ({ data }) => { parts = parts.then(async () => { this._chunks.push(new Uint8Array(await data.arrayBuffer())); }); };
    this._encoder.onerror = ({ error }) => this._fail(error ?? new DOMException('The sound cannot be written', 'EncodingError'));
    this._encoder.onstop = async () => {
      if (!this._isDone || this._call.signal.aborted) return;
      try {
        await parts;
        this._write();
        this._end({ duration: this.time() });
      } catch (error) { this._fail(error); }
    };
    this._encoder.start(200);
  }
  _write() {
    const { path, kind, format, channels = 1, bits = 16, isFloat = false, isBigEndian = false } = this._values;
    if (path === undefined) return;
    if (this._isSampled) {
      this._files.write(path, writeSound({ kind, format, rate: this._context.sampleRate, channels, bits, isFloat, isBigEndian }, this._chunks.length > 0 ? this._chunks : [[new Float32Array(0)]]));
      return;
    }
    const bytes = new Uint8Array(this._chunks.reduce((sum, chunk) => sum + chunk.length, 0));
    this._chunks.reduce((at, chunk) => {
      bytes.set(chunk, at);
      return at + chunk.length;
    }, 0);
    this._files.write(path, bytes);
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
    if (this._isDone || !this._end) return;
    this._isDone = true;
    try {
      this._write();
      if (this._encoder) this._encoder.stop();
      else this._end({ duration: this.time() });
    } catch (error) { this._fail(error); }
  }
  close() {
    this._isDone = true;
    if (this._encoder && this._encoder.state !== 'inactive') this._encoder.stop();
    for (const track of this._stream.getTracks()) track.stop();
    this._listener?.disconnect();
    this._context?.close();
  }

  time() { return this._context ? this._frames / this._context.sampleRate : 0; }
  level() {
    const channels = this._values.channels ?? 1;
    if (this._isPaused || this._latest.length === 0) return { average: Array(channels).fill(SILENCE), peak: Array(channels).fill(SILENCE) };
    const levels = this._latest[0].map((_, channel) => levelOf(this._latest.map((chunk) => chunk[channel])));
    return { average: levels.map(({ average }) => average), peak: levels.map(({ peak }) => peak) };
  }
}
