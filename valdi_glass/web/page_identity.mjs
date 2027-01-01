// Whether the owner of the device is there, as the device itself asks by a finger, a face or its code, as a service of the page (page_services.mjs).
//
//   known() -> { canAsk }          at once: whether the device has a way to ask
//   ask({ name, reason }, call)    ends when they showed who they are, and fails with NotAllowedError when they did not want to
//
// A page is only let ask by way of a passkey. Its private half never leaves the device and its public half goes nowhere: all that counts here is that the device says
// that it has asked. There is one for each app, and it is made the first time.

const PLACE = 'neovaldi-identity';
/** In what a device says with its answer, the 33rd byte has the marks: bit 2 is that it knows its owner. */
const knowsOwner = (said) => (new Uint8Array(said)[32] & 4) !== 0;
const bytesOf = (text) => Uint8Array.from(atob(text), (letter) => letter.charCodeAt(0));

export class Identity {
  constructor(app = '') { this._place = `${PLACE}:${app}`; }

  async prepare() { this._canAsk = globalThis.isSecureContext === true && (await globalThis.PublicKeyCredential?.isUserVerifyingPlatformAuthenticatorAvailable?.().catch(() => false)) === true; }

  known() { return { canAsk: this._canAsk === true }; }

  async ask({ name }, { signal }) {
    if (!this._canAsk) throw new DOMException('This device has no way to ask for its owner', 'NotSupportedError');
    const challenge = crypto.getRandomValues(new Uint8Array(32));
    const known = localStorage.getItem(this._place);
    const verified = known ? await this._check(bytesOf(known), challenge, signal) : await this._make(name, challenge, signal);
    if (!verified) throw new DOMException('The device did not ask for its owner', 'NotAllowedError');
  }

  async _check(id, challenge, signal) {
    try {
      const { response } = await navigator.credentials.get({ signal, publicKey: { challenge, allowCredentials: [{ type: 'public-key', id, transports: ['internal'] }], userVerification: 'required' } });
      return knowsOwner(response.authenticatorData);
    } catch (error) {
      // The user may have said no, or have deleted the passkey: no browser says which. The next time there is a new one in its place.
      if (error.name !== 'AbortError') localStorage.removeItem(this._place);
      throw error;
    }
  }

  async _make(name, challenge, signal) {
    const made = await navigator.credentials.create({
      signal,
      publicKey: {
        challenge, rp: { name },
        // Always the same one, so that a new passkey takes the place of the old one.
        user: { id: new TextEncoder().encode(this._place).slice(0, 64), name, displayName: name },
        pubKeyCredParams: [-7, -257].map((alg) => ({ type: 'public-key', alg })),
        authenticatorSelection: { authenticatorAttachment: 'platform', userVerification: 'required', residentKey: 'discouraged' },
      },
    });
    localStorage.setItem(this._place, btoa(String.fromCharCode(...new Uint8Array(made.rawId))));
    return knowsOwner(made.response.getAuthenticatorData());
  }
}
