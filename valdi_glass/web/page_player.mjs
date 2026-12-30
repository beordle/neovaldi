// Plays sound and video with the browser's own player, as a service of the page (page_services.mjs). The pictures of a video stay in the
// page: an app is told their numbers.
//
//   sound({ path }, call) -> { duration, channels, rate, bits, format }      at once: what a file of sound says of itself (page_sound_files.mjs);
//                             `path` is that of a file of the app's, or else the file is in `call.content`. Fails where it is none, or one of a kind
//                             that the browser plays nothing of
//   look({ url | path }, call) -> { duration, width, height, hasSound }        of what can be played; no duration for what goes on for ever, and `hasSound` is
//                             null where the browser does not say
//   picture({ url | path, time, size }, call) -> { time }            and the picture of a video at that time
//
//   open({ url | path, … }, call)      gets something ready to be played, until the call ends. It takes what `set` does as well, and tells
//                             { what, isReady, duration, width, height, loaded, seekable, isMoving, isRefused } each time that something of it is another;
//                             `loaded` and `seekable` are [[from, to]]. `what` is 'changed', or that it 'ended', 'stalled', 'jumped' to another
//                             time, was 'refused', or was 'stopped' by the browser or 'backgrounded', for the page is not seen any more. Fails when it cannot be played, or no more
//   set({ player, volume, pan, isMuted, keepsPitch, end, loops, isMeasured, staysAwake, background })     `player` is the number of the call of `open`;
//                             `loops` is how often it is played again, or -1 for ever, and `end` the time to end at instead of its own.
//                             `background` is 'automatic' for a video that is shown to stop when the page is not seen, 'continues' or 'pauses'
//   play({ player, rate, delay }) -> mayBeHeard       A browser lets no page make a sound that the user has not touched. Then it says that it
//                             `isRefused`, and plays at the next touch, unless it was paused by then
//   pause({ player }), fade({ player, volume, seconds })
//   seek({ player, time, isLoose }) -> { time }       when it is there
//   time({ player }) -> seconds,   level({ player }) -> { average, peak }      at once
//   pictures({ player }, call)         tells each picture for as long as the call goes on, and the one that it stands at

import { MediaPictures } from './page_media_pictures.mjs';
import { keepAwake } from './page_device.mjs';
import { Reply } from './page_services.mjs';
import { Meter, SILENCE } from './page_sound.mjs';
import { readSound } from './page_sound_files.mjs';

const refusal = (message, name) => new DOMException(message, name);
const TYPES = { mp4: 'video/mp4', m4v: 'video/mp4', mov: 'video/quicktime', webm: 'video/webm', ogv: 'video/ogg', m3u8: 'application/vnd.apple.mpegurl' };
const ERRORS = { 1: 'AbortError', 2: 'NetworkError', 3: 'EncodingError', 4: 'NotSupportedError' };
/** What browsers can do, more or less. */
const RATES = [0.0625, 16];
const ranges = (list) => Array.from({ length: list.length }, (_, i) => [list.start(i), Math.min(list.end(i), Number.MAX_VALUE)]);

export class Players {
  constructor(files, pictures, sound) {
    Object.assign(this, { _files: files, _pictures: pictures, _sound: sound });
    this._open = new Map();
  }

  _read(path) {
    try { return this._files.read(path); } catch { throw refusal(`There is no file ${path}`, 'NotFoundError'); }
  }

  /** What a player takes, and how it is given back. */
  _source({ url, path }, content) {
    if (url !== undefined) return { url, isRemote: !/^(data|blob):/.test(url), drop: () => {} };
    let blob;
    const bytes = path === undefined ? content : this._read(path);
    try {
      const { playable: own, plain } = readSound(bytes);
      const playable = plain && !plays(own.type) ? plain() : own;
      blob = new Blob([playable.bytes], { type: playable.type });
    } catch { blob = new Blob([bytes], { type: TYPES[path?.split('.').pop().toLowerCase()] ?? '' }); }
    const own = URL.createObjectURL(blob);
    return { url: own, isRemote: false, drop: () => URL.revokeObjectURL(own) };
  }

  /** Something to be played, once the browser knows what it is; gone when the signal says so. */
  async _load(values, content, signal, prepare = () => {}) {
    const source = this._source(values, content);
    const make = (asks) => new Promise((ready, fail) => {
      const element = document.createElement('video');
      Object.assign(element, { playsInline: true, preload: 'auto' });
      // Without this the browser plays what another server has, but shows the page none of its pictures.
      if (asks) element.crossOrigin = 'anonymous';
      element.addEventListener('loadedmetadata', () => ready(element), { once: true });
      element.addEventListener('error', () => fail(refusal(element.error?.message || 'It cannot be played', ERRORS[element.error?.code] ?? 'NotSupportedError')), { once: true });
      signal.addEventListener('abort', () => {
        element.pause();
        element.removeAttribute('src');
        element.load();
        fail(refusal('It is not wanted any more', 'AbortError'));
      });
      prepare(element);
      element.src = source.url;
    });
    signal.addEventListener('abort', source.drop);
    try { return await make(source.isRemote); } catch (error) {
      if (!source.isRemote || signal.aborted) throw error;
      let element;
      try { element = await make(false); } catch { throw error; }
      if (element.videoWidth > 0) throw refusal(`The server of ${new URL(source.url, document.baseURI).host} does not let this page show its videos: it must send Access-Control-Allow-Origin`, 'SecurityError');
      // Heard as it is: what another server keeps to itself cannot be changed or measured either.
      element.isKept = true;
      return element;
    }
  }

  sound({ path }, { content }) {
    const { playable, plain, ...said } = readSound(path === undefined ? content : this._read(path));
    if (!plain && !plays(playable.type)) {
      throw refusal(`This browser plays no sound of the kind ${said.kind} ${said.format}`, 'NotSupportedError');
    }
    return said;
  }

  async look(values, call) {
    const element = await this._load(values, call.content, call.signal);
    return { duration: lengthOf(element), width: element.videoWidth, height: element.videoHeight, hasSound: hasSound(element) };
  }

  async picture({ time, size, ...values }, call) {
    const element = await this._load(values, call.content, call.signal, (it) => { it.muted = true; });
    if (!element.videoWidth) throw refusal('There are no pictures in it', 'NotFoundError');
    if (Number.isFinite(element.duration) && time > element.duration) throw refusal('It ends before that time', 'IndexSizeError');
    await arrived(element, () => { element.currentTime = time; });
    const scale = Math.min(1, (size?.[0] || Infinity) / element.videoWidth, (size?.[1] || Infinity) / element.videoHeight);
    const canvas = new OffscreenCanvas(Math.max(1, Math.round(element.videoWidth * scale)), Math.max(1, Math.round(element.videoHeight * scale)));
    const context = canvas.getContext('2d');
    context.imageSmoothingQuality = 'high';
    context.drawImage(element, 0, 0, canvas.width, canvas.height);
    return new Reply({ time: element.currentTime }, { picture: this._pictures.hold(canvas) });
  }

  async open({ url, path, ...values }, call) {
    const player = new Player(this._sound, call);
    this._open.set(call.number, player);
    call.signal.addEventListener('abort', () => this._open.delete(call.number));
    try {
      player.set(values);
      const element = await this._load({ url, path }, call.content, call.signal, (it) => player.prepare(it));
      await player.run(element);
    } finally {
      this._open.delete(call.number);
      player.stop();
    }
  }

  _player(number) {
    const player = this._open.get(number);
    if (!player) throw refusal('Nothing is open to be played', 'InvalidStateError');
    return player;
  }
  set({ player, ...values }) { this._player(player).set(values); }
  play({ player, rate, delay }) { return this._player(player).play(rate, delay); }
  pause({ player }) { this._player(player).pause(); }
  fade({ player, volume, seconds }) { this._player(player).fade(volume, seconds); }
  seek({ player, time, isLoose }) { return this._player(player).seek(time, isLoose); }
  time({ player }) { return this._player(player).time(); }
  level({ player }) { return this._player(player).level(); }
  pictures({ player }, call) { return this._player(player).show(this._pictures, call); }
}

const plays = (type) => document.createElement('video').canPlayType(type) !== '';
const lengthOf = ({ duration }) => (Number.isFinite(duration) ? duration : null);

/** Each browser says it in a way of its own. */
function hasSound(element) {
  if (!element.videoWidth) return true;
  if (element.audioTracks) return element.audioTracks.length > 0;
  if (element.mozHasAudio !== undefined) return element.mozHasAudio;
  try { return element.captureStream().getAudioTracks().length > 0; } catch { return null; }
}

/** Until a player is at a time that it was sent to, with its picture. */
function arrived(element, go) {
  return new Promise((there, fail) => {
    element.addEventListener('seeked', () => {
      if (element.readyState >= 2) there();
      else element.addEventListener('loadeddata', there, { once: true });
    }, { once: true });
    element.addEventListener('error', () => fail(refusal(element.error?.message || 'It cannot be read', ERRORS[element.error?.code] ?? 'EncodingError')), { once: true });
    go();
  });
}

class Player {
  constructor(sound, call) {
    Object.assign(this, { _sound: sound, _call: call, _wants: false, _isRefused: false, _isMoving: false, _loops: 0, _showing: 0, _seeking: 0 });
    this._settings = { volume: 1, pan: 0, isMuted: false, keepsPitch: true, end: null, loops: 0, isMeasured: false, staysAwake: true, background: 'automatic' };
    this._readiness = new Promise((ready) => { this._isReadyNow = ready; });
    this._readiness.then(() => { this._isReady = true; });
  }

  /** Before it has anything to play: a browser begins with these. */
  prepare(element) {
    this._element = element;
    this._apply();
  }

  /** Until it can be played no more, or is not wanted. */
  run(element) {
    this._element = element;
    this._isReady = true;
    this._apply();
    this._isReadyNow();
    const on = (names, hear) => names.split(' ').forEach((name) => element.addEventListener(name, hear, { signal: this._call.signal }));
    return new Promise((ended, fail) => {
      this._call.signal.addEventListener('abort', ended);
      on('error', () => fail(refusal(element.error?.message || 'It cannot be played any further', ERRORS[element.error?.code] ?? 'EncodingError')));
      on('playing', () => {
        this._isRefused = false;
        this._move(true);
        this._watchEnd();
      });
      on('waiting', () => {
        this._move(false);
        this._tell('stalled');
      });
      on('pause', () => {
        this._move(false);
        // The browser stops it when another app takes the sound, or the user presses a key for it.
        if (this._wants && !element.ended && !this._isEnding) {
          this._wants = false;
          this._tell('stopped');
        }
      });
      on('ended', () => this._ended());
      on('seeked', () => {
        this._watchEnd();
        this._tell('jumped');
      });
      on('ratechange', () => this._watchEnd());
      on('durationchange resize canplaythrough progress', () => this._tell('changed'));
      document.addEventListener('visibilitychange', () => this._leave(), { signal: this._call.signal });
      this._tell('changed');
      if (this._wants) this._start();
    });
  }
  /** The page is not seen any more. */
  _leave() {
    const { background } = this._settings;
    const stops = background === 'pauses' || (background === 'automatic' && this._showing > 0 && this._element.videoWidth > 0);
    if (document.visibilityState !== 'hidden' || !this._wants || !stops) return;
    this.pause();
    this._tell('backgrounded');
  }

  _tell(what) {
    const { _element: element } = this;
    this._call.tell({
      what, isReady: this._isReady === true, duration: element ? lengthOf(element) : null, width: element?.videoWidth ?? 0, height: element?.videoHeight ?? 0,
      loaded: element ? ranges(element.buffered) : [], seekable: element ? ranges(element.seekable) : [], isMoving: this._isMoving, isRefused: this._isRefused,
    });
  }
  _move(isMoving) {
    if (isMoving === this._isMoving) return;
    this._isMoving = isMoving;
    this._hear();
    this._stayAwake();
    this._tell('changed');
  }

  set(values) {
    if (values.loops !== undefined) this._loops = values.loops;
    if (values.volume !== undefined) clearInterval(this._fading);
    Object.assign(this._settings, values);
    this._apply();
  }
  _apply() {
    const { _element: element, _settings: settings } = this;
    if (!element) return;
    element.muted = settings.isMuted;
    element.preservesPitch = settings.keepsPitch;
    element.webkitPreservesPitch = settings.keepsPitch;
    element.loop = this._loops < 0 && settings.end === null;
    if (!this._gain) element.volume = Math.min(1, Math.max(0, settings.volume));
    // What only goes through nodes: the side it is heard from, how loud it is, and the volume on phones, which leave it to their buttons.
    const needsNodes = settings.pan !== 0 || settings.isMeasured || element.volume !== Math.min(1, Math.max(0, settings.volume));
    if (needsNodes && !this._gain && this._isReady && !element.isKept) this._connect();
    if (this._gain) {
      element.volume = 1;
      this._gain.gain.value = settings.volume;
      this._panner.pan.value = settings.pan;
    }
    this._watchEnd();
    this._stayAwake();
  }
  _connect() {
    this._letGo = this._sound.hold();
    const { context } = this._sound;
    this._source = context.createMediaElementSource(this._element);
    [this._gain, this._panner] = [context.createGain(), context.createStereoPanner()];
    this._source.connect(this._gain).connect(this._panner).connect(context.destination);
    this._meter = new Meter(context, this._source, 2);
    this._hear();
  }
  /** What it goes through runs only while there is something to hear. */
  _hear(isHeard = this._isMoving) {
    if (isHeard && this._gain) this._letGo ??= this._sound.hold();
    if (isHeard) return;
    this._letGo?.();
    this._letGo = undefined;
  }

  play(rate, delay = 0) {
    this._wants = true;
    this._rate = Math.min(Math.max(rate, RATES[0]), RATES[1]);
    clearTimeout(this._later);
    if (delay > 0) this._later = setTimeout(() => this._start(), delay * 1000);
    else if (this._isReady) this._start();
    return this._settings.isMuted || this._sound.wasTouched();
  }
  async _start() {
    const { _element: element } = this;
    if (!this._wants || !element || !this._isReady || this._seeking > 0) return;
    element.defaultPlaybackRate = this._rate;
    element.playbackRate = this._rate;
    if (!element.paused && !element.ended) return;
    // A browser starts at the beginning again what is at its end; whoever wants that says so.
    if (this._isAtEnd()) {
      this._tell('ended');
      return;
    }
    // Before it begins: that takes a moment too.
    this._hear(true);
    try { await element.play(); } catch (error) {
      if (error.name !== 'NotAllowedError' || !this._wants || this._isRefused) return;
      this._isRefused = true;
      this._tell('refused');
      await this._sound.touched(this._call.signal);
      this._isRefused = false;
      this._start();
    }
  }
  pause() {
    this._wants = false;
    this._isRefused = false;
    clearTimeout(this._later);
    this._element?.pause();
    this._hear(false);
  }
  stop() {
    this._wants = false;
    clearTimeout(this._later);
    clearTimeout(this._ending);
    clearInterval(this._fading);
    this._source?.disconnect();
    this._panner?.disconnect();
    this._isMoving = false;
    this._hear();
    this._stayAwake();
  }

  // --- Its end ---

  _isAtEnd() {
    const { _element: element, _settings: { end } } = this;
    return element.ended || (end !== null && element.currentTime >= end);
  }
  _watchEnd() {
    clearTimeout(this._ending);
    const { _element: element, _settings: { end } } = this;
    if (end === null || !element || element.paused) return;
    const left = (end - element.currentTime) / element.playbackRate;
    if (left > 0.002) {
      this._ending = setTimeout(() => this._watchEnd(), Math.min(left * 1000, 1000));
      return;
    }
    this._isEnding = true;
    element.pause();
    this._isEnding = false;
    this._ended();
  }
  _ended() {
    if (this._loops !== 0) {
      if (this._loops > 0) this._loops -= 1;
      this._element.currentTime = 0;
      if (this._wants) this._element.play().catch(() => {});
      return;
    }
    this._isMoving = false;
    this._hear();
    this._stayAwake();
    this._tell('ended');
  }

  // --- Its time ---

  time() { return this._element?.currentTime ?? 0; }
  async seek(time, isLoose) {
    this._seeking += 1;
    try { return await this._jump(time, isLoose); } finally {
      this._seeking -= 1;
      // What was at its end and is wanted goes on from here.
      if (this._wants && !this._call.signal.aborted) this._start();
    }
  }
  async _jump(time, isLoose) {
    await this._readiness;
    const { _element: element } = this;
    if (this._call.signal.aborted) throw refusal('It is not wanted any more', 'AbortError');
    const to = Math.min(Math.max(time, 0), Number.isFinite(element.duration) ? element.duration : Number.MAX_VALUE);
    await arrived(element, () => { if (isLoose && element.fastSeek) element.fastSeek(to); else element.currentTime = to; });
    return { time: element.currentTime };
  }

  // --- How it is heard ---

  fade(volume, seconds) {
    clearInterval(this._fading);
    const from = this._settings.volume;
    const begin = performance.now();
    this._fading = setInterval(() => {
      const share = Math.min(1, (performance.now() - begin) / 1000 / Math.max(seconds, 0.001));
      this._settings.volume = from + (volume - from) * share;
      if (share === 1) clearInterval(this._fading);
      this._apply();
    }, 20);
  }
  level() { return this._meter && this._isMoving ? this._meter.read() : { average: [SILENCE, SILENCE], peak: [SILENCE, SILENCE] }; }

  // --- What is seen of it ---

  show(pictures, call) {
    this._showing += 1;
    this._stayAwake();
    return this._readiness.then(() => new Promise((ended) => {
      if (call.signal.aborted) {
        ended();
        return;
      }
      // Nothing more is there of one that is closed.
      this._call.signal.addEventListener('abort', ended);
      call.signal.addEventListener('abort', ended);
      new MediaPictures(this._element, pictures, call).show();
    })).finally(() => {
      this._showing -= 1;
      this._stayAwake();
    });
  }
  /** The screen stays on while a video is looked at. */
  _stayAwake() {
    const isWanted = this._isMoving && this._showing > 0 && this._settings.staysAwake && this._element?.videoWidth > 0;
    if (isWanted === (this._awake !== undefined)) return;
    this._awake?.abort();
    this._awake = isWanted ? new AbortController() : undefined;
    if (isWanted) keepAwake(this._awake.signal);
  }
}
