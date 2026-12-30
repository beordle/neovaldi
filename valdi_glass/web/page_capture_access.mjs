// Whether the page may see and hear the user, and with what. Nothing is opened before the user allowed it to the browser.
//
//   const access = new CaptureAccess()
//     prepare()                         asks the browser what it knows already
//     state(name)                       of 'camera' or 'microphone': 'prompt', 'granted' or 'denied'; 'unable' where neither the app nor the user can change that
//                                       there is none for a page: one that is not safe, that is in another which keeps it to itself, or a browser without
//     open(name, constraints) -> stream      asks the user, if they have not said yet
//     devices                           as `enumerateDevices` has them
//     listeners                         functions that are called when any of this is another

export class CaptureAccess {
  constructor() {
    this._state = { camera: 'prompt', microphone: 'prompt' };
    this.devices = [];
    this.listeners = new Set();
  }

  async prepare() {
    if (!this._isAble('camera') && !this._isAble('microphone')) return;
    await Promise.all(['camera', 'microphone'].map(async (name) => {
      try {
        const status = await navigator.permissions.query({ name });
        this._state[name] = status.state;
        status.onchange = () => {
          this._state[name] = status.state;
          this._changed();
        };
      } catch { /* Some browsers do not say. Then what the user answers is what is known. */ }
    }));
    await this._look();
    navigator.mediaDevices.addEventListener('devicechange', () => this._changed());
  }

  state(name) { return this._isAble(name) ? this._state[name] : 'unable'; }
  _isAble(name) {
    const policy = document.permissionsPolicy ?? document.featurePolicy;
    return Boolean(navigator.mediaDevices?.getUserMedia) && policy?.allowsFeature(name) !== false;
  }

  async _look() { this.devices = await navigator.mediaDevices.enumerateDevices(); }
  async _changed() {
    await this._look();
    this._tell();
  }
  _tell() { for (const tell of this.listeners) tell(); }

  async open(name, constraints) {
    if (!this._isAble(name)) throw new DOMException(`This page may not use the ${name}: it must be served by https, and by itself`, 'SecurityError');
    try {
      const stream = await navigator.mediaDevices.getUserMedia(constraints);
      this._state[name] = 'granted';
      await this._look();
      return stream;
    } catch (error) {
      if (error.name === 'NotAllowedError') this._state[name] = 'denied';
      throw error;
    } finally { this._tell(); }
  }
}
