// An app that builds the engine's element tree itself instead of being a TSX component: a Wasm
// module of its own, such as a SwiftUI app (valdi_swiftui). The two modules have a memory each;
// what goes between them is copied here.
//
//   loadNativeApp(mod, url) -> Promise<app>    `mod` is the engine, not yet initialised
//   app.start(viewport)    initialises the engine for the app and shows it; throws when it cannot
//   app.beforeFrame(viewport)  tells the app of a new size and has it bring its elements up to date

const utf8 = new TextEncoder();

/** What a Swift module asks of its system: a clock, random numbers and somewhere to write. It has no files. */
function wasiImports(memory) {
  const BAD_DESCRIPTOR = 8;
  const NOT_SUPPORTED = 52;
  const view = () => new DataView(memory().buffer);
  const lines = { 1: '', 2: '' };
  const functions = {
    args_sizes_get(count, size) { view().setUint32(count, 0, true); view().setUint32(size, 0, true); return 0; },
    args_get: () => 0,
    environ_sizes_get(count, size) { view().setUint32(count, 0, true); view().setUint32(size, 0, true); return 0; },
    environ_get: () => 0,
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
      if (!(descriptor in lines)) return BAD_DESCRIPTOR;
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
    fd_prestat_get: () => BAD_DESCRIPTOR,
    fd_fdstat_get: () => BAD_DESCRIPTOR,
    fd_close: () => BAD_DESCRIPTOR,
    sched_yield: () => 0,
    proc_exit(code) { throw new Error(`The app exited with ${code}`); },
  };
  return new Proxy(functions, { get: (known, name) => known[name] ?? (() => NOT_SUPPORTED) });
}

export async function loadNativeApp(mod, url) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`App fetch failed: ${url} (${response.status})`);
  const module = await WebAssembly.compileStreaming(response);

  let app;
  const bytes = (at, size) => new Uint8Array(app.memory.buffer, at, size);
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
      window.open(new TextDecoder().decode(bytes(at, size)), '_blank', 'noopener');
    },
  };

  const wasi = wasiImports(() => app.memory);
  const imports = { neovaldi: engine, wasi_snapshot_preview1: {} };
  for (const { module: from, name } of WebAssembly.Module.imports(module)) {
    if (from === 'wasi_snapshot_preview1') imports[from][name] = wasi[name];
  }
  app = (await WebAssembly.instantiate(module, imports)).exports;
  app._initialize?.();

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
