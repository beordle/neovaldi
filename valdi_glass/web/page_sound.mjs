// What all that plays or records in a page has in common, as a service of the page (page_services.mjs): when a browser lets a page be
// heard, what the system is told of the sound, and what sound goes through on its way to be changed or measured.
//
//   const sound = new Sound()
//     touched(signal)   a promise for the next time that the user touches the page, or presses a key: a browser lets a page make no sound of
//                       its own before that, and lets it in that moment
//     wasTouched()      whether they did so before
//     context()         the one AudioContext, running from the first touch on
//     Meter             measures what goes through a node of a context
//   known() -> { rate }              samples a second of the device
//   setKind({ kind })                the kind of sound for the system, as `navigator.audioSession` has it, in browsers that do
//   interruptions({}, call)          tells true when something else, such as a phone call, took the sound away, and false when it is given back

const TOUCHES = ['pointerup', 'touchend', 'keydown', 'click'];
/** What there is of a silence, in decibels. */
export const SILENCE = -160;
const decibels = (level) => (level > 0 ? Math.max(20 * Math.log10(level), SILENCE) : SILENCE);

export class Sound {
  constructor() {
    this._waiting = new Set();
    this._isListening = false;
  }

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

  context() {
    if (!this._context) {
      this._context = new AudioContext();
      const run = async () => {
        while (this._context.state !== 'running') {
          await this.touched();
          await this._context.resume().catch(() => {});
        }
      };
      this._context.resume().catch(() => {});
      run();
    }
    return this._context;
  }

  known() {
    // Only an `AudioContext` knows, which not every page needs.
    this._rate ??= this._context?.sampleRate ?? (globalThis.OfflineAudioContext ? rateOfDevice() : 48000);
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
