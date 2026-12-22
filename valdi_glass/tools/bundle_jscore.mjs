// Bundles valdi_core_shim.mjs + valdi_ds_engine.mjs + all 25 compiled Valdi TSX modules
// into a single self-contained JS script for native Apple JavaScriptCore (JSContext)
// using the EXACT unified IPlatformHost + ISceneSink contract (ZERO monkey-patches!).

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const ts = require('typescript');

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const webDir = path.join(rootDir, 'web');
const distDir = path.join(webDir, 'design_system_dist');
const outFile = path.join(rootDir, 'build', 'valdi_gallery_jscore.js');

function toCjs(code, fileName) {
  const res = ts.transpileModule(code, {
    fileName: fileName.replace(/\.mjs$/, '.js'),
    compilerOptions: {
      target: ts.ScriptTarget.ES2022,
      module: ts.ModuleKind.CommonJS,
      esModuleInterop: true,
    },
  });
  return res.outputText;
}

const modules = {};
for (const name of ['valdi_core_shim.mjs', 'valdi_ds_engine.mjs']) {
  const src = fs.readFileSync(path.join(webDir, name), 'utf8');
  modules[`./${name}`] = toCjs(src, name);
}
for (const file of fs.readdirSync(distDir).filter((f) => f.endsWith('.js')).sort()) {
  const src = fs.readFileSync(path.join(distDir, file), 'utf8');
  modules[`./design_system_dist/${file}`] = toCjs(src, file);
}

const bundle = `// Auto-generated Valdi-Glass Unified JSCore Bundle (IPlatformHost + ISceneSink, ZERO monkey-patches)
(function(global) {
  if (typeof global.performance === 'undefined') {
    global.performance = { now: function() { return Date.now(); } };
  }
  if (typeof global.setTimeout === 'undefined') {
    global.setTimeout = function(fn) { try { fn(); } catch(e) {} return 0; };
  }

  const __mods = {
${Object.entries(modules)
  .map(([id, code]) => `    ${JSON.stringify(id)}: function(require, module, exports) {\n${code}\n    }`)
  .join(',\n')}
  };

  const __cache = {};
  function __resolve(from, req) {
    if (req.startsWith('../')) return './' + req.slice(3);
    if (req.startsWith('./')) {
      const dir = from.includes('/design_system_dist/') ? './design_system_dist/' : './';
      return dir + req.slice(2);
    }
    return req;
  }
  function __require(from, req) {
    const id = __resolve(from, req);
    if (__cache[id]) return __cache[id].exports;
    const fn = __mods[id];
    if (!fn) throw new Error('Valdi JSCore missing module: ' + id + ' (from ' + from + ')');
    const mod = { exports: {} };
    __cache[id] = mod;
    fn(function(r) { return __require(id, r); }, mod, mod.exports);
    return mod.exports;
  }

  const dsMod = __require('./', './valdi_ds_engine.mjs');
  const galMod = __require('./', './design_system_dist/Gallery.js');

  // Contract A: Native C++ IPlatformHost Adapter
  const nativeHost = {
    measureText: function(text, fontStr, maxWidth, numberOfLines) {
      const { size, weight } = dsMod.parseFont(fontStr);
      const raw = String(text ?? '');
      const lineH = Math.ceil(size * 1.32);
      const w = global.__vg_measureText(raw, size, weight);
      const limit = (maxWidth > 0 && isFinite(maxWidth)) ? maxWidth : 1e9;
      const linesCount = (numberOfLines === 0 && w > limit) ? Math.max(1, Math.ceil(w / limit)) : 1;
      return { width: Math.min(limit, Math.ceil(w)), height: Math.max(lineH, linesCount * lineH), lineH, size, weight };
    },
    focusIme: function() {},
    blurIme: function() {},
    requestFrame: function() {},
    triggerHaptic: function() {},
  };

  // Contract B: Native C++ ISceneSink Adapter (8 Primitives -> GlassScene)
  const nativeSink = {
    pushClip: function(x, y, w, h, radius) { global.__vg_pushClip(x, y, w, h, radius || 0); },
    popClip:  function()                   { global.__vg_popClip(); },
    setMeshGradient: function(paletteHex, points) {
      if (global.__vg_setMeshGradient && paletteHex && points) {
        global.__vg_setMeshGradient(paletteHex, points);
      }
    },
    pushRect: function(x, y, w, h, r, col, n, bc, bw, col2, gradAngle, rotation) {
      const b = bc || [0, 0, 0, 0];
      const c2 = col2 || col;
      global.__vg_pushRect(
        x, y, w, h, r,
        col[0], col[1], col[2], col[3],
        b[0], b[1], b[2], b[3], bw || 0, n || 4,
        c2[0], c2[1], c2[2], c2[3], gradAngle || 0, rotation || 0
      );
    },
    pushVarBlur: function(x, y, w, h, maxLod, tint, gs, ge, radius) {
      if (global.__vg_pushVarBlur) {
        global.__vg_pushVarBlur(x, y, w, h, maxLod, tint[0], tint[1], tint[2], tint[3], gs[0], gs[1], ge[0], ge[1], radius || 0);
      }
    },
    pushJfaGlass: function(x, y, w, h, opts) {
      if (global.__vg_pushJfaGlass) {
        const t = opts.tint || [0.95, 0.98, 1.0, 0.14];
        global.__vg_pushJfaGlass(x, y, w, h, opts.bevel ?? 18, opts.refract ?? 26, opts.blurLod ?? 0.55, opts.rim ?? 1.25, t[0], t[1], t[2], t[3], opts.sat ?? 1.62, opts.edr ?? 1.75, opts.lift ?? 0.03);
      }
    },
    pushShadow: function(x, y, w, h, r, blur, oy, col, n) {
      global.__vg_pushShadow(x, y, w, h, r, blur, oy, col[0], col[1], col[2], col[3], n || 4);
    },
    pushText: function(x, y, w, h, text, fontStr, numLines, align, col, vibrancy) {
      const { size, weight } = dsMod.parseFont(fontStr);
      global.__vg_pushText(x, y, w, h, text, size, weight, numLines === 0 ? 0 : (numLines || 1), align === 'center' ? 1 : align === 'right' ? 2 : 0, col[0], col[1], col[2], col[3], vibrancy ? 1 : 0);
    },
    pushSvgIcon: function(x, y, w, h, src, col, vibrancy) {
      global.__vg_pushSvgIcon(x, y, w, h, src, col[0], col[1], col[2], col[3], vibrancy ? 1 : 0);
    },
    pushGlassBg: function(g) {
      const flags = (g.nested ? 1 : 0)
        | (((g.profileMode || 0) & 7) << 1)
        | (((g.frostGrain || 0) & 15) << 4)
        | ((g.zeroDispersion ? 1 : 0) << 8);
      return global.__vg_pushGlassBg(
        g.x, g.y, g.w, g.h, g.radius, g.bevel, g.refract, g.blurLod,
        g.tint[0], g.tint[1], g.tint[2], g.tint[3],
        g.rim, g.sat, g.lift, g.edr, g.innerBevel, g.innerShadow, g.outerStroke, flags,
        g.velX || 0, g.velY || 0, g.squircleN || 4.0, g.mergeGroup || 0
      );
    },
    pushGlassGroupBg: function(list) {
      if (!list || list.length === 0) return { offset: -1, count: 0 };
      let first = -1;
      for (let i = 0; i < list.length; i++) {
        const idx = this.pushGlassBg(list[i]);
        if (i === 0) first = idx;
      }
      return { offset: first, count: list.length };
    },
    pushGlassFg: function(idx, count) { global.__vg_pushGlassFg(idx, count || 1); },
    setScrollOffset: function(y) { if (global.__vg_setScrollOffset) global.__vg_setScrollOffset(y); },
    beginScrollLayer: function(key, x, y, w, h, maxY) { if (global.__vg_beginScrollLayer) global.__vg_beginScrollLayer(key, x, y, w, h, maxY); },
    endScrollLayer: function() { if (global.__vg_endScrollLayer) global.__vg_endScrollLayer(); },
  };

  let darkMode = false;
  const engine = new dsMod.ValdiDesignSystemEngine(nativeHost);
  const gallery = engine.mount(galMod.Gallery, {
    safeAreaTop: 0,
    safeAreaBottom: 16,
    keyboardHeight: 0,
    onThemeChange: function(d) { darkMode = !!d; },
    onHaptic: function() {},
  });

  global.__valdiGlassApp = {
    setPage: function(pg, dark) {
      darkMode = !!dark;
      if (pg === 'example' || pg === 'model') {
        gallery.setState({ view: pg, lab: { ...gallery.state.lab, dark: darkMode } });
      } else {
        gallery.setState({ view: 'controls', lab: { ...gallery.state.lab, page: pg || 'foundation', dark: darkMode } });
      }
    },
    stepAndEmit: function(w, h, scale, timeSec, dtSec, forceEmit) {
      const hint = engine.stepFrame(w, h, scale, timeSec, dtSec);
      if (!hint.needsRender && !forceEmit) return 0;
      if (global.__vg_beginCapture) global.__vg_beginCapture();
      engine.emitToScene(nativeSink, darkMode, timeSec);
      return hint.nextWakeMs === 0 ? 2 : 1;
    },
    pointerDown:   function(x, y)     { engine.dispatchPointerDown(x, y); },
    pointerMove:   function(x, y)     { engine.dispatchPointerMove(x, y); },
    pointerUp:     function(x, y)     { engine.dispatchPointerUp(x, y); },
    wheel:         function(x, y, dy) { engine.dispatchWheel(x, y, dy); },
    syncScrollY:   function(y) {
      for (const st of engine._scrollStates.values()) { st.y = y; st.targetY = y; }
    },
    onMarkedText:  function(s)        { engine.onMarkedText(s); },
    onCommitText:  function(s)        { engine.onCommitText(s); },
    onEditCommand:   function(cmd, p)   { engine.onEditCommand(cmd, p || ''); },
    getCaretRect:    function()         { return engine.getCaretRect(); },
    getSelectedText: function()         { return engine.getSelectedText(); },
  };
})(globalThis);
`;

fs.mkdirSync(path.dirname(outFile), { recursive: true });
fs.writeFileSync(outFile, bundle, 'utf8');
console.log(`[bundle_jscore] Emitted ${outFile} (${(bundle.length / 1024).toFixed(1)} KB, ${Object.keys(modules).length} modules, ZERO monkey-patches)`);
