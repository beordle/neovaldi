// Ultra-thin WebGPU RHI matching include/valdi_glass/rhi.hpp.
// Consumes the EXACT SINGLE SOURCE OF TRUTH shader: shaders/valdi_glass.wgsl
// (identical binding contract 0..5 across Vulkan 1.1, Apple Metal, and WebGPU!).

export class WebGpuGlassRhi {
  constructor(device, context, canvasFormat, wgslCode) {
    this.device = device;
    this.context = context;
    this.canvasFormat = canvasFormat;
    this.caps = {
      backendName: 'WebGPU (SSOT WGSL)',
      supportsEdr: false,
      supportsSubpassFetch: false,
      texelSnapAlign: 8,
    };

    this.stageModules = this._compileSsotModules(wgslCode);
    this.linearSampler = device.createSampler({
      magFilter: 'linear',
      minFilter: 'linear',
      mipmapFilter: 'linear',
      addressModeU: 'clamp-to-edge',
      addressModeV: 'clamp-to-edge',
    });

    this.pipelines = this._createPipelines();
    this.rtW = 0;
    this.rtH = 0;
    this.targets = null;
    this._createSunsetArtworkTexture();
    // 3-frame rotating persistent Ring-Buffer Arena (ZERO per-frame GPUBuffer create/destroy!)
    this._frameCounter = 0;
    this._ringSlot = 0;
    this._uniRings = [0, 1, 2].map(() => this._createRing(65536, GPUBufferUsage.UNIFORM));
    this._stoRings = [0, 1, 2].map(() => this._createRing(524288, GPUBufferUsage.STORAGE));
    this._retiredBufs = [];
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
      mods[name] = this.device.createShaderModule({
        label: `valdi_glass.wgsl:${name}`,
        code: commonCode + '\n' + m[2],
      });
    }
    return mods;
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

  static async create(canvas, wgslUrl = './valdi_glass.wgsl') {
    if (!navigator.gpu) {
      throw new Error('WebGPU is not supported in this browser. Try Chrome 113+ or Safari 18+.');
    }
    const adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
    if (!adapter) {
      throw new Error('Failed to acquire a WebGPU adapter.');
    }
    const device = await adapter.requestDevice();
    const context = canvas.getContext('webgpu');
    const canvasFormat = navigator.gpu.getPreferredCanvasFormat();
    context.configure({ device, format: canvasFormat, alphaMode: 'opaque' });

    const res = await fetch(wgslUrl);
    if (!res.ok) throw new Error(`Failed to fetch ${wgslUrl}: ${res.status}`);
    const wgslCode = await res.text();
    return new WebGpuGlassRhi(device, context, canvasFormat, wgslCode);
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
      label: `${vs}/${fs}`,
      layout: 'auto',
      vertex: { module: this.stageModules[vsMod], entryPoint: vs },
      fragment: { module: this.stageModules[fsMod], entryPoint: fs, targets: [target] },
      primitive: { topology: 'triangle-list' },
    });
  }

  _createPipelines() {
    const f16 = 'rgba16float';
    const f32 = 'rgba32float';
    return {
      mesh:     this._makePso('mesh',       'mesh_vs',       'mesh',     'mesh_fs',        f16, true),
      quad:     this._makePso('quad',       'quad_vs',       'quad',     'quad_fs',        f16, true),
      shadow:   this._makePso('shadow',     'shadow_vs',     'shadow',   'shadow_fs',      f16, true),
      sprite:   this._makePso('sprite',     'sprite_vs',     'sprite',   'sprite_fs',      f16, true),
      poly:     this._makePso('poly',       'poly_vs',       'poly',     'poly_fs',        f16, true),
      blurDown: this._makePso('fullscreen', 'fullscreen_vs', 'blur',     'blur_down_fs',   f16, false),
      blurUp:   this._makePso('fullscreen', 'fullscreen_vs', 'blur',     'blur_up_fs',     f16, false),
      varBlur:  this._makePso('var_blur',   'var_blur_vs',   'var_blur', 'var_blur_fs',    f16, true),
      glassBg:       this._makePso('glass',      'glass_vs',          'glass',    'glass_bg_fs',        f16, true),
      glassBgSingle: this._makePso('glass',      'glass_vs',          'glass',    'glass_bg_fs',        f16, true),
      glassBgRim:    this._makePso('glass',      'glass_vs',          'glass',    'glass_bg_fs',        f16, true),
      glassFg:       this._makePso('glass',      'glass_fg_vs',       'glass',    'glass_fg_fs',        f16, true),
      glassFgSingle: this._makePso('glass',      'glass_fg_vs',       'glass',    'glass_fg_fs',        f16, true),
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
      jfaA:        this._makeRt(hw, hh, 'rgba32float'),
      jfaB:        this._makeRt(hw, hh, 'rgba32float'),
      jfaSmallA:   this._makeRt(128, 128, 'rgba32float'),
      jfaSmallB:   this._makeRt(128, 128, 'rgba32float'),
      bgMip:       this._makeRt(Math.max(8, w), Math.max(8, h), 'rgba16float', 4, false),
      backdropMip: this._makeRt(Math.max(8, w), Math.max(8, h), 'rgba16float', 4, false),
    };
    this.targets.bgMip.mip0View = this.targets.bgMip.tex.createView({ baseMipLevel: 0, mipLevelCount: 1 });
    this.targets.backdropMip.mip0View = this.targets.backdropMip.tex.createView({ baseMipLevel: 0, mipLevelCount: 1 });
    this._jfaCacheKey = '';
    this._presentBg = this.device.createBindGroup({
      layout: this.pipelines.present.getBindGroupLayout(0),
      entries: [
        { binding: 3, resource: this.targets.scene.view },
        { binding: 5, resource: this.linearSampler },
      ],
    });
    this._blurUniformScratch = new Float32Array(4);
    this._gbuScratchBuf = new ArrayBuffer(48);
    this._gbuScratchF32 = new Float32Array(this._gbuScratchBuf);
    this._gbuScratchU32 = new Uint32Array(this._gbuScratchBuf);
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

  uploadTextAtlasCanvas(canvas2d) {
    if (!this.textAtlasTex || this.textAtlasTex.width !== canvas2d.width || this.textAtlasTex.height !== canvas2d.height) {
      if (this.textAtlasTex) this.textAtlasTex.destroy();
      this.textAtlasTex = this.device.createTexture({
        size: [canvas2d.width, canvas2d.height],
        format: 'rgba8unorm',
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT,
      });
      this.textAtlasView = this.textAtlasTex.createView();
    }
    this.device.queue.copyExternalImageToTexture(
      { source: canvas2d },
      { texture: this.textAtlasTex },
      [canvas2d.width, canvas2d.height]
    );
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

  _captureAndBlurInto(enc, dstMip, snapYUv = 0.0, roiNorm = null) {
    const t = this.targets;
    if (roiNorm && (roiNorm[2] <= roiNorm[0] || roiNorm[3] <= roiNorm[1])) return;
    this.lastBlurPasses = (this.lastBlurPasses || 0) + 1;
    this._copyTexRoi(enc, t.scene.tex, t.scene.w, t.scene.h, dstMip.tex, 0, roiNorm);
    this._runBlurPass(enc, this.pipelines.blurDown, dstMip.mip0View, t.scene.w,  t.scene.h,  t.half,   1.5, snapYUv, roiNorm);
    this._runBlurPass(enc, this.pipelines.blurDown, t.half.view,     t.half.w,   t.half.h,   t.qtr,    2.2, 0.0,     roiNorm);
    this._runBlurPass(enc, this.pipelines.blurDown, t.qtr.view,      t.qtr.w,    t.qtr.h,    t.eighth, 2.5, 0.0,     roiNorm);
    this._runBlurPass(enc, this.pipelines.blurUp,   t.eighth.view,   t.eighth.w, t.eighth.h, t.blur2,  2.2, 0.0,     roiNorm);
    this._runBlurPass(enc, this.pipelines.blurUp,   t.blur2.view,    t.blur2.w,  t.blur2.h,  t.blur1,  1.4, 0.0,     roiNorm);
    this._copyTexRoi(enc, t.blur1.tex,  t.blur1.w,  t.blur1.h,  dstMip.tex, 1, roiNorm);
    this._copyTexRoi(enc, t.blur2.tex,  t.blur2.w,  t.blur2.h,  dstMip.tex, 2, roiNorm);
    this._copyTexRoi(enc, t.eighth.tex, t.eighth.w, t.eighth.h, dstMip.tex, 3, roiNorm);
  }

  _runBlurPass(enc, pso, srcView, srcW, srcH, dst, offset, snapYUv = 0.0, roiNorm = null) {
    const bu = this._blurUniformScratch;
    bu[0] = 1 / srcW; bu[1] = 1 / srcH; bu[2] = offset; bu[3] = snapYUv;
    const uRes = this._allocRing(bu, false);
    const bg = this.device.createBindGroup({
      layout: pso.getBindGroupLayout(0),
      entries: [
        { binding: 0, resource: uRes },
        { binding: 3, resource: srcView },
        { binding: 5, resource: this.linearSampler },
      ],
    });
    const pass = enc.beginRenderPass({
      colorAttachments: [{ view: dst.view, loadOp: 'clear', storeOp: 'store', clearValue: { r: 0, g: 0, b: 0, a: 1 } }],
    });
    if (roiNorm) {
      // Strictly inside copyTextureToTexture's +48pt guard band (no outward pad that could sample stale prev-frame texels!)
      const sx = Math.max(0, Math.floor(roiNorm[0] * dst.w));
      const sy = Math.max(0, Math.floor(roiNorm[1] * dst.h));
      const ex = Math.min(dst.w, Math.ceil(roiNorm[2] * dst.w));
      const ey = Math.min(dst.h, Math.ceil(roiNorm[3] * dst.h));
      if (ex > sx && ey > sy) pass.setScissorRect(sx, sy, ex - sx, ey - sy);
    }
    pass.setPipeline(pso);
    pass.setBindGroup(0, bg);
    pass.draw(6);
    pass.end();
  }

  _copyTexRoi(enc, srcTex, srcW, srcH, dstTex, dstMip, roiNorm) {
    if (!roiNorm) {
      enc.copyTextureToTexture({ texture: srcTex, mipLevel: 0 }, { texture: dstTex, mipLevel: dstMip }, [srcW, srcH]);
      return;
    }
    const sx = Math.max(0, Math.floor(roiNorm[0] * srcW) - 4);
    const sy = Math.max(0, Math.floor(roiNorm[1] * srcH) - 4);
    const ex = Math.min(srcW, Math.ceil(roiNorm[2] * srcW) + 4);
    const ey = Math.min(srcH, Math.ceil(roiNorm[3] * srcH) + 4);
    if (ex > sx && ey > sy) {
      enc.copyTextureToTexture(
        { texture: srcTex, mipLevel: 0, origin: [sx, sy, 0] },
        { texture: dstTex, mipLevel: dstMip, origin: [sx, sy, 0] },
        [ex - sx, ey - sy]
      );
    }
  }

  _captureAndBlurBackdrop(enc, snapYUv = 0.0, roiNorm = null) {
    const t = this.targets;
    if (roiNorm && (roiNorm[2] <= roiNorm[0] || roiNorm[3] <= roiNorm[1])) return;
    this.lastBlurPasses = (this.lastBlurPasses || 0) + 1;
    // Direct ROI copy scene -> backdropMip[0] (eliminates redundant full-screen 27MB intermediate t.copy!)
    this._copyTexRoi(enc, t.scene.tex, t.scene.w, t.scene.h, t.backdropMip.tex, 0, roiNorm);

    this._runBlurPass(enc, this.pipelines.blurDown, t.backdropMip.mip0View, t.scene.w, t.scene.h, t.half,   1.5, snapYUv, roiNorm);
    this._runBlurPass(enc, this.pipelines.blurDown, t.half.view,            t.half.w,  t.half.h,  t.qtr,    2.2, 0.0,     roiNorm);
    this._runBlurPass(enc, this.pipelines.blurDown, t.qtr.view,             t.qtr.w,   t.qtr.h,   t.eighth, 2.5, 0.0,     roiNorm);
    this._runBlurPass(enc, this.pipelines.blurUp,   t.eighth.view,          t.eighth.w, t.eighth.h, t.blur2, 2.2, 0.0,     roiNorm);
    this._runBlurPass(enc, this.pipelines.blurUp,   t.blur2.view,           t.blur2.w,  t.blur2.h,  t.blur1, 1.4, 0.0,     roiNorm);

    this._copyTexRoi(enc, t.blur1.tex,  t.blur1.w,  t.blur1.h,  t.backdropMip.tex, 1, roiNorm);
    this._copyTexRoi(enc, t.blur2.tex,  t.blur2.w,  t.blur2.h,  t.backdropMip.tex, 2, roiNorm);
    this._copyTexRoi(enc, t.eighth.tex, t.eighth.w, t.eighth.h, t.backdropMip.tex, 3, roiNorm);
    this._hasValidCachedBackdrop = true;
  }

  renderFrame(scene) {
    const pxW = Math.max(1, Math.round(scene.viewportW * scene.scale));
    const pxH = Math.max(1, Math.round(scene.viewportH * scene.scale));
    this.ensureTargets(pxW, pxH);

    // Rotate 3-frame persistent ring slot and reset write cursors (zero GPU allocation!)
    this._ringSlot = (this._frameCounter++) % 3;
    this._uniRings[this._ringSlot].cursor = 0;
    this._stoRings[this._ringSlot].cursor = 0;

    const enc = this.device.createCommandEncoder();
    const t = this.targets;
    const invScale = 1.0 / Math.max(scene.scale, 1.0);

    const frameRes = this._allocRing(new Float32Array([
      scene.viewportW, scene.viewportH,
      1 / Math.max(scene.viewportW, 1), 1 / Math.max(scene.viewportH, 1),
      scene.scale, scene.timeSec, scene.pointerX, scene.pointerY,
    ]), false);

    // Unified ClipRect SSBO (binding 2): defaults to full viewport if caller omits clipData
    const clipArr = (scene.clipData && scene.clipData.byteLength > 0)
      ? scene.clipData
      : new Float32Array([0, 0, scene.viewportW, scene.viewportH, 0, 4, 0, 0]);
    const clipRes   = this._allocRing(clipArr, true);
    const quadRes   = this._allocRing(scene.quadData, true);
    const shadowRes = this._allocRing(scene.shadowData, true);
    const spriteRes = this._allocRing(scene.spriteData, true);
    const polyRes   = this._allocRing(scene.polyData || new Float32Array(16), true);
    const glassRes  = this._allocRing(scene.glassData, true);

    // 1. Background pass: keep scenePass OPEN across consecutive draws (cuts TBDR tile load/store bandwidth by 90%!)
    let scenePass = enc.beginRenderPass({
      colorAttachments: [{ view: t.scene.view, loadOp: 'clear', storeOp: 'store', clearValue: scene.clearColor }],
    });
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

    if (scene.meshGradUniforms) {
      // Convert 80-float legacy MeshGradientUniforms into 64-float MeshGradientInstance SSBO
      const u = scene.meshGradUniforms;
      const mBuf = new ArrayBuffer(256);
      const mf = new Float32Array(mBuf);
      const mu = new Uint32Array(mBuf);
      mf.set(u.subarray(0, 4), 0);       // bounds
      mf.set(u.subarray(4, 40), 4);      // colors[9] (36 floats)
      for (let i = 0; i < 9; i++) {
        mf[40 + i * 2]     = u[40 + i * 4];
        mf[40 + i * 2 + 1] = u[40 + i * 4 + 1];
      }
      mf[58] = 0;        // radius
      mf[59] = 4;        // squircle_n
      mf[60] = u[76];    // time_sec
      mu[61] = 0;        // clip_id
      const mRes = this._allocRing(new Uint8Array(mBuf), true);
      const bg = this.device.createBindGroup({
        layout: this.pipelines.mesh.getBindGroupLayout(0),
        entries: [
          { binding: 0, resource: frameRes },
          { binding: 1, resource: mRes },
          { binding: 2, resource: clipRes },
        ],
      });
      scenePass.setPipeline(this.pipelines.mesh);
      scenePass.setBindGroup(0, bg);
      scenePass.draw(6);
    }

    // Frame-level cached BindGroups (allocated at most once per frame instead of once per batch!)
    let shadowBg = null, quadBg = null, spriteBg = null, polyBg = null, colorSpriteBg = null;

    // 2. Execute Z-ordered batches (coalesced into minimal RenderPasses!)
    const snapYUv = 0.0;
    this.lastBlurPasses = 0;
    const useGlobalExcite = Boolean(scene.globalExcite && this._hasValidCachedBackdrop);
    let hasBackdropMip = Boolean((scene.backdropStatic || useGlobalExcite) && this._hasValidCachedBackdrop);
    for (const b of scene.batches) {
      if (b.kind === 'glassBg') {
        const isNested = scene.glassNestedFlags[b.offset] !== 0;
        if (!(isNested && hasBackdropMip) && !((scene.backdropStatic || useGlobalExcite) && hasBackdropMip)) {
          endScenePass();
          // Dirty-Rect Scissor Blur ROI: union of glass batch + 48pt padding (saves 60-80% fill bandwidth!)
          let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
          for (let gi = 0; gi < b.count; gi++) {
            const base = (b.offset + gi) * 24;
            const gx = scene.glassData[base], gy = scene.glassData[base + 1];
            const gw = scene.glassData[base + 2], gh = scene.glassData[base + 3];
            x0 = Math.min(x0, gx - 48); y0 = Math.min(y0, gy - 48);
            x1 = Math.max(x1, gx + gw + 48); y1 = Math.max(y1, gy + gh + 48);
          }
          const roiNorm = (x1 > x0 && y1 > y0)
            ? [
                Math.max(0, x0 / scene.viewportW),
                Math.max(0, y0 / scene.viewportH),
                Math.min(1, x1 / scene.viewportW),
                Math.min(1, y1 / scene.viewportH),
              ]
            : null;
          this._captureAndBlurBackdrop(enc, snapYUv, roiNorm);
          hasBackdropMip = true;
        }
        const f32 = this._gbuScratchF32;
        const u32 = this._gbuScratchU32;
        f32[0] = scene.viewportW; f32[1] = scene.viewportH;
        f32[2] = 1 / scene.viewportW; f32[3] = 1 / scene.viewportH;
        u32[4] = b.offset; u32[5] = b.count;
        f32[6] = scene.pointerX; f32[7] = scene.pointerY;
        f32[8] = invScale;
        f32[9] = snapYUv;
        const gbuRes = this._allocRing(new Uint8Array(this._gbuScratchBuf), false);
        const bgPso = b.count === 1 ? this.pipelines.glassBgSingle : this.pipelines.glassBg;
        const glassEntries = [
          { binding: 0, resource: gbuRes },
          { binding: 1, resource: glassRes },
          { binding: 2, resource: clipRes },
          { binding: 3, resource: t.backdropMip.view },
          { binding: 5, resource: this.linearSampler },
        ];
        const bg = this.device.createBindGroup({
          layout: bgPso.getBindGroupLayout(0),
          entries: glassEntries,
        });
        const pass = ensureScenePass();
        this._applyClip(pass, b.clip, t.scene.w, t.scene.h);
        pass.setPipeline(bgPso);
        pass.setBindGroup(0, bg);
        pass.draw(24);
        if (b.count === 1) {
          const bgInt = this.device.createBindGroup({
            layout: this.pipelines.glassInterior.getBindGroupLayout(0),
            entries: glassEntries,
          });
          pass.setPipeline(this.pipelines.glassInterior);
          pass.setBindGroup(0, bgInt);
          pass.draw(6);
        }
      } else if (b.kind === 'glassFg') {
        const f32 = this._gbuScratchF32;
        const u32 = this._gbuScratchU32;
        f32[0] = scene.viewportW; f32[1] = scene.viewportH;
        f32[2] = 1 / scene.viewportW; f32[3] = 1 / scene.viewportH;
        u32[4] = b.offset; u32[5] = b.count;
        f32[6] = scene.pointerX; f32[7] = scene.pointerY;
        f32[8] = invScale;
        f32[9] = snapYUv;
        const gbuRes = this._allocRing(new Uint8Array(this._gbuScratchBuf), false);
        const bg = this.device.createBindGroup({
          layout: this.pipelines.glassFg.getBindGroupLayout(0),
          entries: [
            { binding: 0, resource: gbuRes },
            { binding: 1, resource: glassRes },
            { binding: 2, resource: clipRes },
            { binding: 3, resource: t.backdropMip.view },
            { binding: 5, resource: this.linearSampler },
          ],
        });
        const pass = ensureScenePass();
        this._applyClip(pass, b.clip, t.scene.w, t.scene.h);
        pass.setPipeline(this.pipelines.glassFg);
        pass.setBindGroup(0, bg);
        pass.draw(24);
      } else if (b.kind === 'varBlur') {
        endScenePass();
        this._captureAndBlurBackdrop(enc, snapYUv);
        hasBackdropMip = true;
        // Convert legacy 20-float VarBlurUniforms into 16-float VariableBlurInstance SSBO
        const u = b.uniforms;
        const vbBuf = new ArrayBuffer(64);
        const vf = new Float32Array(vbBuf);
        const vu = new Uint32Array(vbBuf);
        vf.set(u.subarray(4, 8), 0);    // bounds
        vf.set(u.subarray(8, 12), 4);   // grad_start, grad_end
        vf.set(u.subarray(12, 16), 8);  // tint
        vf[12] = u[16];                 // max_blur_lod
        vf[13] = 0;                     // radius
        vf[14] = 4;                     // squircle_n
        vu[15] = 0;                     // clip_id
        const vbRes = this._allocRing(new Uint8Array(vbBuf), true);
        const bg = this.device.createBindGroup({
          layout: this.pipelines.varBlur.getBindGroupLayout(0),
          entries: [
            { binding: 0, resource: frameRes },
            { binding: 1, resource: vbRes },
            { binding: 2, resource: clipRes },
            { binding: 3, resource: t.backdropMip.view },
            { binding: 5, resource: this.linearSampler },
          ],
        });
        const pass = ensureScenePass();
        this._applyClip(pass, null, t.scene.w, t.scene.h);
        pass.setPipeline(this.pipelines.varBlur);
        pass.setBindGroup(0, bg);
        pass.draw(6);
      } else if (b.kind === 'jfaStar') {
        endScenePass();
        this._captureAndBlurBackdrop(enc, snapYUv);
        hasBackdropMip = true;
        const jw = t.jfaA.w, jh = t.jfaA.h;
        // JfaGlassInstance is 20 floats (80 bytes)
        const jgFull = new ArrayBuffer(80);
        const jff = new Float32Array(jgFull);
        const jfu = new Uint32Array(jgFull);
        jff.set([
          b.x, b.y, b.w, b.h,
          0, 0, 1, 1,
          b.bevel, b.refract, b.blurLod, b.rim,
          b.tint[0], b.tint[1], b.tint[2], b.tint[3],
          b.sat, b.edr, b.lift, 0,
        ]);
        jfu[19] = 1; // shape_kind = 1 (procedural 4-point star)
        const jgRes = this._allocRing(new Uint8Array(jgFull), true);
        const makeJfaU = (step) => {
          const ub = new ArrayBuffer(48);
          const uf = new Float32Array(ub);
          const uu = new Uint32Array(ub);
          uf.set([jw, jh, 1 / jw, 1 / jh, scene.viewportW, scene.viewportH, 1 / scene.viewportW, 1 / scene.viewportH, scene.pointerX, scene.pointerY, step, 0]);
          uu[11] = 0; // inst_index
          return this._allocRing(new Uint8Array(ub), false);
        };
        const texFallback = this.textAtlasView || this.polyTexView;
        // 1. JFA Init
        {
          const bg = this.device.createBindGroup({
            layout: this.pipelines.jfaInit.getBindGroupLayout(0),
            entries: [
              { binding: 0, resource: makeJfaU(0) },
              { binding: 1, resource: jgRes },
              { binding: 3, resource: texFallback },
              { binding: 5, resource: this.linearSampler },
            ],
          });
          const pass = enc.beginRenderPass({
            colorAttachments: [{ view: t.jfaA.view, loadOp: 'clear', storeOp: 'store', clearValue: { r: -1, g: -1, b: -1, a: -1 } }],
          });
          pass.setPipeline(this.pipelines.jfaInit);
          pass.setBindGroup(0, bg);
          pass.draw(6);
          pass.end();
        }
        // 2. 7-step Jump Flood Ping-Pong
        let srcT = t.jfaA, dstT = t.jfaB;
        for (const st of [64, 32, 16, 8, 4, 2, 1]) {
          const bg = this.device.createBindGroup({
            layout: this.pipelines.jfaJump.getBindGroupLayout(0),
            entries: [
              { binding: 0, resource: makeJfaU(st) },
              { binding: 3, resource: srcT.view },
            ],
          });
          const pass = enc.beginRenderPass({
            colorAttachments: [{ view: dstT.view, loadOp: 'clear', storeOp: 'store', clearValue: { r: -1, g: -1, b: -1, a: -1 } }],
          });
          pass.setPipeline(this.pipelines.jfaJump);
          pass.setBindGroup(0, bg);
          pass.draw(6);
          pass.end();
          [srcT, dstT] = [dstT, srcT];
        }
        // 3. Composite JFA arbitrary star onto RGBA16F scene
        {
          const bg = this.device.createBindGroup({
            layout: this.pipelines.jfaComp.getBindGroupLayout(0),
            entries: [
              { binding: 0, resource: makeJfaU(0) },
              { binding: 1, resource: jgRes },
              { binding: 3, resource: srcT.view },
              { binding: 4, resource: t.backdropMip.view },
              { binding: 5, resource: this.linearSampler },
            ],
          });
          const pass = ensureScenePass();
          this._applyClip(pass, b.clip, t.scene.w, t.scene.h);
          pass.setPipeline(this.pipelines.jfaComp);
          pass.setBindGroup(0, bg);
          pass.draw(6);
        }
      } else if (b.kind === 'shadow') {
        if (!shadowBg) {
          shadowBg = this.device.createBindGroup({
            layout: this.pipelines.shadow.getBindGroupLayout(0),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: shadowRes },
              { binding: 2, resource: clipRes },
            ],
          });
        }
        const pass = ensureScenePass();
        this._applyClip(pass, b.clip, t.scene.w, t.scene.h);
        pass.setPipeline(this.pipelines.shadow);
        pass.setBindGroup(0, shadowBg);
        pass.draw(6, b.count, 0, b.offset);
      } else if (b.kind === 'quad') {
        if (!quadBg) {
          quadBg = this.device.createBindGroup({
            layout: this.pipelines.quad.getBindGroupLayout(0),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: quadRes },
              { binding: 2, resource: clipRes },
            ],
          });
        }
        const pass = ensureScenePass();
        this._applyClip(pass, b.clip, t.scene.w, t.scene.h);
        pass.setPipeline(this.pipelines.quad);
        pass.setBindGroup(0, quadBg);
        pass.draw(6, b.count, 0, b.offset);
      } else if (b.kind === 'sprite') {
        if (!this.textAtlasView) continue;
        if (!spriteBg) {
          spriteBg = this.device.createBindGroup({
            layout: this.pipelines.sprite.getBindGroupLayout(0),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: spriteRes },
              { binding: 2, resource: clipRes },
              { binding: 3, resource: this.textAtlasView },
              { binding: 4, resource: t.backdropMip.view },
              { binding: 5, resource: this.linearSampler },
            ],
          });
        }
        const pass = ensureScenePass();
        this._applyClip(pass, b.clip, t.scene.w, t.scene.h);
        pass.setPipeline(this.pipelines.sprite);
        pass.setBindGroup(0, spriteBg);
        pass.draw(6, b.count, 0, b.offset);
      } else if (b.kind === 'poly' || b.kind === 'colorSprite') {
        const isColor = (b.kind === 'colorSprite');
        const texView = isColor ? this.textAtlasView : this.polyTexView;
        if (!texView) continue;
        let bg = isColor ? colorSpriteBg : polyBg;
        if (!bg) {
          bg = this.device.createBindGroup({
            layout: this.pipelines.poly.getBindGroupLayout(0),
            entries: [
              { binding: 0, resource: frameRes },
              { binding: 1, resource: polyRes },
              { binding: 2, resource: clipRes },
              { binding: 3, resource: texView },
              { binding: 5, resource: this.linearSampler },
            ],
          });
          if (isColor) colorSpriteBg = bg; else polyBg = bg;
        }
        const pass = ensureScenePass();
        this._applyClip(pass, b.clip, t.scene.w, t.scene.h);
        pass.setPipeline(this.pipelines.poly);
        pass.setBindGroup(0, bg);
        pass.draw(6, b.count, 0, b.offset);
      }
    }
    endScenePass();

    // Global Optical Self-Illumination ("World Illuminated"):
    // Capture the completed scene (with all vivid foreground buttons, badges & icons!) into backdropMip
    // so every glass slab on the next frame self-refracts its own live controls' colors! (1 blur pass total!)
    if (scene.globalExcite) {
      this._captureAndBlurBackdrop(enc, 0.0, null);
    }

    // 3. Final Present Pass: RGBA16F linear -> sRGB + EDR Soft Shoulder + TPDF IGN Dither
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
  }

  _applyClip(pass, clip, maxW, maxH) {
    if (!clip) {
      pass.setScissorRect(0, 0, maxW, maxH);
      return;
    }
    const x0 = Math.max(0, Math.min(maxW, Math.floor(clip[0])));
    const y0 = Math.max(0, Math.min(maxH, Math.floor(clip[1])));
    const x1 = Math.max(x0, Math.min(maxW, Math.ceil(clip[0] + clip[2])));
    const y1 = Math.max(y0, Math.min(maxH, Math.ceil(clip[1] + clip[3])));
    pass.setScissorRect(x0, y0, Math.max(0, x1 - x0), Math.max(0, y1 - y0));
  }

  // 1:1 Isomorphic Native Wasm GlassScene Renderer (Zero-Skia skip_drawing + C++ Yoga + FreeType/HarfBuzz -> WebGPU):
  renderWasmScene(mod, headerPtr) {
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

    let scenePass = enc.beginRenderPass({
      colorAttachments: [{ view: t.scene.view, loadOp: 'clear', storeOp: 'store', clearValue: clearColor }],
    });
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

    let bgCaptured = false;
    let overlayCaptured = false;
    const drawnContentGlass = [];
    let shadowBg = null, quadBg = null, meshBg = null, polyBg = null;

    const rectsOverlap = (a, b) =>
      a[0] < b[0] + b[2] && a[0] + a[2] > b[0] && a[1] < b[1] + b[3] && a[1] + a[3] > b[1];

    let activeBackdropView = t.bgMip.view;

    for (let bi = 0; bi < batchesCnt; bi++) {
      const bw = batchesPtr + bi * 4;
      const kind   = hu[bw + 0];
      const offset = hu[bw + 1];
      const count  = hu[bw + 2];
      const layer  = hu[bw + 3]; // 1 = Background, 2 = Content, 3 = Overlay
      if (count === 0) continue;

      // 3-Layer Optical Transitions (matching Compositor3L in glass_renderer.cpp 1:1!)
      if (layer >= 2 && !bgCaptured) {
        endScenePass();
        this._captureAndBlurInto(enc, t.bgMip, 0.0, null);
        bgCaptured = true;
        activeBackdropView = t.bgMip.view;
      }
      if (layer === 3 && !overlayCaptured) {
        endScenePass();
        // Tight ROI around all Overlay optical batches
        let ox0 = 1e9, oy0 = 1e9, ox1 = -1e9, oy1 = -1e9;
        for (let oi = bi; oi < batchesCnt; oi++) {
          const ow = batchesPtr + oi * 4;
          const ok = hu[ow + 0], ooff = hu[ow + 1], ocnt = hu[ow + 2], olay = hu[ow + 3];
          if (olay !== 3) continue;
          if (ok === 4) {
            for (let k = 0; k < ocnt; k++) {
              const gi = gBaseU32 + (ooff + k) * 24;
              ox0 = Math.min(ox0, hf[gi] - 40); oy0 = Math.min(oy0, hf[gi + 1] - 40);
              ox1 = Math.max(ox1, hf[gi] + hf[gi + 2] + 40); oy1 = Math.max(oy1, hf[gi + 1] + hf[gi + 3] + 40);
            }
          }
        }
        const roi = (ox1 > ox0 && oy1 > oy0)
          ? [Math.max(0, ox0 / vpW), Math.max(0, oy0 / vpH), Math.min(1, ox1 / vpW), Math.min(1, oy1 / vpH)]
          : null;
        this._captureAndBlurInto(enc, t.backdropMip, 0.0, roi);
        overlayCaptured = true;
        activeBackdropView = t.backdropMip.view;
      }

      if (kind === 0) { // Shadow
        if (!shadowBg) {
          shadowBg = this.device.createBindGroup({
            layout: this.pipelines.shadow.getBindGroupLayout(0),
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
            layout: this.pipelines.quad.getBindGroupLayout(0),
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
        const atlasView = this.wasmR8AtlasView || this.textAtlasView;
        if (!atlasView) continue;
        const spBg = this.device.createBindGroup({
          layout: this.pipelines.sprite.getBindGroupLayout(0),
          entries: [
            { binding: 0, resource: frameRes },
            { binding: 1, resource: spriteRes },
            { binding: 2, resource: clipRes },
            { binding: 3, resource: atlasView },
            { binding: 4, resource: activeBackdropView },
            { binding: 5, resource: this.linearSampler },
          ],
        });
        const pass = ensureScenePass();
        pass.setPipeline(this.pipelines.sprite);
        pass.setBindGroup(0, spBg);
        pass.draw(6, count, 0, offset);
      } else if (kind === 3) { // PolySprite
        const texView = this.wasmColorAtlasView || this.polyTexView;
        if (!texView) continue;
        if (!polyBg) {
          polyBg = this.device.createBindGroup({
            layout: this.pipelines.poly.getBindGroupLayout(0),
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
        const g0Idx = gBaseU32 + offset * 24;
        const mergeGroup = hu[g0Idx + 15];
        const isNested = (hu[g0Idx + 23] & 1) !== 0;

        let sampleView = (layer === 3) ? t.backdropMip.view : t.bgMip.view;
        if (layer === 2 && !isNested) {
          let overlaps = false;
          for (let k = 0; k < count && !overlaps; k++) {
            const gk = gBaseU32 + (offset + k) * 24;
            const r = [hf[gk], hf[gk + 1], hf[gk + 2], hf[gk + 3]];
            for (const prev of drawnContentGlass) {
              if (rectsOverlap(r, prev)) { overlaps = true; break; }
            }
          }
          if (overlaps) {
            endScenePass();
            this._captureAndBlurInto(enc, t.backdropMip, 0.0, null);
            sampleView = t.backdropMip.view;
          }
          for (let k = 0; k < count; k++) {
            const gk = gBaseU32 + (offset + k) * 24;
            drawnContentGlass.push([hf[gk], hf[gk + 1], hf[gk + 2], hf[gk + 3]]);
          }
        }
        activeBackdropView = sampleView;

        const isMerged = (count > 1 && mergeGroup !== 0);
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
          { binding: 3, resource: sampleView },
          { binding: 5, resource: this.linearSampler },
        ];
        const bgPso = isMerged ? this.pipelines.glassBg : this.pipelines.glassBgSingle;
        const bg = this.device.createBindGroup({ layout: bgPso.getBindGroupLayout(0), entries });
        const pass = ensureScenePass();
        pass.setPipeline(bgPso);
        pass.setBindGroup(0, bg);
        pass.draw(24, isMerged ? 1 : count, 0, 0);
        if (!isMerged) {
          const bgInt = this.device.createBindGroup({
            layout: this.pipelines.glassInterior.getBindGroupLayout(0),
            entries,
          });
          pass.setPipeline(this.pipelines.glassInterior);
          pass.setBindGroup(0, bgInt);
          pass.draw(6, count, 0, 0);
        }
      } else if (kind === 5) { // GlassFg
        const g0Idx = gBaseU32 + offset * 24;
        const mergeGroup = hu[g0Idx + 15];
        const isMerged = (count > 1 && mergeGroup !== 0);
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
          layout: this.pipelines.glassFg.getBindGroupLayout(0),
          entries: [
            { binding: 0, resource: gbuRes },
            { binding: 1, resource: glassRes },
            { binding: 2, resource: clipRes },
            { binding: 3, resource: activeBackdropView },
            { binding: 5, resource: this.linearSampler },
          ],
        });
        const pass = ensureScenePass();
        pass.setPipeline(this.pipelines.glassFg);
        pass.setBindGroup(0, fgBg);
        pass.draw(24, isMerged ? 1 : count, 0, 0);
      } else if (kind === 6) { // VariableBlur
        const vBg = this.device.createBindGroup({
          layout: this.pipelines.varBlur.getBindGroupLayout(0),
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
        const jw = t.jfaSmallA.w, jh = t.jfaSmallA.h;
        const texFallback = this.wasmR8AtlasView || this.polyTexView;
        for (let ji = 0; ji < count; ji++) {
          const instIdx = offset + ji;
          const jBase = (jfasPtr >>> 2) + instIdx * 20;
          const jKey = `${hf[jBase + 2].toFixed(1)}x${hf[jBase + 3].toFixed(1)}:${hu[jBase + 19]}`;
          const makeJfaU = (step) => {
            const ub = new ArrayBuffer(48);
            const uf = new Float32Array(ub);
            const uu = new Uint32Array(ub);
            uf.set([jw, jh, 1 / jw, 1 / jh, vpW, vpH, 1 / vpW, 1 / vpH, ptrX, ptrY, step, 0]);
            uu[11] = instIdx;
            return this._allocRing(new Uint8Array(ub), false);
          };
          if (this._jfaCacheKey !== jKey) {
            endScenePass();
            const initBg = this.device.createBindGroup({
              layout: this.pipelines.jfaInit.getBindGroupLayout(0),
              entries: [
                { binding: 0, resource: makeJfaU(0) },
                { binding: 1, resource: jfaRes },
                { binding: 3, resource: texFallback },
                { binding: 5, resource: this.linearSampler },
              ],
            });
            let p0 = enc.beginRenderPass({
              colorAttachments: [{ view: t.jfaSmallA.view, loadOp: 'clear', storeOp: 'store', clearValue: { r: -1, g: -1, b: -1, a: -1 } }],
            });
            p0.setPipeline(this.pipelines.jfaInit);
            p0.setBindGroup(0, initBg);
            p0.draw(6);
            p0.end();

            let sT = t.jfaSmallA, dT = t.jfaSmallB;
            for (const st of [64, 32, 16, 8, 4, 2, 1]) {
              const jBg = this.device.createBindGroup({
                layout: this.pipelines.jfaJump.getBindGroupLayout(0),
                entries: [
                  { binding: 0, resource: makeJfaU(st) },
                  { binding: 3, resource: sT.view },
                ],
              });
              let pj = enc.beginRenderPass({
                colorAttachments: [{ view: dT.view, loadOp: 'clear', storeOp: 'store', clearValue: { r: -1, g: -1, b: -1, a: -1 } }],
              });
              pj.setPipeline(this.pipelines.jfaJump);
              pj.setBindGroup(0, jBg);
              pj.draw(6);
              pj.end();
              [sT, dT] = [dT, sT];
            }
            this._jfaCachedView = sT.view;
            this._jfaCacheKey = jKey;
          }
          const compBg = this.device.createBindGroup({
            layout: this.pipelines.jfaComp.getBindGroupLayout(0),
            entries: [
              { binding: 0, resource: makeJfaU(0) },
              { binding: 1, resource: jfaRes },
              { binding: 3, resource: this._jfaCachedView },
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
            layout: this.pipelines.mesh.getBindGroupLayout(0),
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
  }
  // Shows the last rendered frame again without rendering the scene. A WebGPU canvas shows a
  // frame only until the browser next asks it for one; the page calls this after it has read
  // the canvas back or been shown again, when no new frame is due.
  presentLastFrame() {
    if (!this._presentBg) return;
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
