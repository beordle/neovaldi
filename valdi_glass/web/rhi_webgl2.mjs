// The WebGL 2 device of the scene compositor (scene_compositor.mjs says what one has), for
// browsers and machines without WebGPU. Its shaders are translated from the one source by
// tools/gen_webgl_shaders.mjs; what that does to the instance arrays is said there.
//
// WebGL runs each call as it is made, but the uniforms of a frame are known only as it is
// described. So a frame is recorded, and run by submit() once its uniforms are in one buffer.
import { ColorModel } from './scene_abi.mjs';
import { Binding, PROGRAMS } from './shader_stages.mjs';
import { INSTANCES_PER_ROW, PROGRAM_SHADERS, SHADERS } from './shaders_webgl2.mjs';

const BYTES_PER_TEXEL = { r8unorm: 1, 'rgba8unorm-srgb': 4 };
// Frames whose instance textures are kept apart, so that none is written while the GPU reads it.
const FRAMES_IN_FLIGHT = 3;

export class WebGl2Device {
  // Use WebGl2Device.open().
  constructor(canvas, gl) {
    this.name = 'WebGL 2 (GLSL from the SSOT WGSL)';
    this.canvas = canvas;
    this.gl = gl;
    this.ready = false;
    this.onRestored = null;
    canvas.addEventListener('webglcontextlost', (ev) => {
      ev.preventDefault(); // Asks for it back.
      this.ready = false;
      console.warn('WebGL context lost');
    });
    canvas.addEventListener('webglcontextrestored', async () => {
      try {
        await this._build();
      } catch (err) {
        // Lost again meanwhile: the next event of this kind starts over.
        if (!gl.isContextLost()) console.error('WebGL context could not be set up again', err);
        return;
      }
      if (this.onRestored) this.onRestored();
    });
  }

  // Null when this browser or this machine has no WebGL 2 that can draw into the formats the
  // compositor needs.
  static async open(canvas) {
    const gl = canvas.getContext('webgl2', {
      alpha: false, antialias: false, depth: false, stencil: false, powerPreference: 'high-performance',
    });
    if (!gl) return null;
    const device = new WebGl2Device(canvas, gl);
    if (!(await device._build())) return null;
    return device;
  }

  // Everything on the context: at first, and again when a lost one is back.
  async _build() {
    const { gl } = this;
    // Layers are half floats and distance fields are floats. A GPU that draws only into the
    // first keeps the fields in them too: a field is 128 texels wide, which they tell apart.
    const drawsFloat = gl.getExtension('EXT_color_buffer_float') !== null;
    if (!drawsFloat && !gl.getExtension('EXT_color_buffer_half_float')) return false;
    this._formats = {
      r8unorm: [gl.R8, gl.RED, gl.UNSIGNED_BYTE],
      'rgba8unorm-srgb': [gl.SRGB8_ALPHA8, gl.RGBA, gl.UNSIGNED_BYTE],
      rgba16float: [gl.RGBA16F],
      rgba32float: [drawsFloat ? gl.RGBA32F : gl.RGBA16F],
    };
    this._programs = await this._createPrograms();
    gl.bindVertexArray(gl.createVertexArray()); // Everything drawn is made of vertex indices.
    gl.disable(gl.DITHER);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
    this._copySource = gl.createFramebuffer();

    this._uniformBuffer = gl.createBuffer();
    this._uniformAlignment = gl.getParameter(gl.UNIFORM_BUFFER_OFFSET_ALIGNMENT);
    this._uniformBytes = new Uint8Array(65536);
    this._uniformCursor = 0;
    this._frame = 0;
    // By frame in flight, the textures of the arrays of a frame in the order they are asked for.
    this._instanceTextures = Array.from({ length: FRAMES_IN_FLIGHT }, () => []);
    this._instanceCursor = 0;
    this._commands = [];
    this.ready = true;
    return true;
  }

  // By the names of PROGRAMS: { program, blend, first, units }.
  async _createPrograms() {
    const { gl } = this;
    // All of them are handed over before any is asked about, so that a browser can compile them
    // side by side, and off the page's thread where it says when they are done.
    const parallel = gl.getExtension('KHR_parallel_shader_compile');
    const shaders = {};
    const shaderOf = (name, type) => {
      if (!shaders[name]) {
        shaders[name] = gl.createShader(type);
        gl.shaderSource(shaders[name], SHADERS[name]);
        gl.compileShader(shaders[name]);
      }
      return shaders[name];
    };
    const linking = Object.entries(PROGRAM_SHADERS).map(([name, [vertex, fragment]]) => {
      const program = gl.createProgram();
      gl.attachShader(program, shaderOf(vertex, gl.VERTEX_SHADER));
      gl.attachShader(program, shaderOf(fragment, gl.FRAGMENT_SHADER));
      gl.linkProgram(program);
      return { name, program, stages: [vertex, fragment] };
    });
    const programs = {};
    for (const { name, program, stages } of linking) {
      while (parallel && !gl.isContextLost() && !gl.getProgramParameter(program, parallel.COMPLETION_STATUS_KHR)) {
        await new Promise((resolve) => setTimeout(resolve, 4));
      }
      if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
        const logs = [gl.getProgramInfoLog(program), ...stages.map((stage) => gl.getShaderInfoLog(shaders[stage]))];
        throw new Error(`WebGL program ${name} was not accepted: ${logs.filter(Boolean).join('\n')}`);
      }
      programs[name] = this._describe(name, program);
    }
    for (const shader of Object.values(shaders)) gl.deleteShader(shader); // Kept by their programs.
    return programs;
  }

  // Texture units are the binding numbers, whichever stage reads them. naga names a texture
  // after its binding (`_group_0_binding_3_fs`), and a program has one uniform block at most.
  _describe(name, program) {
    const { gl } = this;
    gl.useProgram(program);
    for (let i = gl.getProgramParameter(program, gl.ACTIVE_UNIFORM_BLOCKS) - 1; i >= 0; i--) {
      gl.uniformBlockBinding(program, i, Binding.Uniforms);
    }
    const units = new Set();
    for (let i = gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS) - 1; i >= 0; i--) {
      const { name: uniform, type } = gl.getActiveUniform(program, i);
      if (type !== gl.SAMPLER_2D && type !== gl.UNSIGNED_INT_SAMPLER_2D) continue;
      const unit = Number(uniform.match(/^_group_0_binding_(\d+)_[vf]s$/)[1]);
      gl.uniform1i(gl.getUniformLocation(program, uniform), unit);
      units.add(unit);
    }
    return {
      program,
      blend: PROGRAMS[name].blend,
      // gl_InstanceID begins at 0 whatever instance a draw begins at; the shaders add this.
      first: gl.getUniformLocation(program, 'naga_vs_first_instance'),
      units: [...units],
    };
  }

  _createTexture2d(w, h, levels, internalFormat, filter) {
    const { gl } = this;
    const tex = gl.createTexture();
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texStorage2D(gl.TEXTURE_2D, levels, internalFormat, w, h);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, levels > 1 ? gl.LINEAR_MIPMAP_LINEAR : filter);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return tex;
  }

  createTarget(w, h, { format, levels = 1, drawable = true }) {
    const { gl } = this;
    // The texels of a field are read one by one, and a float texture need not be filterable.
    const filter = format === 'rgba32float' ? gl.NEAREST : gl.LINEAR;
    const tex = this._createTexture2d(w, h, levels, this._formats[format][0], filter);
    let framebuffer = null;
    if (drawable) {
      framebuffer = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
    }
    return { tex, framebuffer, w, h, format };
  }

  createTexture(w, h, format) {
    const { gl } = this;
    return { tex: this._createTexture2d(w, h, 1, this._formats[format][0], gl.LINEAR), framebuffer: null, w, h, format };
  }

  writeTexture(texture, y, rows, bytes, offset) {
    const { gl } = this;
    const [, format, type] = this._formats[texture.format];
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, texture.tex);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, y, texture.w, rows, format, type, bytes,
      offset + y * texture.w * BYTES_PER_TEXEL[texture.format]);
  }

  destroyTexture(texture) {
    const { gl } = this;
    gl.deleteTexture(texture.tex);
    if (texture.framebuffer) gl.deleteFramebuffer(texture.framebuffer);
  }

  beginFrame() {
    this._frame = (this._frame + 1) % FRAMES_IN_FLIGHT;
    this._instanceCursor = 0;
    this._uniformCursor = 0;
  }

  uniforms(words) {
    const offset = this._uniformCursor;
    // A block is a whole number of vec4.
    const size = Math.ceil(words.byteLength / 16) * 16;
    this._uniformCursor = Math.ceil((offset + size) / this._uniformAlignment) * this._uniformAlignment;
    if (this._uniformCursor > this._uniformBytes.length) {
      const grown = new Uint8Array(Math.max(this._uniformCursor, this._uniformBytes.length * 2));
      grown.set(this._uniformBytes);
      this._uniformBytes = grown;
    }
    this._uniformBytes.set(new Uint8Array(words.buffer, words.byteOffset, words.byteLength), offset);
    return { offset, size };
  }

  instances(bytes, stride) {
    const { gl } = this;
    const texels = stride / 16;
    const width = INSTANCES_PER_ROW * texels;
    const count = bytes.byteLength / stride;
    const rows = Math.ceil(count / INSTANCES_PER_ROW);
    const held = this._instanceTextures[this._frame];
    const slot = this._instanceCursor++;
    let texture = held[slot];
    if (!texture || texture.w !== width || texture.h < rows) {
      if (texture) gl.deleteTexture(texture.tex);
      const h = Math.max(4, 2 ** Math.ceil(Math.log2(rows)));
      texture = held[slot] = { tex: this._createTexture2d(width, h, 1, gl.RGBA32UI, gl.NEAREST), w: width, h };
    }
    const words = new Uint32Array(bytes.buffer, bytes.byteOffset, bytes.byteLength / 4);
    const write = (y, w, h, from) => {
      if (w > 0 && h > 0) gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, y, w, h, gl.RGBA_INTEGER, gl.UNSIGNED_INT, words, from);
    };
    const fullRows = Math.floor(count / INSTANCES_PER_ROW);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, texture.tex);
    write(0, width, fullRows, 0);
    write(fullRows, (count % INSTANCES_PER_ROW) * texels, 1, fullRows * width * 4);
    return texture;
  }

  _begin(framebuffer, w, h, clearColor) {
    const { gl } = this;
    this._commands.push(() => {
      gl.bindFramebuffer(gl.FRAMEBUFFER, framebuffer);
      gl.viewport(0, 0, w, h);
      gl.disable(gl.SCISSOR_TEST);
      if (clearColor) gl.clearBufferfv(gl.COLOR, 0, clearColor);
    });
  }

  beginPass(target, clearColor) {
    this._begin(target.framebuffer, target.w, target.h, clearColor);
  }

  setScissor(x, y, w, h) {
    const { gl } = this;
    this._commands.push(() => {
      gl.enable(gl.SCISSOR_TEST);
      gl.scissor(x, y, w, h);
    });
  }

  endPass() {}

  draw(name, b, vertices, instances = 1, first = 0) {
    const { gl } = this;
    const { program, blend, first: firstLocation, units } = this._programs[name];
    const textures = units.map((unit) => [unit, this._textureOf(b, unit).tex]);
    this._commands.push(() => {
      gl.useProgram(program);
      if (blend) gl.enable(gl.BLEND);
      else gl.disable(gl.BLEND);
      if (firstLocation) gl.uniform1ui(firstLocation, first);
      if (b.uniforms) gl.bindBufferRange(gl.UNIFORM_BUFFER, Binding.Uniforms, this._uniformBuffer, b.uniforms.offset, b.uniforms.size);
      for (const [unit, tex] of textures) {
        gl.activeTexture(gl.TEXTURE0 + unit);
        gl.bindTexture(gl.TEXTURE_2D, tex);
      }
      gl.drawArraysInstanced(gl.TRIANGLES, 0, vertices, instances);
    });
  }

  _textureOf(b, unit) {
    switch (unit) {
      case Binding.Instances: return b.instances;
      case Binding.Clips: return b.clips;
      case Binding.Texture0: return b.tex0;
      default: return b.tex1;
    }
  }

  copy(from, fromLevel, to, toLevel, rect) {
    const { gl } = this;
    this._commands.push(() => {
      gl.bindFramebuffer(gl.FRAMEBUFFER, this._copySource);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, from.tex, fromLevel);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, to.tex);
      gl.copyTexSubImage2D(gl.TEXTURE_2D, toLevel, rect.x0, rect.y0, rect.x0, rect.y0, rect.x1 - rect.x0, rect.y1 - rect.y0);
    });
  }

  present(target, colorModel) {
    const { gl } = this;
    const isDisplay = colorModel === ColorModel.Display;
    // A browser that does not know the property keeps to sRGB, and one that knows it refuses a
    // colour space by keeping the one it had.
    const hasColorSpaces = 'drawingBufferColorSpace' in gl;
    if (hasColorSpaces) gl.drawingBufferColorSpace = isDisplay ? 'display-p3' : 'srgb';
    const isP3 = hasColorSpaces && gl.drawingBufferColorSpace === 'display-p3';
    this._begin(null, gl.drawingBufferWidth, gl.drawingBufferHeight, null);
    this.draw(isDisplay ? (isP3 ? 'presentDisplayP3' : 'presentDisplaySrgb') : 'present', { tex0: target }, 6);
  }

  submit() {
    const { gl } = this;
    if (this._uniformCursor > 0) {
      gl.bindBuffer(gl.UNIFORM_BUFFER, this._uniformBuffer);
      gl.bufferData(gl.UNIFORM_BUFFER, this._uniformBytes.subarray(0, this._uniformCursor), gl.STREAM_DRAW);
    }
    const commands = this._commands;
    this._commands = [];
    for (const command of commands) command();
  }
}
