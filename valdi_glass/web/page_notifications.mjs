// Notifications of the system, as a service of the page (page_services.mjs), once the user lets the page show them.
//
//   known() -> { state, canBadge }        at once; `state` as in page_permission.mjs
//   ask() -> state                        has the browser ask the user, if they have not said yet: at once, or with their next touch where the browser wants one
//   show({ title, body, isSilent, stays, actions, picture }, call)      `actions` are [{ action, title, isQuiet }], and `picture` is a file of the app's. Tells
//                                         { what: 'opened', action } when the user touches it or one of its buttons, which also brings the page to the front if the
//                                         button is not quiet, and
//                                         { what: 'dismissed' } when they put it away and the browser says so. It ends once the notification is gone, and takes
//                                         it away if nobody wants the call any more
//   badge({ count })                      the number on the icon of an installed page, 0 for none
//
// The page's service worker (sw.js) shows them where there is one: on phones nothing else may, only it can show buttons, and what it hears of them it
// passes on. A page without a worker shows them itself.

import { Permission } from './page_permission.mjs';

/** A question that is over sooner than this was never seen by the user. */
const UNSEEN_MS = 150;

/** What no other page is called. Not by `randomUUID`, which is missing in a page that is not safe, and every page has its notifications. */
const nameOfPage = () => Array.from(crypto.getRandomValues(new Uint32Array(4)), (part) => part.toString(36)).join('-');

export class Notifications {
  constructor(files, sound) {
    Object.assign(this, { _files: files, _sound: sound, _open: new Map(), _page: nameOfPage(), _last: 0 });
    this._permission = new Permission('notifications', () => 'Notification' in globalThis && globalThis.isSecureContext !== false);
  }

  async prepare() {
    await this._permission.prepare();
    if (navigator.serviceWorker) {
      navigator.serviceWorker.addEventListener('message', ({ data, ports }) => {
        if (data?.notification?.page !== this._page) return;
        // Then the worker knows that the page is there.
        ports[0]?.postMessage(true);
        this._open.get(data.notification.number)?.(data);
      });
      navigator.serviceWorker.startMessages();
    }
  }

  known() {
    if (this._permission.state() !== 'unable') this._permission.settle({ default: 'prompt' }[Notification.permission] ?? Notification.permission);
    return { state: this._permission.state(), canBadge: typeof navigator.setAppBadge === 'function' };
  }

  async ask() {
    while (this.known().state === 'prompt') {
      const wasTouched = navigator.userActivation?.isActive === true;
      const before = performance.now();
      try { await Notification.requestPermission(); } catch { /* Not without a touch. */ }
      if (this.known().state !== 'prompt' || wasTouched || performance.now() - before > UNSEEN_MS) break;
      await this._sound.touched();
    }
    return this.known().state;
  }

  async show({ title, body, isSilent, stays, actions = [], picture }, call) {
    if (this.known().state !== 'granted') throw new DOMException('The user does not let this page show notifications', 'NotAllowedError');
    const number = ++this._last;
    const url = picture && await this._asURL(picture);
    const options = { body, silent: isSilent, requireInteraction: stays, tag: `${this._page} ${number}`, data: { page: this._page, number, quiet: actions.filter(({ isQuiet }) => isQuiet).map(({ action }) => action) } };
    if (url) Object.assign(options, { icon: url, image: url });
    const registration = await navigator.serviceWorker?.getRegistration?.();
    if (call.signal.aborted) return undefined;
    return registration?.active ? this._showByWorker(registration, title, { ...options, actions: actions.map(({ action, title: said }) => ({ action, title: said })) }, call) : this._showByPage(title, options, call);
  }

  _showByPage(title, options, call) {
    return new Promise((ended, fail) => {
      const notification = new Notification(title, options);
      notification.onclick = () => {
        window.focus();
        call.tell({ what: 'opened' });
        notification.close();
        ended();
      };
      // It may also be the system that puts it away after a while, so this is not said to be the user.
      notification.onclose = () => ended();
      notification.onerror = () => fail(new DOMException('The browser did not show the notification', 'OperationError'));
      call.signal.addEventListener('abort', () => {
        notification.close();
        ended();
      });
    });
  }

  async _showByWorker(registration, title, options, call) {
    const { number } = options.data;
    const over = new Promise((ended) => {
      this._open.set(number, ({ what, action }) => {
        call.tell(action ? { what, action } : { what });
        ended();
      });
      call.signal.addEventListener('abort', ended);
    });
    await registration.showNotification(title, options);
    await over;
    this._open.delete(number);
    if (call.signal.aborted) for (const shown of await registration.getNotifications({ tag: options.tag })) shown.close();
  }

  /** The worker outlives an address of the page's, so the picture itself is in the address. */
  _asURL(path) {
    const content = this._files.read(path);
    if (!content) return undefined;
    return new Promise((read) => {
      const reader = new FileReader();
      reader.onload = () => read(reader.result);
      reader.onerror = () => read(undefined);
      // The kind is found out by who shows it.
      reader.readAsDataURL(new Blob([content], { type: 'image/png' }));
    });
  }

  async badge({ count }) {
    if (typeof navigator.setAppBadge !== 'function') throw new DOMException('This browser shows no number on an icon', 'NotSupportedError');
    await (count > 0 ? navigator.setAppBadge(count) : navigator.clearAppBadge());
  }
}
