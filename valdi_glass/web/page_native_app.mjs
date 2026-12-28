// An app that builds the engine's element tree itself instead of being a TSX component: a Wasm
// module of its own, such as a SwiftUI app (valdi_swiftui). The two modules have a memory each;
// what goes between them is copied here.
//
//   loadNativeApp(mod, url) -> Promise<app>    `mod` is the engine, not yet initialised
//   app.start(viewport)    initialises the engine for the app and shows it; throws when it cannot
//   app.beforeFrame(viewport)  tells the app of a new size and has it bring its elements up to date

import { MemoryFiles } from './page_files.mjs';

const utf8 = new TextEncoder();

// Where the app lies in its files: what it is delivered with is beside its program.
const PROGRAM = '/app/app';
const ENVIRONMENT = { HOME: '/home', TMPDIR: '/tmp' };

/** What a Swift module asks of its system: a clock, random numbers, somewhere to write, and files. */
function wasiImports(memory, files) {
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
    ...stringList('args', [PROGRAM]),
    ...stringList('environ', Object.entries(ENVIRONMENT).map(([name, value]) => `${name}=${value}`)),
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

/** Hands a file to the user: to another app where the system can and `shares` asks for it, else as a download. */
async function handOver(content, name, shares) {
  const file = new File([content], name);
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

export async function loadNativeApp(mod, url) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`App fetch failed: ${url} (${response.status})`);
  const module = await WebAssembly.compileStreaming(response);

  let app;
  const files = new MemoryFiles();
  files.write(PROGRAM, new Uint8Array(0));
  files.makeDirectory(ENVIRONMENT.HOME);
  const bytes = (at, size) => new Uint8Array(app.memory.buffer, at, size);
  const text = (at, size) => new TextDecoder().decode(bytes(at, size));
  // Puts what the user hands in where the app can read it, each in a folder of its own: they may have the same name.
  let handedIn = 0;
  async function takeIn(chosen) {
    const paths = [];
    for (const file of chosen) {
      const path = `/tmp/opened/${++handedIn}/${file.name}`;
      files.write(path, new Uint8Array(await file.arrayBuffer()));
      paths.push(path);
    }
    return paths;
  }
  // Held while the chooser is open: some browsers drop an input that nothing refers to.
  let chooser = null;
  // Copies bytes into the engine for the time of a call.
  function lend(content, use) {
    const at = mod._malloc(Math.max(content.length, 1));
    mod.HEAPU8.set(content, at);
    try { return use(at, content.length); } finally { mod._free(at); }
  }
  let updateAsked = true;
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
    // The browser lets a page do this shortly after a touch, which is when an app asks for it.
    choose_files(request, extensions, extensionsSize, allowsMultiple) {
      const answer = async (chosen) => give(JSON.stringify(await takeIn(chosen)), (at, size) => app.swiftui_files_chosen(request, at, size));
      chooser = document.createElement('input');
      chooser.type = 'file';
      chooser.accept = text(extensions, extensionsSize);
      chooser.multiple = allowsMultiple !== 0;
      chooser.addEventListener('cancel', () => answer([]));
      chooser.addEventListener('change', (event) => answer([...event.target.files]));
      chooser.click();
    },
    hand_over_file(at, size, shares) {
      const path = text(at, size);
      handOver(files.read(path), path.slice(path.lastIndexOf('/') + 1), shares !== 0);
    },
  };

  // The app's tasks run in turns of the page's event loop. A timer comes some milliseconds late, a message at once.
  const turns = new MessageChannel();
  let turn = 0;
  let turnTimer;
  turns.port1.onmessage = ({ data }) => { if (data === turn) app.web_tasks_run(); };
  const system = {
    wake(milliseconds) {
      const number = ++turn;
      clearTimeout(turnTimer);
      if (milliseconds < 1) turns.port2.postMessage(number);
      else turnTimer = setTimeout(() => { if (number === turn) app.web_tasks_run(); }, Math.min(milliseconds, 0x7fffffff));
    },
  };

  const wasi = wasiImports(() => app.memory, files);
  const imports = { neovaldi: engine, web_system: system, wasi_snapshot_preview1: {} };
  for (const { module: from, name } of WebAssembly.Module.imports(module)) {
    if (from === 'wasi_snapshot_preview1') imports[from][name] = wasi[name];
  }
  app = (await WebAssembly.instantiate(module, imports)).exports;
  app._initialize?.();
  app.web_tasks_install?.();

  function give(text, use) {
    const content = utf8.encode(text);
    const at = app.swiftui_alloc(content.length);
    bytes(at, content.length).set(content);
    try { return use(at, content.length); } finally { app.swiftui_free(at); }
  }
  mod.nativeApp = {
    event(element, name, args) {
      give(name, (n, nSize) => give(args, (a, aSize) => app.swiftui_event(element, n, nSize, a, aSize)));
    },
  };

  const dark = window.matchMedia('(prefers-color-scheme: dark)');
  let shown = '';
  function resize(viewport) {
    const safe = viewport.readSafeArea();
    const next = [viewport.w, viewport.h, safe.top, safe.right, safe.bottom, safe.left];
    const key = `${next}/${viewport.dpr}`;
    if (key === shown) return;
    shown = key;
    app.swiftui_resize(...next);
  }
  return {
    start(viewport) {
      if (!mod._neovaldi_init_native(viewport.w, viewport.h, viewport.dpr)) throw new Error('neovaldi_init_native returned 0');
      app.__main_argc_argv(0, 0);
      if (!app.swiftui_start(viewport.w, viewport.h, dark.matches ? 1 : 0)) throw new Error('The app shows nothing');
      dark.addEventListener('change', () => app.swiftui_set_dark_mode(dark.matches ? 1 : 0));
      document.addEventListener('visibilitychange', () => app.swiftui_set_active(document.hidden ? 0 : 1));
      // A file dropped on the page is opened by the app, as one that it is started with.
      document.addEventListener('dragover', (event) => event.preventDefault());
      document.addEventListener('drop', async (event) => {
        event.preventDefault();
        for (const path of await takeIn([...event.dataTransfer.files])) give(path, (at, size) => app.swiftui_open_file(at, size));
      });
      resize(viewport);
    },
    beforeFrame(viewport) {
      resize(viewport);
      if (!updateAsked) return;
      updateAsked = false;
      app.swiftui_update();
    },
  };
}
