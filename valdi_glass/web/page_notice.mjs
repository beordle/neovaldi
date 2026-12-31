// What the page itself has to say to the user, over the app: one line with what can be done about it. It is of the page, not of the
// engine, for it may be that the engine shows nothing any more.
//
//   const notice = new Notice();
//   notice.show({ zh, en }, [{ zh, en, run }]);   in the user's language, in place of what it said before. Each button takes it away
//   notice.hide()
//   Notice.has(element)      whether it is one of a notice
//   Notice.first(isBack)     what the Tab key comes to where the app ends, or with `isBack` where it begins: undefined without a notice. The app's own
//                            keys go round and round in it (page_keyboard.mjs), and the browser's would never leave it

const LOOK = `
  position: fixed; z-index: 1; left: 50%; bottom: calc(24px + env(safe-area-inset-bottom)); transform: translateX(-50%);
  display: flex; flex-wrap: wrap; align-items: center; justify-content: center; gap: 6px 14px; width: max-content; max-width: min(calc(100% - 32px), 560px);
  padding: 10px 16px; border-radius: 22px; background: rgba(28, 28, 32, 0.94); box-shadow: 0 6px 24px rgba(0, 0, 0, 0.28);
  color: #f5f5f7; font: 400 14px/1.4 -apple-system, BlinkMacSystemFont, "PingFang SC", system-ui, sans-serif; touch-action: manipulation;`;
const BUTTON_LOOK = 'padding: 6px 4px; min-height: 32px; border: 0; background: none; color: #64b5ff; font: inherit; font-weight: 600; cursor: pointer;';

const isChinese = () => (navigator.languages?.[0] ?? navigator.language ?? '').startsWith('zh');
const inTheirs = ({ zh, en }) => (isChinese() ? zh : en);

export class Notice {
  show(text, buttons) {
    this.hide();
    const box = document.createElement('div');
    box.style.cssText = LOOK;
    box.setAttribute('data-page-notice', '');
    box.lang = isChinese() ? 'zh' : 'en';
    // Read out when it comes, but it interrupts nobody.
    box.setAttribute('role', 'status');
    const line = document.createElement('span');
    line.textContent = inTheirs(text);
    box.append(line, ...buttons.map(({ run, ...name }) => {
      const button = document.createElement('button');
      button.type = 'button';
      button.style.cssText = BUTTON_LOOK;
      button.textContent = inTheirs(name);
      button.addEventListener('click', () => {
        this.hide();
        run?.();
      });
      return button;
    }));
    // Its keys and touches are not the app's, but for the one that goes on to the app from its last button, or back from its first.
    const leaves = (ev) => ev.key === 'Tab' && ev.target === [...box.querySelectorAll('button')].at(ev.shiftKey ? 0 : -1);
    for (const event of ['pointerdown', 'pointermove', 'pointerup', 'keydown', 'keyup', 'wheel']) box.addEventListener(event, (ev) => { if (!leaves(ev)) ev.stopPropagation(); });
    document.body.append(box);
    this._box = box;
  }
  hide() {
    this._box?.remove();
    this._box = undefined;
  }
  static has(element) { return element instanceof Element && element.closest('[data-page-notice]') !== null; }
  static first(isBack) { return [...document.querySelectorAll('[data-page-notice] button')].at(isBack ? -1 : 0); }
}
