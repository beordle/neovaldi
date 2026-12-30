// Shows a file of the app's in the browser's own viewer, over what the app draws, as a service of the page (page_services.mjs).
//
//   known() -> { showsPDF }                          at once: whether the browser has a viewer for them in a page
//   show({ path, type, title, place }, call)         for as long as the call goes on; `type` is application/pdf or text/html, and `place` is
//                                                    [x, y, width, height] in the window. What is written in a file is shown and never run: it is
//                                                    from anyone, and not the app. Nor does it load anything, which would tell its author that it was
//                                                    opened, and its links open in a tab of their own, where the browser says whose site that is
//   move({ document, place })                        `document` is the number of the call

/** What a page of someone else's may use: what it brings itself. */
const POLICY = "default-src 'none'; img-src data:; media-src data:; font-src data:; style-src 'unsafe-inline' data:";

/** The text of a file, in the letters that it says it is written in, as a browser finds that out. */
function textOf(bytes) {
  const [first, second] = bytes;
  if (first === 0xfe && second === 0xff) return new TextDecoder('utf-16be').decode(bytes);
  if (first === 0xff && second === 0xfe) return new TextDecoder('utf-16le').decode(bytes);
  const [, said] = /<meta[^>]+charset\s*=\s*["']?([\w-]+)/i.exec(new TextDecoder('latin1').decode(bytes.subarray(0, 1024))) ?? [];
  try { if (said) return new TextDecoder(said).decode(bytes); } catch { /* No browser knows it. */ }
  try { return new TextDecoder('utf-8', { fatal: true }).decode(bytes); } catch { return new TextDecoder('windows-1252').decode(bytes); }
}

/** A page that reaches nobody by being looked at. */
function harmless(bytes) {
  // Nothing is loaded or run in a document that is only parsed.
  const page = new DOMParser().parseFromString(textOf(bytes), 'text/html');
  // These go somewhere without being asked, and no policy keeps them from it.
  for (const element of page.querySelectorAll('meta[http-equiv], link, base')) element.remove();
  for (const link of page.querySelectorAll('a, area')) {
    if ((link.getAttribute('href') ?? link.getAttribute('xlink:href') ?? '').startsWith('#')) continue;
    link.setAttribute('target', '_blank');
    link.setAttribute('rel', 'noopener noreferrer');
    link.removeAttribute('ping');
  }
  const policy = page.createElement('meta');
  Object.assign(policy, { httpEquiv: 'Content-Security-Policy', content: POLICY });
  page.head.prepend(policy);
  const { doctype } = page;
  // Without one it would be laid out by other rules, and so it is if it has none.
  const kind = doctype ? `<!DOCTYPE ${doctype.name}${doctype.publicId ? ` PUBLIC "${doctype.publicId}"` : ''}${doctype.systemId ? `${doctype.publicId ? '' : ' SYSTEM'} "${doctype.systemId}"` : ''}>` : '';
  return kind + page.documentElement.outerHTML;
}

export class Documents {
  constructor(files) {
    this._files = files;
    this._shown = new Map();
  }

  known() { return { showsPDF: navigator.pdfViewerEnabled === true }; }

  show({ path, type, title, place }, call) {
    if (type !== 'text/html' && type !== 'application/pdf') throw new DOMException(`There is no viewer for ${type}`, 'NotSupportedError');
    const isPage = type === 'text/html';
    const content = this._files.read(path);
    const url = URL.createObjectURL(isPage ? new Blob([harmless(content)], { type: 'text/html;charset=utf-8' }) : new Blob([content], { type }));
    const frame = document.createElement('iframe');
    // The browser's viewer of PDF files does not open in a frame that may run nothing, and runs nothing of theirs outside of itself.
    if (isPage) frame.sandbox = 'allow-popups allow-popups-to-escape-sandbox';
    Object.assign(frame, { src: url, title });
    Object.assign(frame.style, { position: 'fixed', border: '0', background: 'white', zIndex: '10' });
    this._shown.set(call.number, frame);
    this._put(frame, place);
    document.body.append(frame);
    return new Promise((ended) => {
      call.signal.addEventListener('abort', () => {
        this._shown.delete(call.number);
        frame.remove();
        URL.revokeObjectURL(url);
        ended();
      });
    });
  }

  move({ document: number, place }) {
    const frame = this._shown.get(number);
    if (frame) this._put(frame, place);
  }

  _put(frame, [x, y, width, height]) { Object.assign(frame.style, { left: `${x}px`, top: `${y}px`, width: `${width}px`, height: `${height}px` }); }
}
