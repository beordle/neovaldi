// Shows a file of the app's in the browser's own viewer, over what the app draws, as a service of the page (page_services.mjs).
//
//   known() -> { showsPDF }                          at once: whether the browser has a viewer for them in a page
//   show({ path, type, title, place }, call)         for as long as the call goes on; `type` is application/pdf or text/html, and `place` is
//                                                    [x, y, width, height] in the window. What is written in a file is shown and never run: it is
//                                                    from anyone, and not the app
//   move({ document, place })                        `document` is the number of the call

export class Documents {
  constructor(files) {
    this._files = files;
    this._shown = new Map();
  }

  known() { return { showsPDF: navigator.pdfViewerEnabled === true }; }

  show({ path, type, title, place }, call) {
    if (type !== 'text/html' && type !== 'application/pdf') throw new DOMException(`There is no viewer for ${type}`, 'NotSupportedError');
    const url = URL.createObjectURL(new Blob([this._files.read(path)], { type }));
    const frame = document.createElement('iframe');
    // The browser's viewer of PDF files does not open in a frame that may run nothing, and runs nothing of theirs outside of itself.
    if (type === 'text/html') frame.sandbox = '';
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
