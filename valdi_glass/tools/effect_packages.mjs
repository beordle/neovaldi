// The effect packages of a directory, read and checked (docs/effects.md): what gen_effects.mjs makes
// the build's files from, and what the effect lab (effect_lab.mjs) shows.
import fs from 'node:fs';
import path from 'node:path';

const PARAM_VECTORS = 8; // EffectInstance::params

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

// What an effect can be given besides its parameters, by the names in "inputs".
const IMAGES = ['image', 'image2'];
const SENSES = { touch: 1, tilt: 2 }; // kEffectSenses... of scene.hpp

const shouted = (name) => name.replace(/([A-Z])/g, '_$1').toUpperCase();

function readPackage(root, dir, problems) {
  const report = (text) => problems.push(`effects/${dir}: ${text}`);
  const file = (name) => path.join(root, dir, name);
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
  const known = new Set(['name', 'summary', 'inputs', 'params', 'animated', 'reducedMotion', 'preview']);
  for (const key of Object.keys(about)) if (!known.has(key)) report(`effect.json has an unknown member "${key}"`);
  if (about.name !== dir || !/^[a-z][a-z0-9]*(_[a-z0-9]+)*$/.test(dir)) report('"name" is the name of the directory, in snake_case');
  if (typeof about.summary !== 'string' || !about.summary || /\n|\*\//.test(about.summary)) report('"summary" says in one line what it looks like');
  const inputs = Array.isArray(about.inputs) ? about.inputs : [];
  const images = IMAGES.filter((name) => inputs.includes(name));
  const sensed = Object.keys(SENSES).filter((name) => inputs.includes(name));
  if (JSON.stringify(about.inputs) !== JSON.stringify([...IMAGES.slice(0, images.length), ...sensed])) {
    report('"inputs" lists what it goes by, of "image", "image2", "touch" and "tilt" and in that order; "image2" only after "image"');
  }
  if (typeof about.animated !== 'boolean') report('"animated" says whether it moves by itself');
  if (about.animated && !finite(about.reducedMotion?.time)) report('"reducedMotion.time" is the second it stands at when the person asked for less motion');

  // How the lab shows it: the size in points, and which of its pictures.
  const preview = about.preview ?? {};
  if (preview.size !== undefined && !(Array.isArray(preview.size) && preview.size.length === 2 && preview.size.every((v) => finite(v) && v >= 40 && v <= 600))) {
    report('"preview.size" is a width and a height in points, 40 to 600');
  }

  // Colours take a vector each, numbers what is left behind them.
  const params = [];
  let next = 0;
  const entries = Object.entries(about.params ?? {});
  for (const [name, param] of [...entries.filter(([, p]) => p.type === 'color'), ...entries.filter(([, p]) => p.type !== 'color')]) {
    if (!/^[a-z][A-Za-z0-9]*$/.test(name)) report(`parameter "${name}" is not in camelCase`);
    if (typeof param.label !== 'string' || !param.label) report(`parameter "${name}" has no label`);
    if (IMAGES.includes(name)) report(`parameter "${name}" has the name of an input`);
    if (param.type === 'color') {
      if (!/^#[0-9A-Fa-f]{6}$/.test(param.default)) report(`the default of "${name}" is not a colour like #7C5CFF`);
      params.push({ name, ...param, slot: next });
      next += 4;
    } else if (param.type === 'float') {
      const { min, max, default: value } = param;
      if (![min, max, value].every(finite) || min >= max || value < min || value > max) report(`parameter "${name}" needs numbers min <= default <= max`);
      params.push({ name, ...param, slot: next });
      next += 1;
    } else if (param.type === 'choice') {
      const options = Object.entries(param.options ?? {});
      if (options.length < 2 || !options.every(([key, label]) => /^[a-z][a-zA-Z0-9]*$/.test(key) && typeof label === 'string' && label)) {
        report(`parameter "${name}" needs "options", two or more, each a name in camelCase with its label`);
      }
      if (!(param.default in (param.options ?? {}))) report(`the default of "${name}" is not one of its options`);
      params.push({ name, ...param, slot: next });
      next += 1;
    } else {
      report(`parameter "${name}" is neither a "float", a "color" nor a "choice"`);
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
  for (const name of IMAGES) {
    if (!images.includes(name) && new RegExp(`\\b${name}\\s*\\(`).test(bare)) report(`effect.wgsl reads ${name}(), which "inputs" does not name`);
  }
  for (const name of Object.keys(SENSES)) {
    if (!sensed.includes(name) && new RegExp(`\\bin\\s*\\.\\s*${name}\\b`).test(bare)) report(`effect.wgsl reads in.${name}, which "inputs" does not name`);
  }
  if (/\beffect_(?:params|vs|fs|image_places|has_image|picture\w*)\b/.test(bare)) report('effect.wgsl uses a name of the engine\'s own (effect_...)');
  checkLoops(bare, report);
  const senses = sensed.reduce((bits, name) => bits | SENSES[name], 0);
  return { name: dir, id: idOf(dir), about, params, images, senses, source };
}

// `struct Params` and what fills it from the numbers of an instance; for a choice, the number of
// the option, and a constant with that number for each: `finish` of "gold" is FINISH_GOLD.
const TYPES = { color: 'vec4<f32>', float: 'f32', choice: 'u32' };
function paramsCode({ params }) {
  const members = params.map(({ name, type }) => `    ${name}: ${TYPES[type]},`);
  const values = params.map(({ type, slot }) => {
    if (type === 'color') return `v[${slot / 4}]`;
    const number = `v[${slot >> 2}].${'xyzw'[slot % 4]}`;
    return type === 'choice' ? `u32(${number} + 0.5)` : number;
  });
  const options = params.filter(({ type }) => type === 'choice').flatMap(({ name, options }) =>
    Object.keys(options).map((option, i) => `const ${shouted(name)}_${shouted(option)}: u32 = ${i}u;`));
  return [
    ...options, 'struct Params {', ...(members.length ? members : ['    _none: f32,']), '};',
    `fn effect_params(v: array<vec4<f32>, ${PARAM_VECTORS}>) -> Params { return Params(${values.length ? values.join(', ') : '0.0'}); }`,
  ].join('\n');
}

// The images it reads, as functions: transparent where there is none (yet), and past its edges the
// colour of the edge.
function imagesCode({ images }) {
  if (images.length === 0) return '';
  return ['@group(0) @binding(5) var effect_picture_sampler: sampler;', ...images.map((name, i) => `@group(0) @binding(${3 + i}) var effect_picture${i}: texture_2d<f32>;
fn ${name}(uv: vec2<f32>) -> vec4<f32> {
    if (!effect_has_image[${i}]) { return vec4<f32>(0.0); }
    // Half a texel inside, so that what lies beside it in the atlas does not come in at its edges.
    let place = effect_image_places[${i}];
    let inset = 0.5 / vec2<f32>(textureDimensions(effect_picture${i}));
    let at = mix(place.xy, place.zw, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)));
    let inside = clamp(at, min(place.xy, place.zw) + inset, max(place.xy, place.zw) - inset);
    return textureSampleLevel(effect_picture${i}, effect_picture_sampler, inside, 0.0);
}`), ''].join('\n');
}

// { packages, problems }: every package under `root` that can be read, and what is wrong with any.
export function readPackages(root) {
  const problems = [];
  const packages = fs.readdirSync(root, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name).sort()
    .map((dir) => readPackage(root, dir, problems)).filter(Boolean);
  const byId = new Map();
  for (const { name, id } of packages) {
    if (byId.has(id)) problems.push(`effects/${name} and effects/${byId.get(id)} have the same id; rename one`);
    byId.set(id, name);
  }
  return { packages, problems };
}

// The module EFFECTS is read from, web/effects.generated.mjs.
export const tableOf = (packages) =>
  packages.map((p) => ({ id: p.id, name: p.name, images: p.images.length, code: `${imagesCode(p)}${paramsCode(p)}\n${p.source}\n` }));
export const tableCode = (packages) => `// Generated by tools/gen_effects.mjs from effects/. Do not edit.
// The effect packages: the id a scene states for one, its name, how many images it reads, and what
// goes behind the effect stage of shaders/valdi_glass.wgsl to draw it.
export const EFFECTS = [
${tableOf(packages).map((entry) => `  ${JSON.stringify(entry)},`).join('\n')}
];
`;
