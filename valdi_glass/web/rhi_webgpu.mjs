// The WebGPU device of the scene compositor (scene_compositor.mjs says what one has). It
// compiles shaders/valdi_glass.wgsl as it is.
import { ColorModel } from './scene_abi.mjs';
import { Binding, PROGRAMS, shaderModules } from './shader_stages.mjs';

const BYTES_PER_TEXEL = { r8unorm: 1, 'rgba8unorm-srgb': 4 };

export class WebGpuDevice {
  // Use WebGpuDevice.open(); the constructor alone leaves it without a GPU.
  constructor(canvas, wgsl) {
    this.name = 'WebGPU (SSOT WGSL)';
    this.canvas = canvas;
    this.modulesCode = shaderModules(wgsl);
    // Null while there is no usable GPU: before the first one arrives and from the moment one
    // is lost until its replacement is ready.
    this.device = null;
    this.onRestored = null;
  }

  // Null when this browser or this machine has no WebGPU. The canvas is then left untouched, so
  // it can still be given to another device: a canvas keeps the first kind of context asked of it.
  static async open(canvas, wgslUrl) {
    if (!navigator.gpu || !(await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' }))) return null;
    const res = await fetch(wgslUrl);
    if (!res.ok) throw new Error(`Failed to fetch ${wgslUrl}: ${res.status}`);
    const rhi = new WebGpuDevice(canvas, await res.text());
    await rhi._acquire();
    return rhi;
  }

  get ready() {
    return this.device !== null;
  }

  async _acquire() {
    const adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
    if (!adapter) throw new Error('Failed to acquire a WebGPU adapter.');
    const device = await adapter.requestDevice();
    try {
      this._build(device);
    } catch (err) {
      this.device = null;
      throw err;
    }
    // Nothing here destroys the device, so whatever the reason given, the loss was not asked
    // for and the device is replaced.
    device.lost.then((info) => this._onLost(device, info));
  }

  // Everything this keeps on a device. Nothing of a previous one is reused or destroyed: that
  // device is gone and its objects with it.
  _build(device) {
    this.device = device;
    this.context = this.canvas.getContext('webgpu');
    this.canvasFormat = navigator.gpu.getPreferredCanvasFormat();
    this._canvasColorSpace = null;
    this._setCanvasColorSpace('srgb');
    this.linearSampler = device.createSampler({
      magFilter: 'linear',
      minFilter: 'linear',
      mipmapFilter: 'linear',
      addressModeU: 'clamp-to-edge',
      addressModeV: 'clamp-to-edge',
    });
    this._programs = this._createPrograms();
    // 3-frame rotating persistent Ring-Buffer Arena (ZERO per-frame GPUBuffer create/destroy!)
    this._frame = 0;
    this._slot = 0;
    this._uniRings = [0, 1, 2].map(() => this._createRing(65536, GPUBufferUsage.UNIFORM));
    this._stoRings = [0, 1, 2].map(() => this._createRing(524288, GPUBufferUsage.STORAGE));
    this._retiredBufs = [];
    this._encoder = null;
    this._pass = null;
  }

  _onLost(device, info) {
    if (device !== this.device) return;
    this.device = null;
    console.warn(`WebGPU device lost (${info.reason || 'unknown'}): ${info.message}`);
    this._restore();
  }

  async _restore() {
    let failureReported = false;
    for (let delayMs = 250; ; delayMs = Math.min(delayMs * 2, 4000)) {
      // A hidden page is where devices get lost (the system reclaims the GPU), and it has
      // nothing to show; the replacement is asked for once the page is visible again.
      while (document.hidden) {
        await new Promise((resolve) => document.addEventListener('visibilitychange', resolve, { once: true }));
      }
      try {
        await this._acquire();
        break;
      } catch (err) {
        if (!failureReported) {
          failureReported = true;
          console.error('WebGPU device could not be replaced yet; retrying', err);
        }
      }
      await new Promise((resolve) => setTimeout(resolve, delayMs));
    }
    if (this.onRestored) this.onRestored();
  }

  // { pipeline, layout, bindings, groups } by the names of PROGRAMS. `groups` are the bind
  // groups made this frame.
  _createPrograms() {
    const modules = new Map(); // By their code: a variant with every option on is its stage.
    const moduleOf = (name) => {
      const code = this.modulesCode[name];
      if (!modules.has(code)) modules.set(code, this.device.createShaderModule({ label: `valdi_glass.wgsl:${name}`, code }));
      return modules.get(code);
    };
    const programs = {};
    for (const [name, { vertex, fragment, target, blend, bindings }] of Object.entries(PROGRAMS)) {
      const output = { format: target === 'canvas' ? this.canvasFormat : target };
      if (blend) {
        output.blend = {
          color: { srcFactor: 'one', dstFactor: 'one-minus-src-alpha', operation: 'add' },
          alpha: { srcFactor: 'one', dstFactor: 'one-minus-src-alpha', operation: 'add' },
        };
      }
      const pipeline = this.device.createRenderPipeline({
        label: name,
        layout: 'auto',
        vertex: { module: moduleOf(vertex[0]), entryPoint: vertex[1] },
        fragment: { module: moduleOf(fragment[0]), entryPoint: fragment[1], targets: [output] },
        primitive: { topology: 'triangle-list' },
      });
      programs[name] = { pipeline, layout: pipeline.getBindGroupLayout(0), bindings, groups: [] };
    }
    return programs;
  }

  _createRing(size, usage) {
    return {
      buf: this.device.createBuffer({ size, usage: usage | GPUBufferUsage.COPY_DST }),
      size,
      usage,
      cursor: 0,
    };
  }

  _alloc(ring, words) {
    const rawLen = Math.max(64, Math.ceil(words.byteLength / 16) * 16);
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
    this.device.queue.writeBuffer(ring.buf, offset, words);
    return { buffer: ring.buf, offset, size: rawLen };
  }

  createTarget(w, h, { format, levels = 1, drawable = true }) {
    let usage = GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_SRC | GPUTextureUsage.COPY_DST;
    if (drawable) usage |= GPUTextureUsage.RENDER_ATTACHMENT;
    const tex = this.device.createTexture({ size: [w, h], format, mipLevelCount: levels, usage });
    return { tex, view: tex.createView(), w, h, format };
  }

  createTexture(w, h, format) {
    const tex = this.device.createTexture({
      size: [w, h],
      format,
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
    });
    return { tex, view: tex.createView(), w, h, format };
  }

  writeTexture(texture, y, rows, bytes, offset) {
    const bytesPerRow = texture.w * BYTES_PER_TEXEL[texture.format];
    this.device.queue.writeTexture(
      { texture: texture.tex, origin: [0, y, 0] },
      bytes,
      { offset: offset + y * bytesPerRow, bytesPerRow, rowsPerImage: rows },
      [texture.w, rows, 1]
    );
  }

  destroyTexture(texture) {
    texture.tex.destroy();
  }

  beginFrame() {
    this._slot = (this._frame++) % 3;
    this._uniRings[this._slot].cursor = 0;
    this._stoRings[this._slot].cursor = 0;
    for (const program of Object.values(this._programs)) program.groups = [];
  }

  uniforms(words) {
    return this._alloc(this._uniRings[this._slot], words);
  }

  instances(bytes) {
    return this._alloc(this._stoRings[this._slot], bytes);
  }

  _commands() {
    this._encoder ??= this.device.createCommandEncoder();
    return this._encoder;
  }

  _beginPass(view, clearColor) {
    const attachment = { view, loadOp: clearColor ? 'clear' : 'load', storeOp: 'store' };
    if (clearColor) attachment.clearValue = clearColor;
    this._pass = this._commands().beginRenderPass({ colorAttachments: [attachment] });
  }

  beginPass(target, clearColor) {
    this._beginPass(target.view, clearColor);
  }

  setScissor(x, y, w, h) {
    this._pass.setScissorRect(x, y, w, h);
  }

  endPass() {
    this._pass.end();
    this._pass = null;
  }

  draw(name, b, vertices, instances = 1, first = 0) {
    const program = this._programs[name];
    this._pass.setPipeline(program.pipeline);
    this._pass.setBindGroup(0, this._bindGroup(program, b));
    this._pass.draw(vertices, instances, 0, first);
  }

  // Batches of a kind often differ only in their instances' range: a group made this frame for
  // the same resources is used again.
  _bindGroup(program, b) {
    for (const { of, group } of program.groups) {
      if (of.uniforms === b.uniforms && of.instances === b.instances && of.clips === b.clips &&
          of.tex0 === b.tex0 && of.tex1 === b.tex1) return group;
    }
    const resourceOf = (binding) => {
      switch (binding) {
        case Binding.Uniforms: return b.uniforms;
        case Binding.Instances: return b.instances;
        case Binding.Clips: return b.clips;
        case Binding.Texture0: return b.tex0.view;
        case Binding.Texture1: return b.tex1.view;
        default: return this.linearSampler;
      }
    };
    const group = this.device.createBindGroup({
      layout: program.layout,
      entries: program.bindings.map((binding) => ({ binding, resource: resourceOf(binding) })),
    });
    program.groups.push({ of: b, group });
    return group;
  }

  copy(from, fromLevel, to, toLevel, rect) {
    this._commands().copyTextureToTexture(
      { texture: from.tex, mipLevel: fromLevel, origin: [rect.x0, rect.y0, 0] },
      { texture: to.tex, mipLevel: toLevel, origin: [rect.x0, rect.y0, 0] },
      [rect.x1 - rect.x0, rect.y1 - rect.y0]
    );
  }

  _setCanvasColorSpace(colorSpace) {
    if (colorSpace === this._canvasColorSpace) return;
    this.context.configure({ device: this.device, format: this.canvasFormat, alphaMode: 'opaque', colorSpace });
    this._canvasColorSpace = colorSpace;
  }

  // The canvas's texture is a new one every frame the browser shows, so the whole of the target
  // is drawn into it each time.
  present(target, colorModel) {
    const isDisplay = colorModel === ColorModel.Display;
    this._setCanvasColorSpace(isDisplay ? 'display-p3' : 'srgb');
    this._beginPass(this.context.getCurrentTexture().createView(), [0, 0, 0, 1]);
    this.draw(isDisplay ? 'presentDisplayP3' : 'present', { tex0: target }, 6);
    this.endPass();
  }

  submit() {
    this.device.queue.submit([this._commands().finish()]);
    this._encoder = null;
    if (this._retiredBufs.length > 0) {
      const toDestroy = this._retiredBufs.splice(0);
      this.device.queue.onSubmittedWorkDone().then(() => {
        for (const buf of toDestroy) buf.destroy();
      });
    }
  }
}
