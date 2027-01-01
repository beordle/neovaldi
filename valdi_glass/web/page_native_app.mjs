// An app that builds the engine's element tree itself instead of being a TSX component: a Wasm
// module of its own, such as a SwiftUI app (valdi_swiftui). The two modules have a memory each;
// what goes between them is copied here.
//
//   loadNativeApp({ mod, rhi }, url, options) -> Promise<app>    `mod` is the engine, not yet initialised, and `rhi`
//                          the compositor. The options are what the page's meta elements say, each empty or left out for none:
//                          `files` is the address of a list of what the app is delivered with.
//                          `extension` is a module of the app's own for what its program imports beyond the engine and
//                          the system, empty for none. Its default export gets { files, text, give, exports, notices }: the app's
//                          files, a text at an address of the program, `give(text, use)` to lend it one, what it
//                          exports, and an object for what the app says itself of its files where the page would
//                          (`leaveTo` of page_file_notices.mjs), such as { full: (isSo) => ... }; and returns
//                          { module: { name: function } }.
//                          `id` is what the app's files are kept under among those of other apps of this origin (page_kept_files.mjs);
//                          if empty, that is the folder that the page is in.
//                          `languages` names what the app writes in whoever reads it, with spaces between (page_languages.mjs).
//                          `map` is where its maps come from (page_map.mjs), empty for the usual place.
//   app.start(viewport)    initialises the engine for the app and shows it; throws when it cannot
//   app.beforeFrame(viewport)  tells the app of a new size and has it bring its elements up to date

import { Cameras } from './page_camera.mjs';
import { CaptureAccess } from './page_capture_access.mjs';
import { Clipboard } from './page_clipboard.mjs';
import { Connection, Device, Site } from './page_device.mjs';
import { Documents } from './page_documents.mjs';
import { Edges } from './page_edges.mjs';
import { FileExchange } from './page_exchange.mjs';
import { FileNotices } from './page_file_notices.mjs';
import { MemoryFiles } from './page_files.mjs';
import { Fonts } from './page_fonts.mjs';
import { Identity } from './page_identity.mjs';
import { keepFiles } from './page_kept_files.mjs';
import { addLanguagePacks, fetchLanguagePacks } from './page_languages.mjs';
import { Locations } from './page_location.mjs';
import { Maps } from './page_map.mjs';
import { MeshRenderer } from './page_mesh_renderer.mjs';
import { Motion, MotionAccess } from './page_motion.mjs';
import { hasCommandKey, KeyReader, KEY_UP } from './page_native_keys.mjs';
import { Notifications } from './page_notifications.mjs';
import { Photos } from './page_photos.mjs';
import { Pictures, PictureWork } from './page_pictures.mjs';
import { Players } from './page_player.mjs';
import { Recorders } from './page_recorder.mjs';
import { SceneValues, SCENE_VALUES } from './page_scene_values.mjs';
import { Services } from './page_services.mjs';
import { Sound } from './page_sound.mjs';
import { Speech } from './page_speech.mjs';
import { readersTimeZone, timeZoneFile, timeZoneNames } from './page_time_zones.mjs';
import { Videos } from './page_video.mjs';
import { covered } from './page_viewport.mjs';
import { Words } from './page_words.mjs';

const utf8 = new TextEncoder();

/** What is done to an element by its name; the numbers are those of `AccessibilityRequest`. */
const REQUESTS = { activate: 0, escape: 1, increment: 2, decrement: 3, named: 4, zoom: 5, scroll: 6 };

// Where the app lies in its files: what it is delivered with is beside its program.
const PROGRAM = '/app/app';
const HOME = '/home', LIBRARY = `${HOME}/Library`;
/** The folders of an app as Apple documents them: by these names Foundation finds them where they are not its own system's. */
const CACHES = `${LIBRARY}/Caches`, PREFERENCES = `${LIBRARY}/Preferences`;
const ENVIRONMENT = { HOME, TMPDIR: '/tmp', TZ: readersTimeZone(), XDG_CACHE_HOME: CACHES, XDG_CONFIG_HOME: PREFERENCES, XDG_DATA_HOME: `${LIBRARY}/Application Support`,
  // Foundation finds defaults by a name, from where all of them are.
  SCENE_STORAGE: `${PREFERENCES.replace(/[^/]+/g, '..').slice(1)}${SCENE_VALUES}` };

/** What a Swift module asks of its system: a clock, random numbers, somewhere to write, and files. */
function wasiImports(memory, files, options, environment) {
  const NOT_SUPPORTED = 52;
  const view = () => new DataView(memory().buffer);
  const lines = { 1: '', 2: '' };
  const onFiles = files.wasi(memory);
  // A list of strings as C has them: the module asks for their number and size, makes room, and has them written.
  function stringList(name, strings) {
    const contents = strings.map((string) => utf8.encode(`${string}\0`));
    return {
      [`${name}_sizes_get`](count, size) {
        view().setUint32(count, contents.length, true);
        view().setUint32(size, contents.reduce((sum, content) => sum + content.length, 0), true);
        return 0;
      },
      [`${name}_get`](places, at) {
        for (const content of contents) {
          view().setUint32(places, at, true);
          new Uint8Array(memory().buffer, at, content.length).set(content);
          places += 4;
          at += content.length;
        }
        return 0;
      },
    };
  }
  const functions = {
    ...onFiles,
    ...stringList('args', [PROGRAM, ...options]),
    ...stringList('environ', Object.entries(environment).map(([name, value]) => `${name}=${value}`)),
    clock_res_get(clock, out) { view().setBigUint64(out, 1000n, true); return 0; },
    clock_time_get(clock, precision, out) {
      const ms = clock === 0 ? performance.timeOrigin + performance.now() : performance.now();
      view().setBigUint64(out, BigInt(Math.round(ms * 1e6)), true);
      return 0;
    },
    random_get(at, size) {
      // At most 65536 bytes a call.
      for (let done = 0; done < size; done += 65536) {
        crypto.getRandomValues(new Uint8Array(memory().buffer, at + done, Math.min(65536, size - done)));
      }
      return 0;
    },
    // Its output is a terminal, which can be written to and not sought in: the C library gives away each line at once then, and not only a full buffer.
    fd_fdstat_get(descriptor, out) {
      if (!(descriptor in lines)) return onFiles.fd_fdstat_get(descriptor, out);
      const CHARACTER_DEVICE = 2, MAY_WRITE = 1n << 6n;
      new Uint8Array(memory().buffer, out, 24).fill(0);
      view().setUint8(out, CHARACTER_DEVICE);
      view().setBigUint64(out + 8, MAY_WRITE, true);
      return 0;
    },
    fd_write(descriptor, vectors, count, written) {
      if (!(descriptor in lines)) return onFiles.fd_write(descriptor, vectors, count, written);
      let size = 0;
      for (let i = 0; i < count; i++) {
        const at = view().getUint32(vectors + i * 8, true);
        const length = view().getUint32(vectors + i * 8 + 4, true);
        lines[descriptor] += new TextDecoder().decode(new Uint8Array(memory().buffer, at, length));
        size += length;
      }
      const whole = lines[descriptor].split('\n');
      lines[descriptor] = whole.pop();
      whole.forEach((line) => (descriptor === 2 ? console.error(line) : console.log(line)));
      view().setUint32(written, size, true);
      return 0;
    },
    sched_yield: () => 0,
    proc_exit(code) { throw new Error(`The app exited with ${code}`); },
  };
  return new Proxy(functions, { get: (known, name) => known[name] ?? (() => NOT_SUPPORTED) });
}

/** The app's HTTP requests and WebSockets, which the browser does. The events have the numbers of `CWebSystem.h`. */
export function transfers(app) {
  const HEAD = 0, DATA = 1, TEXT = 2, END = 3, FAILED = 4;
  const open = new Map();
  const text = (at, size) => new TextDecoder().decode(new Uint8Array(app().memory.buffer, at, size));
  const copy = (at, size) => new Uint8Array(app().memory.buffer, at, size).slice();
  function tell(number, event, code, content) {
    if (!open.has(number)) return;
    if (event === END || event === FAILED) open.delete(number);
    const data = typeof content === 'string' ? utf8.encode(content) : content;
    const at = app().web_transfer_allocate(data.length);
    new Uint8Array(app().memory.buffer, at, data.length).set(data);
    app().web_transfer_event(number, event, code, at, data.length);
  }
  async function transfer(number, url, options) {
    try {
      const response = await fetch(url, options);
      if (response.type === 'opaqueredirect') return tell(number, FAILED, 1, 'The answer is a redirect');
      const fields = [...response.headers].map(([name, value]) => `\n${name}: ${value}`).join('');
      tell(number, HEAD, response.status, response.url + fields);
      for (const reader = response.body?.getReader(); reader;) {
        const { done, value } = await reader.read();
        if (done) break;
        tell(number, DATA, 0, value);
      }
      return tell(number, END, 0, '');
    } catch (error) {
      return tell(number, FAILED, 0, String(error.message));
    }
  }
  // The browser sets these itself and refuses them from a page.
  const withoutThese = /^(accept-encoding|connection|content-length|host|origin|user-agent)$/i;
  return {
    fetch(number, url, urlSize, methodAt, fields, fieldsSize, body, bodySize, followsRedirects) {
      const all = new Uint8Array(app().memory.buffer);
      const method = text(methodAt, all.indexOf(0, methodAt) - methodAt);
      const headers = text(fields, fieldsSize).split('\n').filter(Boolean)
        .map((line) => [line.slice(0, line.indexOf(':')), line.slice(line.indexOf(':') + 1).trim()])
        .filter(([name]) => !withoutThese.test(name));
      const stop = new AbortController();
      open.set(number, () => stop.abort());
      transfer(number, text(url, urlSize), {
        method, headers, signal: stop.signal, redirect: followsRedirects ? 'follow' : 'manual',
        body: method === 'GET' || method === 'HEAD' ? undefined : copy(body, bodySize),
      });
    },
    open_socket(number, url, urlSize, protocols, protocolsSize) {
      const names = text(protocols, protocolsSize).split(',').map((name) => name.trim()).filter(Boolean);
      let socket;
      try { socket = new WebSocket(text(url, urlSize), names); } catch (error) {
        open.set(number, () => {});
        tell(number, FAILED, 0, String(error.message));
        return;
      }
      socket.binaryType = 'arraybuffer';
      open.set(number, socket);
      socket.onopen = () => tell(number, HEAD, 0, socket.protocol);
      socket.onmessage = ({ data }) => (typeof data === 'string' ? tell(number, TEXT, 0, data) : tell(number, DATA, 0, new Uint8Array(data)));
      socket.onclose = ({ code, reason }) => tell(number, END, code, reason);
    },
    send(number, at, size, isText) {
      open.get(number)?.send(isText ? text(at, size) : copy(at, size));
    },
    close(number, code, reason, reasonSize) {
      const transfer = open.get(number);
      open.delete(number);
      if (typeof transfer === 'function') transfer();
      // A page may only give these codes.
      else transfer?.close(code === 1000 || (code >= 3000 && code < 5000) ? code : 1000, text(reason, reasonSize));
    },
  };
}

/** The reader's languages as the browser has them, where an app's Foundation looks for the user's preferences. */
function writePreferences(files) {
  const languages = navigator.languages?.length ? navigator.languages : [navigator.language];
  const path = `${PREFERENCES}/.GlobalPreferences.plist`;
  const content = utf8.encode(`<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>AppleLanguages</key><array>${languages.map((language) => `<string>${language}</string>`).join('')}</array>
<key>AppleLocale</key><string>${languages[0].replaceAll('-', '_')}</string>
</dict></plist>
`);
  // As it mostly is, also in the files that are kept.
  try { if (files.read(path).join() === content.join()) return; } catch { /* There is none. */ }
  // They are the page's to say, also in one that only reads the app's files.
  files.place(path, content);
}

/** What earlier pages of the app have left of its files, as they are before it starts. */
async function restore(files, id) {
  const notices = new FileNotices({ takeOver: () => kept.takeOver() });
  const kept = await keepFiles(files, { home: HOME, id, caches: CACHES, notify: (what) => notices.tell(what) });
  // They are there before the app starts, as on a device.
  for (const folder of [`${HOME}/Documents`, PREFERENCES]) files.makeDirectory(folder);
  return notices;
}

/** What the app is delivered with: `list` is the address of a JSON list of files, each by its path beside the list. */
async function deliver(list, files) {
  const load = async (url) => {
    const response = await fetch(url);
    if (!response.ok) throw new Error(`App file fetch failed: ${url} (${response.status})`);
    return response;
  };
  const place = new URL(list, document.baseURI);
  await Promise.all((await (await load(place)).json()).map(async (path) => {
    files.write(`${PROGRAM.slice(0, PROGRAM.lastIndexOf('/'))}/${path}`, new Uint8Array(await (await load(new URL(path, place))).arrayBuffer()));
  }));
}

async function compile(url) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`App fetch failed: ${url} (${response.status})`);
  return WebAssembly.compileStreaming(response);
}

/** The module, and what the reader needs of Foundation's own data, of which it has nothing. One that was linked with all of it asks for none. */
async function program(url, languages) {
  const module = await compile(url);
  const needsLanguages = WebAssembly.Module.exports(module).some(({ name }) => name === 'language_data_add');
  return { module, packs: needsLanguages ? await fetchLanguagePacks(new URL('./languages/', new URL(url, document.baseURI)), languages.split(' ').filter(Boolean)) : [] };
}

/** What an app has in its user defaults comes into their files this many milliseconds after it did something. */
const SETTLES_AFTER = 500;

export async function loadNativeApp({ mod, rhi }, url, { files: list = '', extension = '', id = '', languages = '', map = '' } = {}) {
  let app;
  const files = new MemoryFiles();
  files.write(PROGRAM, new Uint8Array(0));
  for (const name of timeZoneNames()) files.provide(`/usr/share/zoneinfo/${name}`, () => timeZoneFile(name));
  const name = id || new URL('.', document.baseURI).pathname;
  const scene = new SceneValues(files, name);
  const coming = Promise.all([program(url, languages), list && deliver(list, files), restore(files, name)]);
  // A test starts the app with options and with files of its own.
  const { options = [], contents = {} } = window.__neovaldiHooks?.appLaunch ?? {};
  const bytes = (at, size) => new Uint8Array(app.memory.buffer, at, size);
  const text = (at, size) => new TextDecoder().decode(bytes(at, size));
  // Copies bytes into the engine for the time of a call.
  function lend(content, use) {
    const at = mod._malloc(Math.max(content.length, 1));
    mod.HEAPU8.set(content, at);
    try { return use(at, content.length); } finally { mod._free(at); }
  }
  const meshes = new MeshRenderer({ rhi, mod, redraw: () => app.swiftui_redraw() });
  const pictures = new Pictures();
  const exchange = new FileExchange(files);
  const access = new CaptureAccess();
  const sound = new Sound();
  const motions = new MotionAccess(sound);
  // What the app's modules of the system ask for, each by its name; the page has one file for each.
  const services = new Services((call, kind, values, content, picture) => {
    const said = values === undefined || values === null ? '' : JSON.stringify(values);
    give(said, (at, size) => give(content ?? '', (from, length) => app.swiftui_service_answer(call, kind, at, size, from, length, picture, ...pictures.size(picture))));
  }, pictures, {
    camera: new Cameras(pictures, access), clipboard: new Clipboard(), connection: new Connection(), device: new Device(), document: new Documents(files), edges: new Edges(), files: exchange, fonts: new Fonts(), identity: new Identity(name), keyboard: covered,
    location: new Locations(motions), map: new Maps(pictures, map), motion: new Motion(motions), notifications: new Notifications(files, sound), photos: new Photos(files, pictures), pictures: new PictureWork(pictures),
    player: new Players(files, pictures, sound), recorder: new Recorders(files, access), site: new Site(), sound, speech: new Speech(sound), video: new Videos(pictures), words: new Words(),
  });
  // A picture as the app hands it over; the numbers are those of `CNeoValdi.h`.
  function picture(kind, at, size) {
    if (kind === 2) return pictures.get(size >>> 0);
    if (kind === 3) return files.read(text(at, size)) ?? new Uint8Array();
    return kind === 1 ? bytes(at, size).slice() : JSON.parse(text(at, size));
  }
  let updateAsked = true;
  // What the app says of its elements that the engine's accessibility tree has no words for: `SpokenDetails.json`.
  const details = new Map();
  let detailsRevision = 0;
  // Where the focus is, as the app was told, and what was noticed of how it is used.
  let focused = 0;
  let isAssisted = false;
  let lastKeyTime = -Infinity;
  const keys = new KeyReader(hasCommandKey);
  const measured = mod._malloc(12);
  const engine = {
    submit(at, size) {
      if (!lend(bytes(at, size), (edits, length) => mod._neovaldi_native_submit(edits, length))) {
        throw new Error('The engine refused the app\'s edits');
      }
    },
    measure_text(text, textSize, font, fontSize, maxWidth, maxLines, spacing, out) {
      lend(bytes(text, textSize), (t, tSize) => lend(bytes(font, fontSize), (f, fSize) =>
        mod._neovaldi_native_measure_text(t, tSize, f, fSize, maxWidth, maxLines, spacing, measured)));
      new Float32Array(app.memory.buffer, out, 3).set(mod.HEAPF32.subarray(measured >> 2, (measured >> 2) + 3));
    },
    request_update() {
      updateAsked = true;
      mod.requestFrame?.();
    },
    open_url(at, size) {
      // `noopener`: what is opened has no hold on the app.
      window.open(text(at, size), '_blank', 'noopener');
    },
    describe_field: (at, size) => mod.textInput?.describe(text(at, size)),
    // Later: the engine is in the middle of what the app does this in.
    end_editing: () => queueMicrotask(() => mod.textInput?.leave()),
    // Not every browser has it, and not every device can.
    vibrate: (at, count) => navigator.vibrate?.([...new Int32Array(app.memory.buffer, at, count)]),
    call_service: (call, name, nameSize, values, valuesSize, content, contentSize) =>
      services.call(call, text(name, nameSize), JSON.parse(text(values, valuesSize)), bytes(content, contentSize).slice()),
    cancel_service: (call) => services.cancel(call),
    describe(element, at, size) {
      if (size === 0) {
        details.delete(element);
      } else {
        const said = JSON.parse(text(at, size));
        if (!hasCommandKey && !said.shortcut?.includes('Control')) said.shortcut = said.shortcut?.replace('Meta', 'Control');
        details.set(element, said);
      }
      detailsRevision += 1;
    },
    draws_meshes: () => (meshes.isAvailable ? 1 : 0),
    set_program: (id, at, size) => meshes.setProgram(id, text(at, size)),
    set_mesh: (id, corners, cornersSize, indices, indicesSize) => meshes.setMesh(id, bytes(corners, cornersSize), bytes(indices, indicesSize)),
    set_picture: (id, kind, at, size) => meshes.setPicture(id, picture(kind, at, size)),
    show_picture: (id, kind, at, size, width, height, smoothing) => meshes.show(id, picture(kind, at, size), width > 0 ? { width, height, smoothing } : null),
    drop: (id) => meshes.drop(id),
    draw_meshes(id, width, height, background, draws, count, uniforms, uniformsSize) {
      const pixels = (points) => Math.max(1, Math.round(points * density));
      meshes.draw(id, pixels(width), pixels(height), new Float32Array(app.memory.buffer, background, 4),
        new Int32Array(app.memory.buffer, draws, count * 6), bytes(uniforms, uniformsSize));
    },
  };

  // The app's tasks run in turns of the page's event loop. A timer comes some milliseconds late, a message at once.
  const turns = new MessageChannel();
  let turn = 0;
  let turnTimer;
  const runTasks = () => {
    app.web_tasks_run();
    settleSoon();
  };
  // Foundation writes user defaults when it is told to, which Apple's does by itself soon after a change. It has no word for that there was one.
  let settling;
  const settle = () => {
    clearTimeout(settling);
    settling = undefined;
    app.swiftui_settle();
    scene.keep();
  };
  const settleSoon = () => { settling ??= setTimeout(settle, SETTLES_AFTER); };
  turns.port1.onmessage = ({ data }) => { if (data === turn) runTasks(); };
  const system = {
    ...transfers(() => app),
    wake(milliseconds) {
      const number = ++turn;
      clearTimeout(turnTimer);
      if (milliseconds < 1) turns.port2.postMessage(number);
      else turnTimer = setTimeout(() => { if (number === turn) runTasks(); }, Math.min(milliseconds, 0x7fffffff));
    },
  };

  const wasi = wasiImports(() => app.memory, files, options, ENVIRONMENT);
  // The browser takes a moment to say what it knows. It has that while the app comes, which mostly takes longer.
  const [[{ module, packs }, , fileNotices]] = await Promise.all([coming, services.prepare()]);
  writePreferences(files);
  for (const [path, content] of Object.entries(contents)) files.place(path, Uint8Array.from(atob(content), (letter) => letter.charCodeAt(0)));
  const imports = { neovaldi: engine, web_system: system, wasi_snapshot_preview1: {} };
  for (const { module: from, name } of WebAssembly.Module.imports(module)) {
    if (from === 'wasi_snapshot_preview1') imports[from][name] = wasi[name];
  }
  const ownNotices = {};
  if (extension) {
    const { default: own } = await import(new URL(extension, document.baseURI).href);
    Object.assign(imports, own({ files, text, give, exports: () => app, notices: ownNotices }));
  }
  app = (await WebAssembly.instantiate(module, imports)).exports;
  app._initialize?.();
  addLanguagePacks(app, packs);
  app.web_tasks_install?.();

  function give(lent, use) {
    const content = typeof lent === 'string' ? utf8.encode(lent) : lent;
    const at = app.swiftui_alloc(content.length);
    bytes(at, content.length).set(content);
    try { return use(at, content.length); } finally {
      app.swiftui_free(at);
      settleSoon();
    }
  }
  const perform = (element, request, index = 0) => app.swiftui_perform(element, request, index) !== 0;
  mod.nativeApp = {
    event(element, name, args) {
      give(name, (n, nSize) => give(args, (a, aSize) => app.swiftui_event(element, n, nSize, a, aSize)));
    },
    detailsRevision: () => detailsRevision,
    details: (element) => details.get(element),
    /** Presses an element, or does the action of this number to it, by its name. Whether the app knew how. */
    activate: (element) => perform(element, REQUESTS.activate),
    act: (element, index) => perform(element, REQUESTS.named, index),
    /** Where a pointer is that touches nothing. The engine then says what it came over. */
    hover: (x, y) => app.swiftui_hover(x, y),
    /** A wheel turned there. Whether the app has something under the pointer that wants it, other than a scroll view. */
    wheel: (x, y, dx, dy) => app.swiftui_wheel(x, y, dx, dy) !== 0,
    /** The focus came to an element, or to none, which is 0. */
    focus(element) {
      if (element === focused) return;
      focused = element;
      app.swiftui_focus(element);
    },
    /** The element that the app was last told has the focus; 0 for none. */
    focusedElement: () => focused,
    /** Asks the app about a key event before anything else hears it. Whether it was for the app. */
    key(ev) {
      if (ev.type === 'keydown') lastKeyTime = ev.timeStamp;
      const { key, typed, modifiers, phase } = keys.read(ev);
      const taken = give(key, (name, nameSize) => give(typed, (at, size) => app.swiftui_key(name, nameSize, at, size, modifiers, phase))) !== 0;
      if (taken) return true;
      // The arrows step a value that has the focus.
      const step = { ArrowUp: REQUESTS.increment, ArrowRight: REQUESTS.increment, ArrowDown: REQUESTS.decrement, ArrowLeft: REQUESTS.decrement }[ev.key];
      const isPlain = !ev.shiftKey && !ev.ctrlKey && !ev.altKey && !ev.metaKey;
      const said = details.get(focused);
      if (phase === KEY_UP || said === undefined) return false;
      if (isPlain && step !== undefined && said.adjusts === true) return perform(focused, step);
      // Plus and minus make it larger and smaller, on some keyboards with Shift, and the keys for pages scroll it: to its top, or its bottom.
      const isAlone = !ev.ctrlKey && !ev.altKey && !ev.metaKey;
      const zoom = { '+': 0, '=': 0, '-': 1, _: 1 }[ev.key], edge = { PageUp: 0, PageDown: 2 }[ev.key];
      if (isAlone && zoom !== undefined && said.zooms === true) return perform(focused, REQUESTS.zoom, zoom);
      return isPlain && edge !== undefined && said.scrolls === true && perform(focused, REQUESTS.scroll, edge);
    },
    /** A click came to an element that no pointer reaches: from the keys, or else from what uses the app for the user. */
    noticeClick(ev) {
      if (isAssisted || !ev.isTrusted || ev.timeStamp - lastKeyTime < 1000) return;
      isAssisted = true;
      tellWishes();
    },
  };

  const dark = window.matchMedia('(prefers-color-scheme: dark)');
  // What the user asked the system for, in the order of the bits that the app reads.
  const wishes = [['(prefers-reduced-motion: reduce)'], ['(prefers-reduced-transparency: reduce)'], ['(prefers-contrast: more)'], ['(inverted-colors: inverted)'],
    ['(monochrome)', '(forced-colors: active)']].map((queries) => queries.map((query) => window.matchMedia(query)));
  const wished = () => wishes.reduce((bits, queries, bit) => bits | (queries.some((query) => query.matches) ? 1 << bit : 0),
    (isAssisted ? 1 << wishes.length : 0) | (hasCommandKey ? 0 : 2 << wishes.length));
  const tellWishes = () => app.swiftui_set_preferences(wished());
  let shown = '';
  // Pixels to a point.
  let density = 1;
  /** The window as the app is told of it, or nothing if it is as it was. */
  function changed(viewport) {
    const safe = viewport.readSafeArea();
    const next = [viewport.w, viewport.h, viewport.dpr, safe.top, safe.right, safe.bottom, safe.left, safe.coveredBottom];
    if (`${next}` === shown) return undefined;
    shown = `${next}`;
    density = viewport.dpr;
    return next;
  }
  return {
    start(viewport) {
      if (!mod._neovaldi_init_native(viewport.w, viewport.h, viewport.dpr)) throw new Error('neovaldi_init_native returned 0');
      app.swiftui_prepare();
      app.__main_argc_argv(0, 0);
      if (!app.swiftui_start(...changed(viewport), dark.matches ? 1 : 0, wished())) throw new Error('The app shows nothing');
      fileNotices.leaveTo(ownNotices);
      dark.addEventListener('change', () => app.swiftui_set_dark_mode(dark.matches ? 1 : 0));
      for (const query of wishes.flat()) query.addEventListener('change', tellWishes);
      // The user may copy something else here, and anywhere else.
      document.addEventListener('visibilitychange', () => {
        app.swiftui_set_active(document.hidden ? 0 : 1);
        settle();
      });
      // A file dropped on the page is opened by the app, as one that it is started with.
      document.addEventListener('dragover', (event) => event.preventDefault());
      document.addEventListener('drop', async (event) => {
        event.preventDefault();
        for (const path of await exchange.takeIn([...event.dataTransfer.files])) give(path, (at, size) => app.swiftui_open_file(at, size));
      });
    },
    beforeFrame(viewport) {
      const next = changed(viewport);
      if (next) app.swiftui_resize(...next);
      if (meshes.wasReset()) app.swiftui_renderer_was_reset();
      if (!updateAsked) return;
      updateAsked = false;
      app.swiftui_update();
      settleSoon();
    },
  };
}
