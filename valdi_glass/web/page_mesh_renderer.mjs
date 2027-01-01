// Draws an app's meshes into pictures that the compositor shows where the app has an
// ExternalTextureView: the page's half of valdi_swiftui's `_MeshRenderer`.
//
//   new MeshRenderer({ rhi, mod, redraw })   `rhi` is the compositor, whose device it draws with; `redraw()` is called
//                          when a picture that meshes are drawn with came later than they did
//     isAvailable        false where the browser has no WebGPU
//     wasReset()         true once after the device was replaced: nothing it was given is there any more
//     setProgram(id, wgsl), setMesh(id, corners, indices), setPicture(id, content), drop(id)
//     show(id, content, fit)  shows a picture that is not drawn from meshes; `fit` is { width, height, smoothing }, the pixels
//                        to decode a file into, or null for those that it has
//     draw(id, width, height, [r, g, b, a], draws, uniforms)
//
// A picture's content is what a texture can be made from (a canvas, a video's picture), a list of drawing steps as
// `CGImage` has it, or the bytes of an image file, which are decoded meanwhile.
//
// What is shown is kept in the light that it gives, with its opacity in its colors, as what is drawn from meshes is: only so are
// the edges of a picture without a rim when it is not shown pixel by pixel. The compositor's `polyPremultiplied` reads it.
//
// A program's uniforms are two blocks: the one of the frame, at the start of `uniforms`, and a draw's
// own, the last `draws` pieces of 256 bytes.

const TARGET = 'rgba8unorm-srgb', DEPTH = 'depth24plus', SAMPLES = 4;
const DRAW_BYTES = 256, DRAW_FIELDS = 6;
const LINES = 1, DOUBLE_SIDED = 2, WRITES_DEPTH = 4, READS_DEPTH = 8;

const CORNERS = {
  arrayStride: 36,
  attributes: [
    { shaderLocation: 0, offset: 0, format: 'float32x3' },
    { shaderLocation: 1, offset: 12, format: 'float32x3' },
    { shaderLocation: 2, offset: 24, format: 'unorm8x4' },
    { shaderLocation: 3, offset: 28, format: 'float32x2' },
  ],
};

const PREMULTIPLY = `
@group(0) @binding(0) var straight: texture_2d<f32>;
@vertex fn corner(@builtin(vertex_index) index: u32) -> @builtin(position) vec4<f32> {
  return vec4<f32>(f32((index << 1u) & 2u) * 2.0 - 1.0, f32(index & 2u) * 2.0 - 1.0, 0.0, 1.0);
}
@fragment fn light(@builtin(position) at: vec4<f32>) -> @location(0) vec4<f32> {
  let texel = textureLoad(straight, vec2<i32>(at.xy), 0);
  return vec4<f32>(texel.rgb * texel.a, texel.a);
}`;

/** Carries out the steps that `CGImage` describes. */
export function paint({ width, height, steps }) {
  const canvas = new OffscreenCanvas(width, height);
  const context = canvas.getContext('2d');
  for (const [kind, color, ...rest] of steps) {
    if (kind === 'fill') {
      context.fillStyle = color;
      context.fillRect(...rest);
    } else if (kind === 'lines') {
      const [lineWidth, lines] = rest;
      context.strokeStyle = color;
      context.lineWidth = lineWidth;
      context.beginPath();
      for (const line of lines) {
        for (let i = 0; i < line.length; i += 2) (i ? context.lineTo(line[i], line[i + 1]) : context.moveTo(line[0], line[1]));
      }
      context.stroke();
    } else {
      const [weight, size, x, y, text] = rest;
      context.fillStyle = color;
      context.font = `${weight} ${size}px system-ui, sans-serif`;
      // `y` is the top of the line, above the letters.
      context.fillText(text, x, y + size * 0.95);
    }
  }
  return canvas;
}

const isVector = (file) => /^\s*(\ufeff)?<(\?xml|svg|!--|!DOCTYPE)/.test(new TextDecoder().decode(file.subarray(0, 64)));
// The values of `CGImage._Smoothing`.
const SMOOTHING = ['pixelated', 'low', 'medium', 'high'];

/** A drawing as large as it is to be: a browser makes bitmaps of these only by way of an element. */
async function draw(file, fit) {
  const url = URL.createObjectURL(new Blob([file], { type: 'image/svg+xml' }));
  try {
    const element = new Image();
    element.src = url;
    await element.decode();
    const canvas = new OffscreenCanvas(fit?.width ?? Math.max(1, element.naturalWidth), fit?.height ?? Math.max(1, element.naturalHeight));
    canvas.getContext('2d').drawImage(element, 0, 0, canvas.width, canvas.height);
    return canvas;
  } finally { URL.revokeObjectURL(url); }
}
/** Calls `use` with what a texture can be made from: at once, or when the browser has decoded it. No side is longer than `most`. */
async function decode(file, use, fit, most) {
  let bitmap;
  const sized = ({ width, height }, smoothing) => {
    const part = Math.min(1, most / Math.max(width, height));
    return { resizeWidth: Math.max(1, Math.floor(width * part)), resizeHeight: Math.max(1, Math.floor(height * part)), resizeQuality: SMOOTHING[smoothing] };
  };
  try {
    if (isVector(file)) {
      const { resizeWidth: width, resizeHeight: height } = fit ? sized(fit, 3) : {};
      return use(await draw(file, fit && { width, height }));
    }
    bitmap = await createImageBitmap(new Blob([file]), fit ? sized(fit, fit.smoothing) : {});
    if (Math.max(bitmap.width, bitmap.height) > most) {
      const whole = bitmap;
      bitmap = await createImageBitmap(whole, sized(whole, 2));
      whole.close();
    }
  } catch (error) {
    console.warn(`[picture] ${error.message}`);
    return undefined;
  }
  use(bitmap);
  return bitmap.close();
}
function make(content, use, fit = null, most = 8192) {
  if (content instanceof Uint8Array) decode(content, use, fit, most);
  else if (content.steps) use(paint(content));
  else use(fit ? resized(content, fit, most) : content);
}
/** A picture that is there already in another size, at once. */
function resized(source, { width, height, smoothing }, most) {
  const part = Math.min(1, most / Math.max(width, height));
  const canvas = new OffscreenCanvas(Math.max(1, Math.floor(width * part)), Math.max(1, Math.floor(height * part)));
  const context = canvas.getContext('2d');
  context.imageSmoothingEnabled = smoothing > 0;
  if (smoothing > 0) context.imageSmoothingQuality = SMOOTHING[smoothing];
  context.drawImage(source, 0, 0, canvas.width, canvas.height);
  return canvas.transferToImageBitmap();
}
/** Whether nothing shines through it, as far as its kind says it. */
const isOpaque = (content) => (content instanceof Uint8Array ? content[0] === 0xff && content[1] === 0xd8 : !content.steps && !(content instanceof ImageBitmap));
const sizeOf = (source) => [source.displayWidth ?? source.width, source.displayHeight ?? source.height];

export class MeshRenderer {
  constructor({ rhi, mod, redraw }) {
    this.rhi = rhi;
    this.mod = mod;
    this._redraw = redraw;
    this._start();
  }

  get isAvailable() { return Boolean(this._gpu); }
  // The compositor's device is null from the moment it is lost until there is another.
  get _current() { return this.rhi.device.device ?? null; }

  wasReset() {
    if (!this._current || this._current === this._gpu) return false;
    this._start();
    return true;
  }

  _start() {
    this._gpu = this._current;
    this._programs = new Map();
    this._meshes = new Map();
    this._pictures = new Map();
    this._targets = new Map();
    this._shown = new Map();
    this._premultiplier = undefined;
    if (!this._gpu) return;
    const { VERTEX, FRAGMENT } = GPUShaderStage;
    this._layout = this._gpu.createBindGroupLayout({
      entries: [
        { binding: 0, visibility: VERTEX | FRAGMENT, buffer: {} },
        { binding: 1, visibility: VERTEX | FRAGMENT, buffer: { hasDynamicOffset: true, minBindingSize: DRAW_BYTES } },
        { binding: 2, visibility: FRAGMENT, sampler: {} },
        { binding: 3, visibility: FRAGMENT, texture: {} },
      ],
    });
    this._pipelineLayout = this._gpu.createPipelineLayout({ bindGroupLayouts: [this._layout] });
    this._sampler = this._gpu.createSampler({ magFilter: 'linear', minFilter: 'linear', mipmapFilter: 'linear', maxAnisotropy: 8 });
    // For what has no picture: it is not asked for its color.
    this._blank = this._texture(1, 1, TARGET, GPUTextureUsage.TEXTURE_BINDING);
  }

  _texture(width, height, format, usage, options = {}) {
    return this._gpu.createTexture({ size: [width, height], format, usage, ...options });
  }
  _buffer(content, usage) {
    const buffer = this._gpu.createBuffer({ size: Math.max(content.byteLength, 4), usage: usage | GPUBufferUsage.COPY_DST });
    this._gpu.queue.writeBuffer(buffer, 0, content);
    return buffer;
  }

  setProgram(id, code) {
    this._programs.set(id, { module: this._gpu.createShaderModule({ label: `program ${id}`, code }), pipelines: new Map() });
  }

  setMesh(id, corners, indices) {
    this.drop(id);
    this._meshes.set(id, { corners: this._buffer(corners, GPUBufferUsage.VERTEX), indices: this._buffer(indices, GPUBufferUsage.INDEX) });
  }

  setPicture(id, content) {
    this.drop(id);
    // Whether it is still this one that is waited for when the file is decoded.
    const place = {};
    this._pictures.set(id, place);
    let isLate = false;
    make(content, (source) => {
      if (this._pictures.get(id) !== place) return;
      this._pictures.set(id, this._levels(source));
      if (isLate) this._redraw();
    });
    isLate = true;
  }

  /** A texture with the picture in smaller and smaller sizes. */
  _levels(source) {
    const [width, height] = sizeOf(source);
    let canvas = new OffscreenCanvas(width, height);
    canvas.getContext('2d').drawImage(source, 0, 0);
    const levels = 1 + Math.floor(Math.log2(Math.max(width, height)));
    const { TEXTURE_BINDING, COPY_DST, RENDER_ATTACHMENT } = GPUTextureUsage;
    const texture = this._texture(canvas.width, canvas.height, TARGET, TEXTURE_BINDING | COPY_DST | RENDER_ATTACHMENT, { mipLevelCount: levels });
    for (let mipLevel = 0; mipLevel < levels; mipLevel++) {
      if (mipLevel > 0) {
        const half = new OffscreenCanvas(Math.max(1, canvas.width >> 1), Math.max(1, canvas.height >> 1));
        half.getContext('2d').drawImage(canvas, 0, 0, half.width, half.height);
        canvas = half;
      }
      this._gpu.queue.copyExternalImageToTexture({ source: canvas }, { texture, mipLevel }, [canvas.width, canvas.height]);
    }
    return texture;
  }

  show(id, content, fit) {
    if (this._current !== this._gpu) return;
    const shown = this._shown.get(id) ?? { picture: null, asked: 0, drawn: 0 };
    this._shown.set(id, shown);
    const order = ++shown.asked;
    make(content, (source) => {
      // It may be gone by now, or a later one may have been faster.
      if (this._current !== this._gpu || this._shown.get(id) !== shown || order < shown.drawn) return;
      shown.drawn = order;
      const [width, height] = sizeOf(source);
      if (shown.picture?.w !== width || shown.picture.h !== height) {
        shown.picture?.tex.destroy();
        const { TEXTURE_BINDING, COPY_DST, RENDER_ATTACHMENT } = GPUTextureUsage;
        const tex = this._texture(width, height, TARGET, TEXTURE_BINDING | COPY_DST | RENDER_ATTACHMENT);
        shown.picture = { tex, view: tex.createView(), w: width, h: height, format: TARGET };
        this.rhi.setExternalTexture(id, shown.picture);
      }
      if (isOpaque(content)) this._gpu.queue.copyExternalImageToTexture({ source }, { texture: shown.picture.tex, colorSpace: 'display-p3' }, [width, height]);
      else this._premultiply(source, shown.picture);
      this.mod._neovaldi_external_picture_changed();
    }, fit, this._gpu.limits.maxTextureDimension2D);
  }

  /** Puts a picture into a texture with the opacity in its light. The browser would put it into the numbers for a display, which is another thing. */
  _premultiply(source, { view, w, h }) {
    const { TEXTURE_BINDING, COPY_DST, RENDER_ATTACHMENT } = GPUTextureUsage;
    const straight = this._texture(w, h, TARGET, TEXTURE_BINDING | COPY_DST | RENDER_ATTACHMENT);
    this._gpu.queue.copyExternalImageToTexture({ source }, { texture: straight, premultipliedAlpha: false, colorSpace: 'display-p3' }, [w, h]);
    this._premultiplier ??= this._gpu.createRenderPipeline({
      layout: 'auto',
      ...((module) => ({ vertex: { module, entryPoint: 'corner' }, fragment: { module, entryPoint: 'light', targets: [{ format: TARGET }] } }))(this._gpu.createShaderModule({ label: 'premultiply', code: PREMULTIPLY })),
    });
    const encoder = this._gpu.createCommandEncoder();
    const pass = encoder.beginRenderPass({ colorAttachments: [{ view, loadOp: 'clear', storeOp: 'store', clearValue: [0, 0, 0, 0] }] });
    pass.setPipeline(this._premultiplier);
    pass.setBindGroup(0, this._gpu.createBindGroup({ layout: this._premultiplier.getBindGroupLayout(0), entries: [{ binding: 0, resource: straight.createView() }] }));
    pass.draw(3);
    pass.end();
    this._gpu.queue.submit([encoder.finish()]);
    straight.destroy();
  }

  drop(id) {
    const mesh = this._meshes.get(id);
    mesh?.corners.destroy();
    mesh?.indices.destroy();
    // One that is still being decoded has no texture yet.
    this._pictures.get(id)?.destroy?.();
    if (this._shown.has(id)) {
      this.rhi.setExternalTexture(id, null);
      this._shown.get(id).picture?.tex.destroy();
    }
    const target = this._targets.get(id);
    if (target) {
      this.rhi.setExternalTexture(id, null);
      this._destroyTarget(target);
    }
    for (const things of [this._meshes, this._pictures, this._targets, this._programs, this._shown]) things.delete(id);
  }

  _destroyTarget({ picture, samples, depth, uniforms }) {
    picture.tex.destroy();
    samples.destroy();
    depth.destroy();
    uniforms?.destroy();
  }

  _pictureOrBlank(id) {
    const picture = this._pictures.get(id);
    return picture?.createView ? picture : this._blank;
  }

  _target(id, width, height) {
    const known = this._targets.get(id);
    if (known?.picture.w === width && known.picture.h === height) return known;
    if (known) this._destroyTarget(known);
    const { RENDER_ATTACHMENT, TEXTURE_BINDING, COPY_SRC } = GPUTextureUsage;
    const tex = this._texture(width, height, TARGET, RENDER_ATTACHMENT | TEXTURE_BINDING | COPY_SRC);
    const target = {
      picture: { tex, view: tex.createView(), w: width, h: height, format: TARGET },
      samples: this._texture(width, height, TARGET, RENDER_ATTACHMENT, { sampleCount: SAMPLES }),
      depth: this._texture(width, height, DEPTH, RENDER_ATTACHMENT, { sampleCount: SAMPLES }),
      uniforms: null,
    };
    this._targets.set(id, target);
    this.rhi.setExternalTexture(id, target.picture);
    return target;
  }

  _pipeline(program, options) {
    let pipeline = program.pipelines.get(options);
    if (!pipeline) {
      const over = { srcFactor: 'one', dstFactor: 'one-minus-src-alpha', operation: 'add' };
      pipeline = this._gpu.createRenderPipeline({
        layout: this._pipelineLayout,
        vertex: { module: program.module, entryPoint: 'vertex_main', buffers: [CORNERS] },
        fragment: { module: program.module, entryPoint: 'fragment_main', targets: [{ format: TARGET, blend: { color: over, alpha: over } }] },
        primitive: { topology: options & LINES ? 'line-list' : 'triangle-list', cullMode: options & (DOUBLE_SIDED | LINES) ? 'none' : 'back' },
        depthStencil: { format: DEPTH, depthWriteEnabled: (options & WRITES_DEPTH) !== 0, depthCompare: options & READS_DEPTH ? 'less-equal' : 'always' },
        multisample: { count: SAMPLES },
      });
      program.pipelines.set(options, pipeline);
    }
    return pipeline;
  }

  draw(id, width, height, [r, g, b, a], draws, uniforms) {
    // Between a loss and the new device; everything is asked for again then.
    if (this._current !== this._gpu) return;
    const target = this._target(id, width, height);
    if (!target.uniforms || target.uniforms.size < uniforms.byteLength) {
      target.uniforms?.destroy();
      // Room for more, so that a scene that grows does not have a new one each time.
      target.uniforms = this._gpu.createBuffer({ size: Math.max(uniforms.byteLength * 2, 4096), usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
    }
    if (uniforms.byteLength > 0) this._gpu.queue.writeBuffer(target.uniforms, 0, uniforms);

    const encoder = this._gpu.createCommandEncoder();
    const pass = encoder.beginRenderPass({
      colorAttachments: [{
        view: target.samples.createView(), resolveTarget: target.picture.view, clearValue: { r, g, b, a }, loadOp: 'clear', storeOp: 'discard',
      }],
      depthStencilAttachment: { view: target.depth.createView(), depthClearValue: 1, depthLoadOp: 'clear', depthStoreOp: 'discard' },
    });
    const count = draws.length / DRAW_FIELDS;
    const frameBytes = uniforms.byteLength - count * DRAW_BYTES;
    const groups = new Map();
    for (let i = 0; i < count; i++) {
      const [program, mesh, picture, first, size, options] = draws.subarray(i * DRAW_FIELDS, (i + 1) * DRAW_FIELDS);
      if (!groups.has(picture)) {
        groups.set(picture, this._gpu.createBindGroup({
          layout: this._layout,
          entries: [
            { binding: 0, resource: { buffer: target.uniforms, size: frameBytes } },
            { binding: 1, resource: { buffer: target.uniforms, size: DRAW_BYTES } },
            { binding: 2, resource: this._sampler },
            { binding: 3, resource: this._pictureOrBlank(picture).createView() },
          ],
        }));
      }
      const { corners, indices } = this._meshes.get(mesh);
      pass.setPipeline(this._pipeline(this._programs.get(program), options));
      pass.setBindGroup(0, groups.get(picture), [frameBytes + i * DRAW_BYTES]);
      pass.setVertexBuffer(0, corners);
      pass.setIndexBuffer(indices, 'uint32');
      pass.drawIndexed(size, 1, first);
    }
    pass.end();
    this._gpu.queue.submit([encoder.finish()]);
    this.mod._neovaldi_external_picture_changed();
  }
}
