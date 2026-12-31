// What all that plays or records in a page has in common, as a service of the page (page_services.mjs): when a browser lets a page be
// heard, what the system is told of the sound, and what sound goes through on its way to be changed or measured.
//
//   const sound = new Sound()
//     touched(signal)   a promise for the next time that the user touches the page, or presses a key: a browser lets a page make no sound of
//                       its own before that, and lets it in that moment
//     wasTouched()      whether they did so before
//     context           the one AudioContext, once something held it
//     hold()            has it run, from the first touch on, until the function that this returns is called by all who held it: what runs keeps the
//                       sound of the device busy
//     Meter             measures what goes through a node of a context
//   known() -> { rate }              samples a second of the device
//   setKind({ kind })                the kind of sound for the system, as `navigator.audioSession` has it, in browsers that do
//   interruptions({}, call)          tells true when something else, such as a phone call, took the sound away, and false when it is given back

const TOUCHES = ['pointerup', 'touchend', 'keydown', 'click'];
/** What there is of a silence, in decibels. */
export const SILENCE = -160;
const decibels = (level) => (level > 0 ? Math.max(20 * Math.log10(level), SILENCE) : SILENCE);

/** For how long the context goes on when nobody holds it: the next sound may come soon, and to begin takes a moment. */
const REST_AFTER_MS = 1000;

export class Sound {
  constructor() { Object.assign(this, { _waiting: new Set(), _isListening: false, _holders: 0 }); }

  wasTouched() { return navigator.userActivation ? navigator.userActivation.hasBeenActive : this._wasTouched === true; }

  touched(signal) {
    if (!this._isListening) {
      this._isListening = true;
      for (const name of TOUCHES) {
        document.addEventListener(name, (event) => {
          if (!event.isTrusted) return;
          this._wasTouched = true;
          const waiting = [...this._waiting];
          this._waiting.clear();
          for (const go of waiting) go();
        }, { capture: true, passive: true });
      }
    }
    return new Promise((go) => {
      this._waiting.add(go);
      signal?.addEventListener('abort', () => this._waiting.delete(go));
    });
  }

  hold() {
    this.context ??= new AudioContext();
    this._holders += 1;
    clearTimeout(this._rest);
    this._wake();
    let isHeld = true;
    return () => {
      if (!isHeld) return;
      isHeld = false;
      this._holders -= 1;
      if (this._holders === 0) this._rest = setTimeout(() => this.context.suspend().catch(() => {}), REST_AFTER_MS);
    };
  }
  async _wake() {
    const { context } = this;
    context.resume().catch(() => {});
    if (this._isWaking) return;
    this._isWaking = true;
    while (this._holders > 0 && context.state !== 'running') {
      const changed = new AbortController();
      await Promise.race([this.touched(changed.signal), new Promise((then) => { context.addEventListener('statechange', then, { signal: changed.signal }); })]);
      changed.abort();
      if (this._holders > 0) context.resume().catch(() => {});
    }
    this._isWaking = false;
  }

  known() {
    // Only an `AudioContext` knows, which not every page needs.
    this._rate ??= this.context?.sampleRate ?? (globalThis.OfflineAudioContext ? rateOfDevice() : 48000);
    return { rate: this._rate };
  }

  setKind({ kind }) { if (navigator.audioSession) navigator.audioSession.type = kind; }

  interruptions(values, call) {
    return new Promise((ended) => {
      const session = navigator.audioSession;
      if (!session?.addEventListener) return;
      let was = false;
      const tell = () => {
        const is = session.state === 'interrupted';
        if (is !== was) call.tell(is);
        was = is;
      };
      session.addEventListener('statechange', tell);
      call.signal.addEventListener('abort', () => {
        session.removeEventListener('statechange', tell);
        ended();
      });
    });
  }
}

function rateOfDevice() {
  const context = new AudioContext();
  context.close();
  return context.sampleRate;
}

/** How loud it is in each channel of what a node gives: the last twentieth of a second, more or less. */
export class Meter {
  constructor(context, node, channels) {
    const splitter = context.createChannelSplitter(channels);
    node.connect(splitter);
    this._channels = Array.from({ length: channels }, (_, i) => {
      const analyser = context.createAnalyser();
      analyser.fftSize = 2048;
      splitter.connect(analyser, i);
      return analyser;
    });
    this._samples = new Float32Array(2048);
  }
  read() {
    const levels = this._channels.map((analyser) => {
      analyser.getFloatTimeDomainData(this._samples);
      return levelOf([this._samples]);
    });
    return { average: levels.map(({ average }) => average), peak: levels.map(({ peak }) => peak) };
  }
}

/** The average and the peak of samples from -1 to 1, in decibels. */
export function levelOf(chunks) {
  let sum = 0;
  let most = 0;
  let count = 0;
  for (const chunk of chunks) {
    for (const sample of chunk) {
      sum += sample * sample;
      most = Math.max(most, Math.abs(sample));
    }
    count += chunk.length;
  }
  return { average: decibels(Math.sqrt(sum / Math.max(count, 1))), peak: decibels(most) };
}
