// Ultra-thin WebGPU RHI matching include/valdi_glass/rhi.hpp.
// Consumes the EXACT SINGLE SOURCE OF TRUTH shader: shaders/valdi_glass.wgsl
// (identical binding contract 0..5 across Vulkan 1.1, Apple Metal, and WebGPU!).

// Where everything lies in Wasm memory and in the uniform blocks: word offsets, strides, batch
// kinds, layers and flag bits. Generated from abi/scene_abi.json; nothing here indexes that
// memory with a number of its own (tools/gen_scene_abi.mjs --check refuses it).
import {
  BatchDesc, BatchKind, BlurParams, ClipRect, FramePyramid, FrameResourceLoss, FrameStepKind,
  FrameTarget, FrameUniforms, GlassBatchUniforms, GlassInstance, GlassVariant, JFA_FIELD_SLOTS,
  ImageTexture, JfaGlassInstance, JfaUniforms, MeshGradientInstance, MonoSpriteInstance, PlanStep,
  PolySpriteInstance, QuadInstance, SceneHeader, ShadowInstance, VariableBlurInstance,
} from './scene_abi.mjs';

// Writes the two components of a vec2 at word `i` of a uniform block.
const put2 = (words, i, x, y) => { words[i] = x; words[i + 1] = y; };

// Clip 0, the viewport, for a scene that brings no clips.
function viewportClipRect(vpW, vpH) {
  const clip = new Float32Array(ClipRect.WORDS);
  clip[ClipRect.W] = vpW;
  clip[ClipRect.H] = vpH;
  clip[ClipRect.SQUIRCLE_N] = 4;
  return clip;
}

// The fragment variants of the glass stage. Each is the stage's code with some of its `OPT_*`
// constants turned off, so a batch that cannot use a feature does not pay for it. This is the
// one table of them: tools/compile_shaders.mjs builds the native SPIR-V variants from it. Which
// variant a batch is drawn with is the frame plan's decision (GlassVariant, named as these are
// without the `glass` prefix; FramePlanner in src/frame_plan.cpp).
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

// The side of a JFA distance field, and the jumps that build one that size. Which fields are
// kept, and in which slot, is the frame plan's decision.
// What a frame plan is told is gone when nothing the frames before left behind can be counted
// on: a new device, or a frame whose plan was not executed to its end.
const LOST_EVERYTHING = FrameResourceLoss.Pyramids | FrameResourceLoss.JfaFields | FrameResourceLoss.Layers;

const JFA_FIELD_SIZE = 128;
const JFA_JUMP_STEPS = [64, 32, 16, 8, 4, 2, 1];

// The pipeline of each GlassVariant.
const GLASS_VARIANT_PIPELINE = Object.keys(GLASS_FRAGMENT_VARIANTS).reduce((byVariant, name) => {
  const variant = GlassVariant[name.replace(/^glass/, '')];
  if (variant === undefined) throw new Error(`glass fragment variant ${name} is not a GlassVariant of the scene ABI`);
  byVariant[variant] = name;
  return byVariant;
}, []);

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
    this._blurUniformScratch = new Float32Array(BlurParams.WORDS);
    // A uniform block is allocated in multiples of 16 bytes.
    this._gbuScratchBuf = new ArrayBuffer(Math.ceil(GlassBatchUniforms.BYTES / 16) * 16);
    this._gbuScratchF32 = new Float32Array(this._gbuScratchBuf);
    this._gbuScratchU32 = new Uint32Array(this._gbuScratchBuf);
    // The last frame plan executed, for the page's ?debug read-out and for
    // tools/web_retain_check.mjs: how long it was and what it asked of the GPU.
    this.lastPlan = { steps: 0, captures: 0, draws: 0, blurPasses: 0, copies: 0, damageRects: 0, damagePx: 0, presented: 0, retained: false, frame: 0 };
    // Whether the planner is told that this compositor keeps the Content and Composite targets
    // between frames (FramePlanInputs::retained_layers), so that a frame redraws only what
    // changed. The page may turn it off at any time (`?retain=0`); the next frame is then
    // planned in full, as every frame was before.
    this.retainedLayers = true;
    this._retainedLayersTold = null;
    // For tools that drive the page from outside (tools/web_retain_check.mjs).
    canvas.valdiGlassRhi = this;
  }

  static async create(canvas, wgslUrl = new URL('./valdi_glass.wgsl', import.meta.url).href) {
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
    this._presentBgs = [];
    this._presented = -1;
    // What the frame planner is told is gone (FrameResourceLoss) when the next frame is planned.
    this._lostResources = LOST_EVERYTHING;
    this._retainedLayersTold = null;
    // { tex, view } of the engine's R8 glyph atlas and its colour atlas, once uploaded.
    this._glyphAtlas = null;
    this._colorAtlas = null;
    // WasmImageTexture::id -> { tex, view }: images that have a texture of their own.
    this._imageTextures = new Map();
    this._createSunsetArtworkTexture();

    const jfaScratch = () => this._makeRt(JFA_FIELD_SIZE, JFA_FIELD_SIZE, 'rgba32float');
    // `fields` holds the finished distance fields by the slot the frame plan gives them, each
    // created when a plan first builds it.
    this._jfa = { scratchA: jfaScratch(), scratchB: jfaScratch(), fields: new Array(JFA_FIELD_SLOTS).fill(null) };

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
    this._lostResources |= FrameResourceLoss.Pyramids | FrameResourceLoss.Layers;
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
    // The targets and pyramids as a frame plan names them.
    const t = this.targets;
    this._planTargets = [];
    this._planTargets[FrameTarget.Scene] = t.scene;
    this._planTargets[FrameTarget.Half] = t.half;
    this._planTargets[FrameTarget.Quarter] = t.qtr;
    this._planTargets[FrameTarget.Eighth] = t.eighth;
    this._planTargets[FrameTarget.Blur2] = t.blur2;
    this._planTargets[FrameTarget.Blur1] = t.blur1;
    this._planPyramids = [];
    this._planPyramids[FramePyramid.Background] = t.bgMip;
    this._planPyramids[FramePyramid.Local] = t.backdropMip;
    // The bind groups that show a target, by target, and the target shown last (-1: none yet).
    this._presentBgs = [];
    this._presented = -1;
  }

  // The Content and Composite targets of a plan made with kept layers: created when such a plan
  // is first asked for, before it is, so that the planner is told they hold nothing.
  _ensureLayerTargets() {
    const t = this.targets;
    if (t.content) return;
    t.content = this._makeRt(this.rtW, this.rtH, 'rgba16float');
    t.composite = this._makeRt(this.rtW, this.rtH, 'rgba16float');
    this._planTargets[FrameTarget.Content] = t.content;
    this._planTargets[FrameTarget.Composite] = t.composite;
    this._lostResources |= FrameResourceLoss.Layers;
  }

  // The target a plan step names. A plan names only what this compositor said it has.
  _planTarget(id) {
    const target = this._planTargets[id];
    if (!target) throw new Error(`frame plan names a target this compositor does not have: ${id}`);
    return target;
  }

  // Shows a target on the canvas. The canvas's texture is a new one every frame the browser
  // shows, so the whole of the target is drawn into it each time, whatever part of the target
  // the plan redrew.
  _presentTarget(enc, id) {
    if (!this._presentBgs[id]) {
      this._presentBgs[id] = this.device.createBindGroup({
        layout: this._layoutOf(this.pipelines.present),
        entries: [
          { binding: 3, resource: this._planTarget(id).view },
          { binding: 5, resource: this.linearSampler },
        ],
      });
    }
    this._presented = id;
    const pass = enc.beginRenderPass({
      colorAttachments: [{
        view: this.context.getCurrentTexture().createView(),
        loadOp: 'clear', storeOp: 'store', clearValue: { r: 0, g: 0, b: 0, a: 1 },
      }],
    });
    pass.setPipeline(this.pipelines.present);
    pass.setBindGroup(0, this._presentBgs[id]);
    pass.draw(6);
    pass.end();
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

  // Rows [y0, y1) of a square atlas texture from Wasm memory, where the whole of it starts at
  // `ptr`; all of it into a texture that is new. `held` is what this returned the last time.
  _uploadAtlasRows(held, heapU8, { ptr, size, y0, y1, format, bytesPerTexel }) {
    if (!ptr || size <= 0) return held;
    let atlas = held;
    if (!atlas || atlas.tex.width !== size) {
      if (atlas) atlas.tex.destroy();
      const tex = this.device.createTexture({
        size: [size, size],
        format,
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
      });
      atlas = { tex, view: tex.createView() };
      y0 = 0;
      y1 = size;
    }
    if (y1 > y0) {
      const bytesPerRow = size * bytesPerTexel;
      this.device.queue.writeTexture(
        { texture: atlas.tex, origin: [0, y0, 0] },
        heapU8,
        { offset: ptr + y0 * bytesPerRow, bytesPerRow, rowsPerImage: y1 - y0 },
        [size, y1 - y0, 1]
      );
    }
    return atlas;
  }

  // Makes the textures of single images the ones the header lists: those it no longer lists are
  // destroyed, those with pixels are created and filled. Returns whether there were any pixels.
  _syncImageTextures(heapU8, heapU32, ptr, count) {
    const listed = new Set();
    let uploaded = false;
    for (let i = 0; i < count; ++i) {
      const w = (ptr >>> 2) + i * ImageTexture.WORDS;
      const id = heapU32[w + ImageTexture.ID];
      const pixels = heapU32[w + ImageTexture.PIXELS_PTR];
      listed.add(id);
      if (!pixels) continue;
      uploaded = true;
      if (this._imageTextures.has(id)) continue;
      const width = heapU32[w + ImageTexture.WIDTH], height = heapU32[w + ImageTexture.HEIGHT];
      const tex = this.device.createTexture({
        size: [width, height],
        format: 'rgba8unorm-srgb',
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
      });
      this.device.queue.writeTexture(
        { texture: tex }, heapU8, { offset: pixels, bytesPerRow: width * 4, rowsPerImage: height }, [width, height, 1]);
      this._imageTextures.set(id, { tex, view: tex.createView() });
    }
    for (const [id, held] of this._imageTextures) {
      if (listed.has(id)) continue;
      held.tex.destroy(); // What was submitted with it still draws.
      this._imageTextures.delete(id);
    }
    return uploaded;
  }

  // Blurs `src` into `rect` of `dst` (in texels of `dst`). The texels of `dst` outside the rect
  // are left cleared.
  _runBlurPass(enc, pso, src, dst, offset, rect) {
    const bu = this._blurUniformScratch;
    put2(bu, BlurParams.TEXEL_SIZE, 1 / src.w, 1 / src.h);
    bu[BlurParams.OFFSET] = offset;
    bu[BlurParams.SNAP_Y_UV] = 0.0;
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
    pass.setScissorRect(rect.x0, rect.y0, rect.x1 - rect.x0, rect.y1 - rect.y0);
    pass.setPipeline(pso);
    pass.setBindGroup(0, bg);
    pass.draw(6);
    pass.end();
  }

  // Copies `rect` of `srcTex` level `srcMip` to the same place in `dstTex` level `dstMip`.
  _copyTexRect(enc, srcTex, srcMip, dstTex, dstMip, rect) {
    enc.copyTextureToTexture(
      { texture: srcTex, mipLevel: srcMip, origin: [rect.x0, rect.y0, 0] },
      { texture: dstTex, mipLevel: dstMip, origin: [rect.x0, rect.y0, 0] },
      [rect.x1 - rect.x0, rect.y1 - rect.y0]
    );
  }

  // Builds the distance field of a JFA glass shape into the field of `slot`. Must be called
  // outside a render pass.
  _buildJfaField(enc, slot, initBindings, uniformsForStep) {
    const jfa = this._jfa;
    if (!jfa.fields[slot]) jfa.fields[slot] = this._makeRt(JFA_FIELD_SIZE, JFA_FIELD_SIZE, 'rgba32float');
    const field = jfa.fields[slot];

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
    JFA_JUMP_STEPS.forEach((step, i) => {
      // The last jump lands in the field itself.
      const dst = i === JFA_JUMP_STEPS.length - 1 ? field : spare;
      runPass(this.pipelines.jfaJump, dst, [
        { binding: 0, resource: uniformsForStep(step) },
        { binding: 3, resource: src.view },
      ]);
      [src, spare] = [dst, src];
    });
  }

  // Renders the scene the Wasm host built (headerPtr: its WasmSceneHeader) by executing the
  // frame plan the engine makes for it. How a scene becomes a frame is decided there, once for
  // every renderer (FramePlanner, src/frame_plan.cpp): the order of the draws, what is captured
  // as a backdrop, when and where, which blur passes run over which texels, which glass variant
  // a batch uses, whether the background is redrawn, which JFA fields are built. What is decided
  // here is only what a GPU resource is: buffers, bind groups, passes, and textures that are
  // not there yet.
  // Returns false, having drawn nothing, while there is no device.
  renderWasmScene(mod, headerPtr) {
    if (!this.device) return false;
    const h = headerPtr >>> 2;
    const H = SceneHeader, B = BatchDesc, P = PlanStep;

    this.ensureTargets(mod.HEAPU32[h + H.TARGET_W], mod.HEAPU32[h + H.TARGET_H]);
    // An engine built before the switch existed plans every frame in full.
    const canRetain = typeof mod._neovaldi_set_retained_layers === 'function';
    const retained = this.retainedLayers && canRetain;
    if (retained !== this._retainedLayersTold) {
      if (canRetain) mod._neovaldi_set_retained_layers(retained ? 1 : 0);
      this._retainedLayersTold = retained;
    }
    if (retained) this._ensureLayerTargets();
    // Poly sprites are drawn from the colour atlas once there is one, and from the placeholder
    // picture until then: what was drawn from the one is not a picture of the other.
    if (!this._colorAtlas && mod.HEAPU32[h + H.COLOR_ATLAS_DIRTY_Y1] > mod.HEAPU32[h + H.COLOR_ATLAS_DIRTY_Y0]) {
      this._lostResources |= FrameResourceLoss.SpriteTexture;
    }
    // The plan counts on every step of it being executed, and is told what has been lost of
    // what the frames before left behind. Planning can grow Wasm memory, so the views of it
    // are taken afterwards.
    mod._neovaldi_plan_frame(this._lostResources);
    // Until the whole plan has been executed, nothing it promises to leave behind is there.
    this._lostResources = LOST_EVERYTHING;
    const hf = mod.HEAPF32;
    const hu = mod.HEAPU32;
    const hb = mod.HEAPU8;

    const vpW = Math.max(1, hf[h + H.VIEWPORT_W]);
    const vpH = Math.max(1, hf[h + H.VIEWPORT_H]);
    const scale = Math.max(1, hf[h + H.SCALE_FACTOR]);
    const ptrX = hf[h + H.POINTER_X];
    const ptrY = hf[h + H.POINTER_Y];
    const clearColor = { r: hf[h + H.CLEAR_R], g: hf[h + H.CLEAR_G], b: hf[h + H.CLEAR_B], a: hf[h + H.CLEAR_A] };

    // 1. Incremental dirty-row upload of FreeType 2 + HarfBuzz 12.2 R8 & RGBA8 glyph atlases
    const glyphRows = {
      ptr: hu[h + H.ATLAS_PTR], size: hu[h + H.ATLAS_SIZE],
      y0: hu[h + H.ATLAS_DIRTY_Y0], y1: hu[h + H.ATLAS_DIRTY_Y1],
      format: 'r8unorm', bytesPerTexel: 1,
    };
    const colorRows = {
      ptr: hu[h + H.COLOR_ATLAS_PTR], size: hu[h + H.COLOR_ATLAS_SIZE],
      y0: hu[h + H.COLOR_ATLAS_DIRTY_Y0], y1: hu[h + H.COLOR_ATLAS_DIRTY_Y1],
      format: 'rgba8unorm-srgb', bytesPerTexel: 4,
    };
    this._glyphAtlas = this._uploadAtlasRows(this._glyphAtlas, hb, glyphRows);
    // The colour atlas has no texture until something is in it: poly sprites are drawn from the
    // placeholder until then.
    if (colorRows.y1 > colorRows.y0) this._colorAtlas = this._uploadAtlasRows(this._colorAtlas, hb, colorRows);
    const newImages = this._syncImageTextures(hb, hu, hu[h + H.IMAGE_TEXTURES_PTR], hu[h + H.IMAGE_TEXTURES_COUNT]);
    if (glyphRows.y1 > glyphRows.y0 || colorRows.y1 > colorRows.y0 || newImages) mod._neovaldi_clear_atlas_dirty();

    this._ringSlot = (this._frameCounter++) % 3;
    this._uniRings[this._ringSlot].cursor = 0;
    this._stoRings[this._ringSlot].cursor = 0;

    // The bytes of an instance array, or one zeroed instance when the scene has none.
    const sliceBytes = (ptr, count, stride) =>
      (ptr && count > 0) ? hb.subarray(ptr, ptr + count * stride) : new Uint8Array(stride);

    const clipsPtr = hu[h + H.CLIPS_PTR], clipsCnt = hu[h + H.CLIPS_COUNT];
    const clipRes = (clipsPtr && clipsCnt > 0)
      ? this._allocRing(hb.subarray(clipsPtr, clipsPtr + clipsCnt * ClipRect.BYTES), true)
      : this._allocRing(viewportClipRect(vpW, vpH), true);

    const shadowRes = this._allocRing(sliceBytes(hu[h + H.SHADOWS_PTR], hu[h + H.SHADOWS_COUNT], ShadowInstance.BYTES), true);
    const quadRes   = this._allocRing(sliceBytes(hu[h + H.QUADS_PTR], hu[h + H.QUADS_COUNT], QuadInstance.BYTES), true);
    const spriteRes = this._allocRing(sliceBytes(hu[h + H.SPRITES_PTR], hu[h + H.SPRITES_COUNT], MonoSpriteInstance.BYTES), true);
    const polyRes   = this._allocRing(sliceBytes(hu[h + H.POLYS_PTR], hu[h + H.POLYS_COUNT], PolySpriteInstance.BYTES), true);
    const glassRes  = this._allocRing(sliceBytes(hu[h + H.GLASSES_PTR], hu[h + H.GLASSES_COUNT], GlassInstance.BYTES), true);
    const jfaRes    = this._allocRing(sliceBytes(hu[h + H.JFAS_PTR], hu[h + H.JFAS_COUNT], JfaGlassInstance.BYTES), true);
    const vbRes     = this._allocRing(sliceBytes(hu[h + H.VAR_BLURS_PTR], hu[h + H.VAR_BLURS_COUNT], VariableBlurInstance.BYTES), true);
    const meshRes   = this._allocRing(sliceBytes(hu[h + H.MESHES_PTR], hu[h + H.MESHES_COUNT], MeshGradientInstance.BYTES), true);

    const frameUniforms = new Float32Array(FrameUniforms.WORDS);
    put2(frameUniforms, FrameUniforms.VIEWPORT_PTS, vpW, vpH);
    put2(frameUniforms, FrameUniforms.INV_VIEWPORT_PTS, 1 / vpW, 1 / vpH);
    frameUniforms[FrameUniforms.SCALE_FACTOR] = scale;
    frameUniforms[FrameUniforms.TIME_SEC] = 0.0;
    put2(frameUniforms, FrameUniforms.POINTER_UV, ptrX, ptrY);
    const frameRes = this._allocRing(frameUniforms, false);

    const enc = this.device.createCommandEncoder();
    const invScale = 1.0 / scale;

    const rectOf = (step) => ({ x0: hu[step + P.X0], y0: hu[step + P.Y0], x1: hu[step + P.X1], y1: hu[step + P.Y1] });
    // The pass that draws into a target stays open across consecutive draws into it, and is
    // closed by the steps that read a target or render elsewhere.
    let scenePass = null;
    let passTarget = -1;
    let passScissor = '';
    const endScenePass = () => {
      if (scenePass) { scenePass.end(); scenePass = null; }
    };
    const beginScenePass = (targetId, clear) => {
      endScenePass();
      const attachment = { view: this._planTarget(targetId).view, loadOp: clear ? 'clear' : 'load', storeOp: 'store' };
      if (clear) attachment.clearValue = clearColor;
      scenePass = enc.beginRenderPass({ colorAttachments: [attachment] });
      passTarget = targetId;
      passScissor = '';
    };
    // The pass a draw step draws in: into its target, inside its rectangle when it has one.
    const ensureScenePass = (step) => {
      const targetId = hu[step + P.DST];
      if (!scenePass || passTarget !== targetId) beginScenePass(targetId, false);
      const r = rectOf(step);
      const whole = r.x1 <= r.x0 || r.y1 <= r.y0;
      const target = this._planTargets[targetId];
      const scissor = whole ? [0, 0, target.w, target.h] : [r.x0, r.y0, r.x1 - r.x0, r.y1 - r.y0];
      const key = scissor.join();
      if (key !== passScissor) {
        scenePass.setScissorRect(scissor[0], scissor[1], scissor[2], scissor[3]);
        passScissor = key;
      }
      return scenePass;
    };

    // The uniforms of a glass batch that starts at instance `offset`; `batchCount` is 1 unless
    // the batch is one merged group.
    const glassBatchUniforms = (offset, batchCount) => {
      const f32 = this._gbuScratchF32;
      const u32 = this._gbuScratchU32;
      put2(f32, GlassBatchUniforms.VIEWPORT_PTS, vpW, vpH);
      put2(f32, GlassBatchUniforms.INV_VIEWPORT_PTS, 1 / vpW, 1 / vpH);
      u32[GlassBatchUniforms.BATCH_OFFSET] = offset;
      u32[GlassBatchUniforms.BATCH_COUNT] = batchCount;
      put2(f32, GlassBatchUniforms.POINTER_UV, ptrX, ptrY);
      f32[GlassBatchUniforms.INV_SCALE] = invScale;
      f32[GlassBatchUniforms.BLUR_SNAP_Y_UV] = 0.0;
      return this._allocRing(new Uint8Array(this._gbuScratchBuf), false);
    };
    const jfaUniforms = (instIdx, jumpStep) => {
      const ub = new ArrayBuffer(JfaUniforms.BYTES);
      const uf = new Float32Array(ub);
      const uu = new Uint32Array(ub);
      put2(uf, JfaUniforms.TEX_SIZE, JFA_FIELD_SIZE, JFA_FIELD_SIZE);
      put2(uf, JfaUniforms.INV_TEX_SIZE, 1 / JFA_FIELD_SIZE, 1 / JFA_FIELD_SIZE);
      put2(uf, JfaUniforms.VIEWPORT_PTS, vpW, vpH);
      put2(uf, JfaUniforms.INV_VIEWPORT_PTS, 1 / vpW, 1 / vpH);
      put2(uf, JfaUniforms.POINTER_UV, ptrX, ptrY);
      uf[JfaUniforms.JUMP_STEP] = jumpStep;
      uu[JfaUniforms.INST_INDEX] = instIdx;
      uf[JfaUniforms.INV_SCALE] = invScale;
      return this._allocRing(new Uint8Array(ub), false);
    };

    // Bind groups that do not change from batch to batch are made once a frame.
    let shadowBg = null, quadBg = null, meshBg = null;
    const spriteBgs = new Map();
    const polyBgs = new Map(); // By the texture the sprites are drawn from.
    const instancedBindGroup = (pipeline, instances) => this.device.createBindGroup({
      layout: this._layoutOf(pipeline),
      entries: [
        { binding: 0, resource: frameRes },
        { binding: 1, resource: instances },
        { binding: 2, resource: clipRes },
      ],
    });

    // One batch of the scene, reading `backdropView` where its kind reads a backdrop.
    const batchesPtr = hu[h + H.BATCHES_PTR] >>> 2;
    const drawBatch = (step, backdropView) => {
      const bw = batchesPtr + hu[step + P.BATCH] * B.WORDS;
      const kind = hu[bw + B.KIND], offset = hu[bw + B.OFFSET], count = hu[bw + B.COUNT];
      if (kind === BatchKind.Shadow) {
        if (!shadowBg) shadowBg = instancedBindGroup(this.pipelines.shadow, shadowRes);
        const pass = ensureScenePass(step);
        pass.setPipeline(this.pipelines.shadow);
        pass.setBindGroup(0, shadowBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === BatchKind.Quad) {
        if (!quadBg) quadBg = instancedBindGroup(this.pipelines.quad, quadRes);
        const pass = ensureScenePass(step);
        pass.setPipeline(this.pipelines.quad);
        pass.setBindGroup(0, quadBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === BatchKind.MeshGradient) {
        if (!meshBg) meshBg = instancedBindGroup(this.pipelines.mesh, meshRes);
        const pass = ensureScenePass(step);
        pass.setPipeline(this.pipelines.mesh);
        pass.setBindGroup(0, meshBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === BatchKind.MonoSprite) { // FreeType + HarfBuzz R8 atlas, with vibrancy
        const atlasView = this._glyphAtlas && this._glyphAtlas.view;
        if (!atlasView) return; // No atlas has been uploaded yet.
        // Text batches differ only in the backdrop they sample for vibrancy.
        let spBg = spriteBgs.get(backdropView);
        if (!spBg) {
          spBg = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.sprite),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: spriteRes },
              { binding: 2, resource: clipRes },
              { binding: 3, resource: atlasView },
              { binding: 4, resource: backdropView },
              { binding: 5, resource: this.linearSampler },
            ],
          });
          spriteBgs.set(backdropView, spBg);
        }
        const pass = ensureScenePass(step);
        pass.setPipeline(this.pipelines.sprite);
        pass.setBindGroup(0, spBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === BatchKind.PolySprite) {
        const imageId = hu[bw + B.IMAGE_TEXTURE];
        const own = imageId !== 0 ? this._imageTextures.get(imageId) : this._colorAtlas;
        const texView = own ? own.view : imageId !== 0 ? null : this.polyTexView;
        if (!texView) return;
        let polyBg = polyBgs.get(texView);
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
          polyBgs.set(texView, polyBg);
        }
        const pass = ensureScenePass(step);
        pass.setPipeline(this.pipelines.poly);
        pass.setBindGroup(0, polyBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === BatchKind.GlassBg || kind === BatchKind.GlassFg) {
        // Disjoint glasses drawn as instances, or one merged group drawn as a single shape.
        const merged = hu[step + P.MERGED] !== 0;
        const pso = this.pipelines[GLASS_VARIANT_PIPELINE[hu[step + P.VARIANT]]];
        const entries = [
          { binding: 0, resource: glassBatchUniforms(offset, merged ? count : 1) },
          { binding: 1, resource: glassRes },
          { binding: 2, resource: clipRes },
          { binding: 3, resource: backdropView },
          { binding: 5, resource: this.linearSampler },
        ];
        const pass = ensureScenePass(step);
        pass.setPipeline(pso);
        pass.setBindGroup(0, this.device.createBindGroup({ layout: this._layoutOf(pso), entries }));
        pass.draw(24, merged ? 1 : count, 0, 0);
        if (hu[step + P.INTERIOR] !== 0) {
          const interior = this.pipelines.glassInterior;
          pass.setPipeline(interior);
          pass.setBindGroup(0, this.device.createBindGroup({ layout: this._layoutOf(interior), entries }));
          pass.draw(6, count, 0, 0);
        }
      } else if (kind === BatchKind.VariableBlur) {
        const vBg = this.device.createBindGroup({
          layout: this._layoutOf(this.pipelines.varBlur),
          entries: [
            { binding: 0, resource: frameRes },
            { binding: 1, resource: vbRes },
            { binding: 2, resource: clipRes },
            { binding: 3, resource: backdropView },
            { binding: 5, resource: this.linearSampler },
          ],
        });
        const pass = ensureScenePass(step);
        pass.setPipeline(this.pipelines.varBlur);
        pass.setBindGroup(0, vBg);
        pass.draw(6, count, 0, offset);
      }
    };

    const planPtr = hu[h + H.PLAN_PTR] >>> 2;
    const planCnt = hu[h + H.PLAN_COUNT];
    const done = { steps: planCnt, captures: 0, draws: 0, blurPasses: 0, copies: 0, damageRects: 0, damagePx: 0, presented: 0, retained, frame: this._frameCounter };
    for (let si = 0; si < planCnt; si++) {
      const step = planPtr + si * P.WORDS;
      switch (hu[step + P.KIND]) {
        case FrameStepKind.ClearScene:
          beginScenePass(hu[step + P.DST], true);
          break;
        case FrameStepKind.RestoreBackground:
          endScenePass();
          this._copyTexRect(enc, this._planPyramids[hu[step + P.PYRAMID]].tex, 0, this._planTarget(hu[step + P.DST]).tex, 0, rectOf(step));
          done.copies++;
          break;
        case FrameStepKind.DrawBatch:
          drawBatch(step, this._planPyramids[hu[step + P.PYRAMID]].view);
          done.draws++;
          break;
        case FrameStepKind.BuildJfaField: {
          endScenePass();
          const instIdx = hu[step + P.BATCH];
          this._buildJfaField(enc, hu[step + P.SLOT], [
            { binding: 1, resource: jfaRes },
            { binding: 3, resource: this._glyphAtlas ? this._glyphAtlas.view : this.polyTexView },
            { binding: 5, resource: this.linearSampler },
          ], (jumpStep) => jfaUniforms(instIdx, jumpStep));
          break;
        }
        case FrameStepKind.DrawJfaGlass: {
          const compBg = this.device.createBindGroup({
            layout: this._layoutOf(this.pipelines.jfaComp),
            entries: [
              { binding: 0, resource: jfaUniforms(hu[step + P.BATCH], 0) },
              { binding: 1, resource: jfaRes },
              { binding: 2, resource: clipRes },
              { binding: 3, resource: this._jfa.fields[hu[step + P.SLOT]].view },
              { binding: 4, resource: this._planPyramids[hu[step + P.PYRAMID]].view },
              { binding: 5, resource: this.linearSampler },
            ],
          });
          const pass = ensureScenePass(step);
          pass.setPipeline(this.pipelines.jfaComp);
          pass.setBindGroup(0, compBg);
          pass.draw(6);
          done.draws++;
          break;
        }
        case FrameStepKind.CopyToPyramid:
          endScenePass();
          if (hu[step + P.LEVEL] === 0) done.captures++;
          this._copyTexRect(enc, this._planTarget(hu[step + P.SRC]).tex, 0,
            this._planPyramids[hu[step + P.PYRAMID]].tex, hu[step + P.LEVEL], rectOf(step));
          break;
        case FrameStepKind.CopyTarget:
          endScenePass();
          this._copyTexRect(enc, this._planTarget(hu[step + P.SRC]).tex, 0, this._planTarget(hu[step + P.DST]).tex, 0, rectOf(step));
          done.copies++;
          break;
        case FrameStepKind.Damage: {
          // Nothing to do with it here: Present draws the whole of its target into the canvas.
          const r = rectOf(step);
          done.damageRects++;
          done.damagePx += Math.max(0, r.x1 - r.x0) * Math.max(0, r.y1 - r.y0);
          break;
        }
        case FrameStepKind.BlurDown:
        case FrameStepKind.BlurUp:
          endScenePass();
          this._runBlurPass(enc,
            hu[step + P.KIND] === FrameStepKind.BlurDown ? this.pipelines.blurDown : this.pipelines.blurUp,
            this._planTarget(hu[step + P.SRC]), this._planTarget(hu[step + P.DST]),
            hf[step + P.BLUR_OFFSET], rectOf(step));
          done.blurPasses++;
          break;
        case FrameStepKind.Present:
          endScenePass();
          done.presented = hu[step + P.SRC];
          this._presentTarget(enc, done.presented);
          break;
        default:
          throw new Error(`frame plan step ${si} has a kind this compositor does not know: ${hu[step + P.KIND]}`);
      }
    }
    endScenePass();
    this.lastPlan = done;

    this.device.queue.submit([enc.finish()]);
    this._lostResources = 0;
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
    if (!this.device || this._presented < 0) return;
    const enc = this.device.createCommandEncoder();
    this._presentTarget(enc, this._presented);
    this.device.queue.submit([enc.finish()]);
  }
}
