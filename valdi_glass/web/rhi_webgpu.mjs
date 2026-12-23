// Ultra-thin WebGPU RHI matching include/valdi_glass/rhi.hpp.
// Consumes the EXACT SINGLE SOURCE OF TRUTH shader: shaders/valdi_glass.wgsl
// (identical binding contract 0..5 across Vulkan 1.1, Apple Metal, and WebGPU!).

// The fragment variants of the glass stage. Each is the stage's code with some of its `OPT_*`
// constants turned off, so a batch that cannot use a feature does not pay for it. This is the
// one table of them: tools/compile_shaders.mjs builds the native SPIR-V variants from it, and
// the compositors pick a variant per batch by the same rules (see glassBgVariant/glassFgVariant
// below and execute_layer_batches in src/glass_renderer.cpp).
export const GLASS_FRAGMENT_VARIANTS = {
  glassBg:       { entryPoint: 'glass_bg_fs', spv: 'glass_bg_fs.spv',        options: {} },
  glassBgSingle: { entryPoint: 'glass_bg_fs', spv: 'glass_bg_single_fs.spv', options: { OPT_GLASS_MERGE: false } },
  glassBgRim:    { entryPoint: 'glass_bg_fs', spv: 'glass_bg_rim_fs.spv',    options: { OPT_GLASS_MERGE: false, OPT_GLASS_EXTENDED: false, OPT_GLASS_PRESS: false } },
  glassFg:       { entryPoint: 'glass_fg_fs', spv: 'glass_fg_fs.spv',        options: {} },
  glassFgSingle: { entryPoint: 'glass_fg_fs', spv: 'glass_fg_single_fs.spv', options: { OPT_GLASS_MERGE: false, OPT_GLASS_EXTENDED: false, OPT_GLASS_PRESS: false } },
};

// Returns `code` with each named `const OPT_*: bool` set to the given value.
export function specializeWgsl(code, options) {
  let out = code;
  for (const [name, value] of Object.entries(options)) {
    const declaration = new RegExp(`const\\s+${name}\\s*:\\s*bool\\s*=\\s*(true|false);`);
    if (!declaration.test(out)) throw new Error(`WGSL has no bool constant ${name} to specialize`);
    out = out.replace(declaration, `const ${name}: bool = ${value ? 'true' : 'false'};`);
  }
  return out;
}

// Words of a GlassInstance (24 words) that the compositor reads.
const GLASS_WORDS = 24, GLASS_BLUR_LOD = 7, GLASS_MERGE_GROUP = 15, GLASS_SPECULAR_GAIN = 18, GLASS_FLAGS = 23;

// How far beyond the region being captured each blur pass renders, in texels of its own target.
// The scratch targets are cleared, so a pass must only ever read texels the pass before it
// rendered. Working back from the last pass, with each kernel's reach in texels of its source:
// blur1 is kept 2 texels beyond the region; it reaches 5 into blur2 (so 6); blur2 reaches 6 into
// eighth (so 9); eighth reaches 4 into qtr, qtr and half reach 3 into their sources, plus one
// texel for rounding between levels (so 23 and 50). Inside the region the result is therefore
// the same as a full-screen capture. None is smaller than what the native compositor pads
// (16/12/8 in scale_blur_roi's callers).
const BLUR_ROI_PAD = { mip0: 16, half: 50, qtr: 23, eighth: 9, blur2: 6, blur1: 2 };

// How far around a glass, JFA glass or variable blur the backdrop is read (refraction, shadow).
const BACKDROP_READ_PAD_PTS = 40;

// Distance fields kept for JFA glass shapes; the least recently used is replaced.
const JFA_FIELD_SIZE = 128;
const JFA_FIELD_CACHE_SIZE = 8;

export class WebGpuGlassRhi {
  // Use WebGpuGlassRhi.create(); the constructor alone leaves the RHI without a device.
  constructor(canvas, wgslCode) {
    this.canvas = canvas;
    this.context = canvas.getContext('webgpu');
    this.wgslCode = wgslCode;
    this.caps = {
      backendName: 'WebGPU (SSOT WGSL)',
      supportsEdr: false,
      supportsSubpassFetch: false,
      texelSnapAlign: 8,
    };
    // Null while there is no usable device: before the first one arrives and from the moment
    // one is lost until its replacement is ready.
    this.device = null;
    // Called after a lost device has been replaced. Everything that lived on the old device is
    // gone (targets, atlases, the held background), so the caller must have the engine present
    // its scene and upload both atlases again in full.
    this.onDeviceRestored = null;
    this._blurUniformScratch = new Float32Array(4);
    this._gbuScratchBuf = new ArrayBuffer(48);
    this._gbuScratchF32 = new Float32Array(this._gbuScratchBuf);
    this._gbuScratchU32 = new Uint32Array(this._gbuScratchBuf);
  }

  static async create(canvas, wgslUrl = './valdi_glass.wgsl') {
    if (!navigator.gpu) {
      throw new Error('WebGPU is not supported in this browser. Try Chrome 113+ or Safari 18+.');
    }
    const res = await fetch(wgslUrl);
    if (!res.ok) throw new Error(`Failed to fetch ${wgslUrl}: ${res.status}`);
    const rhi = new WebGpuGlassRhi(canvas, await res.text());
    await rhi._acquireDevice();
    return rhi;
  }

  // True when frames can be rendered.
  get ready() {
    return this.device !== null;
  }

  async _acquireDevice() {
    const adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
    if (!adapter) {
      throw new Error('Failed to acquire a WebGPU adapter.');
    }
    const device = await adapter.requestDevice();
    try {
      this._buildDeviceResources(device);
    } catch (err) {
      this.device = null;
      throw err;
    }
    // The RHI never destroys its own device, so whatever the reason given, the loss was not
    // asked for and the device is replaced.
    device.lost.then((info) => this._onDeviceLost(device, info));
  }

  // Everything that lives on a device. Nothing of a previous device is reused or destroyed:
  // that device is gone and its objects with it.
  _buildDeviceResources(device) {
    this.device = device;
    this.canvasFormat = navigator.gpu.getPreferredCanvasFormat();
    this.context.configure({ device, format: this.canvasFormat, alphaMode: 'opaque' });

    this.stageModules = this._compileSsotModules(this.wgslCode);
    this.linearSampler = device.createSampler({
      magFilter: 'linear',
      minFilter: 'linear',
      mipmapFilter: 'linear',
      addressModeU: 'clamp-to-edge',
      addressModeV: 'clamp-to-edge',
    });
    this._layouts = new WeakMap();
    this.pipelines = this._createPipelines();

    this.rtW = 0;
    this.rtH = 0;
    this.targets = null;
    this._presentBg = null;
    this._heldBackgroundKey = null;
    this.wasmR8AtlasTex = null;
    this.wasmR8AtlasView = null;
    this.wasmColorAtlasTex = null;
    this.wasmColorAtlasView = null;
    this._createSunsetArtworkTexture();

    const jfaScratch = () => this._makeRt(JFA_FIELD_SIZE, JFA_FIELD_SIZE, 'rgba32float');
    // `fields` maps a shape's key to its finished distance field, oldest use first.
    this._jfa = { scratchA: jfaScratch(), scratchB: jfaScratch(), fields: new Map() };

    // 3-frame rotating persistent Ring-Buffer Arena (ZERO per-frame GPUBuffer create/destroy!)
    this._frameCounter = 0;
    this._ringSlot = 0;
    this._uniRings = [0, 1, 2].map(() => this._createRing(65536, GPUBufferUsage.UNIFORM));
    this._stoRings = [0, 1, 2].map(() => this._createRing(524288, GPUBufferUsage.STORAGE));
    this._retiredBufs = [];
  }

  _onDeviceLost(device, info) {
    if (device !== this.device) return;
    this.device = null;
    console.warn(`WebGPU device lost (${info.reason || 'unknown'}): ${info.message}`);
    this._restoreDevice();
  }

  async _restoreDevice() {
    let failureReported = false;
    for (let delayMs = 250; ; delayMs = Math.min(delayMs * 2, 4000)) {
      // A hidden page is where devices get lost (the system reclaims the GPU), and it has
      // nothing to show; the replacement is asked for once the page is visible again.
      while (document.hidden) {
        await new Promise((resolve) => document.addEventListener('visibilitychange', resolve, { once: true }));
      }
      try {
        await this._acquireDevice();
        break;
      } catch (err) {
        if (!failureReported) {
          failureReported = true;
          console.error('WebGPU device could not be replaced yet; retrying', err);
        }
      }
      await new Promise((resolve) => setTimeout(resolve, delayMs));
    }
    if (this.onDeviceRestored) this.onDeviceRestored();
  }

  _compileSsotModules(src) {
    const commonMatch = src.match(/\/\/ @common-begin([\s\S]*?)\/\/ @common-end/);
    if (!commonMatch) {
      throw new Error('Invalid SSOT shaders/valdi_glass.wgsl: missing // @common-begin ... // @common-end');
    }
    const commonCode = commonMatch[1];
    const mods = {};
    const stageRe = /\/\/ @stage\s+(\w+)\s*\n([\s\S]*?)(?=\/\/ @stage\s+\w+|$)/g;
    let m;
    while ((m = stageRe.exec(src)) !== null) {
      const name = m[1];
      const code = commonCode + '\n' + m[2];
      mods[name] = this.device.createShaderModule({ label: `valdi_glass.wgsl:${name}`, code });
      if (name !== 'glass') continue;
      for (const [variant, { options }] of Object.entries(GLASS_FRAGMENT_VARIANTS)) {
        mods[`glass/${variant}`] = Object.keys(options).length === 0
          ? mods.glass
          : this.device.createShaderModule({
              label: `valdi_glass.wgsl:glass/${variant}`,
              code: specializeWgsl(code, options),
            });
      }
    }
    return mods;
  }

  // A pipeline's bind group layout; asking the pipeline creates a new object each time.
  _layoutOf(pipeline) {
    let layout = this._layouts.get(pipeline);
    if (!layout) {
      layout = pipeline.getBindGroupLayout(0);
      this._layouts.set(pipeline, layout);
    }
    return layout;
  }

  _createRing(size, usage) {
    return {
      buf: this.device.createBuffer({ size, usage: usage | GPUBufferUsage.COPY_DST }),
      size,
      usage,
      cursor: 0,
    };
  }

  _allocRing(typedArray, isStorage) {
    const rings = isStorage ? this._stoRings : this._uniRings;
    const ring = rings[this._ringSlot];
    const byteLen = typedArray ? typedArray.byteLength : 0;
    const rawLen = Math.max(64, Math.ceil(byteLen / 16) * 16);
    const aligned = Math.ceil(rawLen / 256) * 256;
    if (ring.cursor + aligned > ring.size) {
      const nextSize = Math.max(ring.size * 2, ring.cursor + aligned + 65536);
      this._retiredBufs.push(ring.buf);
      ring.buf = this.device.createBuffer({ size: nextSize, usage: ring.usage | GPUBufferUsage.COPY_DST });
      ring.size = nextSize;
      ring.cursor = 0;
    }
    const offset = ring.cursor;
    ring.cursor += aligned;
    if (byteLen > 0) {
      this.device.queue.writeBuffer(ring.buf, offset, typedArray);
    }
    return { buffer: ring.buf, offset, size: rawLen };
  }

  _makePso(vsMod, vs, fsMod, fs, format, blendPremul) {
    const target = { format };
    if (blendPremul) {
      target.blend = {
        color: { srcFactor: 'one', dstFactor: 'one-minus-src-alpha', operation: 'add' },
        alpha: { srcFactor: 'one', dstFactor: 'one-minus-src-alpha', operation: 'add' },
      };
    }
    return this.device.createRenderPipeline({
      label: `${vs}/${fsMod}:${fs}`,
      layout: 'auto',
      vertex: { module: this.stageModules[vsMod], entryPoint: vs },
      fragment: { module: this.stageModules[fsMod], entryPoint: fs, targets: [target] },
      primitive: { topology: 'triangle-list' },
    });
  }

  _createPipelines() {
    const f16 = 'rgba16float';
    const f32 = 'rgba32float';
    const glassPso = (variant, vs) =>
      this._makePso('glass', vs, `glass/${variant}`, GLASS_FRAGMENT_VARIANTS[variant].entryPoint, f16, true);
    return {
      mesh:     this._makePso('mesh',       'mesh_vs',       'mesh',     'mesh_fs',        f16, true),
      quad:     this._makePso('quad',       'quad_vs',       'quad',     'quad_fs',        f16, true),
      shadow:   this._makePso('shadow',     'shadow_vs',     'shadow',   'shadow_fs',      f16, true),
      sprite:   this._makePso('sprite',     'sprite_vs',     'sprite',   'sprite_fs',      f16, true),
      poly:     this._makePso('poly',       'poly_vs',       'poly',     'poly_fs',        f16, true),
      blurDown: this._makePso('fullscreen', 'fullscreen_vs', 'blur',     'blur_down_fs',   f16, false),
      blurUp:   this._makePso('fullscreen', 'fullscreen_vs', 'blur',     'blur_up_fs',     f16, false),
      varBlur:  this._makePso('var_blur',   'var_blur_vs',   'var_blur', 'var_blur_fs',    f16, true),
      glassBg:       glassPso('glassBg',       'glass_vs'),
      glassBgSingle: glassPso('glassBgSingle', 'glass_vs'),
      glassBgRim:    glassPso('glassBgRim',    'glass_vs'),
      glassFg:       glassPso('glassFg',       'glass_fg_vs'),
      glassFgSingle: glassPso('glassFgSingle', 'glass_fg_vs'),
      glassInterior: this._makePso('glass',      'glass_interior_vs', 'glass',    'glass_interior_fs', f16, false),
      jfaInit:  this._makePso('fullscreen', 'fullscreen_vs', 'jfa',      'jfa_init_fs',    f32, false),
      jfaJump:  this._makePso('fullscreen', 'fullscreen_vs', 'jfa',      'jfa_jump_fs',    f32, false),
      jfaComp:  this._makePso('jfa',        'jfa_comp_vs',   'jfa',      'jfa_comp_fs',    f16, true),
      present:  this._makePso('fullscreen', 'fullscreen_vs', 'present',  'present_sdr_fs', this.canvasFormat, false),
    };
  }

  _makeRt(w, h, format = 'rgba16float', mipLevelCount = 1, renderTarget = true) {
    let usage = GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_SRC | GPUTextureUsage.COPY_DST;
    if (renderTarget) usage |= GPUTextureUsage.RENDER_ATTACHMENT;
    const tex = this.device.createTexture({
      size: [Math.max(1, w), Math.max(1, h)],
      format,
      mipLevelCount,
      usage,
    });
    return { tex, view: tex.createView(), w: Math.max(1, w), h: Math.max(1, h) };
  }

  ensureTargets(w, h) {
    if (this.rtW === w && this.rtH === h && this.targets) return;
    if (this.targets) {
      for (const t of Object.values(this.targets)) t.tex.destroy();
    }
    this.rtW = w;
    this.rtH = h;
    this._heldBackgroundKey = null;
    const hw = Math.max(1, w >> 1), hh = Math.max(1, h >> 1);
    const qw = Math.max(1, w >> 2), qh = Math.max(1, h >> 2);
    const ew = Math.max(1, w >> 3), eh = Math.max(1, h >> 3);
    this.targets = {
      scene:       this._makeRt(w, h, 'rgba16float'),
      half:        this._makeRt(hw, hh, 'rgba16float'),
      qtr:         this._makeRt(qw, qh, 'rgba16float'),
      eighth:      this._makeRt(ew, eh, 'rgba16float'),
      blur1:       this._makeRt(hw, hh, 'rgba16float'),
      blur2:       this._makeRt(qw, qh, 'rgba16float'),
      bgMip:       this._makeRt(Math.max(8, w), Math.max(8, h), 'rgba16float', 4, false),
      backdropMip: this._makeRt(Math.max(8, w), Math.max(8, h), 'rgba16float', 4, false),
    };
    this.targets.bgMip.mip0View = this.targets.bgMip.tex.createView({ baseMipLevel: 0, mipLevelCount: 1 });
    this.targets.backdropMip.mip0View = this.targets.backdropMip.tex.createView({ baseMipLevel: 0, mipLevelCount: 1 });
    this._presentBg = this.device.createBindGroup({
      layout: this._layoutOf(this.pipelines.present),
      entries: [
        { binding: 3, resource: this.targets.scene.view },
        { binding: 5, resource: this.linearSampler },
      ],
    });
  }

  _createSunsetArtworkTexture() {
    const sz = 256;
    const data = new Uint8Array(sz * sz * 4);
    for (let y = 0; y < sz; y++) {
      const fy = y / (sz - 1);
      for (let x = 0; x < sz; x++) {
        const fx = x / (sz - 1);
        let r = 0.14 + 0.82 * Math.pow(fy, 0.75);
        let g = 0.22 + 0.42 * Math.sin(fy * Math.PI) + 0.18 * (1 - fx);
        let b = 0.65 + 0.30 * (1 - fy);
        const dx = fx - 0.66, dy = fy - 0.34;
        const sun = Math.exp(-(dx * dx + dy * dy) * 34.0);
        r += sun * 0.95; g += sun * 0.78; b += sun * 0.40;
        const r1 = 0.60 + 0.10 * Math.sin(fx * 6.5) + 0.05 * Math.cos(fx * 15.0);
        const r2 = 0.72 + 0.08 * Math.cos(fx * 8.2 + 1.0);
        if (fy > r1) { r = 0.16 + 0.10 * (1 - fy); g = 0.14 + 0.14 * (1 - fy); b = 0.34 + 0.18 * (1 - fy); }
        if (fy > r2) { r = 0.07; g = 0.09; b = 0.18; }
        const idx = (y * sz + x) * 4;
        data[idx]     = Math.min(255, Math.max(0, Math.round(r * 255)));
        data[idx + 1] = Math.min(255, Math.max(0, Math.round(g * 255)));
        data[idx + 2] = Math.min(255, Math.max(0, Math.round(b * 255)));
        data[idx + 3] = 255;
      }
    }
    const tex = this.device.createTexture({
      size: [sz, sz],
      format: 'rgba8unorm-srgb',
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
    });
    this.device.queue.writeTexture({ texture: tex }, data, { bytesPerRow: sz * 4 }, [sz, sz]);
    this.polyTexView = tex.createView();
  }

  uploadWasmR8Atlas(heapU8, ptr, size, y0, y1) {
    if (!ptr || size <= 0) return;
    if (!this.wasmR8AtlasTex || this.wasmR8AtlasTex.width !== size) {
      if (this.wasmR8AtlasTex) this.wasmR8AtlasTex.destroy();
      this.wasmR8AtlasTex = this.device.createTexture({
        size: [size, size],
        format: 'r8unorm',
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
      });
      this.wasmR8AtlasView = this.wasmR8AtlasTex.createView();
      y0 = 0;
      y1 = size;
    }
    const rowStart = (y1 > y0 && y1 <= size) ? y0 : 0;
    const rowEnd = (y1 > y0 && y1 <= size) ? y1 : size;
    const rowCount = rowEnd - rowStart;
    if (rowCount <= 0) return;
    const byteOffset = ptr + rowStart * size;
    this.device.queue.writeTexture(
      { texture: this.wasmR8AtlasTex, origin: [0, rowStart, 0] },
      heapU8,
      { offset: byteOffset, bytesPerRow: size, rowsPerImage: rowCount },
      [size, rowCount, 1]
    );
  }

  uploadWasmColorAtlas(heapU8, ptr, size) {
    if (!ptr || size <= 0) return;
    if (!this.wasmColorAtlasTex || this.wasmColorAtlasTex.width !== size) {
      if (this.wasmColorAtlasTex) this.wasmColorAtlasTex.destroy();
      this.wasmColorAtlasTex = this.device.createTexture({
        size: [size, size],
        format: 'rgba8unorm-srgb',
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
      });
      this.wasmColorAtlasView = this.wasmColorAtlasTex.createView();
    }
    this.device.queue.writeTexture(
      { texture: this.wasmColorAtlasTex },
      heapU8,
      { offset: ptr, bytesPerRow: size * 4, rowsPerImage: size },
      [size, size, 1]
    );
  }

  // Copies the scene into `dstMip` level 0 and builds its blurred levels 1..3 from it.
  // `roi` ({x0, y0, x1, y1} in scene pixels), when given, is the only part that will be read:
  // just that part is refreshed and the rest of `dstMip` keeps what it had. A region covering
  // most of the screen is captured whole, as the native compositor does.
  _captureAndBlurInto(enc, dstMip, roi = null) {
    const t = this.targets;
    const useRoi = roi !== null &&
      (roi.x1 - roi.x0) * (roi.y1 - roi.y0) * 100 < t.scene.w * t.scene.h * 75;
    // The region at a level `shift` below the scene, grown by `pad` texels of that level.
    const at = (target, shift, pad) => {
      if (!useRoi) return null;
      const round = (1 << shift) - 1;
      return {
        x0: Math.max(0, (roi.x0 >> shift) - pad),
        y0: Math.max(0, (roi.y0 >> shift) - pad),
        x1: Math.min(target.w, ((roi.x1 + round) >> shift) + pad),
        y1: Math.min(target.h, ((roi.y1 + round) >> shift) + pad),
      };
    };
    const pad = BLUR_ROI_PAD;
    this.lastBlurPasses = (this.lastBlurPasses || 0) + 1;
    this._copyTexRect(enc, t.scene, dstMip.tex, 0, at(t.scene, 0, pad.mip0));
    this._runBlurPass(enc, this.pipelines.blurDown, t.scene,  t.half,   1.5, at(t.half,   1, pad.half));
    this._runBlurPass(enc, this.pipelines.blurDown, t.half,   t.qtr,    2.2, at(t.qtr,    2, pad.qtr));
    this._runBlurPass(enc, this.pipelines.blurDown, t.qtr,    t.eighth, 2.5, at(t.eighth, 3, pad.eighth));
    this._runBlurPass(enc, this.pipelines.blurUp,   t.eighth, t.blur2,  2.2, at(t.blur2,  2, pad.blur2));
    this._runBlurPass(enc, this.pipelines.blurUp,   t.blur2,  t.blur1,  1.4, at(t.blur1,  1, pad.blur1));
    this._copyTexRect(enc, t.blur1,  dstMip.tex, 1, at(t.blur1,  1, pad.blur1));
    this._copyTexRect(enc, t.blur2,  dstMip.tex, 2, at(t.blur2,  2, pad.blur2));
    this._copyTexRect(enc, t.eighth, dstMip.tex, 3, at(t.eighth, 3, pad.eighth));
  }

  // Blurs `src` into `dst`, the whole target or only `rect` of it (in texels of `dst`). With a
  // rect, the texels of `dst` outside it are left cleared and must not be read afterwards; see
  // BLUR_ROI_PAD.
  _runBlurPass(enc, pso, src, dst, offset, rect = null) {
    const bu = this._blurUniformScratch;
    bu[0] = 1 / src.w; bu[1] = 1 / src.h; bu[2] = offset; bu[3] = 0.0;
    const uRes = this._allocRing(bu, false);
    const bg = this.device.createBindGroup({
      layout: this._layoutOf(pso),
      entries: [
        { binding: 0, resource: uRes },
        { binding: 3, resource: src.view },
        { binding: 5, resource: this.linearSampler },
      ],
    });
    const pass = enc.beginRenderPass({
      colorAttachments: [{ view: dst.view, loadOp: 'clear', storeOp: 'store', clearValue: { r: 0, g: 0, b: 0, a: 1 } }],
    });
    if (rect) pass.setScissorRect(rect.x0, rect.y0, rect.x1 - rect.x0, rect.y1 - rect.y0);
    pass.setPipeline(pso);
    pass.setBindGroup(0, bg);
    pass.draw(6);
    pass.end();
  }

  // Copies `src` (level 0), whole or only `rect` of it, to the same place in `dstTex` level `dstMip`.
  _copyTexRect(enc, src, dstTex, dstMip, rect = null) {
    const r = rect || { x0: 0, y0: 0, x1: src.w, y1: src.h };
    enc.copyTextureToTexture(
      { texture: src.tex, mipLevel: 0, origin: [r.x0, r.y0, 0] },
      { texture: dstTex, mipLevel: dstMip, origin: [r.x0, r.y0, 0] },
      [r.x1 - r.x0, r.y1 - r.y0]
    );
  }

  // The distance field of a JFA glass shape, built on first use. A field depends only on the
  // shape: for a glyph mask, where the glyph is in the atlas and which packing of the atlas
  // that is; for an analytic shape, its kind. Must be called outside a render pass.
  _jfaField(enc, key, initBindings, uniformsForStep) {
    const jfa = this._jfa;
    let field = jfa.fields.get(key);
    if (field) {
      // Most recently used last.
      jfa.fields.delete(key);
      jfa.fields.set(key, field);
      return field.view;
    }
    if (jfa.fields.size >= JFA_FIELD_CACHE_SIZE) {
      const oldest = jfa.fields.keys().next().value;
      field = jfa.fields.get(oldest);
      jfa.fields.delete(oldest);
    } else {
      field = this._makeRt(JFA_FIELD_SIZE, JFA_FIELD_SIZE, 'rgba32float');
    }
    jfa.fields.set(key, field);

    const runPass = (pso, dst, entries) => {
      const pass = enc.beginRenderPass({
        colorAttachments: [{ view: dst.view, loadOp: 'clear', storeOp: 'store', clearValue: { r: -1, g: -1, b: -1, a: -1 } }],
      });
      pass.setPipeline(pso);
      pass.setBindGroup(0, this.device.createBindGroup({ layout: this._layoutOf(pso), entries }));
      pass.draw(6);
      pass.end();
    };
    runPass(this.pipelines.jfaInit, jfa.scratchA, [{ binding: 0, resource: uniformsForStep(0) }, ...initBindings]);
    let src = jfa.scratchA, spare = jfa.scratchB;
    const steps = [64, 32, 16, 8, 4, 2, 1];
    steps.forEach((step, i) => {
      // The last jump lands in the field itself.
      const dst = i === steps.length - 1 ? field : spare;
      runPass(this.pipelines.jfaJump, dst, [
        { binding: 0, resource: uniformsForStep(step) },
        { binding: 3, resource: src.view },
      ]);
      [src, spare] = [dst, src];
    });
    return field.view;
  }

  // 1:1 Isomorphic Native Wasm GlassScene Renderer (Zero-Skia skip_drawing + C++ Yoga + FreeType/HarfBuzz -> WebGPU):
  // Returns false, having drawn nothing, while there is no device.
  renderWasmScene(mod, headerPtr) {
    if (!this.device) return false;
    const hf = mod.HEAPF32;
    const hu = mod.HEAPU32;
    const hb = mod.HEAPU8;
    const h = headerPtr >>> 2;

    const vpW = Math.max(1, hf[h + 0]);
    const vpH = Math.max(1, hf[h + 1]);
    const scale = Math.max(1, hf[h + 2]);
    const ptrX = hf[h + 3];
    const ptrY = hf[h + 4];
    const clearColor = { r: hf[h + 5], g: hf[h + 6], b: hf[h + 7], a: hf[h + 8] };

    const pxW = Math.max(1, Math.round(vpW * scale));
    const pxH = Math.max(1, Math.round(vpH * scale));
    this.ensureTargets(pxW, pxH);

    // 1. Incremental dirty-row upload of FreeType 2 + HarfBuzz 12.2 R8 & RGBA8 glyph atlases
    const atlasPtr = hu[h + 30], atlasSize = hu[h + 31], atlasDirty = hu[h + 32];
    if (atlasDirty || !this.wasmR8AtlasView) {
      this.uploadWasmR8Atlas(hb, atlasPtr, atlasSize, hu[h + 33], hu[h + 34]);
    }
    const colAtlasPtr = hu[h + 36], colAtlasSize = hu[h + 37], colAtlasDirty = hu[h + 38];
    if (colAtlasDirty) {
      this.uploadWasmColorAtlas(hb, colAtlasPtr, colAtlasSize);
    }
    if (atlasDirty || colAtlasDirty) {
      mod._neovaldi_clear_atlas_dirty();
    }

    this._ringSlot = (this._frameCounter++) % 3;
    this._uniRings[this._ringSlot].cursor = 0;
    this._stoRings[this._ringSlot].cursor = 0;

    const sliceBytes = (ptr, count, stride, minBytes) =>
      (ptr && count > 0) ? hb.subarray(ptr, ptr + count * stride) : new Uint8Array(minBytes);

    const clipsPtr = hu[h + 10], clipsCnt = hu[h + 11];
    const clipRes = (clipsPtr && clipsCnt > 0)
      ? this._allocRing(hb.subarray(clipsPtr, clipsPtr + clipsCnt * 32), true)
      : this._allocRing(new Float32Array([0, 0, vpW, vpH, 0, 4, 0, 0]), true);

    const shadowRes = this._allocRing(sliceBytes(hu[h + 12], hu[h + 13], 64,  64),  true);
    const quadRes   = this._allocRing(sliceBytes(hu[h + 14], hu[h + 15], 96,  96),  true);
    const spriteRes = this._allocRing(sliceBytes(hu[h + 16], hu[h + 17], 64,  64),  true);
    const polyRes   = this._allocRing(sliceBytes(hu[h + 18], hu[h + 19], 64,  64),  true);
    const glassesPtr = hu[h + 20], glassesCnt = hu[h + 21];
    const glassRes  = this._allocRing(sliceBytes(glassesPtr, glassesCnt, 96,  96),  true);
    const jfasPtr   = hu[h + 22], jfasCnt    = hu[h + 23];
    const jfaRes    = this._allocRing(sliceBytes(jfasPtr,    jfasCnt,    80,  80),  true);
    const vbRes     = this._allocRing(sliceBytes(hu[h + 24], hu[h + 25], 64,  64),  true);
    const meshRes   = this._allocRing(sliceBytes(hu[h + 26], hu[h + 27], 256, 256), true);

    const frameRes = this._allocRing(new Float32Array([
      vpW, vpH, 1 / vpW, 1 / vpH, scale, 0.0, ptrX, ptrY,
    ]), false);

    const enc = this.device.createCommandEncoder();
    const t = this.targets;
    const invScale = 1.0 / scale;
    this.lastBlurPasses = 0;

    // The wallpaper rarely changes while everything above it animates. When the background is
    // the one whose picture and blur pyramid are still held, the frame starts from that picture
    // instead of drawing and blurring it again.
    const backgroundKey = hu[h + 40] + ':' + hu[h + 41];
    const reuseBackground = backgroundKey !== '0:0' && this._heldBackgroundKey === backgroundKey;
    let scenePass = null;
    if (reuseBackground) {
      enc.copyTextureToTexture(
        { texture: t.bgMip.tex, mipLevel: 0 }, { texture: t.scene.tex },
        { width: t.scene.w, height: t.scene.h });
    } else {
      this._heldBackgroundKey = null;
      scenePass = enc.beginRenderPass({
        colorAttachments: [{ view: t.scene.view, loadOp: 'clear', storeOp: 'store', clearValue: clearColor }],
      });
    }
    const ensureScenePass = () => {
      if (!scenePass) {
        scenePass = enc.beginRenderPass({
          colorAttachments: [{ view: t.scene.view, loadOp: 'load', storeOp: 'store' }],
        });
      }
      return scenePass;
    };
    const endScenePass = () => {
      if (scenePass) { scenePass.end(); scenePass = null; }
    };

    const batchesPtr = hu[h + 28] >>> 2;
    const batchesCnt = hu[h + 29];
    const gBaseU32 = glassesPtr >>> 2;
    const jBaseU32 = jfasPtr >>> 2;
    const sBaseU32 = hu[h + 16] >>> 2;
    const vBaseU32 = hu[h + 24] >>> 2;
    const atlasEpoch = hu[h + 35];
    const isNestedGlassBatch = (offset) => (hu[gBaseU32 + offset * GLASS_WORDS + GLASS_FLAGS] & 1) !== 0;

    // The part of the screen, in scene pixels, where batches [first, end) of `layer` read the
    // backdrop: glass and variable blur around themselves, vibrant text under itself. Null when
    // none of them is on screen.
    const backdropReadRoi = (first, end, layer) => {
      let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
      const add = (i, pad) => {
        const ax0 = Math.max(0, hf[i] - pad), ay0 = Math.max(0, hf[i + 1] - pad);
        const ax1 = Math.min(vpW, hf[i] + hf[i + 2] + pad), ay1 = Math.min(vpH, hf[i + 1] + hf[i + 3] + pad);
        if (ax1 <= ax0 || ay1 <= ay0) return; // Off screen: parked, or scrolled away.
        x0 = Math.min(x0, ax0); y0 = Math.min(y0, ay0);
        x1 = Math.max(x1, ax1); y1 = Math.max(y1, ay1);
      };
      for (let i = first; i < end; i++) {
        const w = batchesPtr + i * 4;
        const kind = hu[w], offset = hu[w + 1], count = hu[w + 2];
        if (hu[w + 3] !== layer) continue;
        for (let k = offset; k < offset + count; k++) {
          if (kind === 4 || kind === 5) {
            add(gBaseU32 + k * GLASS_WORDS, BACKDROP_READ_PAD_PTS);
          } else if (kind === 7) {
            add(jBaseU32 + k * 20, BACKDROP_READ_PAD_PTS);
          } else if (kind === 6) {
            add(vBaseU32 + k * 16, BACKDROP_READ_PAD_PTS);
          } else if (kind === 2 && hu[sBaseU32 + k * 16 + 14] !== 0) {
            // A sprite may be rotated about its centre; half its diagonal covers any angle.
            const si = sBaseU32 + k * 16;
            add(si, hf[si + 13] === 0 ? 0 : Math.hypot(hf[si + 2], hf[si + 3]) * 0.5);
          }
        }
      }
      if (x1 <= x0 || y1 <= y0) return null;
      return {
        x0: Math.floor(x0 * scale), y0: Math.floor(y0 * scale),
        x1: Math.min(pxW, Math.ceil(x1 * scale)), y1: Math.min(pxH, Math.ceil(y1 * scale)),
      };
    };

    // Where a content glass that overlaps an earlier one stops reading its own capture: after
    // the foreground batch of the same glasses, or before the next separate glass. Matches the
    // isolated overlap span of execute_layer_batches in src/glass_renderer.cpp.
    const overlapSpanEnd = (first) => {
      const w0 = batchesPtr + first * 4;
      const fgEnd = hu[w0 + 1] + hu[w0 + 2];
      let end = first + 1;
      for (; end < batchesCnt; end++) {
        const w = batchesPtr + end * 4;
        const kind = hu[w], offset = hu[w + 1], count = hu[w + 2];
        if (hu[w + 3] !== 2) break;
        if (count === 0) continue;
        if (kind === 7 || (kind === 4 && !isNestedGlassBatch(offset))) break;
        if (kind === 5 && offset + count === fgEnd) { end++; break; }
      }
      return end;
    };

    let bgCaptured = reuseBackground;
    let overlayCaptured = false;
    const drawnContentGlass = [];
    let shadowBg = null, quadBg = null, meshBg = null, polyBg = null;
    const spriteBgs = new Map();

    const rectsOverlap = (a, b) =>
      a[0] < b[0] + b[2] && a[0] + a[2] > b[0] && a[1] < b[1] + b[3] && a[1] + a[3] > b[1];

    // What the current layer's batches read as their backdrop, and what the batch being drawn
    // reads: the same, except inside the span of a content glass that overlaps an earlier one.
    let layerBackdropView = t.bgMip.view;
    let activeBackdropView = layerBackdropView;
    let overlapSpanEndIndex = -1;

    for (let bi = 0; bi < batchesCnt; bi++) {
      const bw = batchesPtr + bi * 4;
      const kind   = hu[bw + 0];
      const offset = hu[bw + 1];
      const count  = hu[bw + 2];
      const layer  = hu[bw + 3]; // 1 = Background, 2 = Content, 3 = Overlay
      if (bi === overlapSpanEndIndex) {
        activeBackdropView = layerBackdropView;
        overlapSpanEndIndex = -1;
      }
      if (count === 0) continue;
      if (layer === 1 && reuseBackground) continue;

      // 3-Layer Optical Transitions (matching Compositor3L in glass_renderer.cpp 1:1!)
      if (layer >= 2 && !bgCaptured) {
        endScenePass();
        this._captureAndBlurInto(enc, t.bgMip);
        this._heldBackgroundKey = backgroundKey;
        bgCaptured = true;
        layerBackdropView = activeBackdropView = t.bgMip.view;
      }
      if (layer === 3 && !overlayCaptured) {
        // The overlay reads the finished content as its backdrop, but only where something of
        // it reads a backdrop at all; with nothing of the kind on screen there is no capture.
        const roi = backdropReadRoi(bi, batchesCnt, 3);
        if (roi) {
          endScenePass();
          this._captureAndBlurInto(enc, t.backdropMip, roi);
          layerBackdropView = t.backdropMip.view;
        }
        overlayCaptured = true;
        activeBackdropView = layerBackdropView;
        overlapSpanEndIndex = -1;
      }

      if (kind === 0) { // Shadow
        if (!shadowBg) {
          shadowBg = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.shadow),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: shadowRes },
              { binding: 2, resource: clipRes },
            ],
          });
        }
        const pass = ensureScenePass();
        pass.setPipeline(this.pipelines.shadow);
        pass.setBindGroup(0, shadowBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === 1) { // Quad
        if (!quadBg) {
          quadBg = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.quad),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: quadRes },
              { binding: 2, resource: clipRes },
            ],
          });
        }
        const pass = ensureScenePass();
        pass.setPipeline(this.pipelines.quad);
        pass.setBindGroup(0, quadBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === 2) { // MonoSprite (FreeType + HarfBuzz R8 Atlas + Vibrancy!)
        const atlasView = this.wasmR8AtlasView;
        if (!atlasView) continue;
        // Text batches differ only in the backdrop they sample for vibrancy.
        let spBg = spriteBgs.get(activeBackdropView);
        if (!spBg) {
          spBg = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.sprite),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: spriteRes },
              { binding: 2, resource: clipRes },
              { binding: 3, resource: atlasView },
              { binding: 4, resource: activeBackdropView },
              { binding: 5, resource: this.linearSampler },
            ],
          });
          spriteBgs.set(activeBackdropView, spBg);
        }
        const pass = ensureScenePass();
        pass.setPipeline(this.pipelines.sprite);
        pass.setBindGroup(0, spBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === 3) { // PolySprite
        const texView = this.wasmColorAtlasView || this.polyTexView;
        if (!texView) continue;
        if (!polyBg) {
          polyBg = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.poly),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: polyRes },
              { binding: 2, resource: clipRes },
              { binding: 3, resource: texView },
              { binding: 5, resource: this.linearSampler },
            ],
          });
        }
        const pass = ensureScenePass();
        pass.setPipeline(this.pipelines.poly);
        pass.setBindGroup(0, polyBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === 4) { // GlassBg (Disjoint Hardware Instancing OR Metaball merge_group!)
        const g0Idx = gBaseU32 + offset * GLASS_WORDS;
        const mergeGroup = hu[g0Idx + GLASS_MERGE_GROUP];

        if (layer === 2 && !isNestedGlassBatch(offset)) {
          let overlaps = false;
          for (let k = 0; k < count && !overlaps; k++) {
            const gk = gBaseU32 + (offset + k) * GLASS_WORDS;
            const r = [hf[gk], hf[gk + 1], hf[gk + 2], hf[gk + 3]];
            for (const prev of drawnContentGlass) {
              if (rectsOverlap(r, prev)) { overlaps = true; break; }
            }
          }
          if (overlaps) {
            // This glass lies over one already drawn, so it must see that one: what has been
            // drawn so far is captured, only where the batches up to this glass's foreground
            // read it, and those batches read the capture instead of the layer's backdrop.
            overlapSpanEndIndex = overlapSpanEnd(bi);
            const roi = backdropReadRoi(bi, overlapSpanEndIndex, 2);
            if (roi) {
              endScenePass();
              this._captureAndBlurInto(enc, t.backdropMip, roi);
            }
            activeBackdropView = t.backdropMip.view;
          }
          for (let k = 0; k < count; k++) {
            const gk = gBaseU32 + (offset + k) * GLASS_WORDS;
            drawnContentGlass.push([hf[gk], hf[gk + 1], hf[gk + 2], hf[gk + 3]]);
          }
        }

        const isMerged = (count > 1 && mergeGroup !== 0);
        // The variant with the least in it that can still draw every glass of the batch, and
        // whether any of them has an interior worth its own draw; same rules as native.
        let bgPso = this.pipelines.glassBg;
        let anyInterior = false;
        if (!isMerged) {
          let allStandardLarge = true;
          for (let k = 0; k < count; k++) {
            const gk = gBaseU32 + (offset + k) * GLASS_WORDS;
            const flags = hu[gk + GLASS_FLAGS];
            const profile = (flags >>> 1) & 7, grain = (flags >>> 4) & 15;
            const blurLod = hf[gk + GLASS_BLUR_LOD];
            const minSide = Math.min(hf[gk + 2], hf[gk + 3]);
            if (!(profile === 0 && grain === 0 && blurLod >= 0.45 &&
                  hf[gk + GLASS_SPECULAR_GAIN] <= 1.95 && minSide > 84.0)) {
              allStandardLarge = false;
            }
            if (blurLod >= 0.45 && minSide > 16.0) anyInterior = true;
          }
          bgPso = allStandardLarge ? this.pipelines.glassBgRim : this.pipelines.glassBgSingle;
        }
        const f32 = this._gbuScratchF32;
        const u32 = this._gbuScratchU32;
        f32[0] = vpW; f32[1] = vpH;
        f32[2] = 1 / vpW; f32[3] = 1 / vpH;
        u32[4] = offset;
        u32[5] = isMerged ? count : 1;
        f32[6] = ptrX; f32[7] = ptrY;
        f32[8] = invScale;
        f32[9] = 0.0;
        const gbuRes = this._allocRing(new Uint8Array(this._gbuScratchBuf), false);
        const entries = [
          { binding: 0, resource: gbuRes },
          { binding: 1, resource: glassRes },
          { binding: 2, resource: clipRes },
          { binding: 3, resource: activeBackdropView },
          { binding: 5, resource: this.linearSampler },
        ];
        const bg = this.device.createBindGroup({ layout: this._layoutOf(bgPso), entries });
        const pass = ensureScenePass();
        pass.setPipeline(bgPso);
        pass.setBindGroup(0, bg);
        pass.draw(24, isMerged ? 1 : count, 0, 0);
        if (anyInterior) {
          const bgInt = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.glassInterior),
            entries,
          });
          pass.setPipeline(this.pipelines.glassInterior);
          pass.setBindGroup(0, bgInt);
          pass.draw(6, count, 0, 0);
        }
      } else if (kind === 5) { // GlassFg
        const g0Idx = gBaseU32 + offset * GLASS_WORDS;
        const mergeGroup = hu[g0Idx + GLASS_MERGE_GROUP];
        const isMerged = (count > 1 && mergeGroup !== 0);
        let fgPso = this.pipelines.glassFg;
        if (!isMerged) {
          let allStandard = true;
          for (let k = 0; k < count && allStandard; k++) {
            const gk = gBaseU32 + (offset + k) * GLASS_WORDS;
            allStandard = ((hu[gk + GLASS_FLAGS] >>> 1) & 7) === 0 && hf[gk + GLASS_SPECULAR_GAIN] <= 1.95;
          }
          if (allStandard) fgPso = this.pipelines.glassFgSingle;
        }
        const f32 = this._gbuScratchF32;
        const u32 = this._gbuScratchU32;
        f32[0] = vpW; f32[1] = vpH;
        f32[2] = 1 / vpW; f32[3] = 1 / vpH;
        u32[4] = offset;
        u32[5] = isMerged ? count : 1;
        f32[6] = ptrX; f32[7] = ptrY;
        f32[8] = invScale;
        f32[9] = 0.0;
        const gbuRes = this._allocRing(new Uint8Array(this._gbuScratchBuf), false);
        const fgBg = this.device.createBindGroup({
          layout: this._layoutOf(fgPso),
          entries: [
            { binding: 0, resource: gbuRes },
            { binding: 1, resource: glassRes },
            { binding: 2, resource: clipRes },
            { binding: 3, resource: activeBackdropView },
            { binding: 5, resource: this.linearSampler },
          ],
        });
        const pass = ensureScenePass();
        pass.setPipeline(fgPso);
        pass.setBindGroup(0, fgBg);
        pass.draw(24, isMerged ? 1 : count, 0, 0);
      } else if (kind === 6) { // VariableBlur
        const vBg = this.device.createBindGroup({
          layout: this._layoutOf(this.pipelines.varBlur),
          entries: [
            { binding: 0, resource: frameRes },
            { binding: 1, resource: vbRes },
            { binding: 2, resource: clipRes },
            { binding: 3, resource: activeBackdropView },
            { binding: 5, resource: this.linearSampler },
          ],
        });
        const pass = ensureScenePass();
        pass.setPipeline(this.pipelines.varBlur);
        pass.setBindGroup(0, vBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === 7) { // JfaGlass
        const texFallback = this.wasmR8AtlasView || this.polyTexView;
        for (let ji = 0; ji < count; ji++) {
          const instIdx = offset + ji;
          const jBase = jBaseU32 + instIdx * 20;
          const shapeKind = hu[jBase + 19];
          const fieldKey = shapeKind === 0
            ? `glyph:${hf[jBase + 4]},${hf[jBase + 5]},${hf[jBase + 6]},${hf[jBase + 7]}:${atlasEpoch}`
            : `shape:${shapeKind}`;
          const makeJfaU = (step) => {
            const ub = new ArrayBuffer(48);
            const uf = new Float32Array(ub);
            const uu = new Uint32Array(ub);
            uf.set([JFA_FIELD_SIZE, JFA_FIELD_SIZE, 1 / JFA_FIELD_SIZE, 1 / JFA_FIELD_SIZE,
                    vpW, vpH, 1 / vpW, 1 / vpH, ptrX, ptrY, step, 0]);
            uu[11] = instIdx;
            return this._allocRing(new Uint8Array(ub), false);
          };
          if (!this._jfa.fields.has(fieldKey)) endScenePass();
          const fieldView = this._jfaField(enc, fieldKey, [
            { binding: 1, resource: jfaRes },
            { binding: 3, resource: texFallback },
            { binding: 5, resource: this.linearSampler },
          ], makeJfaU);
          const compBg = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.jfaComp),
            entries: [
              { binding: 0, resource: makeJfaU(0) },
              { binding: 1, resource: jfaRes },
              { binding: 3, resource: fieldView },
              { binding: 4, resource: activeBackdropView },
              { binding: 5, resource: this.linearSampler },
            ],
          });
          const pass = ensureScenePass();
          pass.setPipeline(this.pipelines.jfaComp);
          pass.setBindGroup(0, compBg);
          pass.draw(6);
        }
      } else if (kind === 8) { // MeshGradient
        if (!meshBg) {
          meshBg = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.mesh),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: meshRes },
              { binding: 2, resource: clipRes },
            ],
          });
        }
        const pass = ensureScenePass();
        pass.setPipeline(this.pipelines.mesh);
        pass.setBindGroup(0, meshBg);
        pass.draw(6, count, 0, offset);
      }
    }
    endScenePass();

    const presentView = this.context.getCurrentTexture().createView();
    const presentPass = enc.beginRenderPass({
      colorAttachments: [{ view: presentView, loadOp: 'clear', storeOp: 'store', clearValue: { r: 0, g: 0, b: 0, a: 1 } }],
    });
    presentPass.setPipeline(this.pipelines.present);
    presentPass.setBindGroup(0, this._presentBg);
    presentPass.draw(6);
    presentPass.end();

    this.device.queue.submit([enc.finish()]);
    if (this._retiredBufs.length > 0) {
      const toDestroy = this._retiredBufs.splice(0);
      this.device.queue.onSubmittedWorkDone().then(() => {
        for (const buf of toDestroy) buf.destroy();
      });
    }
    return true;
  }

  // Shows the last rendered frame again without rendering the scene. A WebGPU canvas shows a
  // frame only until the browser next asks it for one; the page calls this after it has read
  // the canvas back or been shown again, when no new frame is due.
  presentLastFrame() {
    if (!this.device || !this._presentBg) return;
    const enc = this.device.createCommandEncoder();
    const pass = enc.beginRenderPass({
      colorAttachments: [{
        view: this.context.getCurrentTexture().createView(),
        loadOp: 'clear', storeOp: 'store', clearValue: { r: 0, g: 0, b: 0, a: 1 },
      }],
    });
    pass.setPipeline(this.pipelines.present);
    pass.setBindGroup(0, this._presentBg);
    pass.draw(6);
    pass.end();
    this.device.queue.submit([enc.finish()]);
  }
}
