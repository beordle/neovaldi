// Whether the user lets the page do one thing, as the browser has it. Nothing here asks them.
//
//   const permission = new Permission('geolocation', () => isAble)
//     prepare()          asks the browser what it knows already
//     state()            'prompt', 'granted' or 'denied'; 'unable' where neither the app nor the user can change that the page may not
//     settle(state)      what came out when the user was asked, for browsers that do not say it themselves
//     refuse()           the same, when it was no; it asks the browser what came of it, which takes a moment
//     changes(call)      tells a call of page_services.mjs each time that it is another
//     listeners          functions that are called then

export class Permission {
  constructor(name, isAble) {
    Object.assign(this, { _name: name, _isAble: isAble, _state: 'prompt', listeners: new Set() });
  }

  async prepare() {
    if (!this._isAble()) return;
    try {
      // Held: a browser may forget one that nothing refers to, and never say that it changed.
      this._status = await navigator.permissions.query({ name: this._name });
      this._state = this._status.state;
      this._status.onchange = () => this.settle(this._status.state);
    } catch { /* Some browsers do not say. Then what the user answers is what is known. */ }
  }

  state() { return this._isAble() ? this._state : 'unable'; }

  settle(state) {
    if (state === this._state) return;
    this._state = state;
    for (const tell of this.listeners) tell();
  }

  /** The browser said no. One who closed the question without an answer may be asked again, and only the browser knows that they did. */
  async refuse() {
    try { this.settle((await navigator.permissions.query({ name: this._name })).state); } catch { this.settle('denied'); }
  }

  changes(call) {
    return new Promise((ended) => {
      const tell = () => call.tell(this.state());
      this.listeners.add(tell);
      call.signal.addEventListener('abort', () => {
        this.listeners.delete(tell);
        ended();
      });
    });
  }
}

/** Whether the page that this one may be shown in lets it do a thing. */
export function isAllowed(feature) {
  const policy = document.permissionsPolicy ?? document.featurePolicy;
  return globalThis.isSecureContext !== false && policy?.allowsFeature(feature) !== false;
}
