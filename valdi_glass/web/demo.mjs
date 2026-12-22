import { WebGpuGlassRhi } from './rhi_webgpu.mjs';

function srgbToLin(c) {
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}
function rgbaLin(r, g, b, a = 1) {
  return [srgbToLin(r), srgbToLin(g), srgbToLin(b), a];
}
function hexLin(hex, a = 1) {
  return rgbaLin(((hex >> 16) & 255) / 255, ((hex >> 8) & 255) / 255, (hex & 255) / 255, a);
}

// Lightweight Canvas2D -> WebGPU Text Atlas (matches CoreText / StaticLayout Atlas protocol)
class WebTextAtlas {
  constructor(size = 1024) {
    this.size = size;
    this.canvas = document.createElement('canvas');
    this.canvas.width = size;
    this.canvas.height = size;
    this.ctx = this.canvas.getContext('2d');
    this.entries = new Map();
    this.curX = 4;
    this.curY = 4;
    this.rowH = 0;
    this.dirty = true;
  }

  measureAndPack(text, fontSize, weight = 500, family = '-apple-system, BlinkMacSystemFont, "SF Pro Display", system-ui, sans-serif') {
    const key = `${text}|${fontSize}|${weight}|${family}`;
    if (this.entries.has(key)) return this.entries.get(key);

    const scale = 2;
    const font = `${weight} ${fontSize * scale}px ${family}`;
    this.ctx.font = font;
    const m = this.ctx.measureText(text);
    const w = Math.ceil(m.width) + 12;
    const h = Math.ceil(fontSize * scale * 1.35) + 8;

    if (this.curX + w + 4 > this.size) {
      this.curX = 4;
      this.curY += this.rowH + 4;
      this.rowH = 0;
    }
    const x = this.curX, y = this.curY;
    this.curX += w + 4;
    this.rowH = Math.max(this.rowH, h);

    this.ctx.font = font;
    this.ctx.fillStyle = '#ffffff';
    this.ctx.textBaseline = 'middle';
    this.ctx.fillText(text, x + 6, y + h * 0.52);

    const entry = {
      u0: x / this.size,
      v0: y / this.size,
      u1: (x + w) / this.size,
      v1: (y + h) / this.size,
      ptW: w / scale,
      ptH: h / scale,
    };
    this.entries.set(key, entry);
    this.dirty = true;
    return entry;
  }
}

class SceneBuilder {
  constructor(w, h, scale, timeSec, pointerX, pointerY, clearColor = { r: 0, g: 0, b: 0, a: 1 }) {
    this.viewportW = w;
    this.viewportH = h;
    this.scale = scale;
    this.timeSec = timeSec;
    this.pointerX = pointerX;
    this.pointerY = pointerY;
    this.clearColor = clearColor;
    this.meshGradUniforms = null;
    this.quads = [];
    this.shadows = [];
    this.sprites = [];
    this.glasses = [];
    this.glassNestedFlags = [];
    this.batches = [];
  }

  _appendBatch(kind, idx) {
    const last = this.batches[this.batches.length - 1];
    if (last && last.kind === kind && last.offset + last.count === idx) {
      last.count++;
    } else {
      this.batches.push({ kind, offset: idx, count: 1 });
    }
  }

  setMeshGradient(paletteHex, points) {
    const arr = new Float32Array(4 + 9 * 4 + 9 * 4 + 4);
    arr.set([0, 0, this.viewportW, this.viewportH], 0);
    for (let i = 0; i < 9; i++) {
      arr.set(hexLin(paletteHex[i], 1.0), 4 + i * 4);
      arr.set([points[i][0], points[i][1], 0, 0], 4 + 36 + i * 4);
    }
    arr[4 + 72] = this.timeSec;
    this.meshGradUniforms = arr;
  }

  pushShadow(x, y, w, h, radius, blur, oy, color, n = 4.0) {
    const idx = this.shadows.length / 16;
    this.shadows.push(x, y, w, h, radius, blur, 0, oy, color[0], color[1], color[2], color[3], 0, n, 0, 0);
    this._appendBatch('shadow', idx);
    // Close ambient occlusion shadow
    const idx2 = this.shadows.length / 16;
    this.shadows.push(x, y, w, h, radius, blur * 0.28, 0, oy * 0.25, color[0], color[1], color[2], color[3] * 0.45, 0, n, 0, 0);
    this._appendBatch('shadow', idx2);
  }

  pushQuad(x, y, w, h, radius, fill, fill2 = fill, border = [0, 0, 0, 0], borderW = 0, n = 4.0, gradAngle = 0) {
    const idx = this.quads.length / 24;
    this.quads.push(
      x, y, w, h,
      radius, radius, radius, radius,
      fill[0], fill[1], fill[2], fill[3],
      fill2[0], fill2[1], fill2[2], fill2[3],
      border[0], border[1], border[2], border[3],
      borderW, n, gradAngle, 0
    );
    this._appendBatch('quad', idx);
  }

  pushPolyImage(x, y, w, h, radius, n = 4.0, opacity = 1.0) {
    const idx = this.sprites.length / 16;
    this.sprites.push(x, y, w, h, 0, 0, 1, 1, 1, 1, 1, opacity, radius, n, 1.0, 0);
    this._appendBatch('poly', idx);
  }

  pushText(atlas, text, boxX, boxY, boxW, boxH, fontSize, weight, color, align = 0, family) {
    const e = atlas.measureAndPack(text, fontSize, weight, family);
    let tx = boxX;
    if (align === 1) tx = boxX + (boxW - e.ptW) * 0.5;
    else if (align === 2) tx = boxX + boxW - e.ptW;
    const ty = boxY + (boxH - e.ptH) * 0.5;
    const idx = this.sprites.length / 16;
    this.sprites.push(tx, ty, e.ptW, e.ptH, e.u0, e.v0, e.u1, e.v1, color[0], color[1], color[2], color[3], 0, 0, 0, 0);
    this._appendBatch('sprite', idx);
  }

  pushGlassBg(g) {
    const idx = this.glasses.length / 24;
    const buf = new ArrayBuffer(96);
    const f = new Float32Array(buf);
    const u = new Uint32Array(buf);
    f[0] = g.x; f[1] = g.y; f[2] = g.w; f[3] = g.h;
    f[4] = g.radius; f[5] = g.bevel ?? 22; f[6] = g.refract ?? 18; f[7] = g.blurLod ?? 1.45;
    f[8] = g.tint[0]; f[9] = g.tint[1]; f[10] = g.tint[2]; f[11] = g.tint[3];
    f[12] = g.rim ?? 0.95; f[13] = g.sat ?? 1.42; f[14] = g.n ?? 4.0; u[15] = g.mergeGroup ?? 0;
    f[16] = g.innerBevel ?? 5.5; f[17] = g.lift ?? 0.02; f[18] = g.edr ?? 1.55; f[19] = g.innerShadow ?? 0.22;
    f[20] = g.outerStroke ?? 0.0; f[21] = g.velX ?? 0; f[22] = g.velY ?? 0; u[23] = g.isNested ? 1 : 0;
    for (let i = 0; i < 24; i++) this.glasses.push(f[i]);
    this.glassNestedFlags.push(g.isNested ? 1 : 0);
    this._appendBatch('glassBg', idx);
    return idx;
  }

  pushGlassFg(offset, count = 1) {
    this.batches.push({ kind: 'glassFg', offset, count });
  }

  pushVarBlur(x, y, w, h, maxLod, tint) {
    const uniforms = new Float32Array([
      this.viewportW, this.viewportH, 1 / this.viewportW, 1 / this.viewportH,
      x, y, w, h,
      0, 0, 0, 1,
      tint[0], tint[1], tint[2], tint[3],
      maxLod, 0, 0, 0,
    ]);
    this.batches.push({ kind: 'varBlur', uniforms });
  }

  pushJfaStar(x, y, w, h) {
    this.batches.push({
      kind: 'jfaStar', x, y, w, h,
      bevel: 18, refract: 28, blurLod: 0.55, rim: 1.25, sat: 1.65, edr: 1.85, lift: 0.035,
      tint: rgbaLin(0.95, 0.98, 1.0, 0.14),
    });
  }

  finalize() {
    return {
      viewportW: this.viewportW,
      viewportH: this.viewportH,
      scale: this.scale,
      timeSec: this.timeSec,
      pointerX: this.pointerX,
      pointerY: this.pointerY,
      clearColor: this.clearColor,
      meshGradUniforms: this.meshGradUniforms,
      quadData: new Float32Array(this.quads),
      shadowData: new Float32Array(this.shadows),
      spriteData: new Float32Array(this.sprites),
      glassData: new Float32Array(this.glasses),
      glassNestedFlags: this.glassNestedFlags,
      batches: this.batches,
    };
  }
}

function buildDarkShowcase(atlas, W, H, scale, timeSec, ptrX, ptrY, pillX, pillY, velX, velY) {
  const s = new SceneBuilder(W, H, scale, timeSec, ptrX, ptrY);
  s.setMeshGradient(
    [0xFF4D38, 0x00B4FF, 0x0A3DFF, 0xD92B7A, 0x1E1B5E, 0x7C3AED, 0x0D9488, 0x06B6D4, 0xEC4899],
    [[0.05, 0.05], [0.52, 0.08], [0.95, 0.06], [0.08, 0.48], [0.46, 0.52], [0.92, 0.46], [0.10, 0.94], [0.48, 0.90], [0.94, 0.95]]
  );

  // Accent ribbons behind glass
  s.pushQuad(220, 160, 560, 36, 18, hexLin(0xFDE047, 0.92), hexLin(0xFB923C, 0.92), [0,0,0,0], 0, 2, 1);
  s.pushQuad( 40, 260, 420, 24, 12, hexLin(0x38BDF8, 0.88), hexLin(0x818CF8, 0.88), [0,0,0,0], 0, 2, 1);
  s.pushQuad(140, 460, 620, 28, 14, hexLin(0xF472B6, 0.88), hexLin(0xFB7185, 0.88), [0,0,0,0], 0, 2, 1);

  // Left Panel: Control Center Two-Layer Liquid Glass Card
  s.pushShadow(42, 68, 360, 428, 34, 32, 14, [0, 0, 0, 0.35]);
  const cardG = s.pushGlassBg({
    x: 42, y: 68, w: 360, h: 428, radius: 34, bevel: 26, innerBevel: 6, refract: 22, blurLod: 1.45,
    tint: rgbaLin(0.96, 0.97, 1.0, 0.14), rim: 0.95, sat: 1.45, lift: 0.022, edr: 1.55, innerShadow: 0.24,
  });
  s.pushText(atlas, 'Valdi-Glass WebGPU', 70, 90, 304, 34, 24, 700, rgbaLin(1, 1, 1, 0.96), 0);
  s.pushText(atlas, 'WGSL SSOT • OKLab Mesh • JFA SDF', 70, 124, 304, 24, 13, 500, rgbaLin(0.92, 0.95, 1, 0.82), 0);

  // Nested fused Wi-Fi + AirDrop tiles (isNested: true => reuses parent backdrop mip!)
  const t1G = s.pushGlassBg({
    x: 66, y: 166, w: 150, h: 108, radius: 24, bevel: 18, refract: 16, blurLod: 1.15,
    tint: hexLin(0x0A84FF, 0.24), rim: 0.9, mergeGroup: 1, isNested: true,
  });
  s.pushGlassBg({
    x: 228, y: 166, w: 150, h: 108, radius: 24, bevel: 18, refract: 16, blurLod: 1.15,
    tint: hexLin(0x30D158, 0.20), rim: 0.9, mergeGroup: 1, isNested: true,
  });
  s.pushText(atlas, 'Wi-Fi', 82, 186, 118, 26, 17, 600, rgbaLin(1, 1, 1, 0.98), 0);
  s.pushText(atlas, 'Tahoe-5G', 82, 214, 118, 22, 13, 400, rgbaLin(0.9, 0.95, 1, 0.82), 0);
  s.pushText(atlas, 'AirDrop', 244, 186, 118, 26, 17, 600, rgbaLin(1, 1, 1, 0.98), 0);
  s.pushText(atlas, 'Contacts Only', 244, 214, 118, 22, 13, 400, rgbaLin(0.9, 0.95, 1, 0.82), 0);
  s.pushGlassFg(t1G, 2);

  // Media card with PolySprite sunset artwork
  s.pushQuad(66, 290, 312, 92, 22, rgbaLin(0.06, 0.08, 0.14, 0.42), rgbaLin(0.06, 0.08, 0.14, 0.42), rgbaLin(1, 1, 1, 0.22), 0.8);
  s.pushPolyImage(78, 302, 68, 68, 15, 4.0, 1.0);
  s.pushText(atlas, 'Tahoe Sunset', 158, 308, 206, 26, 16, 600, rgbaLin(1, 1, 1, 0.96), 0);
  s.pushText(atlas, 'PolySprite • Squircle Clip', 158, 336, 206, 24, 12.5, 400, rgbaLin(0.85, 0.90, 1, 0.78), 0);

  // Brightness slider
  s.pushQuad(66, 402, 312, 42, 21, rgbaLin(0, 0, 0, 0.28), rgbaLin(0, 0, 0, 0.28), rgbaLin(1, 1, 1, 0.22), 0.8, 2);
  s.pushQuad(69, 405, 214, 36, 18, rgbaLin(1, 1, 1, 0.92), rgbaLin(1, 1, 1, 0.92), [0,0,0,0], 0, 2);
  s.pushText(atlas, 'WebGPU  120 FPS', 85, 411, 180, 24, 13.5, 600, rgbaLin(0.12, 0.14, 0.18, 0.92), 0);
  s.pushGlassFg(cardG, 1);

  // Right Panel: Dark Liquid Glass Calculator
  s.pushShadow(442, 68, 296, 488, 36, 34, 16, [0, 0, 0, 0.45]);
  const calcG = s.pushGlassBg({
    x: 442, y: 68, w: 296, h: 488, radius: 36, bevel: 24, innerBevel: 5.5, refract: 20, blurLod: 1.65,
    tint: rgbaLin(0.08, 0.08, 0.10, 0.66), rim: 0.88, sat: 1.32, lift: 0.012, edr: 1.48, innerShadow: 0.28,
  });
  [0xFF5F57, 0xFEBC2E, 0x28C840].forEach((c, i) => {
    s.pushQuad(464 + i * 20, 88, 12, 12, 6, hexLin(c, 1), hexLin(c, 1), [0,0,0,0], 0, 2);
  });
  s.pushText(atlas, '1,024', 462, 152, 256, 66, 52, 300, rgbaLin(1, 1, 1, 0.98), 2);

  const keys = [
    ['AC', '+/-', '%', '÷'],
    ['7',  '8',   '9', '×'],
    ['4',  '5',   '6', '−'],
    ['1',  '2',   '3', '+'],
    ['0',  '',    '.', '='],
  ];
  const bx0 = 460, by0 = 232, bw = 58, bh = 54, gap = 9;
  for (let row = 0; row < 5; row++) {
    for (let col = 0; col < 4; col++) {
      if (row === 4 && col === 1) continue;
      const w = (row === 4 && col === 0) ? bw * 2 + gap : bw;
      const bgCol = col === 3 ? hexLin(0xFF9F0A, 0.98)
                  : row === 0 ? rgbaLin(0.46, 0.46, 0.50, 0.72)
                              : rgbaLin(0.24, 0.24, 0.28, 0.78);
      const x = bx0 + col * (bw + gap), y = by0 + row * (bh + gap);
      s.pushQuad(x, y, w, bh, bh * 0.5, bgCol, bgCol, rgbaLin(1, 1, 1, 0.16), 0.7, 2);
      s.pushText(atlas, keys[row][col], x, y, w, bh, col === 3 ? 25 : 20, 500, rgbaLin(1, 1, 1, 0.98), 1);
    }
  }
  s.pushGlassFg(calcG, 1);

  // Top Progressive Variable Blur Toolbar
  s.pushVarBlur(0, 0, W, 58, 1.9, rgbaLin(0.06, 0.08, 0.16, 0.36));
  s.pushText(atlas, 'Valdi-Glass M5  •  WebGPU RHI (WGSL)', 42, 14, 460, 26, 14, 600, rgbaLin(1, 1, 1, 0.92), 0);
  const badgeG = s.pushGlassBg({
    x: W - 196, y: 10, w: 154, h: 30, radius: 15, n: 2, bevel: 10, innerBevel: 3.5, refract: 10, blurLod: 0.85,
    tint: rgbaLin(1, 1, 1, 0.16), rim: 1.05, edr: 1.6, isNested: true,
  });
  s.pushText(atlas, 'RGBA16F • WGSL', W - 196, 10, 154, 30, 12, 600, rgbaLin(1, 1, 1, 0.96), 1);
  s.pushGlassFg(badgeG, 1);

  // Floating Draggable Liquid Glass Pill (with spring velocity liquid squish!)
  s.pushShadow(pillX, pillY, 260, 62, 31, 24, 10, [0, 0, 0, 0.35]);
  const pillG = s.pushGlassBg({
    x: pillX, y: pillY, w: 260, h: 62, radius: 31, bevel: 22, innerBevel: 5, refract: 26, blurLod: 0.95,
    tint: rgbaLin(1, 1, 1, 0.11), rim: 1.15, sat: 1.55, lift: 0.028, edr: 1.75, innerShadow: 0.20, velX, velY,
  });
  s.pushText(atlas, 'Drag Me • Liquid Squish', pillX, pillY, 260, 62, 15, 600, rgbaLin(1, 1, 1, 0.98), 1);
  s.pushGlassFg(pillG, 1);

  // JFA 4-Point Apple Intelligence Liquid Glass Star
  s.pushJfaStar(354, 488, 108, 108);

  return s.finalize();
}

function buildLightDictionary(atlas, W, H, scale, timeSec, ptrX, ptrY) {
  const s = new SceneBuilder(W, H, scale, timeSec, ptrX, ptrY, { r: 0.99, g: 0.99, b: 0.995, a: 1 });
  s.pushQuad(0, 0, W, 94, 0, rgbaLin(0.988, 0.989, 0.992, 1));
  s.pushQuad(0, 94, W, 1, 0, rgbaLin(0.88, 0.885, 0.90, 1));

  [0xFF5F57, 0xFEBC2E, 0x28C840].forEach((c, i) => {
    s.pushQuad(22 + i * 20, 22, 12, 12, 6, hexLin(c, 1), hexLin(c, 1), rgbaLin(0, 0, 0, 0.14), 0.5, 2);
  });

  const addPill = (x, y, w, h, childrenFn) => {
    s.pushShadow(x, y, w, h, h * 0.5, 16, 4.5, rgbaLin(0.08, 0.10, 0.16, 0.15), 2);
    const gi = s.pushGlassBg({
      x, y, w, h, radius: h * 0.5, n: 2, bevel: 10, innerBevel: 3.5, refract: 8, blurLod: 0.9,
      tint: rgbaLin(1, 1, 1, 0.92), rim: 0.72, sat: 1.05, lift: 0.02, edr: 1.2, innerShadow: 0.05, outerStroke: 0.16,
    });
    childrenFn();
    s.pushGlassFg(gi, 1);
  };

  addPill(94, 12, 72, 32, () => {
    s.pushQuad(94 + 35.5, 20, 1, 16, 0, rgbaLin(0.84, 0.85, 0.87, 0.85));
    s.pushText(atlas, '‹', 96, 12, 32, 32, 20, 400, rgbaLin(0.68, 0.69, 0.72, 1), 1);
    s.pushText(atlas, '›', 132, 12, 32, 32, 20, 400, rgbaLin(0.68, 0.69, 0.72, 1), 1);
  });
  s.pushText(atlas, 'Dictionary', 180, 15, 160, 26, 15, 700, rgbaLin(0.24, 0.25, 0.28, 1), 0);
  addPill(380, 12, 74, 32, () => {
    s.pushQuad(380 + 36.5, 20, 1, 16, 0, rgbaLin(0.84, 0.85, 0.87, 0.85));
    s.pushText(atlas, 'A', 382, 13, 33, 30, 11.5, 600, rgbaLin(0.26, 0.27, 0.30, 1), 1);
    s.pushText(atlas, 'A', 418, 12, 34, 32, 16, 500, rgbaLin(0.26, 0.27, 0.30, 1), 1);
  });
  addPill(470, 12, W - 492, 32, () => {
    s.pushQuad(504, 19, 1.8, 18, 0.9, hexLin(0x007AFF, 1));
    s.pushText(atlas, '⌕  Search', 484, 12, 200, 32, 13.5, 400, rgbaLin(0.56, 0.57, 0.60, 1), 0);
  });

  s.pushQuad(16, 60, 38, 22, 6, rgbaLin(0.87, 0.875, 0.89, 0.95), rgbaLin(0.87, 0.875, 0.89, 0.95), [0,0,0,0], 0, 2);
  s.pushText(atlas, 'All', 16, 60, 38, 22, 12, 600, rgbaLin(0.24, 0.25, 0.28, 1), 1);
  s.pushText(atlas, 'Wikipedia', 66, 60, 90, 22, 12, 500, rgbaLin(0.46, 0.47, 0.50, 1), 0);

  s.pushText(atlas, 'Type a word to look up in…', 0, 148, W, 30, 18, 400, rgbaLin(0.48, 0.49, 0.51, 1), 1, 'Georgia, serif');
  s.pushText(atlas, 'Wikipedia', 0, 206, W, 36, 24, 400, rgbaLin(0.48, 0.49, 0.51, 1), 1, 'Georgia, serif');

  return s.finalize();
}

async function main() {
  const canvas = document.getElementById('gpu-canvas');
  const statusEl = document.getElementById('status');
  const modeBtn = document.getElementById('mode-btn');

  const W = 780, H = 600;
  const dpr = Math.min(window.devicePixelRatio || 2, 2);
  canvas.width = Math.round(W * dpr);
  canvas.height = Math.round(H * dpr);
  canvas.style.width = `${W}px`;
  canvas.style.height = `${H}px`;

  let rhi;
  try {
    rhi = await WebGpuGlassRhi.create(canvas, './valdi_glass.wgsl');
  } catch (err) {
    statusEl.textContent = `WebGPU Unavailable: ${err.message}`;
    statusEl.style.color = '#ff6b6b';
    return;
  }

  const atlas = new WebTextAtlas(1024);
  let mode = 'dark';
  let dragging = false;
  let ptrX = 0.28, ptrY = 0.22;
  const springX = { val: 72, vel: 0, target: 72 };
  const springY = { val: 512, vel: 0, target: 512 };

  const stepSpring = (sp, dt) => {
    const sub = 4, h = dt / sub;
    for (let i = 0; i < sub; i++) {
      const f = -320 * (sp.val - sp.target) - 28 * sp.vel;
      sp.vel += f * h;
      sp.val += sp.vel * h;
    }
  };

  const getPt = (e) => {
    const rect = canvas.getBoundingClientRect();
    return [(e.clientX - rect.left) * (W / rect.width), (e.clientY - rect.top) * (H / rect.height)];
  };
  canvas.addEventListener('pointerdown', (e) => {
    dragging = true;
    canvas.setPointerCapture(e.pointerId);
    const [x, y] = getPt(e);
    springX.target = x - 130;
    springY.target = y - 31;
  });
  canvas.addEventListener('pointermove', (e) => {
    const [x, y] = getPt(e);
    ptrX = Math.min(1, Math.max(0, x / W));
    ptrY = Math.min(1, Math.max(0, y / H));
    if (dragging) {
      springX.target = x - 130;
      springY.target = y - 31;
    }
  });
  canvas.addEventListener('pointerup', () => { dragging = false; });

  modeBtn.addEventListener('click', () => {
    mode = (mode === 'dark') ? 'light' : 'dark';
    modeBtn.textContent = mode === 'dark' ? 'Switch to Light Dictionary' : 'Switch to Dark Aurora';
  });

  let lastT = performance.now();
  let frames = 0, fpsTimer = lastT, fps = 0;
  let timeSec = 0;

  function frame(now) {
    const dt = Math.min((now - lastT) / 1000, 0.05);
    lastT = now;
    timeSec += dt;
    frames++;
    if (now - fpsTimer >= 500) {
      fps = Math.round((frames * 1000) / (now - fpsTimer));
      statusEl.textContent = `WebGPU Active • ${fps} FPS • RGBA16F • WGSL SSOT`;
      frames = 0;
      fpsTimer = now;
    }

    stepSpring(springX, dt);
    stepSpring(springY, dt);

    const scene = (mode === 'dark')
      ? buildDarkShowcase(atlas, W, H, dpr, timeSec, ptrX, ptrY, springX.val, springY.val, springX.vel, springY.vel)
      : buildLightDictionary(atlas, W, H, dpr, timeSec, ptrX, ptrY);

    if (atlas.dirty) {
      rhi.uploadTextAtlasCanvas(atlas.canvas);
      atlas.dirty = false;
    }
    rhi.renderFrame(scene);
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
}

main();
