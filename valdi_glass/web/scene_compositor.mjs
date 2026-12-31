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
//   present(target, colorModel)   draws the whole of a target into the canvas. A scene of
//                            ColorModel.Display is in Display P3: the canvas is given that colour
//                            space where the browser has it, and sRGB otherwise
//   submit()                 has the GPU do what was asked since the last one
//
// `program` is a name of PROGRAMS (shader_stages.mjs), and a draw gives exactly the bindings
// listed there. Row 0 of every target and texture is its top.

// Where everything lies in Wasm memory and in the uniform blocks: word offsets, strides, batch
// kinds, layers and flag bits. Generated from abi/scene_abi.json; nothing here indexes that
// memory with a number of its own (tools/gen_scene_abi.mjs --check refuses it).
import {
  BatchDesc, BatchKind, BlurParams, ClipRect, EffectInstance, FramePyramid, FrameResourceLoss, FrameStepKind,
  ColorModel, FrameTarget, FrameUniforms, GlassBatchUniforms, GlassInstance, GlassVariant, JFA_FIELD_SLOTS,
  BlendMode, ImageTexture, GradientInstance, GroupLook, GroupParams, JfaGlassInstance, JfaUniforms, MeshGradientInstance, MonoSpriteInstance, PlanStep,
  PolySpriteInstance, QuadInstance, SceneHeader, ShadowInstance, VariableBlurInstance,
} from './scene_abi.mjs';
import { EFFECTS } from './effects.generated.mjs';
import { effectProgram, GLASS_FRAGMENT_VARIANTS } from './shader_stages.mjs';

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

// The program of each effect package, by the id its instances state.
const EFFECT_PROGRAM = new Map(EFFECTS.map(({ id, name }) => [id, effectProgram(name)]));
const reportedEffects = new Set();

const OPAQUE_BLACK = [0, 0, 0, 1];
const NOTHING = [0, 0, 0, 0];
// No seed: what a texel of a distance field holds before anything is written to it.
const NO_SEED = [-1, -1, -1, -1];

const LAYER_FORMAT = 'rgba16float';
const FIELD_FORMAT = 'rgba32float';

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
    // DrawBatch::texture_id -> texture: pictures that something else on the page draws
    // (setExternalTexture). It owns them, and draws them again when the device was replaced.
    this._externalTextures = new Map();
    // For a shader that has a mask to read and nothing to read it from yet: covers nothing.
    this._blank = this.device.createTexture(1, 1, 'r8unorm');
    this.device.writeTexture(this._blank, 0, 1, new Uint8Array(1), 0);

    const field = () => this.device.createTarget(JFA_FIELD_SIZE, JFA_FIELD_SIZE, { format: FIELD_FORMAT });
    // `fields` holds the finished distance fields by the slot the frame plan gives them, each
    // created when a plan first builds it.
    this._jfa = { scratchA: field(), scratchB: field(), fields: new Array(JFA_FIELD_SLOTS).fill(null) };
    this._frameCounter = 0;
  }

  // What an ExternalTextureView with this id shows, a texture of this compositor's device with its opacity in its colors; null
  // for nothing. The engine is told of a new picture with neovaldi_external_picture_changed.
  setExternalTexture(id, texture) {
    if (texture) this._externalTextures.set(id, texture);
    else this._externalTextures.delete(id);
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
    const sw = Math.max(1, w >> 4), sh = Math.max(1, h >> 4);
    const layer = (lw, lh) => this.device.createTarget(lw, lh, { format: LAYER_FORMAT });
    // Written by copies only.
    const pyramid = () => this.device.createTarget(Math.max(16, w), Math.max(16, h), { format: LAYER_FORMAT, levels: 5, drawable: false });
    this.targets = {
      scene:       layer(w, h),
      half:        layer(hw, hh),
      qtr:         layer(qw, qh),
      eighth:      layer(ew, eh),
      sixteenth:   layer(sw, sh),
      blur4:       layer(sw, sh),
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
    this._planTargets[FrameTarget.Sixteenth] = t.sixteenth;
    this._planTargets[FrameTarget.Blur4] = t.blur4;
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

  // A Groups target or GroupUnder, made when a plan first names it. They hold nothing between frames.
  _ensureGroupsTarget(id) {
    const name = `groups${id}`;
    if (this.targets[name]) return;
    this._planTargets[id] = this.targets[name] = this.device.createTarget(this.rtW, this.rtH, { format: LAYER_FORMAT });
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

  // Blurs `src` into `rects` of `dst` (in texels of `dst`). The texels of `dst` outside them
  // are left cleared.
  _runBlurPass(program, src, dst, offset, rects) {
    const bu = this._blurUniformScratch;
    put2(bu, BlurParams.TEXEL_SIZE, 1 / src.w, 1 / src.h);
    bu[BlurParams.OFFSET] = offset;
    const { device } = this;
    const uniforms = device.uniforms(bu);
    device.beginPass(dst, OPAQUE_BLACK);
    for (const rect of rects) {
      device.setScissor(rect.x0, rect.y0, rect.x1 - rect.x0, rect.y1 - rect.y0);
      device.draw(program, { uniforms, tex0: src }, 6);
    }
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
    const retained = this.retainedLayers;
    if (retained !== this._retainedLayersTold) {
      mod._neovaldi_set_retained_layers(retained ? 1 : 0);
      this._retainedLayersTold = retained;
    }
    if (retained) this._ensureLayerTargets();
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
    const colorModel = hu[h + H.COLOR_MODEL];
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
    // The colour atlas has no texture until something is in it.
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

    const effectsPtr = hu[h + H.EFFECTS_PTR];
    const effects = instancesOf(effectsPtr, hu[h + H.EFFECTS_COUNT], EffectInstance);

    const frameUniforms = new Float32Array(FrameUniforms.WORDS);
    put2(frameUniforms, FrameUniforms.VIEWPORT_PTS, vpW, vpH);
    put2(frameUniforms, FrameUniforms.INV_VIEWPORT_PTS, 1 / vpW, 1 / vpH);
    frameUniforms[FrameUniforms.SCALE_FACTOR] = scale;
    new Uint32Array(frameUniforms.buffer)[FrameUniforms.COLOR_MODEL] = colorModel;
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
      u32[GlassBatchUniforms.COLOR_MODEL] = colorModel;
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
      uu[JfaUniforms.COLOR_MODEL] = colorModel;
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
        drawInstances('gradient', { instances: gradients, tex0: this._glyphAtlas || this._blank });
      } else if (kind === BatchKind.Effect) {
        const id = hu[(effectsPtr >>> 2) + offset * EffectInstance.WORDS + EffectInstance.EFFECT];
        if (EFFECT_PROGRAM.has(id)) {
          const image = (textureId) => (textureId !== 0 ? this._imageTextures.get(textureId) : this._colorAtlas) || this._blank;
          drawInstances(EFFECT_PROGRAM.get(id),
            { instances: effects, tex0: image(hu[bw + B.IMAGE_TEXTURE]), tex1: image(hu[bw + B.IMAGE2_TEXTURE]) });
        } else if (!reportedEffects.has(id)) {
          reportedEffects.add(id);
          console.error(`The scene has an effect ${id} that is not in this build (effects.generated.mjs)`);
        }
      } else if (kind === BatchKind.MonoSprite) { // FreeType + HarfBuzz R8 atlas, with vibrancy
        if (!this._glyphAtlas) return; // No atlas has been uploaded yet.
        drawInstances('sprite', { instances: sprites, tex0: this._glyphAtlas, tex1: backdrop });
      } else if (kind === BatchKind.PolySprite) {
        const imageId = hu[bw + B.IMAGE_TEXTURE], externalId = hu[bw + B.EXTERNAL_TEXTURE];
        const picture = externalId !== 0 ? this._externalTextures.get(externalId)
          : (imageId !== 0 ? this._imageTextures.get(imageId) : this._colorAtlas);
        if (!picture) return;
        drawInstances(externalId !== 0 ? 'polyPremultiplied' : 'poly', { instances: polys, tex0: picture });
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
    // Whether the step at `next`, after the one at `step`, is of another part of the same picture: such
    // blurs in a row are one pass, such copies one capture (goes_on_with_* in frame_plan.hpp).
    const goesOn = (step, next) => [P.KIND, P.SRC, P.DST, P.PYRAMID, P.LEVEL, P.BLUR_OFFSET].every(word => hu[step + word] === hu[next + word]);
    const done = { steps: planCnt, captures: 0, draws: 0, blurPasses: 0, jfaFields: 0, copies: 0, damageRects: 0, damagePx: 0, presented: 0, retained, frame: this._frameCounter };
    for (let si = 0; si < planCnt; si++) {
      const step = planPtr + si * P.WORDS;
      switch (hu[step + P.KIND]) {
        case FrameStepKind.ClearScene:
          beginScenePass(hu[step + P.DST], clearColor);
          break;
        case FrameStepKind.ClearGroups:
          this._ensureGroupsTarget(hu[step + P.DST]);
          beginScenePass(hu[step + P.DST], NOTHING);
          break;
        case FrameStepKind.DrawGroup: {
          ensureScenePass(step);
          const look = (hu[h + H.GROUP_LOOKS_PTR] >> 2) + hu[step + P.SLOT] * GroupLook.WORDS;
          const params = new Float32Array(GroupParams.WORDS), words = new Uint32Array(params.buffer);
          params[GroupParams.OPACITY] = hf[look + GroupLook.OPACITY];
          params[GroupParams.BLUR] = hf[step + P.BLUR_OFFSET];
          words[GroupParams.BLEND] = hu[look + GroupLook.BLEND];
          words[GroupParams.COLOR_MODEL] = colorModel;
          words[GroupParams.RECOLORS] = hu[look + GroupLook.RECOLORS];
          params.set(hf.subarray(look + GroupLook.RECOLOR, look + GroupLook.RECOLOR + 20), GroupParams.RECOLOR);
          const read = { uniforms: device.uniforms(params), tex0: this._planTarget(hu[step + P.SRC]) };
          if (hu[look + GroupLook.BLEND] === BlendMode.Normal) device.draw('group', read, 6);
          else device.draw('groupBlend', { ...read, tex1: this._planTarget(FrameTarget.GroupUnder) }, 6);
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
          this._buildJfaField(hu[step + P.SLOT], jfas, this._glyphAtlas || this._blank,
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
          if (hu[step + P.LEVEL] === 0 && !(si > 0 && goesOn(step - P.WORDS, step))) done.captures++;
          device.copy(this._planTarget(hu[step + P.SRC]), 0,
            this._planPyramids[hu[step + P.PYRAMID]], hu[step + P.LEVEL], rectOf(step));
          break;
        case FrameStepKind.CopyTarget:
          endScenePass();
          if (hu[step + P.DST] === FrameTarget.GroupUnder) this._ensureGroupsTarget(FrameTarget.GroupUnder);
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
        case FrameStepKind.BlurUp: {
          endScenePass();
          const rects = [rectOf(step)];
          while (si + 1 < planCnt && goesOn(step, planPtr + (si + 1) * P.WORDS)) rects.push(rectOf(planPtr + ++si * P.WORDS));
          this._runBlurPass(hu[step + P.KIND] === FrameStepKind.BlurDown ? 'blurDown' : 'blurUp',
            this._planTarget(hu[step + P.SRC]), this._planTarget(hu[step + P.DST]),
            hf[step + P.BLUR_OFFSET], rects);
          done.blurPasses++;
          break;
        }
        case FrameStepKind.Present:
          endScenePass();
          this._presented = done.presented = hu[step + P.SRC];
          this._presentedColorModel = colorModel;
          device.present(this._planTarget(done.presented), this._presentedColorModel);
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
    this.device.present(this._planTarget(this._presented), this._presentedColorModel);
    this.device.submit();
  }
}
