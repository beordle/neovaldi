// What the user is told of the app's files (page_kept_files.mjs): by the page, or by the app itself where that says it better.
//
//   const notices = new FileNotices({ takeOver })   what the button is for with which this page takes the files from another
//   notices.tell(what)        'elsewhere', 'full', 'left', 'unopened' or 'failed', and undefined once that is over
//   notices.leaveTo(own)      once the app has started: `own` has a function for each of these that the app says itself. It is called with true when it is so,
//                             also when it already was, and with false once that is over. The page says nothing of it then

import { Notice } from './page_notice.mjs';

const NOTICES = {
  elsewhere: { zh: '这个 App 已在另一个页面中打开，在这里所做的更改不会保存。', en: 'This app is open in another page. Changes made here are not saved.' },
  full: { zh: '储存空间不足，最近的更改还没有保存。', en: 'Storage is full. The latest changes are not saved yet.' },
  left: { zh: '另一个页面已经关闭。重新加载这个页面后，在这里所做的更改才会保存。', en: 'The other page was closed. What you change here is saved once this page is reloaded.' },
  unopened: { zh: '无法打开这个 App 的文件，在这里所做的更改不会保存。', en: 'The files of this app cannot be opened. Changes made here are not saved.' },
  failed: { zh: '最近的更改没能保存。', en: 'The latest changes could not be saved.' },
};
const RELOAD = { zh: '重新加载', en: 'Reload', run: () => location.reload() };

export class FileNotices {
  #own = {};
  #what;
  constructor({ takeOver, notice = new Notice() }) {
    this.notice = notice;
    this.buttons = { elsewhere: [{ zh: '改在这里使用', en: 'Use Here', run: takeOver }], left: [RELOAD], unopened: [RELOAD] };
  }
  tell(what) {
    const before = this.#what;
    this.#what = what;
    if (before !== what) this.#own[before]?.(false);
    if (what && !this.#own[what]) this.notice.show(NOTICES[what], [...this.buttons[what] ?? [], { zh: '好', en: 'OK' }]);
    else this.notice.hide();
    this.#own[what]?.(true);
  }
  leaveTo(own) {
    this.#own = own;
    if (own[this.#what]) this.tell(this.#what);
  }
}
