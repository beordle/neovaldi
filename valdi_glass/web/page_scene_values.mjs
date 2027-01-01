// What belongs to the app's window (SwiftUI's `SceneStorage`): a file that the app reads and writes, and which goes with the browser's tab. It is
// not among the files of the app, which its windows share: `sessionStorage` has it, which is there again when the tab is loaded again or brought
// back, is copied when the tab is, and is gone with it.
//
//   const values = new SceneValues(files, id)     its file is there, as the tab last had it. `id` tells this app from others of the same origin
//   values.keep()                                 as it is now, for the next page of the tab

/** Outside of the app's folders. */
export const SCENE = '/scene', SCENE_VALUES = `${SCENE}/SceneStorage`;
const FILE = `${SCENE_VALUES}.plist`;

export class SceneValues {
  #files;
  #key;
  #kept;

  constructor(files, id) {
    this.#files = files;
    this.#key = `neovaldi-scene:${id}`;
    files.makeDirectory(SCENE);
    let text = null;
    try { text = sessionStorage.getItem(this.#key); } catch { /* The browser lets this page keep nothing. */ }
    if (text === null) return;
    this.#kept = text;
    files.place(FILE, Uint8Array.from(text, (letter) => letter.charCodeAt(0)));
  }

  keep() {
    // An app that has nothing there any more has no file.
    let text;
    try { text = Array.from(this.#files.read(FILE), (byte) => String.fromCharCode(byte)).join(''); } catch { /* None. */ }
    if (text === this.#kept) return;
    this.#kept = text;
    try {
      if (text === undefined) sessionStorage.removeItem(this.#key); else sessionStorage.setItem(this.#key, text);
    } catch (error) { console.error(`[files] What belongs to this window is not kept: ${error.message}`); }
  }
}
