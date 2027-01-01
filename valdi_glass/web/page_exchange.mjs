// Files between the user and the files of an app (page_files.mjs), as a service of the page (page_services.mjs).
//
//   choose({ accept, multiple, id, startIn }) -> paths    the user chooses files, which become the app's to read; none if they change their mind
//   handOver({ path, shares }) -> isGiven    gives the user a file of the app's; false if they change their mind
//   shareText({ title, text, url })          -> isGiven    opens the system's share sheet for a text, a link or both; fails where there is none
//   move({ paths, id, startIn }) -> isMoved  the user chooses where files of the app's go; false if they change their mind. A browser that does not let a page
//                                            save where they choose, or not so long after a touch, gives them as downloads
//   takeIn(files) -> paths                   the same as `choose` for files that came another way

import { chooseFiles, pickerPlace } from './page_chooser.mjs';

export class FileExchange {
  constructor(files) {
    this._files = files;
    this._taken = 0;
  }

  /** Puts what the user hands in where the app can read it, each in a folder of its own: they may have the same name. */
  async takeIn(chosen) {
    const paths = [];
    for (const file of chosen) {
      const path = `/tmp/opened/${++this._taken}/${file.name.replaceAll('/', '-')}`;
      this._files.write(path, new Uint8Array(await file.arrayBuffer()));
      paths.push(path);
    }
    return paths;
  }

  async choose(kinds) { return this.takeIn(await chooseFiles(kinds)); }

  /** To another app where the system can and `shares` asks for it, else as a download. */
  async handOver({ path, shares }) {
    const name = path.slice(path.lastIndexOf('/') + 1);
    const { blob, giveBack } = this._files.lend(path);
    const file = new File([blob], name);
    if (shares && navigator.canShare?.({ files: [file] })) {
      try {
        await navigator.share({ files: [file] });
        giveBack();
        return true;
      } catch (error) {
        if (error.name === 'AbortError') {
          giveBack();
          return false;
        }
        // Not allowed for this kind of file: a download works for all.
      }
    }
    download(file);
    return true;
  }

  async shareText({ title, text, url }) {
    const shared = Object.fromEntries(Object.entries({ title, text, url }).filter(([, said]) => said));
    if (!navigator.canShare?.(shared)) throw new DOMException('This browser has no share sheet', 'NotSupportedError');
    try { await navigator.share(shared); } catch (error) {
      if (error.name !== 'AbortError') throw error;
      return false;
    }
    return true;
  }

  async move({ paths, id, startIn }) {
    const lent = paths.map((path) => this._files.lend(path));
    const files = lent.map(({ blob }, index) => new File([blob], paths[index].slice(paths[index].lastIndexOf('/') + 1)));
    const giveBack = () => lent.forEach((one) => one.giveBack());
    const isOne = files.length === 1;
    const choose = isOne ? globalThis.showSaveFilePicker : globalThis.showDirectoryPicker;
    if (!choose) {
      files.forEach(download);
      return true;
    }
    let place;
    try {
      place = await choose.call(globalThis, { ...(isOne ? { suggestedName: files[0].name } : { mode: 'readwrite' }), ...pickerPlace({ id, startIn }) });
    } catch (error) {
      if (['SecurityError', 'NotAllowedError'].includes(error.name)) {
        files.forEach(download);
        return true;
      }
      giveBack();
      if (error.name === 'AbortError') return false;
      throw error;
    }
    try {
      for (const file of files) {
        const written = await (isOne ? place : await freePlace(place, file.name)).createWritable();
        await written.write(file);
        await written.close();
      }
      return true;
    } finally { giveBack(); }
  }
}

/** Nobody says when the browser has read it, which may wait for the user. So what a download is made of is not given back while the page is there. */
function download(file) {
  const link = document.createElement('a');
  link.href = URL.createObjectURL(file);
  link.download = file.name;
  link.click();
  // The browser reads it after this turn.
  setTimeout(() => URL.revokeObjectURL(link.href), 60000);
}

/** A new file in a folder of the user's, called by a name that nothing there has. */
async function freePlace(folder, name) {
  const dot = name.lastIndexOf('.');
  const [stem, ending] = dot > 0 ? [name.slice(0, dot), name.slice(dot)] : [name, ''];
  for (let copy = 1; ; copy += 1) {
    const free = copy === 1 ? name : `${stem} ${copy}${ending}`;
    try {
      await folder.getFileHandle(free);
    } catch (error) {
      if (error.name === 'NotFoundError') return folder.getFileHandle(free, { create: true });
      // A folder of that name.
      if (error.name !== 'TypeMismatchError') throw error;
    }
  }
}
