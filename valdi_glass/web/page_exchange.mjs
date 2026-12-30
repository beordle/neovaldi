// Files between the user and the files of an app (page_files.mjs), as a service of the page (page_services.mjs).
//
//   choose({ accept, multiple }) -> paths    the user chooses files, which become the app's to read; none if they change their mind
//   handOver({ path, shares })               gives the user a file of the app's
//   takeIn(files) -> paths                   the same as `choose` for files that came another way

import { chooseFiles } from './page_chooser.mjs';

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
    const file = new File([this._files.read(path)], name);
    if (shares && navigator.canShare?.({ files: [file] })) {
      try {
        await navigator.share({ files: [file] });
        return;
      } catch (error) {
        if (error.name === 'AbortError') return;
        // Not allowed for this kind of file: a download works for all.
      }
    }
    const link = document.createElement('a');
    link.href = URL.createObjectURL(file);
    link.download = name;
    link.click();
    // The browser reads it after this turn.
    setTimeout(() => URL.revokeObjectURL(link.href), 60000);
  }
}
