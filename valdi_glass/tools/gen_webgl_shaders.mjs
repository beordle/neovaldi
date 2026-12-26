#!/usr/bin/env node
// Writes web/shaders_webgl2.mjs: shaders/valdi_glass.wgsl as the GLSL ES 3.00 that WebGL 2 takes.
//
//   node tools/gen_webgl_shaders.mjs [--naga <path>]   translate (needs naga 31: cargo install naga-cli)
//   node tools/gen_webgl_shaders.mjs --check           fail unless the file was made from the
//                                                      sources as they are now (needs no naga)
//
// The WGSL stays the only source; nothing in the generated file is edited by hand. WebGL 2 lacks
// one thing the shader uses, storage buffers, so before naga sees it each instance array
//
//   var<storage, read> s_quads: array<QuadInstance>;      s_quads[i]
//
// becomes an integer texture that holds the same bytes, and a function that reads one element
//
//   var s_quads: texture_2d<u32>;                         load_s_quads(i)
//
// INSTANCES_PER_ROW elements lie in each row, one after another; the WebGL device
// (web/rhi_webgl2.mjs) fills the texture that way.
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PROGRAMS, shaderModules } from '../web/shader_stages.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SOURCES = ['shaders/valdi_glass.wgsl', 'web/shader_stages.mjs', 'web/effects.generated.mjs', 'tools/gen_webgl_shaders.mjs'];
const OUTPUT = path.join(root, 'web', 'shaders_webgl2.mjs');
const INSTANCES_PER_ROW = 64;

const read = (rel) => fs.readFileSync(path.join(root, rel), 'utf8');
const sourcesHash = SOURCES.reduce((hash, rel) => hash.update(read(rel)), createHash('sha256')).digest('hex');

// The words of a struct as WGSL lays it out in a storage buffer: [{ name, type, count, word }]
// and the words of one element of an array of it. `count` is null but for an array member.
const SCALARS = { f32: [1, 1], u32: [1, 1], i32: [1, 1], 'vec2<f32>': [2, 2], 'vec4<f32>': [4, 4] }; // [words, alignment]
const alignTo = (word, alignment) => Math.ceil(word / alignment) * alignment;
function layoutOf(code, struct) {
  const body = code.match(new RegExp(`struct ${struct} \\{([\\s\\S]*?)\\n\\}`));
  if (!body) throw new Error(`no struct ${struct} in the shader`);
  const members = [];
  let end = 0, alignment = 1;
  for (const line of body[1].split('\n')) {
    const member = line.replace(/\/\/.*/, '').match(/^\s*(\w+)\s*:\s*(.+?),?\s*$/);
    if (!member) {
      if (line.replace(/\/\/.*/, '').trim()) throw new Error(`cannot read a member of ${struct}: ${line}`);
      continue;
    }
    const array = member[2].match(/^array<(.+),\s*(\d+)>$/);
    const type = array ? array[1] : member[2];
    if (!SCALARS[type]) throw new Error(`${struct}.${member[1]} has a type this tool does not know: ${member[2]}`);
    const [words, align] = SCALARS[type];
    const word = alignTo(end, align);
    const count = array ? Number(array[2]) : null;
    members.push({ name: member[1], type, count, word });
    end = word + words * (count ?? 1);
    alignment = Math.max(alignment, align);
  }
  const words = alignTo(end, alignment);
  if (words % 4 !== 0) throw new Error(`${struct} is not a whole number of texels: ${words} words`);
  return { members, texels: words / 4 };
}

function loaderOf(code, variable, struct) {
  const { members, texels } = layoutOf(code, struct);
  const value = (type, word) => {
    const at = `t${word >> 2}`, c = 'xyzw'.slice(word % 4, word % 4 + SCALARS[type][0]);
    if (type === 'u32') return `${at}.${c}`;
    return `bitcast<${type}>(${at}${c === 'xyzw' ? '' : `.${c}`})`;
  };
  const fields = members.map(({ type, count, word }) => (count === null
    ? value(type, word)
    : `array<${type}, ${count}>(${Array.from({ length: count }, (_, i) => value(type, word + i * SCALARS[type][0])).join(', ')})`));
  return `fn load_${variable}(index: u32) -> ${struct} {
    let x = i32(index % ${INSTANCES_PER_ROW}u) * ${texels};
    let y = i32(index / ${INSTANCES_PER_ROW}u);
${Array.from({ length: texels }, (_, i) => `    let t${i} = textureLoad(${variable}, vec2<i32>(x + ${i}, y), 0);`).join('\n')}
    return ${struct}(${fields.join(', ')});
}
`;
}

// Module-scope order does not matter in WGSL, so the loaders go at the end.
function withoutStorage(code) {
  let loaders = '';
  const arrays = new Set();
  let out = code.replace(/var<storage, read> (\w+): array<(\w+)>;/g, (_, variable, struct) => {
    loaders += loaderOf(code, variable, struct);
    arrays.add(variable);
    return `var ${variable}: texture_2d<u32>;`;
  });
  out = out.replace(/\b(s_\w+)\[([^\[\]]+)\]/g, (read, variable, index) => (arrays.has(variable) ? `load_${variable}(${index})` : read));
  if (/var<storage/.test(out)) throw new Error('a storage buffer is declared in a way this tool does not know');
  return `${out}\n${loaders}`;
}

if (process.argv.includes('--check')) {
  const held = fs.existsSync(OUTPUT) && fs.readFileSync(OUTPUT, 'utf8').match(/^\/\/ sources: (\w+)$/m)?.[1];
  if (held !== sourcesHash) {
    console.error('web/shaders_webgl2.mjs was not made from the shader as it is now. Run: node valdi_glass/tools/gen_webgl_shaders.mjs');
    process.exit(1);
  }
  console.log('web/shaders_webgl2.mjs is up to date');
  process.exit(0);
}

const nagaArg = process.argv.indexOf('--naga');
const naga = nagaArg > 0 ? process.argv[nagaArg + 1] : 'naga';
const modules = shaderModules(read(SOURCES[0]));
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'webgl-shaders-'));

// The rows of a target begin at its top, as in WebGPU, and naga has the vertex shaders flip what
// they draw to match. The canvas alone begins at its bottom, so what is drawn there is not.
function translate(module, entryPoint, stage, toCanvas) {
  const input = path.join(tmp, 'in.wgsl'), output = path.join(tmp, `out.${stage}`);
  fs.writeFileSync(input, withoutStorage(modules[module]));
  execFileSync(naga, [
    '--profile', 'es300', '--entry-point', entryPoint, '--shader-stage', stage, '--compact',
    ...(toCanvas ? ['--keep-coordinate-space'] : []), input, output,
  ], { stdio: 'inherit' });
  return fs.readFileSync(output, 'utf8').replace(/\n{2,}/g, '\n').trim();
}

const shaders = {};
const programs = {};
for (const [name, { vertex, fragment, target }] of Object.entries(PROGRAMS)) {
  const toCanvas = target === 'canvas';
  const vs = `${vertex[1]}${toCanvas ? '/canvas' : ''}`, fs_ = fragment.join(':');
  shaders[vs] ??= translate(...vertex, 'vert', toCanvas);
  shaders[fs_] ??= translate(...fragment, 'frag', false);
  programs[name] = [vs, fs_];
}
fs.rmSync(tmp, { recursive: true });

fs.writeFileSync(OUTPUT, `// Generated by tools/gen_webgl_shaders.mjs from shaders/valdi_glass.wgsl. Do not edit.
// sources: ${sourcesHash}
export const INSTANCES_PER_ROW = ${INSTANCES_PER_ROW};
// The vertex and the fragment shader of each of PROGRAMS.
export const PROGRAM_SHADERS = ${JSON.stringify(programs, null, 2)};
export const SHADERS = {
${Object.entries(shaders).map(([name, code]) => `${JSON.stringify(name)}: ${JSON.stringify(code)},`).join('\n')}
};
`);
console.log(`web/shaders_webgl2.mjs: ${Object.keys(programs).length} programs, ${Object.keys(shaders).length} shaders, ${(fs.statSync(OUTPUT).size / 1024).toFixed(0)} KiB`);
