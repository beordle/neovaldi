// Draws the scenes the Wasm engine builds, by executing the frame plan it makes for each. How a
// scene becomes a frame is decided there, once for every renderer (FramePlanner,
// src/frame_plan.cpp): the order of the draws, what is captured as a backdrop, when and where,
// which blur passes run over which texels, which glass variant a batch uses, whether the
// background is redrawn, which JFA fields are built. What is decided here is what the plan's
// steps mean in textures, uniforms and draws, once for every API of the browser.
//
// The API is behind a device: rhi_webgpu.mjs or rhi_webgl2.mjs. What one has:
//
//   ready                    false while the GPU has been lost
//   name                     what it is, for the page's read-out
//   onRestored()             set here; called when a lost GPU is back, with nothing made before
//   createTarget(w, h, { format, levels, drawable }) -> { w, h, ... }
//   createTexture(w, h, format) -> { w, h, ... }
//   writeTexture(texture, y, rows, bytes, offset)    from row y on;
//                            `offset` is where row 0 of the texture is in `bytes`, tightly packed
//   destroyTexture(texture)
//   beginFrame()             what uniforms() and instances() returned before is gone
//   uniforms(words)          a uniform block, a typed array
//   instances(bytes, stride) an array the shader reads by index, a view that starts at a word
//   beginPass(target, clearColor)   null keeps what is there; [r, g, b, a] otherwise
//   setScissor(x, y, w, h)   within the pass, which begins with all of its target
//   draw(program, { uniforms, instances, clips, tex0, tex1 }, vertices, instances, first)
//   endPass()
//   copy(from, fromLevel, to, toLevel, rect)    between passes, texel by texel
//   present(target)          draws the whole of a target into the canvas
//   submit()                 has the GPU do what was asked since the last one
//
// `program` is a name of PROGRAMS (shader_stages.mjs), and a draw gives exactly the bindings
// listed there. Row 0 of every target and texture is its top.

// Where everything lies in Wasm memory and in the uniform blocks: word offsets, strides, batch
// kinds, layers and flag bits. Generated from abi/scene_abi.json; nothing here indexes that
// memory with a number of its own (tools/gen_scene_abi.mjs --check refuses it).
import {
  BatchDesc, BatchKind, BlurParams, ClipRect, FramePyramid, FrameResourceLoss, FrameStepKind,
  FrameTarget, FrameUniforms, GlassBatchUniforms, GlassInstance, GlassVariant, JFA_FIELD_SLOTS,
  ImageTexture, GradientInstance, GroupParams, JfaGlassInstance, JfaUniforms, MeshGradientInstance, MonoSpriteInstance, PlanStep,
  PolySpriteInstance, QuadInstance, SceneHeader, ShadowInstance, VariableBlurInstance,
} from './scene_abi.mjs';
import { GLASS_FRAGMENT_VARIANTS } from './shader_stages.mjs';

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

// What a frame plan is told is gone when nothing the frames before left behind can be counted
// on: a new device, or a frame whose plan was not executed to its end.
const LOST_EVERYTHING = FrameResourceLoss.Pyramids | FrameResourceLoss.JfaFields | FrameResourceLoss.Layers;

// The side of a JFA distance field, and the jumps that build one that size. Which fields are
// kept, and in which slot, is the frame plan's decision.
const JFA_FIELD_SIZE = 128;
const JFA_JUMP_STEPS = [64, 32, 16, 8, 4, 2, 1];

// The program of each GlassVariant.
const GLASS_VARIANT_PROGRAM = Object.keys(GLASS_FRAGMENT_VARIANTS).reduce((byVariant, name) => {
  const variant = GlassVariant[name.replace(/^glass/, '')];
  if (variant === undefined) throw new Error(`glass fragment variant ${name} is not a GlassVariant of the scene ABI`);
  byVariant[variant] = name;
  return byVariant;
}, []);

const OPAQUE_BLACK = [0, 0, 0, 1];
const NOTHING = [0, 0, 0, 0];
// No seed: what a texel of a distance field holds before anything is written to it.
const NO_SEED = [-1, -1, -1, -1];

const LAYER_FORMAT = 'rgba16float';
const FIELD_FORMAT = 'rgba32float';

// The picture poly sprites are drawn from until the colour atlas has something in it.
const PLACEHOLDER_SIZE = 256;
function placeholderPicture() {
  const sz = PLACEHOLDER_SIZE;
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
  return data;
}

export class SceneCompositor {
  constructor(canvas, device) {
    this.device = device;
    // Called after a lost GPU has been replaced. Everything that lived on it is gone (targets,
    // atlases, the held background), so the caller must have the engine present its scene and
    // upload both atlases again in full.
    this.onDeviceRestored = null;
    this._blurUniformScratch = new Float32Array(BlurParams.WORDS);
    this._gbuScratchBuf = new ArrayBuffer(GlassBatchUniforms.BYTES);
    this._gbuScratchF32 = new Float32Array(this._gbuScratchBuf);
    this._gbuScratchU32 = new Uint32Array(this._gbuScratchBuf);
    // The last frame plan executed, for the page's ?debug read-out and for
    // tools/web_retain_check.mjs: how long it was and what it asked of the GPU.
    this.lastPlan = { steps: 0, captures: 0, draws: 0, blurPasses: 0, jfaFields: 0, copies: 0, damageRects: 0, damagePx: 0, presented: 0, retained: false, frame: 0 };
    // Whether the planner is told that this compositor keeps the Content and Composite targets
    // between frames (FramePlanInputs::retained_layers), so that a frame redraws only what
    // changed. The page may turn it off at any time (`?retain=0`); the next frame is then
    // planned in full, as every frame was before.
    this.retainedLayers = true;
    this._retainedLayersTold = null;
    this._createResources();
    device.onRestored = () => {
      this._createResources();
      if (this.onDeviceRestored) this.onDeviceRestored();
    };
    // For tools that drive the page from outside (tools/web_retain_check.mjs).
    canvas.valdiGlassRhi = this;
  }

  // True when frames can be rendered.
  get ready() {
    return this.device.ready;
  }

  // Everything that lives on the GPU. Nothing made before is reused or destroyed: when this
  // runs again, the GPU it was on is gone.
  _createResources() {
    this.rtW = 0;
    this.rtH = 0;
    this.targets = null;
    this._presented = -1;
    // What the frame planner is told is gone (FrameResourceLoss) when the next frame is planned.
    this._lostResources = LOST_EVERYTHING;
    this._retainedLayersTold = null;
    // The engine's R8 glyph atlas and its colour atlas, once uploaded.
    this._glyphAtlas = null;
    this._colorAtlas = null;
    // WasmImageTexture::id -> texture: images that have a texture of their own.
    this._imageTextures = new Map();
    this._placeholder = this.device.createTexture(PLACEHOLDER_SIZE, PLACEHOLDER_SIZE, 'rgba8unorm-srgb');
    this.device.writeTexture(this._placeholder, 0, PLACEHOLDER_SIZE, placeholderPicture(), 0);

    const field = () => this.device.createTarget(JFA_FIELD_SIZE, JFA_FIELD_SIZE, { format: FIELD_FORMAT });
    // `fields` holds the finished distance fields by the slot the frame plan gives them, each
    // created when a plan first builds it.
    this._jfa = { scratchA: field(), scratchB: field(), fields: new Array(JFA_FIELD_SLOTS).fill(null) };
    this._frameCounter = 0;
  }

  ensureTargets(w, h) {
    if (this.rtW === w && this.rtH === h && this.targets) return;
    if (this.targets) {
      for (const t of Object.values(this.targets)) this.device.destroyTexture(t);
    }
    this.rtW = w;
    this.rtH = h;
    this._lostResources |= FrameResourceLoss.Pyramids | FrameResourceLoss.Layers;
    const hw = Math.max(1, w >> 1), hh = Math.max(1, h >> 1);
    const qw = Math.max(1, w >> 2), qh = Math.max(1, h >> 2);
    const ew = Math.max(1, w >> 3), eh = Math.max(1, h >> 3);
    const layer = (lw, lh) => this.device.createTarget(lw, lh, { format: LAYER_FORMAT });
    // Written by copies only.
    const pyramid = () => this.device.createTarget(Math.max(8, w), Math.max(8, h), { format: LAYER_FORMAT, levels: 4, drawable: false });
    this.targets = {
      scene:       layer(w, h),
      half:        layer(hw, hh),
      qtr:         layer(qw, qh),
      eighth:      layer(ew, eh),
      blur1:       layer(hw, hh),
      blur2:       layer(qw, qh),
      bgMip:       pyramid(),
      backdropMip: pyramid(),
    };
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
    // The target shown last (-1: none yet).
    this._presented = -1;
  }

  // The Content and Composite targets of a plan made with kept layers: created when such a plan
  // is first asked for, before it is, so that the planner is told they hold nothing.
  _ensureLayerTargets() {
    const t = this.targets;
    if (t.content) return;
    t.content = this.device.createTarget(this.rtW, this.rtH, { format: LAYER_FORMAT });
    t.composite = this.device.createTarget(this.rtW, this.rtH, { format: LAYER_FORMAT });
    this._planTargets[FrameTarget.Content] = t.content;
    this._planTargets[FrameTarget.Composite] = t.composite;
    this._lostResources |= FrameResourceLoss.Layers;
  }

  // The Groups target, made when a plan first names it. It holds nothing between frames.
  _ensureGroupsTarget() {
    const t = this.targets;
    if (t.groups) return;
    t.groups = this.device.createTarget(this.rtW, this.rtH, { format: LAYER_FORMAT });
    this._planTargets[FrameTarget.Groups] = t.groups;
  }

  // The target a plan step names. A plan names only what this compositor said it has.
  _planTarget(id) {
    const target = this._planTargets[id];
    if (!target) throw new Error(`frame plan names a target this compositor does not have: ${id}`);
    return target;
  }

  // Rows [y0, y1) of a square atlas texture from Wasm memory, where the whole of it starts at
  // `ptr`; all of it into a texture that is new. `held` is what this returned the last time.
  _uploadAtlasRows(held, heapU8, { ptr, size, y0, y1, format }) {
    if (!ptr || size <= 0) return held;
    let atlas = held;
    if (!atlas || atlas.w !== size) {
      if (atlas) this.device.destroyTexture(atlas);
      atlas = this.device.createTexture(size, size, format);
      y0 = 0;
      y1 = size;
    }
    if (y1 > y0) this.device.writeTexture(atlas, y0, y1 - y0, heapU8, ptr);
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
      const picture = this.device.createTexture(width, height, 'rgba8unorm-srgb');
      this.device.writeTexture(picture, 0, height, heapU8, pixels);
      this._imageTextures.set(id, picture);
    }
    for (const [id, held] of this._imageTextures) {
      if (listed.has(id)) continue;
      this.device.destroyTexture(held); // What was submitted with it still draws.
      this._imageTextures.delete(id);
    }
    return uploaded;
  }

  // Blurs `src` into `rect` of `dst` (in texels of `dst`). The texels of `dst` outside the rect
  // are left cleared.
  _runBlurPass(program, src, dst, offset, rect) {
    const bu = this._blurUniformScratch;
    put2(bu, BlurParams.TEXEL_SIZE, 1 / src.w, 1 / src.h);
    bu[BlurParams.OFFSET] = offset;
    bu[BlurParams.SNAP_Y_UV] = 0.0;
    const { device } = this;
    const uniforms = device.uniforms(bu);
    device.beginPass(dst, OPAQUE_BLACK);
    device.setScissor(rect.x0, rect.y0, rect.x1 - rect.x0, rect.y1 - rect.y0);
    device.draw(program, { uniforms, tex0: src }, 6);
    device.endPass();
  }

  // Builds the distance field of a JFA glass shape into the field of `slot`. Must be called
  // outside a pass.
  _buildJfaField(slot, instances, shapes, uniformsForStep) {
    const { device, _jfa: jfa } = this;
    if (!jfa.fields[slot]) jfa.fields[slot] = device.createTarget(JFA_FIELD_SIZE, JFA_FIELD_SIZE, { format: FIELD_FORMAT });
    const field = jfa.fields[slot];

    const runPass = (program, dst, bindings) => {
      device.beginPass(dst, NO_SEED);
      device.draw(program, bindings, 6);
      device.endPass();
    };
    runPass('jfaInit', jfa.scratchA, { uniforms: uniformsForStep(0), instances, tex0: shapes });
    let src = jfa.scratchA, spare = jfa.scratchB;
    JFA_JUMP_STEPS.forEach((step, i) => {
      // The last jump lands in the field itself.
      const dst = i === JFA_JUMP_STEPS.length - 1 ? field : spare;
      runPass('jfaJump', dst, { uniforms: uniformsForStep(step), tex0: src });
      [src, spare] = [dst, src];
    });
  }

  // Renders the scene the Wasm host built (headerPtr: its WasmSceneHeader).
  // Returns false, having drawn nothing, while there is no GPU.
  renderWasmScene(mod, headerPtr) {
    const { device } = this;
    if (!device.ready) return false;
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
    const clearColor = [hf[h + H.CLEAR_R], hf[h + H.CLEAR_G], hf[h + H.CLEAR_B], hf[h + H.CLEAR_A]];

    // 1. Incremental dirty-row upload of FreeType 2 + HarfBuzz 12.2 R8 & RGBA8 glyph atlases
    const glyphRows = {
      ptr: hu[h + H.ATLAS_PTR], size: hu[h + H.ATLAS_SIZE],
      y0: hu[h + H.ATLAS_DIRTY_Y0], y1: hu[h + H.ATLAS_DIRTY_Y1],
      format: 'r8unorm',
    };
    const colorRows = {
      ptr: hu[h + H.COLOR_ATLAS_PTR], size: hu[h + H.COLOR_ATLAS_SIZE],
      y0: hu[h + H.COLOR_ATLAS_DIRTY_Y0], y1: hu[h + H.COLOR_ATLAS_DIRTY_Y1],
      format: 'rgba8unorm-srgb',
    };
    this._glyphAtlas = this._uploadAtlasRows(this._glyphAtlas, hb, glyphRows);
    // The colour atlas has no texture until something is in it: poly sprites are drawn from the
    // placeholder until then.
    if (colorRows.y1 > colorRows.y0) this._colorAtlas = this._uploadAtlasRows(this._colorAtlas, hb, colorRows);
    const newImages = this._syncImageTextures(hb, hu, hu[h + H.IMAGE_TEXTURES_PTR], hu[h + H.IMAGE_TEXTURES_COUNT]);
    if (glyphRows.y1 > glyphRows.y0 || colorRows.y1 > colorRows.y0 || newImages) mod._neovaldi_clear_atlas_dirty();

    device.beginFrame();
    this._frameCounter++;

    // An instance array of the scene, or one zeroed instance when it has none.
    const instancesOf = (ptr, count, Instance) => device.instances(
      (ptr && count > 0) ? hb.subarray(ptr, ptr + count * Instance.BYTES) : new Uint8Array(Instance.BYTES), Instance.BYTES);

    const clips = hu[h + H.CLIPS_COUNT] > 0
      ? instancesOf(hu[h + H.CLIPS_PTR], hu[h + H.CLIPS_COUNT], ClipRect)
      : device.instances(new Uint8Array(viewportClipRect(vpW, vpH).buffer), ClipRect.BYTES);
    const shadows = instancesOf(hu[h + H.SHADOWS_PTR], hu[h + H.SHADOWS_COUNT], ShadowInstance);
    const quads   = instancesOf(hu[h + H.QUADS_PTR], hu[h + H.QUADS_COUNT], QuadInstance);
    const sprites = instancesOf(hu[h + H.SPRITES_PTR], hu[h + H.SPRITES_COUNT], MonoSpriteInstance);
    const polys   = instancesOf(hu[h + H.POLYS_PTR], hu[h + H.POLYS_COUNT], PolySpriteInstance);
    const glasses = instancesOf(hu[h + H.GLASSES_PTR], hu[h + H.GLASSES_COUNT], GlassInstance);
    const jfas    = instancesOf(hu[h + H.JFAS_PTR], hu[h + H.JFAS_COUNT], JfaGlassInstance);
    const varBlurs = instancesOf(hu[h + H.VAR_BLURS_PTR], hu[h + H.VAR_BLURS_COUNT], VariableBlurInstance);
    const meshes  = instancesOf(hu[h + H.MESHES_PTR], hu[h + H.MESHES_COUNT], MeshGradientInstance);
    const gradients = instancesOf(hu[h + H.GRADIENTS_PTR], hu[h + H.GRADIENTS_COUNT], GradientInstance);

    const frameUniforms = new Float32Array(FrameUniforms.WORDS);
    put2(frameUniforms, FrameUniforms.VIEWPORT_PTS, vpW, vpH);
    put2(frameUniforms, FrameUniforms.INV_VIEWPORT_PTS, 1 / vpW, 1 / vpH);
    frameUniforms[FrameUniforms.SCALE_FACTOR] = scale;
    frameUniforms[FrameUniforms.TIME_SEC] = 0.0;
    put2(frameUniforms, FrameUniforms.POINTER_UV, ptrX, ptrY);
    const frame = device.uniforms(frameUniforms);

    const invScale = 1.0 / scale;

    const rectOf = (step) => ({ x0: hu[step + P.X0], y0: hu[step + P.Y0], x1: hu[step + P.X1], y1: hu[step + P.Y1] });
    // The pass that draws into a target stays open across consecutive draws into it, and is
    // closed by the steps that read a target or render elsewhere.
    let passTarget = -1;
    let passScissor = '';
    const endScenePass = () => {
      if (passTarget < 0) return;
      device.endPass();
      passTarget = -1;
    };
    const beginScenePass = (targetId, clear = null) => {
      endScenePass();
      device.beginPass(this._planTarget(targetId), clear);
      passTarget = targetId;
      passScissor = '';
    };
    // Has the pass a draw step draws in open: into its target, inside its rectangle when it has one.
    const ensureScenePass = (step) => {
      const targetId = hu[step + P.DST];
      if (passTarget !== targetId) beginScenePass(targetId);
      const r = rectOf(step);
      const whole = r.x1 <= r.x0 || r.y1 <= r.y0;
      const target = this._planTargets[targetId];
      const scissor = whole ? [0, 0, target.w, target.h] : [r.x0, r.y0, r.x1 - r.x0, r.y1 - r.y0];
      const key = scissor.join();
      if (key !== passScissor) {
        device.setScissor(scissor[0], scissor[1], scissor[2], scissor[3]);
        passScissor = key;
      }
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
      return device.uniforms(f32);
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
      return device.uniforms(uf);
    };

    // One batch of the scene, reading `backdrop` where its kind reads one.
    const batchesPtr = hu[h + H.BATCHES_PTR] >>> 2;
    const drawBatch = (step, backdrop) => {
      const bw = batchesPtr + hu[step + P.BATCH] * B.WORDS;
      const kind = hu[bw + B.KIND], offset = hu[bw + B.OFFSET], count = hu[bw + B.COUNT];
      const drawInstances = (program, bindings) => {
        ensureScenePass(step);
        device.draw(program, { uniforms: frame, clips, ...bindings }, 6, count, offset);
      };
      if (kind === BatchKind.Shadow) {
        drawInstances('shadow', { instances: shadows });
      } else if (kind === BatchKind.Quad) {
        drawInstances('quad', { instances: quads });
      } else if (kind === BatchKind.MeshGradient) {
        drawInstances('mesh', { instances: meshes });
      } else if (kind === BatchKind.Gradient) { // Only its masks read the atlas.
        drawInstances('gradient', { instances: gradients, tex0: this._glyphAtlas || this._placeholder });
      } else if (kind === BatchKind.MonoSprite) { // FreeType + HarfBuzz R8 atlas, with vibrancy
        if (!this._glyphAtlas) return; // No atlas has been uploaded yet.
        drawInstances('sprite', { instances: sprites, tex0: this._glyphAtlas, tex1: backdrop });
      } else if (kind === BatchKind.PolySprite) {
        const imageId = hu[bw + B.IMAGE_TEXTURE];
        const picture = imageId !== 0 ? this._imageTextures.get(imageId) : this._colorAtlas || this._placeholder;
        if (!picture) return;
        drawInstances('poly', { instances: polys, tex0: picture });
      } else if (kind === BatchKind.GlassBg || kind === BatchKind.GlassFg) {
        // Disjoint glasses drawn as instances, or one merged group drawn as a single shape.
        const merged = hu[step + P.MERGED] !== 0;
        const bindings = { uniforms: glassBatchUniforms(offset, merged ? count : 1), instances: glasses, clips, tex0: backdrop };
        ensureScenePass(step);
        device.draw(GLASS_VARIANT_PROGRAM[hu[step + P.VARIANT]], bindings, 24, merged ? 1 : count);
        if (hu[step + P.INTERIOR] !== 0) device.draw('glassInterior', bindings, 6, count);
      } else if (kind === BatchKind.VariableBlur) {
        drawInstances('varBlur', { instances: varBlurs, tex0: backdrop });
      }
    };

    const planPtr = hu[h + H.PLAN_PTR] >>> 2;
    const planCnt = hu[h + H.PLAN_COUNT];
    const done = { steps: planCnt, captures: 0, draws: 0, blurPasses: 0, jfaFields: 0, copies: 0, damageRects: 0, damagePx: 0, presented: 0, retained, frame: this._frameCounter };
    for (let si = 0; si < planCnt; si++) {
      const step = planPtr + si * P.WORDS;
      switch (hu[step + P.KIND]) {
        case FrameStepKind.ClearScene:
          beginScenePass(hu[step + P.DST], clearColor);
          break;
        case FrameStepKind.ClearGroups:
          this._ensureGroupsTarget();
          beginScenePass(hu[step + P.DST], NOTHING);
          break;
        case FrameStepKind.DrawGroup: {
          ensureScenePass(step);
          const params = new Float32Array(GroupParams.WORDS);
          params[GroupParams.OPACITY] = hf[step + P.OPACITY];
          device.draw('group', { uniforms: device.uniforms(params), tex0: this._planTarget(hu[step + P.SRC]) }, 6);
          done.draws++;
          break;
        }
        case FrameStepKind.RestoreBackground:
          endScenePass();
          device.copy(this._planPyramids[hu[step + P.PYRAMID]], 0, this._planTarget(hu[step + P.DST]), 0, rectOf(step));
          done.copies++;
          break;
        case FrameStepKind.DrawBatch:
          drawBatch(step, this._planPyramids[hu[step + P.PYRAMID]]);
          done.draws++;
          break;
        case FrameStepKind.BuildJfaField: {
          endScenePass();
          const instIdx = hu[step + P.BATCH];
          this._buildJfaField(hu[step + P.SLOT], jfas, this._glyphAtlas || this._placeholder,
            (jumpStep) => jfaUniforms(instIdx, jumpStep));
          done.jfaFields++;
          break;
        }
        case FrameStepKind.DrawJfaGlass:
          ensureScenePass(step);
          device.draw('jfaComp', {
            uniforms: jfaUniforms(hu[step + P.BATCH], 0), instances: jfas, clips,
            tex0: this._jfa.fields[hu[step + P.SLOT]], tex1: this._planPyramids[hu[step + P.PYRAMID]],
          }, 6);
          done.draws++;
          break;
        case FrameStepKind.CopyToPyramid:
          endScenePass();
          if (hu[step + P.LEVEL] === 0) done.captures++;
          device.copy(this._planTarget(hu[step + P.SRC]), 0,
            this._planPyramids[hu[step + P.PYRAMID]], hu[step + P.LEVEL], rectOf(step));
          break;
        case FrameStepKind.CopyTarget:
          endScenePass();
          device.copy(this._planTarget(hu[step + P.SRC]), 0, this._planTarget(hu[step + P.DST]), 0, rectOf(step));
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
          this._runBlurPass(hu[step + P.KIND] === FrameStepKind.BlurDown ? 'blurDown' : 'blurUp',
            this._planTarget(hu[step + P.SRC]), this._planTarget(hu[step + P.DST]),
            hf[step + P.BLUR_OFFSET], rectOf(step));
          done.blurPasses++;
          break;
        case FrameStepKind.Present:
          endScenePass();
          this._presented = done.presented = hu[step + P.SRC];
          device.present(this._planTarget(done.presented));
          break;
        default:
          throw new Error(`frame plan step ${si} has a kind this compositor does not know: ${hu[step + P.KIND]}`);
      }
    }
    endScenePass();
    this.lastPlan = done;

    device.submit();
    this._lostResources = 0;
    return true;
  }

  // Shows the last rendered frame again without rendering the scene. The canvas shows a frame
  // only until the browser next asks it for one; the page calls this after it has read the
  // canvas back or been shown again, when no new frame is due.
  presentLastFrame() {
    if (!this.device.ready || this._presented < 0) return;
    this.device.present(this._planTarget(this._presented));
    this.device.submit();
  }
}
