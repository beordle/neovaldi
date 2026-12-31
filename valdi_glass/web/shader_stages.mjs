// How the one shader source, shaders/valdi_glass.wgsl, is taken apart and what is drawn with it.
// Read by the WebGPU device (rhi_webgpu.mjs), which compiles the WGSL as it is, and by the tools
// that translate it: compile_shaders.mjs (SPIR-V, Metal) and gen_webgl_shaders.mjs (GLSL).
import { EFFECTS } from './effects.generated.mjs';

// The fragment variants of the glass stage. Each is the stage's code with some of its `OPT_*`
// constants turned off, so a batch that cannot use a feature does not pay for it. This is the
// one table of them. Which variant a batch is drawn with is the frame plan's decision
// (GlassVariant, named as these are without the `glass` prefix; FramePlanner in
// src/frame_plan.cpp).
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

// The binding contract of the shader, @group(0).
export const Binding = { Uniforms: 0, Instances: 1, Clips: 2, Texture0: 3, Texture1: 4, Sampler: 5 };

const { Uniforms, Instances, Clips, Texture0, Texture1, Sampler } = Binding;
const LAYER = 'rgba16float', FIELD = 'rgba32float', CANVAS = 'canvas';
const program = (vertex, fragment, target, blend, bindings) => ({ vertex, fragment, target, blend, bindings });
const instanced = (stage, bindings) =>
  program([stage, `${stage}_vs`], [stage, `${stage}_fs`], LAYER, true, bindings);
const fullscreen = (module, entryPoint, target, bindings) =>
  program(['fullscreen', 'fullscreen_vs'], [module, entryPoint], target, false, bindings);
const glass = (variant, vertex) =>
  program(['glass', vertex], [`glass/${variant}`, GLASS_FRAGMENT_VARIANTS[variant].entryPoint], LAYER, true,
    [Uniforms, Instances, Clips, Texture0, Sampler]);

// The module, and the program, of an effect package.
export const effectProgram = (name) => `effect/${name}`;
export function effectProgramOf({ name, images }) {
  const module = effectProgram(name);
  const read = images === 0 ? [] : [Texture0, Texture1].slice(0, images).concat(Sampler);
  return program([module, 'effect_vs'], [module, 'effect_fs'], LAYER, true, [Uniforms, Instances, Clips, ...read]);
}

// Everything a compositor draws with: the [module, entry point] of each stage, the format drawn
// into, whether it is blended over what is there (premultiplied), and the bindings it reads.
export const PROGRAMS = {
  mesh:          instanced('mesh', [Uniforms, Instances, Clips]),
  gradient:      instanced('gradient', [Uniforms, Instances, Clips, Texture0, Sampler]),
  quad:          instanced('quad', [Uniforms, Instances, Clips]),
  shadow:        instanced('shadow', [Uniforms, Instances, Clips]),
  sprite:        instanced('sprite', [Uniforms, Instances, Clips, Texture0, Texture1, Sampler]),
  poly:          instanced('poly', [Uniforms, Instances, Clips, Texture0, Sampler]),
  polyPremultiplied: program(['poly', 'poly_vs'], ['poly', 'poly_premultiplied_fs'], LAYER, true, [Uniforms, Instances, Clips, Texture0, Sampler]),
  varBlur:       instanced('var_blur', [Uniforms, Instances, Clips, Texture0, Sampler]),
  blurDown:      fullscreen('blur', 'blur_down_fs', LAYER, [Uniforms, Texture0, Sampler]),
  blurUp:        fullscreen('blur', 'blur_up_fs', LAYER, [Uniforms, Texture0, Sampler]),
  glassBg:       glass('glassBg', 'glass_vs'),
  glassBgSingle: glass('glassBgSingle', 'glass_vs'),
  glassBgRim:    glass('glassBgRim', 'glass_vs'),
  glassFg:       glass('glassFg', 'glass_fg_vs'),
  glassFgSingle: glass('glassFgSingle', 'glass_fg_vs'),
  glassInterior: program(['glass', 'glass_interior_vs'], ['glass', 'glass_interior_fs'], LAYER, false,
    [Uniforms, Instances, Clips, Texture0, Sampler]),
  jfaInit:       fullscreen('jfa', 'jfa_init_fs', FIELD, [Uniforms, Instances, Texture0, Sampler]),
  jfaJump:       fullscreen('jfa', 'jfa_jump_fs', FIELD, [Uniforms, Texture0]),
  jfaComp:       program(['jfa', 'jfa_comp_vs'], ['jfa', 'jfa_comp_fs'], LAYER, true,
    [Uniforms, Instances, Clips, Texture0, Texture1, Sampler]),
  group:         program(['fullscreen', 'fullscreen_vs'], ['group', 'group_fs'], LAYER, true, [Uniforms, Texture0, Sampler]),
  groupBlend:    fullscreen('group', 'group_blend_fs', LAYER, [Uniforms, Texture0, Texture1, Sampler]),
  present:       fullscreen('present', 'present_sdr_fs', CANVAS, [Texture0, Sampler]),
  presentDisplayP3:   fullscreen('present', 'present_display_p3_fs', CANVAS, [Texture0, Sampler]),
  presentDisplaySrgb: fullscreen('present', 'present_display_srgb_fs', CANVAS, [Texture0, Sampler]),
  ...Object.fromEntries(EFFECTS.map((effect) => [effectProgram(effect.name), effectProgramOf(effect)])),
};

// The code of every module PROGRAMS names, by name: each `@stage` of the source behind the
// `@common` part, `glass/<variant>` for the variants of the glass stage, and `effect/<name>` for
// each effect package, whose code goes behind the effect stage.
export function shaderModules(source, effects = EFFECTS) {
  const common = source.match(/\/\/ @common-begin([\s\S]*?)\/\/ @common-end/);
  if (!common) throw new Error('Invalid shaders/valdi_glass.wgsl: missing // @common-begin ... // @common-end');
  const modules = {};
  for (const [, name, code] of source.matchAll(/\/\/ @stage\s+(\w+)\s*\n([\s\S]*?)(?=\/\/ @stage\s+\w+|$)/g)) {
    modules[name] = `${common[1]}\n${code}`;
  }
  for (const [variant, { options }] of Object.entries(GLASS_FRAGMENT_VARIANTS)) {
    modules[`glass/${variant}`] = specializeWgsl(modules.glass, options);
  }
  for (const { name, code } of effects) modules[effectProgram(name)] = `${modules.effect}\n${code}`;
  delete modules.effect; // The shell alone is not a module.
  return modules;
}
