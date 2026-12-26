#!/usr/bin/env node
// Checks the effect packages of effects/ and writes what is made from them:
//
//   web/effects.generated.mjs                  the code of each, behind the effect stage's shell
//   glass_kit/src/GlassEffects.generated.tsx   a typed component for each
//
//   node tools/gen_effects.mjs [--naga <path>]   check, translate for every platform, write
//   node tools/gen_effects.mjs --check           fail unless the files are those of the packages as
//                                                they are now (needs no naga)
//
// A package is a directory with an effect.json and an effect.wgsl (docs/effects.md). After this,
// tools/gen_webgl_shaders.mjs makes the GLSL.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const PACKAGES = path.join(root, 'effects');
const TABLE = 'web/effects.generated.mjs';
const COMPONENTS = 'glass_kit/src/GlassEffects.generated.tsx';
const PARAM_VECTORS = 8; // EffectInstance::params

const problems = [];

// The id a scene states for an effect: FNV-1a of its name, so that neither the engine nor an app
// has to hand out numbers.
function idOf(name) {
  let hash = 0x811c9dc5;
  for (const byte of Buffer.from(name)) hash = Math.imul(hash ^ byte, 0x01000193) >>> 0;
  return hash;
}

const withoutComments = (code) => code.replace(/\/\*[\s\S]*?\*\//g, ' ').replace(/\/\/.*/g, '');

// The text between the brace at `open` and the one that closes it.
function block(code, open) {
  let depth = 0;
  for (let i = open; i < code.length; i++) {
    if (code[i] === '{') depth++;
    if (code[i] === '}' && --depth === 0) return code.slice(open + 1, i);
  }
  return code.slice(open + 1);
}

// A loop that does not end hangs the GPU, and with it the whole screen. So a loop counts, in a
// variable of its own, from a number to a number.
function checkLoops(code, report) {
  if (/\b(while|loop)\b/.test(code)) report('uses `while` or `loop`; use a `for` that counts to a number');
  for (const loop of code.matchAll(/\bfor\s*\(/g)) {
    const head = code.slice(loop.index).match(
      /^for\s*\(\s*var\s+(\w+)(?:\s*:\s*\w+)?\s*=\s*\d+[ui]?\s*;\s*\1\s*<=?\s*(\d+)[ui]?\s*;\s*\1\s*(?:\+\+|\+=\s*[1-9]\d*[ui]?)\s*\)\s*\{/);
    if (!head) {
      report(`has a loop that does not count up from a number to a number: ${code.slice(loop.index).split('\n')[0].trim()}`);
      continue;
    }
    if (Number(head[2]) > 256) report(`has a loop of ${head[2]} turns; 256 is the most`);
    const body = block(code, loop.index + head[0].length - 1);
    if (new RegExp(`\\b${head[1]}\\s*(?:[-+*/%&|^]|<<|>>)?=(?!=)|\\b${head[1]}\\s*(?:\\+\\+|--)|&\\s*${head[1]}\\b`).test(body)) {
      report(`changes the counter \`${head[1]}\` inside its loop`);
    }
  }
}

const finite = (v) => typeof v === 'number' && Number.isFinite(v);

function readPackage(dir) {
  const report = (text) => problems.push(`effects/${dir}: ${text}`);
  const file = (name) => path.join(PACKAGES, dir, name);
  for (const name of ['effect.json', 'effect.wgsl']) {
    if (!fs.existsSync(file(name))) {
      report(`has no ${name}`);
      return null;
    }
  }
  let about;
  try {
    about = JSON.parse(fs.readFileSync(file('effect.json'), 'utf8'));
  } catch (error) {
    report(`effect.json cannot be read: ${error.message}`);
    return null;
  }
  const known = new Set(['name', 'summary', 'inputs', 'params', 'animated', 'reducedMotion']);
  for (const key of Object.keys(about)) if (!known.has(key)) report(`effect.json has an unknown member "${key}"`);
  if (about.name !== dir || !/^[a-z][a-z0-9]*(_[a-z0-9]+)*$/.test(dir)) report('"name" is the name of the directory, in snake_case');
  if (typeof about.summary !== 'string' || !about.summary || /\n|\*\//.test(about.summary)) report('"summary" says in one line what it looks like');
  if (!Array.isArray(about.inputs) || about.inputs.length > 0) report('"inputs" must be []: images, touch and tilt are not there yet');
  if (typeof about.animated !== 'boolean') report('"animated" says whether it moves by itself');
  if (about.animated && !finite(about.reducedMotion?.time)) report('"reducedMotion.time" is the second it stands at when the person asked for less motion');

  // Colours take a vector each, numbers what is left behind them.
  const params = [];
  let next = 0;
  const entries = Object.entries(about.params ?? {});
  for (const [name, param] of [...entries.filter(([, p]) => p.type === 'color'), ...entries.filter(([, p]) => p.type !== 'color')]) {
    if (!/^[a-z][A-Za-z0-9]*$/.test(name)) report(`parameter "${name}" is not in camelCase`);
    if (typeof param.label !== 'string' || !param.label) report(`parameter "${name}" has no label`);
    if (param.type === 'color') {
      if (!/^#[0-9A-Fa-f]{6}$/.test(param.default)) report(`the default of "${name}" is not a colour like #7C5CFF`);
      params.push({ name, ...param, slot: next });
      next += 4;
    } else if (param.type === 'float') {
      const { min, max, default: value } = param;
      if (![min, max, value].every(finite) || min >= max || value < min || value > max) report(`parameter "${name}" needs numbers min <= default <= max`);
      params.push({ name, ...param, slot: next });
      next += 1;
    } else {
      report(`parameter "${name}" is neither a "float" nor a "color"`);
    }
  }
  if (next > PARAM_VECTORS * 4) report(`its parameters take ${next} numbers; ${PARAM_VECTORS * 4} is the most, and a colour takes 4`);

  const source = fs.readFileSync(file('effect.wgsl'), 'utf8').trimEnd();
  const bare = withoutComments(source);
  if (!/\bfn\s+effect\s*\(\s*in\s*:\s*EffectInput\s*,\s*p\s*:\s*Params\s*,?\s*\)\s*->\s*vec4(?:<f32>|f)\s*\{/.test(bare)) {
    report('effect.wgsl has no `fn effect(in: EffectInput, p: Params) -> vec4<f32>`');
  }
  if (/@\s*(group|binding|vertex|fragment|compute)\b/.test(bare)) report('effect.wgsl declares a binding or an entry point; those are the engine\'s');
  if (/\/\/\s*@(stage|common)/.test(source)) report('effect.wgsl has a line that begins like the engine\'s stages (// @stage)');
  checkLoops(bare, report);
  return { name: dir, id: idOf(dir), about, params, source };
}

// `struct Params` and what fills it from the numbers of an instance.
function paramsCode({ params }) {
  const members = params.map(({ name, type }) => `    ${name}: ${type === 'color' ? 'vec4<f32>' : 'f32'},`);
  const values = params.map(({ type, slot }) => (type === 'color' ? `v[${slot / 4}]` : `v[${slot >> 2}].${'xyzw'[slot % 4]}`));
  return [
    'struct Params {', ...(members.length ? members : ['    _none: f32,']), '};',
    `fn effect_params(v: array<vec4<f32>, ${PARAM_VECTORS}>) -> Params { return Params(${values.length ? values.join(', ') : '0.0'}); }`,
  ].join('\n');
}

function componentCode({ name, id, about, params }) {
  const title = name.replace(/(^|_)(\w)/g, (_, __, c) => c.toUpperCase());
  const constant = name.toUpperCase();
  const base = about.animated ? 'GlassAnimatedEffectViewModel' : 'GlassEffectViewModel';
  const props = params.map((p) => `  /** ${p.label}${p.type === 'float' ? `, ${p.min} to ${p.max}` : ''}; ${p.default} unless given. */\n  ${p.name}?: ${p.type === 'color' ? 'string' : 'number'};`);
  const taken = params.map((p) => `${p.name} = ${p.type === 'color' ? `'${p.default}'` : p.default}`);
  const slots = params.map((p) => `      ${p.type === 'color' ? `effectColor${p.slot / 4}` : `effectParam${p.slot}`}={${p.name}}`);
  return `const ${constant}: GlassEffectPackage = { id: ${id}, animated: ${about.animated}, reducedMotionTime: ${about.reducedMotion?.time ?? 0} };

export interface ${title}Params {
${props.join('\n')}
}

export interface ${title}ViewModel extends ${base}, ${title}Params {}

/** That no parameter has the name of something every effect takes. */
export type ${title}OwnNames = Distinct<Extract<keyof ${title}Params, keyof ${base}>>;

/** ${about.summary}. */
export class ${title} extends Component<${title}ViewModel> {
  onRender(): void {
    const { children, ${[...taken, '...surface'].join(', ')} } = this.viewModel;
    <GlassEffectSurface
      {...surface}
      effect={${constant}}
${slots.join('\n')}
    >
      <slot />
    </GlassEffectSurface>;
  }
}
`;
}

const packages = fs.readdirSync(PACKAGES, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name).sort()
  .map(readPackage).filter(Boolean);
const byId = new Map();
for (const { name, id } of packages) {
  if (byId.has(id)) problems.push(`effects/${name} and effects/${byId.get(id)} have the same id; rename one`);
  byId.set(id, name);
}

function finish() {
  if (problems.length === 0) return;
  console.error(problems.join('\n'));
  process.exit(1);
}
finish();

const table = packages.map((p) => ({ id: p.id, name: p.name, code: `${paramsCode(p)}\n${p.source}\n` }));
const bases = [...new Set(packages.map(({ about }) => (about.animated ? 'GlassAnimatedEffectViewModel' : 'GlassEffectViewModel')))];
const outputs = {
  [TABLE]: `// Generated by tools/gen_effects.mjs from effects/. Do not edit.
// The effect packages: the id a scene states for one, its name, and what goes behind the effect
// stage of shaders/valdi_glass.wgsl to draw it.
export const EFFECTS = [
${table.map((entry) => `  ${JSON.stringify(entry)},`).join('\n')}
];
`,
  [COMPONENTS]: `// Generated by valdi_glass/tools/gen_effects.mjs from valdi_glass/effects. Do not edit.
import { Component } from 'valdi_core/src/Component';
import { ${[...bases, 'Distinct', 'GlassEffectPackage', 'GlassEffectSurface'].sort().join(', ')} } from './GlassEffect';

${packages.map(componentCode).join('\n')}`,
};

if (process.argv.includes('--check')) {
  for (const [file, text] of Object.entries(outputs)) {
    const at = path.join(root, file);
    if (!fs.existsSync(at) || fs.readFileSync(at, 'utf8') !== text) {
      problems.push(`${file} is not of the effect packages as they are now. Run: node valdi_glass/tools/gen_effects.mjs`);
    }
  }
  finish();
  console.log(`${packages.length} effect package(s); generated files current`);
  process.exit(0);
}

// shader_stages.mjs reads the table; what it holds does not matter here.
if (!fs.existsSync(path.join(root, TABLE))) fs.writeFileSync(path.join(root, TABLE), 'export const EFFECTS = [];\n');

// Each is translated for Vulkan and Metal here, so that a package is not found wanting on a phone
// long after it was written; for WebGL by gen_webgl_shaders.mjs.
const { effectProgram, shaderModules } = await import('../web/shader_stages.mjs');
const nagaArg = process.argv.indexOf('--naga');
const naga = nagaArg > 0 ? process.argv[nagaArg + 1] : 'naga';
const modules = shaderModules(fs.readFileSync(path.join(root, 'shaders/valdi_glass.wgsl'), 'utf8'), table);
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'effects-'));
for (const { name, source } of packages) {
  const input = path.join(tmp, `${name}.wgsl`);
  fs.writeFileSync(input, modules[effectProgram(name)]);
  try {
    execFileSync(naga, [input, path.join(tmp, `${name}.spv`)], { stdio: ['ignore', 'ignore', 'pipe'] });
    execFileSync(naga, ['--metal-version', '2.4', input, path.join(tmp, `${name}.metal`)], { stdio: ['ignore', 'ignore', 'pipe'] });
  } catch (error) {
    if (error.code === 'ENOENT') throw new Error(`no naga at "${naga}": cargo install naga-cli`);
    // The author's own file is the end of the module; say where in it.
    const [before] = modules[effectProgram(name)].split(source);
    const above = before.split('\n').length - 1;
    const text = String(error.stderr).replaceAll(/\S+\.wgsl:(\d+):(\d+)/g, (at, line, column) =>
      (Number(line) > above ? `effects/${name}/effect.wgsl:${line - above}:${column}` : at));
    problems.push(`effects/${name} cannot be translated:\n${text}`);
  }
}
fs.rmSync(tmp, { recursive: true });
finish();
for (const [file, text] of Object.entries(outputs)) fs.writeFileSync(path.join(root, file), text);
console.log(`${packages.length} effect package(s): ${packages.map((p) => p.name).join(', ')}`);
