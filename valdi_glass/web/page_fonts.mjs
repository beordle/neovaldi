// The files of the page's own fonts, for an app that asks what their glyphs look like (the service "fonts" of page_services.mjs).
//
//   fonts.file { name }    its bytes, at once: "Inter" is what English is written in, "RobotoMono" what code is

import { Reply } from './page_services.mjs';

const FILES = { Inter: './fonts/Inter.ttf', RobotoMono: './fonts/RobotoMono.ttf' };

export class Fonts {
  file({ name }) {
    const place = Object.hasOwn(FILES, name) ? FILES[name] : undefined;
    if (!place) throw new DOMException(`The page has no font ${name}`, 'NotFoundError');
    // The app waits for it in the middle of its work, and has it from the browser's cache where the engine writes with it. An app that never asks
    // loads nothing.
    const request = new XMLHttpRequest();
    request.open('GET', new URL(place, import.meta.url).href, false);
    // A request that is waited for may only give text: this way each letter of it is a byte.
    request.overrideMimeType('text/plain; charset=x-user-defined');
    request.send();
    if (request.status !== 200) throw new DOMException(`The font ${name} did not come`, 'NetworkError');
    return new Reply(undefined, { content: Uint8Array.from(request.responseText, (letter) => letter.charCodeAt(0) & 0xFF) });
  }
}
