// Reads texts aloud with the voices of the browser, as a service of the page (page_services.mjs). Many of them are the system's; some are those
// of a server, which then gets the text: `isLocal` says which.
//
//   known() -> { language, voices }     at once; voices are [{ id, name, language, isLocal, isDefault }]
//   changes({}, call)                   tells `known()` each time that there are other voices
//   speak({ text, voice, language, rate, pitch, volume }, call)      until the text ends; `rate` is 1 for how the voice speaks by itself. Tells
//                                       { what: 'started' }, { what: 'word', from, length } before each word if the voice says so, 'paused' and 'resumed'.
//                                       A page is not heard before the user touched it: then it begins with the next touch. It ends early if
//                                       nobody wants the call any more, and fails if there is no voice that can speak it
//   pause(), resume()

/** How long a browser may take to begin. One that has no voice says nothing, not even that. */
const PATIENCE_MS = 4000;

export class Speech {
  constructor(sound) { this._sound = sound; }

  async prepare() {
    const synthesis = globalThis.speechSynthesis;
    if (!synthesis || synthesis.getVoices().length > 0) return;
    // A browser looks for them once it is asked.
    await new Promise((found) => {
      synthesis.addEventListener('voiceschanged', found, { once: true });
      setTimeout(found, 300);
    });
  }

  known() {
    const voices = globalThis.speechSynthesis?.getVoices() ?? [];
    return {
      language: navigator.language,
      voices: voices.map((voice) => ({ id: voice.voiceURI, name: voice.name, language: voice.lang.replaceAll('_', '-'), isLocal: voice.localService, isDefault: voice.default })),
    };
  }

  changes(values, call) {
    return new Promise((ended) => {
      const tell = () => call.tell(this.known());
      globalThis.speechSynthesis?.addEventListener('voiceschanged', tell);
      call.signal.addEventListener('abort', () => {
        globalThis.speechSynthesis?.removeEventListener('voiceschanged', tell);
        ended();
      });
    });
  }

  async speak(values, call) {
    const synthesis = globalThis.speechSynthesis;
    if (!synthesis) throw new DOMException('This browser reads nothing aloud', 'NotSupportedError');
    while (!call.signal.aborted) {
      if (this._sound.wasTouched()) {
        try { return await this._say(synthesis, values, call); } catch (error) { if (error.name !== 'NotAllowedError') throw error; }
      }
      await Promise.race([this._sound.touched(call.signal), new Promise((over) => { call.signal.addEventListener('abort', over); })]);
    }
    return undefined;
  }

  _say(synthesis, { text, voice, language, rate = 1, pitch = 1, volume = 1 }, call) {
    return new Promise((ended, fail) => {
      const utterance = new SpeechSynthesisUtterance(text);
      // Held as long as it is spoken: some browsers forget what nothing refers to, and never say that it ended.
      this._spoken = utterance;
      const known = synthesis.getVoices().find(({ voiceURI }) => voiceURI === voice);
      if (known) utterance.voice = known;
      Object.assign(utterance, { rate, pitch, volume });
      if (known || language) utterance.lang = known?.lang ?? language;
      const hasNone = setTimeout(() => {
        synthesis.cancel();
        fail(new DOMException('The browser has no voice that begins to speak', 'NotSupportedError'));
      }, PATIENCE_MS);
      utterance.onstart = () => {
        clearTimeout(hasNone);
        call.tell({ what: 'started' });
      };
      utterance.onboundary = ({ name, charIndex, charLength }) => {
        if (name === 'word') call.tell({ what: 'word', from: charIndex, length: charLength ?? /^\S*/.exec(text.slice(charIndex))[0].length });
      };
      utterance.onpause = () => call.tell({ what: 'paused' });
      utterance.onresume = () => call.tell({ what: 'resumed' });
      utterance.onend = () => {
        clearTimeout(hasNone);
        ended();
      };
      utterance.onerror = ({ error }) => {
        clearTimeout(hasNone);
        if (error === 'canceled' || error === 'interrupted') ended();
        else fail(new DOMException(`The browser does not read it aloud: ${error}`, error === 'not-allowed' ? 'NotAllowedError' : 'NotSupportedError'));
      };
      call.signal.addEventListener('abort', () => {
        clearTimeout(hasNone);
        if (this._spoken === utterance) synthesis.cancel();
        ended();
      });
      // One that was paused when it was stopped would keep the next one waiting.
      if (synthesis.paused) synthesis.resume();
      synthesis.speak(utterance);
    });
  }

  pause() { globalThis.speechSynthesis?.pause(); }
  resume() { globalThis.speechSynthesis?.resume(); }
}
