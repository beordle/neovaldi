// Valdi-Glass Unified L2 UI Engine Core (Zero-DOM, Zero-Skia, 100% Platform-Agnostic).
// Talks ONLY to two clean contracts matching include/valdi_glass/platform_host.hpp:
//   - Contract A: IPlatformHost (measureText, focusIme, blurIme, requestFrame, triggerHaptic)
//   - Contract B: ISceneSink    (pushClip/popClip, pushRect, pushShadow, pushText, pushSvgIcon,
//                                pushGlassBg, pushGlassGroupBg, pushGlassFg)
// Shared identically by WebGPU (Chrome/Safari) AND Native Metal (macOS/iOS JSCore) with ZERO monkey-patches!

import { setActiveValdiEngine } from './valdi_core_shim.mjs';

export function srgbToLin(c) {
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

const _colorCache = new Map();
export function parseColorToLinear(str, multAlpha = 1.0) {
  if (!str || str === 'transparent') return [0, 0, 0, 0];
  if (Array.isArray(str)) return [str[0], str[1], str[2], str[3] * multAlpha];
  let base = _colorCache.get(str);
  if (!base) {
    const s = String(str).trim();
    if (s.startsWith('#')) {
      let hex = s.slice(1);
      if (hex.length === 3) hex = hex[0] + hex[0] + hex[1] + hex[1] + hex[2] + hex[2];
      const r = parseInt(hex.slice(0, 2), 16) / 255;
      const g = parseInt(hex.slice(2, 4), 16) / 255;
      const b = parseInt(hex.slice(4, 6), 16) / 255;
      const a = hex.length === 8 ? parseInt(hex.slice(6, 8), 16) / 255 : 1.0;
      base = [srgbToLin(r), srgbToLin(g), srgbToLin(b), a];
    } else {
      const m = s.match(/rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)/i);
      base = m
        ? [srgbToLin(Number(m[1]) / 255), srgbToLin(Number(m[2]) / 255), srgbToLin(Number(m[3]) / 255), m[4] !== undefined ? Number(m[4]) : 1.0]
        : [1, 1, 1, 1];
    }
    if (_colorCache.size < 512) _colorCache.set(str, base);
  }
  return multAlpha === 1.0 ? base : [base[0], base[1], base[2], base[3] * multAlpha];
}

const _fontCache = new Map();
export function parseFont(fontStr) {
  if (!fontStr) return { size: 15, weight: 400 };
  let res = _fontCache.get(fontStr);
  if (!res) {
    const s = String(fontStr);
    const nums = s.match(/(\d+(?:\.\d+)?)/g);
    const size = nums ? parseFloat(nums[0]) : 15;
    let weight = 400;
    if (nums && nums.length >= 2) weight = parseInt(nums[1], 10);
    else if (/bold/i.test(s)) weight = 700;
    else if (/semibold/i.test(s)) weight = 600;
    else if (/medium/i.test(s)) weight = 500;
    res = { size, weight };
    if (_fontCache.size < 256) _fontCache.set(fontStr, res);
  }
  return res;
}

const _shadowCache = new Map();
function parseBoxShadow(str) {
  if (!str || typeof str !== 'string') return null;
  let res = _shadowCache.get(str);
  if (res !== undefined) return res;
  const m = str.match(/(?:complex\s+)?(-?[\d.]+)\s+(-?[\d.]+)\s+([\d.]+)\s+(rgba?\([^)]+\)|#[0-9a-fA-F]+)/);
  res = m ? { dx: parseFloat(m[1]), dy: parseFloat(m[2]), blur: parseFloat(m[3]), color: parseColorToLinear(m[4]) } : null;
  if (_shadowCache.size < 256) _shadowCache.set(str, res);
  return res;
}

// =============================================================================
// Web L4 Adapter: Canvas2D Retina Text & SVG Icon Rolling Atlas (2048x2048)
// =============================================================================
export class GpuAssetAtlas {
  constructor(size = 2048, onAsyncReady = null) {
    this.size = size;
    this.scale = 2;
    this.onAsyncReady = onAsyncReady;
    this.canvas = document.createElement('canvas');
    this.canvas.width = size;
    this.canvas.height = size;
    this.ctx = this.canvas.getContext('2d');
    this.entries = new Map();
    this.svgImages = new Map();
    this.curX = 4;
    this.curY = 4;
    this.rowH = 0;
    this.dirty = true;
    this._measureCtx = document.createElement('canvas').getContext('2d');
  }

  beginFrame() {
    if (this.curY > this.size * 0.85) {
      this.ctx.clearRect(0, 0, this.size, this.size);
      this.entries.clear();
      this.curX = 4;
      this.curY = 4;
      this.rowH = 0;
      this.dirty = true;
    }
  }

  _fontCss(size, weight, pxScale = 1) {
    return `${weight} ${size * pxScale}px -apple-system, BlinkMacSystemFont, "SF Pro Display", "PingFang SC", "Helvetica Neue", system-ui, sans-serif`;
  }

  _wrapLines(text, size, weight, maxWidth, maxLines) {
    const raw = String(text ?? '');
    if (!raw) return [''];
    this._measureCtx.font = this._fontCss(size, weight, 1);
    const paragraphs = raw.split('\n');
    const lines = [];
    const limit = maxWidth > 0 && isFinite(maxWidth) ? maxWidth : 1e9;

    for (const para of paragraphs) {
      if (!para) { lines.push(''); continue; }
      if (this._measureCtx.measureText(para).width <= limit) {
        lines.push(para);
        continue;
      }
      let cur = '';
      for (const ch of Array.from(para)) {
        const next = cur + ch;
        if (cur && this._measureCtx.measureText(next).width > limit) {
          lines.push(cur);
          cur = ch === ' ' ? '' : ch;
        } else {
          cur = next;
        }
      }
      if (cur) lines.push(cur);
    }
    if (maxLines > 0 && lines.length > maxLines) {
      const sliced = lines.slice(0, maxLines);
      let last = sliced[maxLines - 1];
      while (last.length > 1 && this._measureCtx.measureText(last + '…').width > limit) {
        last = last.slice(0, -1);
      }
      sliced[maxLines - 1] = last + '…';
      return sliced;
    }
    return lines;
  }

  measureText(text, fontStr, maxWidth = Infinity, numberOfLines = 1) {
    const wBucket = isFinite(maxWidth) ? Math.round(maxWidth) : 0;
    const mKey = `${text}|${fontStr || ''}|${wBucket}|${numberOfLines}`;
    if (!this._measureCache) this._measureCache = new Map();
    const cached = this._measureCache.get(mKey);
    if (cached) return cached;
    const { size, weight } = parseFont(fontStr);
    const maxLines = numberOfLines === 0 ? 0 : (numberOfLines || 1);
    const lines = this._wrapLines(text, size, weight, maxWidth, maxLines);
    this._measureCtx.font = this._fontCss(size, weight, 1);
    let maxW = 0;
    for (const ln of lines) {
      maxW = Math.max(maxW, this._measureCtx.measureText(ln).width);
    }
    const lineH = Math.ceil(size * 1.32);
    const res = {
      width: Math.ceil(maxW) + 2,
      height: Math.max(lineH, lines.length * lineH),
      lines,
      lineH,
      size,
      weight,
    };
    if (this._measureCache.size > 2048) this._measureCache.clear();
    this._measureCache.set(mKey, res);
    return res;
  }

  packText(text, fontStr, maxWidth = Infinity, numberOfLines = 1, align = 'left') {
    const wBucket = isFinite(maxWidth) ? Math.round(maxWidth) : 0;
    const fastKey = `T|${text}|${fontStr || ''}|${wBucket}|${numberOfLines}|${align}`;
    const fastHit = this.entries.get(fastKey);
    if (fastHit) return fastHit;
    const m = this.measureText(text, fontStr, maxWidth, numberOfLines);
    const key = fastKey;

    const sc = this.scale;
    const ptW = Math.max(1, Math.min(isFinite(maxWidth) ? Math.max(m.width, 1) : m.width, 1000));
    const ptH = Math.max(1, m.height);
    const pxW = Math.ceil(ptW * sc) + 8;
    const pxH = Math.ceil(ptH * sc) + 6;
    if (pxW > this.size - 8 || pxH > this.size - 8) return null;

    if (this.curX + pxW + 4 > this.size) {
      this.curX = 4;
      this.curY += this.rowH + 4;
      this.rowH = 0;
    }
    if (this.curY + pxH + 4 > this.size) return null;

    const x = this.curX, y = this.curY;
    this.curX += pxW + 4;
    this.rowH = Math.max(this.rowH, pxH);

    const ctx = this.ctx;
    ctx.save();
    ctx.font = this._fontCss(m.size, m.weight, sc);
    ctx.fillStyle = '#ffffff';
    ctx.textBaseline = 'middle';
    ctx.textAlign = align === 'center' ? 'center' : align === 'right' ? 'right' : 'left';
    const drawX = align === 'center' ? x + pxW * 0.5 : align === 'right' ? x + pxW - 4 : x + 4;
    const linePx = m.lineH * sc;
    for (let i = 0; i < m.lines.length; i++) {
      ctx.fillText(m.lines[i], drawX, y + 3 + (i + 0.5) * linePx);
    }
    ctx.restore();

    const entry = {
      u0: x / this.size, v0: y / this.size,
      u1: (x + pxW) / this.size, v1: (y + pxH) / this.size,
      ptW: pxW / sc, ptH: pxH / sc,
    };
    this.entries.set(key, entry);
    this.dirty = true;
    return entry;
  }

  packSvg(src, ptW, ptH) {
    if (!src || !String(src).startsWith('data:image/svg+xml')) return null;
    const key = `S|${src}|${Math.round(ptW)}|${Math.round(ptH)}`;
    if (this.entries.has(key)) return this.entries.get(key);

    let rec = this.svgImages.get(src);
    if (!rec) {
      const whiteSrc = String(src)
        .replace(/stroke%3D%22black%22/gi, 'stroke%3D%22white%22')
        .replace(/fill%3D%22black%22/gi, 'fill%3D%22white%22')
        .replace(/stroke="black"/gi, 'stroke="white"')
        .replace(/fill="black"/gi, 'fill="white"');
      const img = new Image();
      rec = { img, loaded: false };
      img.onload = () => {
        rec.loaded = true;
        if (this.onAsyncReady) this.onAsyncReady();
      };
      img.src = whiteSrc;
      this.svgImages.set(src, rec);
    }
    if (!rec.loaded) return null;

    const sc = this.scale;
    const pxW = Math.max(4, Math.ceil(ptW * sc));
    const pxH = Math.max(4, Math.ceil(ptH * sc));
    if (this.curX + pxW + 4 > this.size) {
      this.curX = 4;
      this.curY += this.rowH + 4;
      this.rowH = 0;
    }
    if (this.curY + pxH + 4 > this.size) return null;

    const x = this.curX, y = this.curY;
    this.curX += pxW + 4;
    this.rowH = Math.max(this.rowH, pxH);
    this.ctx.drawImage(rec.img, x, y, pxW, pxH);

    const entry = {
      u0: x / this.size, v0: y / this.size,
      u1: (x + pxW) / this.size, v1: (y + pxH) / this.size,
      ptW, ptH,
    };
    this.entries.set(key, entry);
    this.dirty = true;
    return entry;
  }
}

// =============================================================================
// Web L4 Adapter: WebGpuSceneSink (implements Contract B: ISceneSink)
// =============================================================================
export class WebGpuSceneSink {
  constructor(atlas, w, h, scale, timeSec, ptrX, ptrY, isScrolling = false) {
    this.atlas = atlas;
    this.viewportW = w;
    this.viewportH = h;
    this.scale = scale;
    this.timeSec = timeSec;
    this.pointerX = ptrX;
    this.pointerY = ptrY;
    this.isScrolling = isScrolling;
    this.blurScrollY = 0;
    this.clearColor = { r: 0, g: 0, b: 0, a: 1 };
    this.meshGradUniforms = null;
    this.quads = [];
    this.shadows = [];
    this.sprites = [];
    this.glasses = [];
    this.glassNestedFlags = [];
    this.batches = [];
    this._clipStack = [];
    // Hardware Squircle SDF ClipRect SSBO (matches C++ GlassScene::clips 1:1!)
    this.clips = [new Float32Array([0, 0, 10000, 10000, 0, 4, 0, 0])];
    this._clipIdStack = [0];
    this._clipRectStack = [[0, 0, 10000, 10000]];
  }

  pushClip(x, y, w, h, radius = 0, squircleN = 4.0) {
    const px = [x * this.scale, y * this.scale, w * this.scale, h * this.scale];
    if (this._clipStack.length > 0) {
      const p = this._clipStack[this._clipStack.length - 1];
      const x0 = Math.max(p[0], px[0]);
      const y0 = Math.max(p[1], px[1]);
      const x1 = Math.min(p[0] + p[2], px[0] + px[2]);
      const y1 = Math.min(p[1] + p[3], px[1] + px[3]);
      this._clipStack.push([x0, y0, Math.max(0, x1 - x0), Math.max(0, y1 - y0)]);
    } else {
      this._clipStack.push(px);
    }
    const pr = this._clipRectStack[this._clipRectStack.length - 1];
    const rx0 = Math.max(pr[0], x);
    const ry0 = Math.max(pr[1], y);
    const rx1 = Math.min(pr[0] + pr[2], x + w);
    const ry1 = Math.min(pr[1] + pr[3], y + h);
    const rw = Math.max(0, rx1 - rx0);
    const rh = Math.max(0, ry1 - ry0);
    // Inherit parent rounded squircle clip when a child <scroll> shares the same bounds with radius=0!
    let effRadius = radius || 0;
    let effN = squircleN || 4.0;
    if (effRadius <= 0 && this._clipIdStack.length > 1) {
      const parentClip = this.clips[this._curClipId()];
      if (parentClip && parentClip[4] > 0 &&
          Math.abs(rx0 - pr[0]) < 1.5 && Math.abs(ry0 - pr[1]) < 1.5 &&
          Math.abs(rw - pr[2]) < 1.5 && Math.abs(rh - pr[3]) < 1.5) {
        effRadius = parentClip[4];
        effN = parentClip[5];
      }
    }
    const cid = this.clips.length;
    this.clips.push(new Float32Array([rx0, ry0, rw, rh, effRadius, effN, 0, 0]));
    this._clipIdStack.push(cid);
    this._clipRectStack.push([rx0, ry0, rw, rh]);
  }

  popClip() {
    this._clipStack.pop();
    if (this._clipIdStack.length > 1) this._clipIdStack.pop();
    if (this._clipRectStack.length > 1) this._clipRectStack.pop();
  }

  _curClipId() {
    return this._clipIdStack[this._clipIdStack.length - 1] || 0;
  }

  setScrollOffset(y) {
    this.blurScrollY = y;
  }

  _curClip() {
    return this._clipStack.length > 0 ? this._clipStack[this._clipStack.length - 1] : null;
  }

  _sameClip(a, b) {
    if (!a && !b) return true;
    if (!a || !b) return false;
    return a[0] === b[0] && a[1] === b[1] && a[2] === b[2] && a[3] === b[3];
  }

  _append(kind, idx) {
    const clip = this._curClip();
    const last = this.batches[this.batches.length - 1];
    if (last && last.kind === kind && last.offset + last.count === idx && this._sameClip(last.clip, clip)) {
      last.count++;
    } else {
      this.batches.push({ kind, offset: idx, count: 1, clip });
    }
  }

  setMeshGradient(paletteHex, points) {
    if (!paletteHex || paletteHex.length < 9 || !points || points.length < 9) return;
    const arr = new Float32Array(4 + 9 * 4 + 9 * 4 + 4);
    arr.set([0, 0, this.viewportW, this.viewportH], 0);
    for (let i = 0; i < 9; i++) {
      const hex = paletteHex[i];
      const sr = ((hex >> 16) & 255) / 255;
      const sg = ((hex >> 8) & 255) / 255;
      const sb = (hex & 255) / 255;
      const lin = (c) => (c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4));
      arr.set([lin(sr), lin(sg), lin(sb), 1.0], 4 + i * 4);
      arr.set([points[i][0], points[i][1], 0, 0], 4 + 36 + i * 4);
    }
    arr[4 + 72] = this.timeSec;
    this.meshGradUniforms = arr;
  }

  pushRect(x, y, w, h, radius, color, squircleN = 4.0, borderColor = null, borderWidth = 0, color2 = null, gradAngle = 0, rotation = 0) {
    if (w <= 0 || h <= 0) return;
    const c2 = color2 || color;
    if (color[3] <= 0.001 && c2[3] <= 0.001 && (!borderColor || borderColor[3] <= 0.001 || borderWidth === 0)) return;
    const idx = this.quads.length;
    const r = Math.min(radius, Math.min(w, h) * 0.5);
    const bc = borderColor || [0, 0, 0, 0];
    const buf = new ArrayBuffer(96);
    const f = new Float32Array(buf);
    const u = new Uint32Array(buf);
    const hasRot = Math.abs(rotation || 0) > 1e-4;
    f.set([
      x, y, w, h,
      r, hasRot ? rotation : r, hasRot ? 0 : r, hasRot ? 0 : r,
      color[0], color[1], color[2], color[3],
      c2[0], c2[1], c2[2], c2[3],
      bc[0], bc[1], bc[2], bc[3],
      borderWidth, squircleN, gradAngle || 0, 0,
    ]);
    u[23] = this._curClipId();
    this.quads.push(f);
    this._append('quad', idx);
  }

  pushVarBlur(x, y, w, h, maxLod, tint, gradStart = [0, 0], gradEnd = [0, 1], radius = 0) {
    if (w <= 0 || h <= 0) return;
    const uniforms = new Float32Array([
      this.viewportW, this.viewportH, 1 / Math.max(this.viewportW, 1), 1 / Math.max(this.viewportH, 1),
      x, y, w, h,
      gradStart[0], gradStart[1], gradEnd[0], gradEnd[1],
      tint[0], tint[1], tint[2], tint[3],
      maxLod, radius || 0, 0, 0,
    ]);
    this.batches.push({ kind: 'varBlur', uniforms, clip: this._curClip() });
  }

  pushJfaGlass(x, y, w, h, opts = {}) {
    if (w <= 0 || h <= 0) return;
    this.batches.push({
      kind: 'jfaStar',
      x, y, w, h,
      bevel: opts.bevel ?? 18,
      refract: opts.refract ?? 26,
      blurLod: opts.blurLod ?? 0.55,
      rim: opts.rim ?? 1.25,
      sat: opts.sat ?? 1.62,
      edr: opts.edr ?? 1.75,
      lift: opts.lift ?? 0.03,
      tint: opts.tint || [0.95, 0.98, 1.0, 0.14],
      clip: this._curClip(),
    });
  }

  pushShadow(x, y, w, h, radius, blur, offsetY, color, squircleN = 4.0) {
    if (w <= 0 || h <= 0 || color[3] <= 0.001) return;
    const idx = this.shadows.length;
    const r = Math.min(radius, Math.min(w, h) * 0.5);
    const buf = new ArrayBuffer(64);
    const f = new Float32Array(buf);
    const u = new Uint32Array(buf);
    f.set([
      x, y, w, h,
      r, blur, 0, offsetY,
      color[0], color[1], color[2], color[3],
      0, squircleN, 0, 0,
    ]);
    u[14] = this._curClipId();
    this.shadows.push(f);
    this._append('shadow', idx);
  }

  pushText(x, y, w, h, text, fontStr, numberOfLines, align, color, vibrancy = 0) {
    if (!this.atlas || !text) return;
    const entry = this.atlas.packText(text, fontStr, w, numberOfLines, align);
    if (!entry) return;
    let dx = x;
    if (align === 'center') dx = x + (w - entry.ptW) * 0.5;
    else if (align === 'right') dx = x + w - entry.ptW;
    const rawDy = y + (h - entry.ptH) * 0.5;
    const dy = this.isScrolling ? rawDy : (Math.round(rawDy * this.scale) / this.scale);
    const idx = this.sprites.length;
    const buf = new ArrayBuffer(64);
    const f = new Float32Array(buf);
    const u = new Uint32Array(buf);
    f.set([
      dx, dy, entry.ptW, entry.ptH,
      entry.u0, entry.v0, entry.u1, entry.v1,
      color[0], color[1], color[2], color[3],
      0, 0, 0, 0,
    ]);
    u[12] = this._curClipId();
    u[14] = vibrancy ? 1 : 0;
    this.sprites.push(f);
    this._append('sprite', idx);
  }

  pushSvgIcon(x, y, w, h, src, color, vibrancy = 0) {
    if (!this.atlas || !src) return;
    const entry = this.atlas.packSvg(src, w, h);
    if (!entry) return;
    const idx = this.sprites.length;
    const buf = new ArrayBuffer(64);
    const f = new Float32Array(buf);
    const u = new Uint32Array(buf);
    f.set([
      x, y, w, h,
      entry.u0, entry.v0, entry.u1, entry.v1,
      color[0], color[1], color[2], color[3],
      0, 0, 0, 0,
    ]);
    u[12] = this._curClipId();
    u[14] = vibrancy ? 1 : 0;
    this.sprites.push(f);
    this._append('sprite', idx);
  }

  _packGlass(g) {
    const buf = new ArrayBuffer(96);
    const f = new Float32Array(buf);
    const u = new Uint32Array(buf);
    f[0] = g.x; f[1] = g.y; f[2] = g.w; f[3] = g.h;
    f[4] = Math.min(g.radius, Math.min(g.w, g.h) * 0.5);
    f[5] = g.bevel; f[6] = g.refract; f[7] = g.blurLod;
    f[8] = g.tint[0]; f[9] = g.tint[1]; f[10] = g.tint[2]; f[11] = g.tint[3];
    f[12] = g.rim; f[13] = g.sat; f[14] = g.squircleN ?? 4.0; u[15] = g.mergeGroup || 0;
    f[16] = g.innerBevel; f[17] = g.lift; f[18] = g.edr; f[19] = g.innerShadow;
    f[20] = g.outerStroke; f[21] = g.velX || 0; f[22] = g.velY || 0;
    u[23] = (g.nested ? 1 : 0)
      | (((g.profileMode || 0) & 7) << 1)
      | (((g.frostGrain || 0) & 15) << 4)
      | ((g.zeroDispersion ? 1 : 0) << 8);
    return f;
  }

  pushGlassBg(g) {
    const idx = this.glasses.length;
    this.glasses.push(this._packGlass(g));
    this.glassNestedFlags.push(g.nested ? 1 : 0);
    this.batches.push({ kind: 'glassBg', offset: idx, count: 1, clip: this._curClip() });
    return idx;
  }

  pushGlassGroupBg(glassConfigs) {
    if (!glassConfigs || glassConfigs.length === 0) return { offset: -1, count: 0 };
    const offset = this.glasses.length;
    for (let i = 0; i < glassConfigs.length; i++) {
      this.glasses.push(this._packGlass(glassConfigs[i]));
      this.glassNestedFlags.push(glassConfigs[i].nested ? 1 : 0);
    }
    this.batches.push({ kind: 'glassBg', offset, count: glassConfigs.length, clip: this._curClip() });
    return { offset, count: glassConfigs.length };
  }

  pushGlassFg(idx, count = 1) {
    this.batches.push({ kind: 'glassFg', offset: idx, count, clip: this._curClip() });
  }

  _pack(arr, stride) {
    if (arr.length === 0) return new Float32Array(stride);
    const out = new Float32Array(arr.length * stride);
    for (let i = 0; i < arr.length; i++) out.set(arr[i], i * stride);
    return out;
  }

  finalize() {
    this.clipData   = this._pack(this.clips, 8);
    this.quadData   = this._pack(this.quads, 24);
    this.shadowData = this._pack(this.shadows, 16);
    this.spriteData = this._pack(this.sprites, 16);
    this.glassData  = this._pack(this.glasses, 24);
    return this;
  }
}

// Backwards-compatible alias for any callers importing SceneEmitter
export { WebGpuSceneSink as SceneEmitter };

// =============================================================================
// L2 Unified Engine Core (Zero DOM, Zero Platform Branches!)
// =============================================================================
export class ValdiDesignSystemEngine {
  constructor(host) {
    // host implements Contract A (IPlatformHost):
    //   measureText(text, fontStr, maxWidth, numberOfLines)
    //   focusIme?(config), blurIme?(), requestFrame?(), triggerHaptic?(style)
    this.host = host;
    this.rootComponent = null;
    this.rootNode = null;
    this._instances = new Map();
    this._seenKeys = new Set();
    this._stack = [];
    this._slotStack = [];
    this._siblingCounters = [];
    this._pathStack = [];

    // Dirty & Viewport State
    this._dirty = true;
    this._needsRender = true;
    this._lastViewportW = 0;
    this._lastViewportH = 0;
    this._lastDpr = 2.0;

    // Unified Scroll Physics State
    this._scrollStates = new Map();
    this._isScrolling = false;

    // Unified Focus, Caret (0.53s Blink), Selection, ScrollX, Undo/Redo, & IME State Machine
    this._focusedTextField = null; // { id, props, frame }
    this._imeComposition = '';
    this._caretIndex = 0;
    this._selAnchor = 0;
    this._tfScrollX = 0;
    this._tfDraggingSel = false;
    this._tfLastClickMs = 0;
    this._tfUndoStack = [];
    this._tfRedoStack = [];
    this._caretRect = [100, 100, 2, 20];
    this._lastInputTime = 0;
    this._lastBlinkPhase = -1;
    this._lastTimeSec = 0;

    // Pointer / Drag / Tactile Glass Press State
    this._activeDrag = null;
    this._activeTouchNode = null;
    this._pressedGlassKey = null;
    this._pointerDownPos = null;

    // CoreAnimation-style PresentationLayer (120Hz Velocity-Continuous Springs + Liquid Squish)
    this._presMap = new Map();
    this._animTxDepth = 0;
    this._pendingAnimOpts = null;
    this._activeSpringCount = 0;
  }

  mount(RootClass, viewModel = {}, context = {}) {
    this.rootComponent = new RootClass(this, viewModel, context);
    this.rootComponent.onCreate();
    this._dirty = true;
    this._needsRender = true;
    return this.rootComponent;
  }

  scheduleRender() {
    this._dirty = true;
    this._needsRender = true;
    if (this.host && typeof this.host.requestFrame === 'function') {
      this.host.requestFrame();
    }
  }

  beginAnimationTransaction(opts) {
    this._animTxDepth++;
    this._pendingAnimOpts = this._normalizeSpringOpts(opts);
  }

  endAnimationTransaction() {
    this._animTxDepth = Math.max(0, this._animTxDepth - 1);
  }

  _normalizeSpringOpts(opts) {
    if (!opts) return { stiffness: 340, damping: 28 };
    if (typeof opts.stiffness === 'number') {
      return { stiffness: opts.stiffness, damping: opts.damping ?? Math.sqrt(opts.stiffness) * 1.6 };
    }
    const dur = Math.max(0.06, Math.min(0.8, opts.duration ?? 0.2));
    const omega = 5.6 / dur;
    return { stiffness: omega * omega, damping: 2.0 * 0.92 * omega };
  }

  // ---- Unified Viewport & DPI Notification ----
  onViewportChanged(w, h, dpr = 2.0) {
    if (w !== this._lastViewportW || h !== this._lastViewportH || dpr !== this._lastDpr) {
      this._lastViewportW = w;
      this._lastViewportH = h;
      this._lastDpr = dpr;
      this._dirty = true;
      this._needsRender = true;
    }
  }

  // ---- Unified Frame Step & Power Scheduler (Shared by macOS / Android / Web) ----
  // Returns { needsRender: boolean, nextWakeMs: number }
  //   nextWakeMs === 0  -> 120Hz active animation/scroll
  //   nextWakeMs === 530 -> idle except focused TextField caret blink
  //   nextWakeMs === -1 -> 0% GPU complete idle
  stepFrame(viewportW, viewportH, dpr, timeSec, dtSec = 1 / 120) {
    this._lastTimeSec = timeSec;
    this.onViewportChanged(viewportW, viewportH, dpr);

    // 1. Step 120Hz Wheel-to-VSync Target Chasing
    let animatingScroll = false;
    const nowMs = performance.now();
    const chaseAlpha = 1.0 - Math.exp(-Math.min(0.05, Math.max(0.001, dtSec)) / 0.016);
    for (const st of this._scrollStates.values()) {
      if (nowMs - st.lastWheelMs > 90) {
        if (st.targetY < 0) {
          st.targetY += (0 - st.targetY) * Math.min(1, dtSec * 14);
          if (Math.abs(st.targetY) < 0.15) st.targetY = 0;
          else animatingScroll = true;
        } else if (st.targetY > st.maxY) {
          st.targetY += (st.maxY - st.targetY) * Math.min(1, dtSec * 14);
          if (Math.abs(st.targetY - st.maxY) < 0.15) st.targetY = st.maxY;
          else animatingScroll = true;
        }
      }
      const diff = st.targetY - st.y;
      if (Math.abs(diff) > 0.08) {
        st.y += diff * chaseAlpha;
        animatingScroll = true;
      } else {
        st.y = st.targetY;
      }
    }
    this._isScrolling = animatingScroll;

    // 2. Converge Component Render + Flexbox Layout ONLY when tree/viewport is dirty (O(1) zero-layout scroll!)
    const hadTreeChange = this._dirty;
    let animOpts = this._pendingAnimOpts;
    let layoutRan = false;
    if (this._dirty) {
      for (let pass = 0; pass < 3; pass++) {
        if (this._dirty) this.renderTree();
        if (this._pendingAnimOpts) animOpts = this._pendingAnimOpts;
        if (!this.rootNode) break;
        this._layoutNode(this.rootNode, 0, 0, viewportW, viewportH);
        layoutRan = true;
        if (!this._dirty) break;
      }
    }
    this._pendingAnimOpts = null;

    // 3. Step PresentationLayer 120Hz Springs
    let animatingSprings = false;
    if (this.rootNode) {
      if (hadTreeChange || layoutRan || animOpts) {
        const seenAnimKeys = new Set();
        this._syncPresentationTree(this.rootNode, null, animOpts, hadTreeChange, seenAnimKeys);
        for (const k of this._presMap.keys()) {
          if (!seenAnimKeys.has(k)) this._presMap.delete(k);
        }
      }
      animatingSprings = this._stepPresentationSprings(dtSec);
    }

    // 4. Unified 0.53s Caret Blink Wakeup
    let blinkFlipped = false;
    if (this._focusedTextField && this._imeComposition.length === 0) {
      const elapsed = Math.max(0, timeSec - this._lastInputTime);
      const phase = Math.floor(elapsed / 0.53);
      if (phase !== this._lastBlinkPhase) {
        this._lastBlinkPhase = phase;
        blinkFlipped = true;
      }
    }

    const needsRender = this._needsRender || animatingScroll || animatingSprings || blinkFlipped;
    this._needsRender = false;
    const nextWakeMs = (animatingScroll || animatingSprings) ? 0 : (this._focusedTextField ? 530 : -1);
    return { needsRender, nextWakeMs };
  }

  // ---- Unified OS IME & Full TextField Edit Engine ----
  _tfChars() {
    if (!this._focusedTextField) return [];
    return Array.from(String(this._focusedTextField.props.value ?? ''));
  }

  _tfClampIndices(len) {
    this._caretIndex = Math.max(0, Math.min(len, this._caretIndex));
    this._selAnchor = Math.max(0, Math.min(len, this._selAnchor));
  }

  _tfPushUndo(chars) {
    this._tfUndoStack.push({ text: chars.join(''), caret: this._caretIndex, anchor: this._selAnchor });
    if (this._tfUndoStack.length > 64) this._tfUndoStack.shift();
    this._tfRedoStack.length = 0;
  }

  _tfCommitValue(nextText, nextCaret) {
    const tf = this._focusedTextField.props;
    this._caretIndex = nextCaret;
    this._selAnchor = nextCaret;
    this._lastInputTime = this._lastTimeSec;
    this._focusedTextField.props = { ...tf, value: nextText };
    if (typeof tf.onChange === 'function') {
      tf.onChange({ text: nextText });
    }
    this.scheduleRender();
  }

  _tfHitCharIndex(tfProps, localX) {
    const raw = String(tfProps.value ?? '');
    const isPwd = tfProps.contentType === 'password';
    const chars = Array.from(isPwd ? '•'.repeat(Array.from(raw).length) : raw);
    const targetX = Math.max(0, localX + this._tfScrollX);
    let bestIdx = 0;
    let bestDist = targetX;
    for (let i = 1; i <= chars.length; i++) {
      const w = this.host.measureText(chars.slice(0, i).join(''), tfProps.font, Infinity, 1).width;
      const d = Math.abs(w - targetX);
      if (d <= bestDist) {
        bestDist = d;
        bestIdx = i;
      } else {
        break;
      }
    }
    return bestIdx;
  }

  getSelectedText() {
    if (!this._focusedTextField) return '';
    const chars = this._tfChars();
    this._tfClampIndices(chars.length);
    const lo = Math.min(this._caretIndex, this._selAnchor);
    const hi = Math.max(this._caretIndex, this._selAnchor);
    if (lo === hi) return '';
    return chars.slice(lo, hi).join('');
  }

  onMarkedText(text) {
    if (!this._focusedTextField) return;
    this._imeComposition = String(text || '');
    this._lastInputTime = this._lastTimeSec;
    this.scheduleRender();
  }

  onCommitText(text) {
    if (!this._focusedTextField) return;
    this._imeComposition = '';
    if (!text) { this.scheduleRender(); return; }
    const chars = this._tfChars();
    this._tfClampIndices(chars.length);
    this._tfPushUndo(chars);
    const lo = Math.min(this._caretIndex, this._selAnchor);
    const hi = Math.max(this._caretIndex, this._selAnchor);
    const ins = Array.from(String(text));
    const next = [...chars.slice(0, lo), ...ins, ...chars.slice(hi)];
    this._tfCommitValue(next.join(''), lo + ins.length);
  }

  onReplaceText(fullText) {
    if (!this._focusedTextField) return;
    this._imeComposition = '';
    const next = String(fullText ?? '');
    this._tfCommitValue(next, Array.from(next).length);
  }

  onEditCommand(cmd, payload = '') {
    if (!this._focusedTextField) return;
    const tf = this._focusedTextField.props;
    this._lastInputTime = this._lastTimeSec;
    const chars = this._tfChars();
    this._tfClampIndices(chars.length);
    const lo = Math.min(this._caretIndex, this._selAnchor);
    const hi = Math.max(this._caretIndex, this._selAnchor);
    const hasSel = lo !== hi;

    if (cmd === 'Left' || cmd === 'ShiftLeft') {
      const extend = cmd === 'ShiftLeft';
      this._caretIndex = (!extend && hasSel) ? lo : Math.max(0, this._caretIndex - 1);
      if (!extend) this._selAnchor = this._caretIndex;
    } else if (cmd === 'Right' || cmd === 'ShiftRight') {
      const extend = cmd === 'ShiftRight';
      this._caretIndex = (!extend && hasSel) ? hi : Math.min(chars.length, this._caretIndex + 1);
      if (!extend) this._selAnchor = this._caretIndex;
    } else if (cmd === 'Home' || cmd === 'ShiftHome') {
      this._caretIndex = 0;
      if (cmd === 'Home') this._selAnchor = 0;
    } else if (cmd === 'End' || cmd === 'ShiftEnd') {
      this._caretIndex = chars.length;
      if (cmd === 'End') this._selAnchor = chars.length;
    } else if (cmd === 'SelectAll') {
      this._selAnchor = 0;
      this._caretIndex = chars.length;
    } else if (cmd === 'Backspace') {
      this._imeComposition = '';
      if (hasSel) {
        this._tfPushUndo(chars);
        this._tfCommitValue([...chars.slice(0, lo), ...chars.slice(hi)].join(''), lo);
        return;
      } else if (this._caretIndex > 0) {
        this._tfPushUndo(chars);
        const delAt = this._caretIndex - 1;
        this._tfCommitValue([...chars.slice(0, delAt), ...chars.slice(delAt + 1)].join(''), delAt);
        return;
      }
    } else if (cmd === 'Delete') {
      this._imeComposition = '';
      if (hasSel) {
        this._tfPushUndo(chars);
        this._tfCommitValue([...chars.slice(0, lo), ...chars.slice(hi)].join(''), lo);
        return;
      } else if (this._caretIndex < chars.length) {
        this._tfPushUndo(chars);
        this._tfCommitValue([...chars.slice(0, this._caretIndex), ...chars.slice(this._caretIndex + 1)].join(''), this._caretIndex);
        return;
      }
    } else if (cmd === 'Cut') {
      if (hasSel) {
        this._tfPushUndo(chars);
        this._tfCommitValue([...chars.slice(0, lo), ...chars.slice(hi)].join(''), lo);
        return;
      }
    } else if (cmd === 'Paste' && payload) {
      this.onCommitText(String(payload));
      return;
    } else if (cmd === 'Undo') {
      if (this._tfUndoStack.length > 0) {
        this._tfRedoStack.push({ text: chars.join(''), caret: this._caretIndex, anchor: this._selAnchor });
        const snap = this._tfUndoStack.pop();
        this._caretIndex = snap.caret;
        this._selAnchor = snap.anchor;
        if (typeof tf.onChange === 'function') tf.onChange({ text: snap.text });
      }
    } else if (cmd === 'Redo') {
      if (this._tfRedoStack.length > 0) {
        this._tfUndoStack.push({ text: chars.join(''), caret: this._caretIndex, anchor: this._selAnchor });
        const snap = this._tfRedoStack.pop();
        this._caretIndex = snap.caret;
        this._selAnchor = snap.anchor;
        if (typeof tf.onChange === 'function') tf.onChange({ text: snap.text });
      }
    } else if (cmd === 'Enter') {
      this._imeComposition = '';
      if (typeof tf.onReturn === 'function') tf.onReturn();
    } else if (cmd === 'Escape') {
      this.blurTextField();
      return;
    }
    this.scheduleRender();
  }

  blurTextField() {
    if (!this._focusedTextField) return;
    this._focusedTextField = null;
    this._imeComposition = '';
    this._tfDraggingSel = false;
    if (this.host && typeof this.host.blurIme === 'function') {
      this.host.blurIme();
    }
    this.scheduleRender();
  }

  hasFocusedTextField() {
    return !!this._focusedTextField;
  }

  getCaretRect() {
    return this._caretRect;
  }

  // ---- Component Reconciler ----
  _emitElement(tag, props, childrenFn) {
    if (tag === 'slot') {
      const slotFn = this._slotStack[this._slotStack.length - 1];
      if (slotFn) slotFn();
      return null;
    }

    if (typeof tag === 'function') {
      const parentPath = this._pathStack[this._pathStack.length - 1] || 'root';
      const counters = this._siblingCounters[this._siblingCounters.length - 1];
      const idx = counters ? (counters.c++) : 0;
      const keyPart = props.key !== undefined ? `k:${props.key}`
        : props.id !== undefined ? `i:${props.id}` : `n:${idx}`;
      const instKey = `${parentPath}/${tag.name || 'C'}[${keyPart}]`;
      this._seenKeys.add(instKey);

      let inst = this._instances.get(instKey);
      if (!inst) {
        inst = new tag(this, props, {});
        this._instances.set(instKey, inst);
        inst.onCreate();
      } else {
        const prev = inst.viewModel;
        inst.viewModel = props;
        inst.onViewModelUpdate(prev);
      }

      this._pathStack.push(instKey);
      this._siblingCounters.push({ c: 0 });
      this._slotStack.push(childrenFn);
      inst.onRender();
      this._slotStack.pop();
      this._siblingCounters.pop();
      this._pathStack.pop();
      return null;
    }

    const parentPath = this._pathStack[this._pathStack.length - 1] || 'root';
    const counters = this._siblingCounters[this._siblingCounters.length - 1];
    const idx = counters ? (counters.c++) : 0;
    const scrollKey = tag === 'scroll'
      ? `${parentPath}/scroll[${props.key ?? props.accessibilityId ?? idx}]`
      : null;

    const nodeAnimKey = `${parentPath}/${tag}[${props.key ?? props.accessibilityId ?? props.class ?? idx}]`;
    const node = {
      tag,
      props,
      children: [],
      frame: { x: 0, y: 0, width: 0, height: 0 },
      scrollKey,
      animKey: nodeAnimKey,
      contentHeight: 0,
    };

    if (tag === 'textfield' && this._focusedTextField && props.accessibilityId === this._focusedTextField.id) {
      this._focusedTextField.props = props;
    }

    if (this._stack.length === 0) {
      this.rootNode = node;
    } else {
      this._stack[this._stack.length - 1].children.push(node);
    }

    this._stack.push(node);
    this._pathStack.push(nodeAnimKey);
    this._siblingCounters.push({ c: 0 });
    if (childrenFn) childrenFn();
    this._siblingCounters.pop();
    this._pathStack.pop();
    this._stack.pop();
    return node;
  }

  renderTree() {
    if (!this.rootComponent) return;
    this._seenKeys.clear();
    this._stack = [];
    this._slotStack = [];
    this._siblingCounters = [{ c: 0 }];
    this._pathStack = ['root'];
    this.rootNode = null;

    setActiveValdiEngine(this);
    try {
      this.rootComponent.onRender();
    } finally {
      setActiveValdiEngine(null);
    }

    for (const [k, inst] of this._instances) {
      if (!this._seenKeys.has(k)) {
        inst._destroyed = true;
        inst.onDestroy();
        this._instances.delete(k);
      }
    }
    this._dirty = false;
  }

  // ---- PresentationLayer Springs ----
  _makeChan(val) {
    return { val, target: val, vel: 0, active: false, stiffness: 340, damping: 28 };
  }

  _updateChan(ch, target, animOpts) {
    if (Math.abs(target - ch.target) < 1e-4) return;
    ch.target = target;
    if (animOpts) {
      ch.stiffness = animOpts.stiffness;
      ch.damping = animOpts.damping;
      ch.active = true;
    } else if (!ch.active) {
      ch.val = target;
      ch.vel = 0;
    }
  }

  _syncPresentationTree(node, parentFrame, animOpts, hadTreeChange, seenAnimKeys) {
    const p = node.props;
    const f = node.frame;
    const key = node.animKey;
    seenAnimKeys.add(key);

    const lx = parentFrame ? (f.x - parentFrame.x) : f.x;
    const ly = parentFrame ? (f.y - parentFrame.y) : f.y;
    const bg = p.backgroundColor ? parseColorToLinear(p.backgroundColor, 1.0) : [0, 0, 0, 0];
    const op = p.opacity ?? 1.0;
    const sx = p.scaleX ?? 1.0;
    const sy = p.scaleY ?? 1.0;
    const tx = p.translationX ?? 0.0;
    const ty = p.translationY ?? 0.0;

    let pres = this._presMap.get(key);
    if (!pres) {
      pres = {
        lx: this._makeChan(lx), ly: this._makeChan(ly),
        w: this._makeChan(f.width), h: this._makeChan(f.height),
        sx: this._makeChan(sx), sy: this._makeChan(sy),
        tx: this._makeChan(tx), ty: this._makeChan(ty),
        op: this._makeChan(op),
        press: { val: 0, target: 0, vel: 0, active: false, stiffness: 460, damping: 21 },
        lens: { val: 0, target: 0, vel: 0, active: false, stiffness: 360, damping: 22 },
        r: this._makeChan(bg[0]), g: this._makeChan(bg[1]), b: this._makeChan(bg[2]), a: this._makeChan(bg[3]),
      };
      this._presMap.set(key, pres);
    } else if (hadTreeChange || animOpts) {
      this._updateChan(pres.lx, lx, animOpts);
      this._updateChan(pres.ly, ly, animOpts);
      this._updateChan(pres.w, f.width, animOpts);
      this._updateChan(pres.h, f.height, animOpts);
      this._updateChan(pres.sx, sx, animOpts);
      this._updateChan(pres.sy, sy, animOpts);
      this._updateChan(pres.tx, tx, animOpts);
      this._updateChan(pres.ty, ty, animOpts);
      this._updateChan(pres.op, op, animOpts);
      this._updateChan(pres.r, bg[0], animOpts);
      this._updateChan(pres.g, bg[1], animOpts);
      this._updateChan(pres.b, bg[2], animOpts);
      this._updateChan(pres.a, bg[3], animOpts);
    } else {
      if (!pres.lx.active) pres.lx.val = pres.lx.target = lx;
      if (!pres.ly.active) pres.ly.val = pres.ly.target = ly;
      if (!pres.w.active) pres.w.val = pres.w.target = f.width;
      if (!pres.h.active) pres.h.val = pres.h.target = f.height;
    }

    for (const c of node.children) {
      this._syncPresentationTree(c, f, animOpts, hadTreeChange, seenAnimKeys);
    }
  }

  _stepPresentationSprings(dtSec) {
    // Never slow-motion springs on 20-30fps devices: allow up to 80ms real-time step with adaptive sub-steps!
    const dt = Math.min(0.08, Math.max(0.001, dtSec));
    const subSteps = Math.max(4, Math.ceil(dt / 0.005));
    const h = dt / subSteps;
    let anyActive = false;
    let activeCount = 0;

    for (const pres of this._presMap.values()) {
      for (const ch of [pres.lx, pres.ly, pres.w, pres.h, pres.sx, pres.sy, pres.tx, pres.ty, pres.op, pres.press, pres.lens, pres.r, pres.g, pres.b, pres.a]) {
        if (!ch || !ch.active) continue;
        for (let s = 0; s < subSteps; s++) {
          const disp = ch.val - ch.target;
          const acc = -ch.stiffness * disp - ch.damping * ch.vel;
          ch.vel += acc * h;
          ch.val += ch.vel * h;
        }
        if (Math.abs(ch.val - ch.target) < 0.015 && Math.abs(ch.vel) < 0.25) {
          ch.val = ch.target;
          ch.vel = 0;
          ch.active = false;
        } else {
          anyActive = true;
          activeCount++;
        }
      }
    }
    this._activeSpringCount = activeCount;
    return anyActive;
  }

  // ---- Flexbox Layout Engine ----
  _resolveDim(val, parentSize) {
    if (typeof val === 'number' && isFinite(val)) return val;
    if (typeof val === 'string' && val.endsWith('%') && isFinite(parentSize)) {
      return (parseFloat(val) / 100) * parentSize;
    }
    return undefined;
  }

  _padding(p) {
    return {
      l: p.paddingLeft ?? p.paddingHorizontal ?? p.padding ?? 0,
      r: p.paddingRight ?? p.paddingHorizontal ?? p.padding ?? 0,
      t: p.paddingTop ?? p.paddingVertical ?? p.padding ?? 0,
      b: p.paddingBottom ?? p.paddingVertical ?? p.padding ?? 0,
    };
  }

  _margin(p) {
    return {
      l: p.marginLeft ?? p.marginHorizontal ?? p.margin ?? 0,
      r: p.marginRight ?? p.marginHorizontal ?? p.margin ?? 0,
      t: p.marginTop ?? p.marginVertical ?? p.margin ?? 0,
      b: p.marginBottom ?? p.marginVertical ?? p.margin ?? 0,
    };
  }

  _measureIntrinsic(node, availW) {
    const p = node.props;
    const pad = this._padding(p);
    const maxW = this._resolveDim(p.maxWidth, availW);
    const expW = this._resolveDim(p.width, availW);
    const expH = this._resolveDim(p.height, Infinity);
    const effW = expW !== undefined ? expW : (maxW !== undefined ? Math.min(availW, maxW) : availW);

    if (node.tag === 'label') {
      const m = this.host.measureText(
        p.value ?? '', p.font,
        Math.max(10, effW - pad.l - pad.r),
        p.numberOfLines ?? 1
      );
      let w = expW ?? Math.min(effW, m.width + pad.l + pad.r);
      let h = expH ?? (m.height + pad.t + pad.b);
      if (p.minWidth) w = Math.max(w, p.minWidth);
      if (p.minHeight) h = Math.max(h, p.minHeight);
      return { w, h };
    }
    if (node.tag === 'image') return { w: expW ?? p.minWidth ?? 20, h: expH ?? p.minHeight ?? 20 };
    if (node.tag === 'textfield') return { w: expW ?? effW, h: expH ?? p.minHeight ?? 48 };
    if (node.tag === 'scroll') return { w: expW ?? effW, h: expH ?? p.minHeight ?? 200 };

    const innerW = Math.max(0, effW - pad.l - pad.r);
    const isRow = p.flexDirection === 'row';
    const gap = p.gap ?? 0;
    const flowKids = node.children.filter((c) => c.props.position !== 'absolute');

    let contentW = 0;
    let contentH = 0;

    if (isRow && p.flexWrap === 'wrap') {
      let lineW = 0, lineH = 0;
      for (const c of flowKids) {
        const cm = this._margin(c.props);
        const sz = this._measureIntrinsic(c, innerW);
        const cw = sz.w + cm.l + cm.r;
        const ch = sz.h + cm.t + cm.b;
        if (lineW > 0 && lineW + gap + cw > innerW) {
          contentW = Math.max(contentW, lineW);
          contentH += lineH + gap;
          lineW = cw; lineH = ch;
        } else {
          lineW = lineW > 0 ? lineW + gap + cw : cw;
          lineH = Math.max(lineH, ch);
        }
      }
      contentW = Math.max(contentW, lineW);
      contentH += lineH;
    } else if (isRow) {
      let count = 0;
      for (const c of flowKids) {
        const cm = this._margin(c.props);
        const sz = this._measureIntrinsic(c, innerW);
        contentW += sz.w + cm.l + cm.r + (count > 0 ? gap : 0);
        contentH = Math.max(contentH, sz.h + cm.t + cm.b);
        count++;
      }
    } else {
      let count = 0;
      for (const c of flowKids) {
        const cm = this._margin(c.props);
        const sz = this._measureIntrinsic(c, Math.max(0, innerW - cm.l - cm.r));
        contentW = Math.max(contentW, sz.w + cm.l + cm.r);
        contentH += sz.h + cm.t + cm.b + (count > 0 ? gap : 0);
        count++;
      }
    }

    let w = expW ?? (contentW + pad.l + pad.r);
    let h = expH ?? (contentH + pad.t + pad.b);
    if (p.minWidth) w = Math.max(w, p.minWidth);
    if (p.minHeight) h = Math.max(h, p.minHeight);
    if (maxW !== undefined) w = Math.min(w, maxW);
    return { w, h };
  }

  _layoutNode(node, x, y, availW, availH) {
    const p = node.props;
    const prevW = node.frame.width;
    const prevH = node.frame.height;
    node.frame = { x, y, width: availW, height: availH };

    if (typeof p.onLayout === 'function' && (Math.abs(availW - prevW) >= 0.5 || Math.abs(availH - prevH) >= 0.5)) {
      p.onLayout({ x, y, width: availW, height: availH });
    }
    if (node.children.length === 0) return;

    const pad = this._padding(p);
    const innerX = x + pad.l;
    let innerY = y + pad.t;
    const innerW = Math.max(0, availW - pad.l - pad.r);
    const innerH = Math.max(0, availH - pad.t - pad.b);

    let scrollSt = null;
    if (node.tag === 'scroll') {
      scrollSt = this._scrollStates.get(node.scrollKey);
      if (!scrollSt) {
        scrollSt = { y: 0, targetY: 0, maxY: 0, contentH: 0, lastWheelMs: 0 };
        this._scrollStates.set(node.scrollKey, scrollSt);
      }
      // NOTE: scrollSt.y is applied as an O(1) camera offset in _emitNode & _findDeepest (never triggers relayout!)
    }

    const flowKids = [];
    const absKids = [];
    for (const c of node.children) {
      if (c.props.position === 'absolute') absKids.push(c);
      else flowKids.push(c);
    }

    const isRow = p.flexDirection === 'row';
    const gap = p.gap ?? 0;

    if (isRow && p.flexWrap === 'wrap') {
      let cx = 0, cy = 0, lineH = 0;
      for (const c of flowKids) {
        const cm = this._margin(c.props);
        const sz = this._measureIntrinsic(c, innerW);
        const cw = this._resolveDim(c.props.width, innerW) ?? sz.w;
        const ch = this._resolveDim(c.props.height, innerH) ?? sz.h;
        if (cx > 0 && cx + gap + cm.l + cw + cm.r > innerW) {
          cx = 0; cy += lineH + gap; lineH = 0;
        }
        const ox = cx > 0 ? cx + gap : 0;
        this._layoutNode(c, innerX + ox + cm.l, innerY + cy + cm.t, cw, ch);
        cx = ox + cm.l + cw + cm.r;
        lineH = Math.max(lineH, cm.t + ch + cm.b);
      }
    } else {
      const mainSize = isRow ? innerW : innerH;
      const crossSize = isRow ? innerH : innerW;
      const totalGaps = flowKids.length > 1 ? gap * (flowKids.length - 1) : 0;

      let fixedMain = totalGaps;
      let totalGrow = 0;
      let totalShrink = 0;

      const meta = flowKids.map((c) => {
        const cp = c.props;
        const cm = this._margin(cp);
        const mStart = isRow ? cm.l : cm.t;
        const mEnd = isRow ? cm.r : cm.b;
        const grow = cp.flexGrow ?? 0;
        const shrink = cp.flexShrink ?? 0;
        const expMain = isRow ? this._resolveDim(cp.width, innerW) : this._resolveDim(cp.height, innerH);
        const expCross = isRow ? this._resolveDim(cp.height, innerH) : this._resolveDim(cp.width, innerW);
        const maxCross = isRow ? this._resolveDim(cp.maxHeight, innerH) : this._resolveDim(cp.maxWidth, innerW);

        let basis;
        if (cp.flexBasis !== undefined) {
          basis = this._resolveDim(cp.flexBasis, mainSize) ?? 0;
        } else if (expMain !== undefined) {
          basis = expMain;
        } else if (grow > 0 && !isRow && node.tag !== 'scroll') {
          basis = 0;
        } else {
          const measW = isRow ? innerW : Math.min(innerW - cm.l - cm.r, maxCross ?? innerW);
          const sz = this._measureIntrinsic(c, Math.max(0, measW));
          basis = isRow ? sz.w : sz.h;
        }
        fixedMain += mStart + mEnd + basis;
        totalGrow += grow;
        totalShrink += shrink;
        return { c, cp, cm, mStart, mEnd, grow, shrink, basis, expCross, maxCross };
      });

      const freeMain = mainSize - fixedMain;
      let cursor = 0;
      let spaceBetween = 0;
      if (totalGrow === 0 && freeMain > 0 && node.tag !== 'scroll') {
        if (p.justifyContent === 'center') cursor = freeMain * 0.5;
        else if (p.justifyContent === 'flex-end') cursor = freeMain;
        else if (p.justifyContent === 'space-between' && meta.length > 1) {
          spaceBetween = freeMain / (meta.length - 1);
        }
      }

      for (let i = 0; i < meta.length; i++) {
        const m = meta[i];
        let cMain = m.basis;
        if (freeMain > 0 && totalGrow > 0 && m.grow > 0 && node.tag !== 'scroll') {
          cMain += (freeMain * m.grow) / totalGrow;
        } else if (freeMain < 0 && totalShrink > 0 && m.shrink > 0 && isRow) {
          cMain = Math.max(m.cp.minWidth ?? 0, cMain + (freeMain * m.shrink) / totalShrink);
        }

        const cMarginCross = isRow ? (m.cm.t + m.cm.b) : (m.cm.l + m.cm.r);
        let cCross;
        const align = m.cp.alignSelf ?? p.alignItems ?? 'stretch';
        if (m.expCross !== undefined) {
          cCross = m.expCross;
        } else if (align === 'stretch' && !isRow) {
          cCross = Math.max(0, crossSize - cMarginCross);
        } else if (align === 'stretch' && isRow && m.c.tag !== 'label') {
          cCross = Math.max(0, crossSize - cMarginCross);
        } else {
          const sz = this._measureIntrinsic(m.c, isRow ? cMain : Math.max(0, crossSize - cMarginCross));
          cCross = isRow ? sz.h : sz.w;
        }
        if (m.maxCross !== undefined) cCross = Math.min(cCross, m.maxCross);
        if (!isRow && m.cp.minWidth) cCross = Math.max(cCross, m.cp.minWidth);
        if (isRow && m.cp.minHeight) cCross = Math.max(cCross, m.cp.minHeight);

        if (isRow && m.c.tag === 'label' && m.expCross === undefined) {
          const sz = this._measureIntrinsic(m.c, cMain);
          cCross = sz.h;
        }

        let crossOff = isRow ? m.cm.t : m.cm.l;
        if (align === 'center') crossOff = (crossSize - cCross) * 0.5;
        else if (align === 'flex-end') crossOff = crossSize - cCross - (isRow ? m.cm.b : m.cm.r);

        const cx = isRow ? (innerX + cursor + m.mStart) : (innerX + crossOff);
        const cy = isRow ? (innerY + crossOff) : (innerY + cursor + m.mStart);
        const cw = isRow ? cMain : cCross;
        const ch = isRow ? cCross : cMain;

        this._layoutNode(m.c, cx, cy, cw, ch);
        cursor += m.mStart + cMain + m.mEnd + (i < meta.length - 1 ? gap + spaceBetween : 0);
      }

      if (scrollSt) {
        scrollSt.contentH = cursor + pad.t + pad.b;
        scrollSt.maxY = Math.max(0, scrollSt.contentH - availH);
        node.contentHeight = scrollSt.contentH;
      }
    }

    for (const c of absKids) {
      const cp = c.props;
      const top = this._resolveDim(cp.top, availH);
      const bottom = this._resolveDim(cp.bottom, availH);
      const left = this._resolveDim(cp.left, availW);
      const right = this._resolveDim(cp.right, availW);
      let cw = this._resolveDim(cp.width, availW);
      let ch = this._resolveDim(cp.height, availH);

      if (cw === undefined && left !== undefined && right !== undefined) cw = Math.max(0, availW - left - right);
      if (ch === undefined && top !== undefined && bottom !== undefined) ch = Math.max(0, availH - top - bottom);

      if (cw === undefined || ch === undefined) {
        const sz = this._measureIntrinsic(c, cw ?? availW);
        if (cw === undefined) cw = sz.w;
        if (ch === undefined) ch = sz.h;
      }
      if (cp.maxWidth !== undefined) cw = Math.min(cw, this._resolveDim(cp.maxWidth, availW) ?? cw);

      let cx;
      if (left !== undefined) cx = x + left;
      else if (right !== undefined) cx = x + availW - right - cw;
      else {
        const hAlign = isRow ? (p.justifyContent ?? 'flex-start') : (cp.alignSelf ?? p.alignItems ?? 'flex-start');
        cx = x + (hAlign === 'center' ? (availW - cw) * 0.5 : hAlign === 'flex-end' ? (availW - cw) : 0);
      }

      let cy;
      if (top !== undefined) cy = y + top;
      else if (bottom !== undefined) cy = y + availH - bottom - ch;
      else {
        const vAlign = isRow ? (cp.alignSelf ?? p.alignItems ?? 'flex-start') : (p.justifyContent ?? 'flex-start');
        cy = y + (vAlign === 'center' ? (availH - ch) * 0.5 : vAlign === 'flex-end' ? (availH - ch) : 0);
      }
      this._layoutNode(c, cx, cy, cw, ch);
    }
  }

  // ---- Unified Pointer, Drag, & Wheel Dispatch ----
  dispatchPointerDown(px, py) {
    this._pointerDownPos = { x: px, y: py, time: performance.now() };
    this._activeDrag = null;
    this._activeTouchNode = null;
    if (!this.rootNode) return;

    const hitPress = this._findDeepest(this.rootNode, px, py, (n) =>
      n.tag === 'glass' || n.props.class === 'oc-pill-button' || n.props.class === 'oc-toggle-track'
    );
    if (hitPress) {
      this._pressedGlassKey = hitPress.animKey;
      const pr = this._presMap.get(hitPress.animKey);
      if (pr && pr.press) {
        pr.press.target = 1.0;
        pr.press.stiffness = 460;
        pr.press.damping = 21; // Juicy slightly underdamped Apple 26 glass swell!
        pr.press.active = true;
      }
      this._needsRender = true;
    }

    const hitDrag = this._findDeepest(this.rootNode, px, py, (n) => typeof n.props.onDrag === 'function');
    if (hitDrag) {
      this._activeDrag = { node: hitDrag, startX: px, startY: py, lastX: px, lastTime: performance.now() };
      if (hitDrag.children && hitDrag.children.some((c) => c.props && c.props.class === 'oc-tab-indicator')) {
        this._activeTabBarPress = true;
        this._tabScrubNode = hitDrag;
        this._tabScrubX = px - hitDrag.frame.x;
        this._tabScrubDragging = false;
        this._needsRender = true;
      }
    }

    const hitTouch = this._findDeepest(this.rootNode, px, py, (n) =>
      typeof n.props.onTouchStart === 'function' || typeof n.props.onDrag === 'function' || n.tag === 'textfield'
    );
    if (hitTouch) {
      this._activeTouchNode = hitTouch;
      if (typeof hitTouch.props.onTouchStart === 'function') {
        hitTouch.props.onTouchStart({ x: px - hitTouch.frame.x, y: py - hitTouch.frame.y });
      }
      if (hitTouch.tag === 'textfield' && hitTouch.props.enabled !== false) {
        const isSameTf = this._focusedTextField && this._focusedTextField.id === hitTouch.props.accessibilityId;
        this._focusedTextField = { id: hitTouch.props.accessibilityId, props: hitTouch.props, frame: hitTouch.frame };
        this._imeComposition = '';
        this._lastInputTime = this._lastTimeSec;
        if (!isSameTf) {
          this._tfScrollX = 0;
          this._tfUndoStack = [];
          this._tfRedoStack = [];
        }
        const nowMs = performance.now();
        const isDoubleClick = isSameTf && (nowMs - this._tfLastClickMs < 320);
        this._tfLastClickMs = nowMs;
        if (isDoubleClick) {
          this._selAnchor = 0;
          this._caretIndex = Array.from(String(hitTouch.props.value ?? '')).length;
          this._tfDraggingSel = false;
        } else {
          const hitIdx = this._tfHitCharIndex(hitTouch.props, px - hitTouch.frame.x);
          this._caretIndex = hitIdx;
          this._selAnchor = hitIdx;
          this._tfDraggingSel = true;
        }
        if (this.host && typeof this.host.focusIme === 'function') {
          this.host.focusIme({
            frame: hitTouch.frame,
            contentType: hitTouch.props.contentType || 'text',
            value: String(hitTouch.props.value ?? ''),
          });
        }
        this.scheduleRender();
      } else if (this._focusedTextField) {
        this.blurTextField();
      }
    } else if (this._focusedTextField) {
      this.blurTextField();
    }
  }

  dispatchPointerMove(px, py) {
    if (this._tfDraggingSel && this._focusedTextField) {
      const f = this._focusedTextField.frame;
      this._caretIndex = this._tfHitCharIndex(this._focusedTextField.props, px - f.x);
      this._lastInputTime = this._lastTimeSec;
      this._needsRender = true;
      return;
    }
    if (!this._activeDrag) return;
    const d = this._activeDrag;
    const f = d.node.frame;
    const now = performance.now();
    const dt = Math.max(0.004, (now - d.lastTime) / 1000);
    const vx = (px - d.lastX) / dt;
    d.lastX = px;
    d.lastTime = now;
    if (this._activeTabBarPress && this._tabScrubNode === d.node) {
      this._tabScrubX = px - f.x;
      if (Math.abs(px - d.startX) > 4) this._tabScrubDragging = true;
      this._tabScrubVel = vx;
    }
    d.node.props.onDrag({
      x: px - f.x,
      y: py - f.y,
      deltaX: px - d.startX,
      deltaY: py - d.startY,
      velocityX: vx,
      state: 1,
    });
    this._needsRender = true;
  }

  dispatchPointerUp(px, py) {
    this._tfDraggingSel = false;
    if (this._activeTabBarPress) {
      this._activeTabBarPress = false;
      this._tabScrubDragging = false;
      this._tabScrubNode = null;
      this._needsRender = true;
    }
    if (this._pressedGlassKey) {
      const pr = this._presMap.get(this._pressedGlassKey);
      if (pr && pr.press) {
        pr.press.target = 0.0;
        pr.press.stiffness = 380;
        pr.press.damping = 19; // Tactile rebound bounce!
        pr.press.active = true;
      }
      this._pressedGlassKey = null;
    }
    if (this._activeDrag) {
      const d = this._activeDrag;
      const f = d.node.frame;
      d.node.props.onDrag({
        x: px - f.x,
        y: py - f.y,
        deltaX: px - d.startX,
        deltaY: py - d.startY,
        velocityX: 0,
        state: 2,
      });
    }
    if (this._activeTouchNode && typeof this._activeTouchNode.props.onTouchEnd === 'function') {
      this._activeTouchNode.props.onTouchEnd();
    }
    const dist = this._pointerDownPos
      ? Math.hypot(px - this._pointerDownPos.x, py - this._pointerDownPos.y)
      : 999;
    if (dist < 10 && this.rootNode) {
      const tapNode = this._findDeepest(this.rootNode, px, py, (n) => typeof n.props.onTap === 'function');
      if (tapNode) {
        tapNode.props.onTap({ x: px - tapNode.frame.x, y: py - tapNode.frame.y });
      }
    }
    this._activeDrag = null;
    this._activeTouchNode = null;
    this._pointerDownPos = null;
    this._needsRender = true;
  }

  dispatchWheel(px, py, deltaY) {
    if (!this.rootNode) return;
    const scrollNode = this._findDeepest(
      this.rootNode, px, py,
      (n) => n.tag === 'scroll' && n.props.scrollEnabled !== false
    );
    if (!scrollNode) return;
    const st = this._scrollStates.get(scrollNode.scrollKey);
    if (!st) return;
    let d = deltaY;
    if ((st.targetY < 0 && d < 0) || (st.targetY > st.maxY && d > 0)) {
      const over = st.targetY < 0 ? -st.targetY : (st.targetY - st.maxY);
      const L = Math.max(120, scrollNode.frame.height);
      const resist = 1.0 / (1.0 + (over * 0.55) / (L * 0.25));
      d *= resist;
    }
    st.targetY = Math.max(-140, Math.min(st.maxY + 140, st.targetY + d));
    st.lastWheelMs = performance.now();
    this._needsRender = true;
    if (this.host && typeof this.host.requestFrame === 'function') {
      this.host.requestFrame();
    }
  }

  _findDeepest(node, px, py, predicate) {
    const f = node.frame;
    const ext = node.props.touchAreaExtension ?? 0;
    if (node.props.touchEnabled === false) return null;
    const inBounds = px >= f.x - ext && py >= f.y - ext && px <= f.x + f.width + ext && py <= f.y + f.height + ext;
    if (!inBounds && node.props.position !== 'absolute') {
      if (node.tag === 'scroll' || node.props.slowClipping) return null;
    }
    let kids = node.children;
    if (kids.length > 1) {
      let hasZ = false;
      for (let i = 0; i < kids.length; i++) {
        if (kids[i].props.zIndex) { hasZ = true; break; }
      }
      if (hasZ) kids = [...kids].sort((a, b) => (a.props.zIndex ?? 0) - (b.props.zIndex ?? 0));
    }
    const scrollOffY = (node.tag === 'scroll' && this._scrollStates.has(node.scrollKey))
      ? this._scrollStates.get(node.scrollKey).y : 0;
    for (let i = kids.length - 1; i >= 0; i--) {
      const hit = this._findDeepest(kids[i], px, py + scrollOffY, predicate);
      if (hit) return hit;
    }
    if (inBounds && predicate(node)) return node;
    return null;
  }

  // ---- Unified Scene Emitter (Calls ONLY the 8 Contract B ISceneSink Primitives!) ----
  emitToScene(sink, darkMode = false, timeSec = 0) {
    if (!this.rootNode) return;
    this._glassCount = 0;
    this._mergeGroupSeq = 0;
    // Report primary scroll offset to RHI for 120Hz Kawase Texel Snapping
    if (typeof sink.setScrollOffset === 'function') {
      let activeScrollY = 0;
      for (const st of this._scrollStates.values()) {
        if (Math.abs(st.y) > Math.abs(activeScrollY)) activeScrollY = st.y;
      }
      sink.setScrollOffset(activeScrollY);
    }
    this._emitNode(this.rootNode, null, 1.0, 0, 0, sink, darkMode, timeSec);
  }

  _emitNode(node, parentPos, parentAlpha, ox, oy, sink, darkMode, timeSec) {
    const p = node.props;
    const f = node.frame;
    const pres = this._presMap.get(node.animKey);

    const alpha = parentAlpha * (pres ? Math.max(0, Math.min(1, pres.op.val)) : (p.opacity ?? 1.0));
    if (alpha <= 0.004) return;

    const tx = ox + (pres ? pres.tx.val : (p.translationX ?? 0));
    const ty = oy + (pres ? pres.ty.val : (p.translationY ?? 0));
    let sx = pres ? pres.sx.val : (p.scaleX ?? 1.0);
    let sy = pres ? pres.sy.val : (p.scaleY ?? 1.0);

    const baseX = parentPos ? (parentPos.x + (pres ? pres.lx.val : (f.x - parentPos.modelX))) : (pres ? pres.lx.val : f.x);
    const baseY = parentPos ? (parentPos.y + (pres ? pres.ly.val : (f.y - parentPos.modelY))) : (pres ? pres.ly.val : f.y);
    const baseW = pres ? Math.max(0, pres.w.val) : f.width;
    const baseH = pres ? Math.max(0, pres.h.val) : f.height;

    const isTabIndicator = p.class === 'oc-tab-indicator';
    const isSlidingPill = isTabIndicator || p.class === 'oc-toggle-knob';
    // Continuous finger-tracking during TabBar horizontal scrubbing (with Apple c=0.55 edge rubber-band!)
    if (isTabIndicator && pres && this._tabScrubDragging && this._tabScrubNode && parentPos) {
      const trackW = this._tabScrubNode.frame.width;
      const maxX = Math.max(0, trackW - baseW);
      let rawX = this._tabScrubX - baseW * 0.5;
      if (rawX < 0) {
        const d = -rawX;
        rawX = -(d * 0.55 * 60) / (d * 0.55 + 60);
      } else if (rawX > maxX) {
        const d = rawX - maxX;
        rawX = maxX + (d * 0.55 * 60) / (d * 0.55 + 60);
      }
      pres.lx.val = rawX;
      pres.lx.vel = (this._tabScrubVel || 0) * 0.35;
      pres.lx.active = true;
    }
    if (isSlidingPill && pres && pres.lx.active) {
      const stretch = Math.min(0.10, Math.abs(pres.lx.vel) * 0.00014);
      sx *= (1.0 + stretch);
      sy /= (1.0 + stretch * 0.50);
    }

    // Apple iOS 26 Liquid Lens state machine for TabBar indicator:
    // Lifts crisply while pressed or mid-flight, settles CONCURRENTLY as it approaches the target (never waits serially!)
    let tabLensLift = 0.0;
    if (isTabIndicator && pres && pres.lens) {
      const isMidFlight = pres.lx.active && Math.abs(pres.lx.val - pres.lx.target) > 16.0;
      const isTabPressed = Boolean(this._activeTabBarPress);
      const wantLens = (isMidFlight || isTabPressed) ? 1.0 : 0.0;
      if (pres.lens.target !== wantLens) {
        pres.lens.target = wantLens;
        pres.lens.stiffness = wantLens > 0.5 ? 620 : 540;
        pres.lens.damping = wantLens > 0.5 ? 32 : 34;
        pres.lens.active = true;
      }
      tabLensLift = Math.max(0.0, Math.min(1.08, pres.lens.val));
    }

    const pressVal = (pres && pres.press) ? Math.max(-0.25, pres.press.val) : 0.0;
    if (Math.abs(pressVal) > 0.001 && (node.tag === 'glass' || p.class === 'oc-pill-button' || p.class === 'oc-toggle-track')) {
      // Apple 26 Tactile Press Swell (swells UP toward finger instead of flat dimming!)
      const swell = 1.0 + (node.tag === 'glass' ? 0.036 : 0.045) * pressVal;
      sx *= swell;
      sy *= swell;
    }

    const w = baseW * sx;
    const h = baseH * sy;
    const x = baseX + tx + (baseW - w) * 0.5;
    const y = baseY + ty + (baseH - h) * 0.5;

    const retainedScroll = typeof sink.beginScrollLayer === 'function';
    if (!retainedScroll && (y > this._lastViewportH + 80 || y + h < -80 || x > this._lastViewportW + 80 || x + w < -80)) {
      if (node.children.length === 0) return;
    }

    const radius = p.borderRadius ?? 0;

    // 1. Box Shadow -> Dual-layer Apple 26 Gaussian Soft Shadow
    // (Skip for <glass> since glass_bg_fs renders the integrated Apple Colored Transmissive Glass Shadow!)
    if (p.boxShadow && node.tag !== 'glass') {
      const sh = parseBoxShadow(p.boxShadow);
      if (sh) {
        const aBase = Math.min(0.65, darkMode ? Math.pow(sh.color[3], 0.78) : (sh.color[3] * 1.15)) * alpha;
        sink.pushShadow(x + sh.dx, y, w, h, radius, sh.blur * 1.15, sh.dy, [sh.color[0], sh.color[1], sh.color[2], aBase * 0.72], 4.0);
        sink.pushShadow(x + sh.dx, y, w, h, radius, Math.max(1.8, sh.blur * 0.32), sh.dy * 0.35, [sh.color[0], sh.color[1], sh.color[2], aBase * 0.42], 4.0);
      }
    }

    // 0. <mesh-backdrop> -> OKLab 3x3 Fluid MeshGradient Wallpaper
    if (node.tag === 'mesh-backdrop') {
      if (typeof sink.setMeshGradient === 'function' && p.palette && p.points) {
        sink.setMeshGradient(p.palette, p.points);
      } else if (p.fallbackColor) {
        sink.pushRect(x, y, w, h, 0, parseColorToLinear(p.fallbackColor, alpha), 4.0, null, 0);
      }
      const myPos = { x: baseX, y: baseY, modelX: f.x, modelY: f.y };
      for (const c of node.children) this._emitNode(c, myPos, alpha, tx, ty, sink, darkMode, timeSec);
      return;
    }

    // 0B. <var-blur> -> Apple 4-Tap Diagonal Progressive Variable Blur
    if (node.tag === 'var-blur') {
      if (typeof sink.pushVarBlur === 'function') {
        const tint = p.tintColor ? parseColorToLinear(p.tintColor, alpha) : [0, 0, 0, 0];
        const gs = p.direction === 'bottom' ? [0, 1] : [0, 0];
        const ge = p.direction === 'bottom' ? [0, 0] : [0, 1];
        sink.pushVarBlur(x, y, w, h, p.maxBlurLod ?? 2.0, tint, gs, ge, radius);
      }
      return;
    }

    // 0C. <jfa-glass> -> Arbitrary-Shape Subpixel JFA Liquid Glass + Dual-Layer Brim Outline
    if (node.tag === 'jfa-glass') {
      if (typeof sink.pushJfaGlass === 'function') {
        const tint = p.glassTintColor ? parseColorToLinear(p.glassTintColor, alpha) : [0.95, 0.98, 1.0, 0.14 * alpha];
        sink.pushJfaGlass(x, y, w, h, {
          bevel: p.glassBevel ?? 18,
          refract: p.glassRefract ?? 26,
          blurLod: p.glassBlurLod ?? 0.55,
          rim: p.glassRim ?? 1.25,
          sat: p.glassSat ?? 1.62,
          edr: p.glassEdr ?? 1.75,
          lift: p.glassLift ?? 0.03,
          tint,
        });
      }
      return;
    }

    // 2A. <glass-group> -> Contiguous multi-pill smooth-union
    if (node.tag === 'glass-group') {
      const glassKids = node.children.filter((c) => c.tag === 'glass');
      const isNested = p.glassNested !== undefined ? !!p.glassNested : ((this._glassDepth || 0) > 0);
      this._glassCount += glassKids.length;
      const mergeGroupId = p.mergeGroup === 0 ? 0 : (p.mergeGroup || (++this._mergeGroupSeq));
      const myPos = { x: baseX, y: baseY, modelX: f.x, modelY: f.y };
      const configs = glassKids.map((c) => {
        const cp = c.props;
        const cf = c.frame;
        const cpres = this._presMap.get(c.animKey);
        const cx = myPos.x + (cpres ? cpres.lx.val : (cf.x - myPos.modelX)) + tx + (cpres ? cpres.tx.val : (cp.translationX ?? 0));
        const cy = myPos.y + (cpres ? cpres.ly.val : (cf.y - myPos.modelY)) + ty + (cpres ? cpres.ty.val : (cp.translationY ?? 0));
        const cw = cpres ? Math.max(0, cpres.w.val) : cf.width;
        const ch = cpres ? Math.max(0, cpres.h.val) : cf.height;
        const ctint = cp.glassTintColor
          ? parseColorToLinear(cp.glassTintColor, alpha)
          : (darkMode ? [0.06, 0.08, 0.14, 0.22 * alpha] : [0.97, 0.98, 1.0, 0.20 * alpha]);
        return {
          x: cx, y: cy, w: cw, h: ch,
          radius: cp.borderRadius || Math.min(cw, ch) * 0.5,
          bevel: cp.glassBevel ?? Math.min(20, Math.min(cw, ch) * 0.36),
          innerBevel: cp.glassInnerBevel ?? 4.5,
          refract: cp.glassRefract ?? (darkMode ? 22.0 : 20.0),
          blurLod: cp.glassBlurLod ?? 1.15,
          tint: ctint,
          rim: cp.glassRim ?? (darkMode ? 1.12 : 1.08),
          sat: cp.glassSat ?? (darkMode ? 1.52 : 1.45),
          lift: cp.glassLift ?? (darkMode ? 0.024 : 0.030),
          edr: cp.glassEdr ?? (darkMode ? 1.65 : 1.52),
          innerShadow: cp.glassInnerShadow ?? (darkMode ? 0.22 : 0.12),
          outerStroke: cp.glassOuterStroke ?? (darkMode ? 0.14 : 0.18),
          nested: cp.glassNested !== undefined ? !!cp.glassNested : isNested,
          profileMode: cp.glassProfileMode ?? 0,
          frostGrain: cp.glassFrostGrain ?? 0,
          zeroDispersion: !!cp.glassZeroDispersion,
          mergeGroup: mergeGroupId,
          velX: cp.glassVelX ?? 0,
          velY: cp.glassVelY ?? 0,
          squircleN: cp.squircleN ?? 4.0,
        };
      });
      const grp = sink.pushGlassGroupBg(configs);
      this._glassDepth = (this._glassDepth || 0) + 1;
      for (const c of node.children) {
        if (c.tag === 'glass') {
          const cf = c.frame;
          const cp = c.props;
          const cpres = this._presMap.get(c.animKey);
          const cx = myPos.x + (cpres ? cpres.lx.val : (cf.x - myPos.modelX));
          const cy = myPos.y + (cpres ? cpres.ly.val : (cf.y - myPos.modelY));
          const ctx = tx + (cpres ? cpres.tx.val : (cp.translationX ?? 0));
          const cty = ty + (cpres ? cpres.ty.val : (cp.translationY ?? 0));
          const cPos = { x: cx, y: cy, modelX: cf.x, modelY: cf.y };
          for (const gc of c.children) this._emitNode(gc, cPos, alpha, ctx, cty, sink, darkMode, timeSec);
        } else {
          this._emitNode(c, myPos, alpha, tx, ty, sink, darkMode, timeSec);
        }
      }
      this._glassDepth = Math.max(0, (this._glassDepth || 1) - 1);
      if (grp.offset >= 0) sink.pushGlassFg(grp.offset, grp.count);
      return;
    }

    // 2B. <glass> -> Two-Layer Liquid Glass
    let glassIdx = -1;
    if (node.tag === 'glass') {
      const isNested = p.glassNested !== undefined ? !!p.glassNested : ((this._glassDepth || 0) > 0);
      this._glassCount++;
      // Deterministic Subsurface Backlight Emission (rendered into backdrop BEFORE glassBg captures!)
      // Gives glass slabs controllable Apple Keynote / visionOS internal backlit glow with ZERO frame-feedback bugs.
      if (!isNested && Array.isArray(p.glassBacklights) && p.glassBacklights.length > 0) {
        sink.pushClip(x, y, w, h, radius || 28, p.squircleN ?? 4.0);
        for (let bi = 0; bi < p.glassBacklights.length; bi++) {
          const bl = p.glassBacklights[bi];
          if (!bl || !bl.color || (bl.opacity ?? 1) <= 0.004) continue;
          const raw = parseColorToLinear(bl.color, 1.0);
          // Apple-authentic state-driven subsurface glow: slow organic drift + gentle breathing
          // (Pointer/gyro ONLY tilts the 1px Fresnel specular rim angle, never a fake hover flashlight!)
          const phase = bi * 2.15;
          const driftX = Math.sin(timeSec * 0.65 + phase) * 14.0;
          const driftY = Math.cos(timeSec * 0.52 + phase * 1.3) * 10.0;
          const breathe = 0.92 + 0.10 * Math.sin(timeSec * 1.35 + phase);
          const gain = (bl.hdr ?? 1.85) * breathe;
          const op = Math.min(1.0, (bl.opacity ?? 0.90) * alpha);
          const bx = x + (bl.x ?? 0) + driftX;
          const by = y + (bl.y ?? 0) + driftY;
          const bw = bl.w ?? w;
          const bh = bl.h ?? h;
          const br = bl.radius ?? Math.min(bw, bh) * 0.5;
          const bBlur = bl.blur ?? 52;
          // Broad diffused subsurface glow + luminous core right behind the active control
          sink.pushShadow(bx, by, bw, bh, br, bBlur * 1.45, 0, [raw[0] * gain, raw[1] * gain, raw[2] * gain, op * 0.85], 4.0);
          sink.pushShadow(bx, by, bw, bh, br, bBlur * 0.58, 0, [raw[0] * gain * 1.30, raw[1] * gain * 1.30, raw[2] * gain * 1.30, op * 0.95], 4.0);
        }
        sink.popClip();
      }
      const tint = p.glassTintColor
        ? parseColorToLinear(p.glassTintColor, alpha)
        : (darkMode ? [0.06, 0.07, 0.11, 0.20 * alpha] : [0.98, 0.99, 1.0, 0.22 * alpha]);
      const pPos = Math.max(0.0, pressVal);
      const baseBlur = p.glassBlurLod ?? (darkMode ? 1.15 : 1.05);
      const baseRefract = p.glassRefract ?? (darkMode ? 24.0 : 22.0);
      const baseRim = p.glassRim ?? (darkMode ? 1.18 : 1.12);
      const baseSat = p.glassSat ?? (darkMode ? 1.56 : 1.48);
      const baseLift = p.glassLift ?? (darkMode ? 0.024 : 0.032);
      const baseEdr = p.glassEdr ?? (darkMode ? 1.65 : 1.55);
      glassIdx = sink.pushGlassBg({
        x, y, w, h,
        radius: radius || 28,
        bevel: p.glassBevel ?? Math.min(24, Math.min(w, h) * 0.38),
        innerBevel: (p.glassInnerBevel ?? 5.0) + pPos * 2.0,
        refract: baseRefract * (1.0 + 0.45 * pPos),
        blurLod: Math.max(0.45, baseBlur - 0.35 * pPos),
        tint,
        rim: baseRim * (1.0 + 0.55 * pPos),
        sat: baseSat + 0.18 * pPos,
        lift: baseLift + 0.028 * pPos,
        edr: baseEdr + 1.05 * pPos,
        innerShadow: p.glassInnerShadow ?? (darkMode ? 0.22 : 0.10),
        outerStroke: p.glassOuterStroke ?? (darkMode ? 0.14 : 0.18),
        nested: isNested,
        profileMode: p.glassProfileMode ?? 0,
        frostGrain: p.glassFrostGrain ?? 0,
        zeroDispersion: !!p.glassZeroDispersion,
        mergeGroup: p.mergeGroup || 0,
        velX: p.glassVelX ?? 0,
        velY: p.glassVelY ?? 0,
        squircleN: p.squircleN ?? 4.0,
      });
    } else if (isTabIndicator) {
      // Seamless continuous Apple iOS 26 morph: ZERO threshold pop!
      // Resting soft pill fades smoothly out as Liquid Lens swells smoothly in.
      const restAlpha = alpha * Math.max(0, 1.0 - tabLensLift * 0.92);
      if (restAlpha > 0.004 && p.backgroundColor) {
        const bg = parseColorToLinear(p.backgroundColor, restAlpha);
        sink.pushRect(x, y, w, h, radius, bg, 4.0, null, 0);
      }
      const lxVel = pres ? pres.lx.vel : 0;
      const liftW = w * (1.0 + 0.055 * tabLensLift);
      const liftH = h * (1.0 + 0.085 * tabLensLift);
      const liftX = x + (w - liftW) * 0.5;
      const liftY = y + (h - liftH) * 0.5;
      this._deferredLiquidLens = {
        x: liftX, y: liftY, w: liftW, h: liftH,
        radius: Math.min(liftW, liftH) * 0.5,
        lift: tabLensLift,
        velX: lxVel,
        alpha,
        darkMode,
      };
    } else if (p.backgroundColor || (p.borderWidth !== 0 && p.borderWidth !== undefined && p.borderColor)) {
      const bg = p.backgroundColor
        ? (pres ? [Math.max(0, pres.r.val), Math.max(0, pres.g.val), Math.max(0, pres.b.val), Math.max(0, Math.min(1, pres.a.val)) * alpha] : parseColorToLinear(p.backgroundColor, alpha))
        : [0, 0, 0, 0];
      const bg2 = p.backgroundColor2 ? parseColorToLinear(p.backgroundColor2, alpha) : null;
      let bc = (p.borderWidth !== 0 && p.borderWidth !== undefined && p.borderColor) ? parseColorToLinear(p.borderColor, alpha) : null;
      let bw = p.borderWidth ?? 0;
      if (!bc && p.boxShadow && bg[0] > 0.75 && bg[1] > 0.75 && bg[2] > 0.75 && bg[3] > 0.8) {
        bc = [0.02, 0.02, 0.03, 0.09 * alpha];
        bw = 0.75;
      }
      const sqN = p.squircleN ?? globalThis.__valdiActiveSquircleN ?? 4.0;
      sink.pushRect(x, y, w, h, radius, bg, sqN, bc, bw, bg2, p.gradientAngle ?? 0, p.rotation ?? 0);
      // Optional Apple rim_outline_lph zero-exp soft outer glow (e.g. TextField focus halo / AI breathing ring!)
      if (p.outerGlowColor && p.outerGlowWidth > 0) {
        const gc = parseColorToLinear(p.outerGlowColor, alpha);
        sink.pushRect(x, y, w, h, radius, [0, 0, 0, 0], sqN, gc, -p.outerGlowWidth, null, 0, p.rotation ?? 0);
      } else if (this._focusedTextField && node.children && node.children.length > 0) {
        const focusedTf = node.children.find((ch) => ch.tag === 'textfield' && ch.props.accessibilityId === this._focusedTextField.id);
        if (focusedTf) {
          const focusCol = darkMode ? [0.22, 0.74, 0.98, 0.55 * alpha] : [0.04, 0.52, 1.0, 0.42 * alpha];
          sink.pushRect(x, y, w, h, radius, [0, 0, 0, 0], sqN, focusCol, -10.0, null, 0, p.rotation ?? 0);
          focusedTf._focusHaloDrawn = true;
        }
      }
    }
    // Apple SiriUICore Intelligence Plasma Aura + EdgeLightFragment2 Shockwave overlay (works on ANY view or glass!)
    if (p.aiAura && p.aiAura.width > 0 && (p.aiAura.opacity ?? 1.0) > 0.005) {
      const aura = p.aiAura;
      const op = Math.max(0, Math.min(1, aura.opacity ?? 0.92)) * alpha;
      const power = Math.max(0, Math.min(1, aura.power ?? 0.78));
      const br = aura.burstRadius || 0;
      const bx = aura.burstX ?? 0.5;
      const by = aura.burstY ?? 0.5;
      sink.pushRect(x, y, w, h, radius || 22, [br, bx, by, 0], p.squircleN ?? 4.0, [1, 1, 1, op], -aura.width, null, -1.0 - power, p.rotation ?? 0);
    }

    // 3. <label> -> Unified sink.pushText(...)
    if (node.tag === 'label' && p.value !== undefined && String(p.value).length > 0) {
      const useOverride = this._colorOverride && p.color !== '#FFFFFF' && p.color !== '#ffffff';
      const col = useOverride ? this._colorOverride : parseColorToLinear(p.color ?? (darkMode ? '#FFFFFF' : '#171821'), alpha);
      const vib = p.vibrancy !== undefined ? p.vibrancy : (this._glassDepth > 0 ? 1 : 0);
      sink.pushText(x, y, w, h, String(p.value), p.font, p.numberOfLines ?? 1, p.textAlign ?? 'left', col, vib);
    }

    // 4. <image> -> Unified sink.pushSvgIcon(...)
    if (node.tag === 'image' && p.src) {
      const col = this._colorOverride ? this._colorOverride : parseColorToLinear(p.tint ?? '#FFFFFF', alpha);
      const vib = p.vibrancy !== undefined ? p.vibrancy : (this._glassDepth > 0 ? 1 : 0);
      sink.pushSvgIcon(x, y, w, h, p.src, col, vib);
    }

    // 5. <textfield> -> Full Editing TextField (selection highlight + horizontal scroll clip + IME underline + 0.53s caret)
    if (node.tag === 'textfield') {
      const isFocused = this._focusedTextField && this._focusedTextField.id === p.accessibilityId;
      if (isFocused) {
        this._focusedTextField.props = p;
        this._focusedTextField.frame = { x, y, width: w, height: h };
        // Fallback focus halo only for bare/inline TextFields without a styled parent container
        if (!node._focusHaloDrawn) {
          const focusCol = darkMode ? [0.22, 0.74, 0.98, 0.55 * alpha] : [0.04, 0.52, 1.0, 0.42 * alpha];
          sink.pushRect(x, y, w, h, radius || 6, [0, 0, 0, 0], p.squircleN ?? 4.0, focusCol, -10.0, null, 0, p.rotation ?? 0);
        }
        node._focusHaloDrawn = false;
      }
      const val = String(p.value ?? '');
      const comp = isFocused ? this._imeComposition : '';
      const isPwd = p.contentType === 'password';
      const valChars = Array.from(isPwd ? '•'.repeat(Array.from(val).length) : val);
      let caretIdx = isFocused ? Math.max(0, Math.min(valChars.length, this._caretIndex)) : valChars.length;
      let anchorIdx = isFocused ? Math.max(0, Math.min(valChars.length, this._selAnchor)) : valChars.length;
      const lo = Math.min(caretIdx, anchorIdx);
      const hi = Math.max(caretIdx, anchorIdx);

      // Build display text with IME markedText inserted at exact caret/selection position
      const prefix = valChars.slice(0, lo).join('');
      const suffix = valChars.slice(hi).join('');
      const fullDisplay = isFocused && comp.length > 0 ? (prefix + comp + suffix) : valChars.join('');
      const hasContent = fullDisplay.length > 0;
      const shown = hasContent ? fullDisplay : (p.placeholder ?? '');
      const col = parseColorToLinear(hasContent ? (p.color ?? (darkMode ? '#FFFFFF' : '#171821')) : (p.placeholderColor ?? '#797984'), alpha);

      // Compute caret X and auto-adjust horizontal scrollX inside [0, w - 8]
      const { size } = parseFont(p.font);
      const preW = prefix.length > 0 ? this.host.measureText(prefix, p.font, Infinity, 1).width : 0;
      const compEndW = (prefix.length + comp.length) > 0 ? this.host.measureText(prefix + comp, p.font, Infinity, 1).width : 0;
      const caretLocalX = isFocused
        ? (comp.length > 0 ? compEndW : (caretIdx > 0 ? this.host.measureText(valChars.slice(0, caretIdx).join(''), p.font, Infinity, 1).width : 0))
        : 0;
      let scrollX = isFocused ? this._tfScrollX : 0;
      if (isFocused) {
        const innerVisW = Math.max(20, w - 8);
        if (caretLocalX - scrollX > innerVisW) scrollX = caretLocalX - innerVisW;
        if (caretLocalX - scrollX < 0) scrollX = Math.max(0, caretLocalX - 16);
        this._tfScrollX = scrollX;
      }

      sink.pushClip(x - 2, y, w + 4, h);
      // Selection highlight rectangle
      if (isFocused && lo !== hi && comp.length === 0) {
        const selX0 = lo > 0 ? this.host.measureText(valChars.slice(0, lo).join(''), p.font, Infinity, 1).width : 0;
        const selX1 = hi > 0 ? this.host.measureText(valChars.slice(0, hi).join(''), p.font, Infinity, 1).width : 0;
        const selCol = darkMode ? [0.22, 0.45, 0.98, 0.42 * alpha] : [0.16, 0.35, 0.85, 0.22 * alpha];
        sink.pushRect(x + selX0 - scrollX, y + h * 0.22, Math.max(2, selX1 - selX0), h * 0.56, 4, selCol, 2.0);
      }
      if (shown.length > 0) {
        const drawW = hasContent ? Math.max(w, this.host.measureText(shown, p.font, Infinity, 1).width + 12) : w;
        sink.pushText(x - scrollX, y, drawW, h, shown, p.font, 1, 'left', col);
      }
      if (isFocused) {
        if (comp.length > 0) {
          sink.pushRect(x + preW - scrollX, y + h * 0.5 + size * 0.62, Math.max(8, compEndW - preW), 1.5, 0.5, parseColorToLinear('#2850C3', alpha), 2.0);
        }
        const caretScreenX = x + caretLocalX - scrollX + 1;
        this._caretRect = [caretScreenX, y + h * 0.24, 2, h * 0.52];
        const blinkElapsed = Math.max(0, timeSec - this._lastInputTime);
        const caretOn = comp.length > 0 || (Math.floor(blinkElapsed / 0.53) % 2 === 0);
        if (caretOn && (lo === hi || comp.length > 0)) {
          sink.pushRect(caretScreenX, y + h * 0.24, 2, h * 0.52, 1, parseColorToLinear('#2850C3', alpha), 2.0);
        }
      }
      sink.popClip();
    }

    // 6. Children (with unified hardware clip — including rounded corner radius for slowClipping!)
    const shouldClip = node.tag === 'scroll' || p.slowClipping === true;
    if (shouldClip) sink.pushClip(x, y, w, h, p.slowClipping ? radius : 0);

    let kids = node.children;
    if (kids.length > 1) {
      let hasZ = false;
      for (let i = 0; i < kids.length; i++) {
        if (kids[i].props.zIndex) { hasZ = true; break; }
      }
      if (hasZ) kids = [...kids].sort((a, b) => (a.props.zIndex ?? 0) - (b.props.zIndex ?? 0));
    }
    const myPos = { x: baseX, y: baseY, modelX: f.x, modelY: f.y };
    if (glassIdx >= 0) this._glassDepth = (this._glassDepth || 0) + 1;
    const isScrollNode = node.tag === 'scroll' && this._scrollStates.has(node.scrollKey);
    const scrollSt = isScrollNode ? this._scrollStates.get(node.scrollKey) : null;
    if (isScrollNode && retainedScroll) {
      sink.beginScrollLayer(node.scrollKey, x, y, w, h, scrollSt.maxY);
      for (const c of kids) {
        this._emitNode(c, myPos, alpha, tx, ty, sink, darkMode, timeSec);
      }
      sink.endScrollLayer();
    } else {
      const scrollOffY = scrollSt ? scrollSt.y : 0;
      const isTabTrack = kids.some((c) => c.props && c.props.class === 'oc-tab-indicator');
      if (isTabTrack) {
        // ALWAYS draw base TabBar icons in neutral unselected color; the active blue icons are
        // ALWAYS clipped strictly to the moving pill/droplet's Squircle SDF -> 100% seamless ZERO-POP morph!
        for (const c of kids) {
          if (c.props && c.props.class === 'oc-pill-button') {
            this._colorOverride = parseColorToLinear(darkMode ? '#A1A1AA' : '#52525B', alpha);
            this._emitNode(c, myPos, alpha, tx, ty - scrollOffY, sink, darkMode, timeSec);
            this._colorOverride = null;
          } else {
            this._emitNode(c, myPos, alpha, tx, ty - scrollOffY, sink, darkMode, timeSec);
          }
        }
      } else {
        for (const c of kids) {
          this._emitNode(c, myPos, alpha, tx, ty - scrollOffY, sink, darkMode, timeSec);
        }
      }
    }

    if (shouldClip) sink.popClip();

    // Emit seamless Apple iOS 26 TabBar Pill -> Liquid Lens overlay (ZERO jump at any t in [0, 1]!)
    if (this._deferredLiquidLens && node.children.some((c) => c.props && c.props.class === 'oc-tab-indicator')) {
      const dl = this._deferredLiquidLens;
      this._deferredLiquidLens = null;
      const t = Math.min(1.0, dl.lift);
      let lensIdx = -1;
      if (t > 0.015) {
        // 1. Subtle contact shadow (lifts clear droplet off light TabBar without gray outline)
        sink.pushShadow(dl.x, dl.y, dl.w, dl.h, dl.radius, 6.5 * t, 2.0 * t, [0, 0, 0, (dl.darkMode ? 0.24 : 0.085) * t * dl.alpha], 4.0);
        // 2. Plano-Convex 1.075x magnifying crystal glass (ROI Mip0 copy-only, 0 blur passes!)
        lensIdx = sink.pushGlassBg({
          x: dl.x, y: dl.y, w: dl.w, h: dl.h,
          radius: dl.radius,
          bevel: 11.5,
          innerBevel: 3.5,
          refract: 14.0 * t,
          blurLod: 0.14,
          tint: dl.darkMode ? [0.92, 0.96, 1.0, 0.05 * t * dl.alpha] : [1.0, 1.0, 1.0, 0.06 * t * dl.alpha],
          rim: 1.28 * t,
          sat: 1.38,
          lift: 0.045 * t,
          edr: 1.65 * t,
          innerShadow: dl.darkMode ? 0.08 : 0.02,
          outerStroke: 0.0,
          nested: false,
          squircleN: 4.0,
          velX: dl.velX,
          velY: 0,
        });
      }
      // 3. Active blue icon overlay ONLY when resting (fades out cleanly as Liquid Lens lifts so the lens
      // refracts & magnifies the single underlying icon with ZERO double-vision or ghost badge!)
      const overlayAlpha = dl.alpha * Math.max(0, 1.0 - t * 2.8);
      if (overlayAlpha > 0.01) {
        sink.pushClip(dl.x, dl.y, dl.w, dl.h, dl.radius);
        this._colorOverride = parseColorToLinear(dl.darkMode ? '#4E82FF' : '#2850C3', overlayAlpha);
        for (const c of kids) {
          if (c.props && c.props.class === 'oc-pill-button') {
            this._emitNode(c, myPos, overlayAlpha, tx, ty, sink, dl.darkMode, timeSec);
          }
        }
        this._colorOverride = null;
        sink.popClip();
      }
      // 4. Luminous 1px Fresnel specular rim on top
      if (lensIdx >= 0) sink.pushGlassFg(lensIdx, 1);
    }

    if (glassIdx >= 0) {
      this._glassDepth = Math.max(0, (this._glassDepth || 1) - 1);
      sink.pushGlassFg(glassIdx, 1);
    }
  }
}
