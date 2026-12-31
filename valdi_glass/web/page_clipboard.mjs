// The system's clipboard, as a service of the page (page_services.mjs).
//
//   write({ text }, call)         `call.content` is a picture as a PNG file, or empty. Fails where the browser does not let the page, as without a touch before
//   read({ types }, call)         tells { item, type } with the content for each that is there. A browser asks the user first, or shows them a button of its own
//                                 where they touched; fails if they say no
//   changes({}, call)             tells the text that the user pastes into the page, and null when something else may have been copied, here or elsewhere

const TEXT = 'text/plain';

export class Clipboard {
  async write({ text }, call) {
    if (!navigator.clipboard) throw new DOMException('This page may not use the clipboard: it must be served by https', 'NotSupportedError');
    if (!call.content?.length) return navigator.clipboard.writeText(text);
    const parts = { 'image/png': new Blob([call.content], { type: 'image/png' }) };
    if (text) parts[TEXT] = new Blob([text], { type: TEXT });
    return navigator.clipboard.write([new ClipboardItem(parts)]);
  }

  async read({ types }, call) {
    if (!navigator.clipboard) throw new DOMException('This page may not use the clipboard: it must be served by https', 'NotSupportedError');
    if (!navigator.clipboard.read) {
      if (types.includes(TEXT)) call.tell({ item: 0, type: TEXT }, { content: new TextEncoder().encode(await navigator.clipboard.readText()) });
      return;
    }
    const items = await navigator.clipboard.read();
    for (const [item, content] of items.entries()) {
      for (const type of content.types.filter((one) => types.includes(one))) {
        call.tell({ item, type }, { content: new Uint8Array(await (await content.getType(type)).arrayBuffer()) });
      }
    }
  }

  changes(values, call) {
    return new Promise((ended) => {
      const { signal } = call;
      const left = () => call.tell(null);
      for (const name of ['copy', 'cut']) document.addEventListener(name, left, { signal });
      window.addEventListener('blur', left, { signal });
      document.addEventListener('paste', (event) => {
        const text = event.clipboardData?.getData(TEXT);
        if (text) call.tell(text);
      }, { signal, capture: true });
      signal.addEventListener('abort', ended);
    });
  }
}
