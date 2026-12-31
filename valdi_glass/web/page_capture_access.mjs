// Whether the page may see and hear the user, and with what. Nothing is opened before the user allowed it to the browser.
//
//   const access = new CaptureAccess()
//     prepare()                         asks the browser what it knows already
//     state(name)                       of 'camera' or 'microphone', as in page_permission.mjs
//     open(name, constraints) -> stream      asks the user, if they have not said yet
//     devices                           as `enumerateDevices` has them
//     listeners                         functions that are called when any of this is another

import { Permission, isAllowed } from './page_permission.mjs';

export class CaptureAccess {
  constructor() {
    this._permissions = Object.fromEntries(['camera', 'microphone'].map((name) =>
      [name, new Permission(name, () => Boolean(navigator.mediaDevices?.getUserMedia) && isAllowed(name))]));
    this.devices = [];
    this.listeners = new Set();
  }

  async prepare() {
    const permissions = Object.values(this._permissions);
    if (permissions.every((permission) => permission.state() === 'unable')) return;
    await Promise.all(permissions.map((permission) => permission.prepare()));
    await this._look();
    for (const permission of permissions) permission.listeners.add(() => this._changed());
    navigator.mediaDevices.addEventListener('devicechange', () => this._changed());
  }

  state(name) { return this._permissions[name].state(); }

  async _look() { this.devices = await navigator.mediaDevices.enumerateDevices().catch(() => this.devices); }
  async _changed() {
    await this._look();
    this._tell();
  }
  _tell() { for (const tell of this.listeners) tell(); }

  async open(name, constraints) {
    const permission = this._permissions[name];
    if (permission.state() === 'unable') throw new DOMException(`This page may not use the ${name}: it must be served by https, and by itself`, 'SecurityError');
    try {
      const stream = await navigator.mediaDevices.getUserMedia(constraints);
      permission.settle('granted');
      // Only now does the browser name them.
      await this._look();
      return stream;
    } catch (error) {
      if (error.name === 'NotAllowedError') await permission.refuse();
      throw error;
    } finally { this._tell(); }
  }
}
