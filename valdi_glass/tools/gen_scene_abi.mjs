#!/usr/bin/env node
// Generates, from abi/scene_abi.json, the scene ABI constants each language uses, and checks the
// declarations that stay hand-written against the same file.
//
//   node valdi_glass/tools/gen_scene_abi.mjs           writes the generated files, then checks
//   node valdi_glass/tools/gen_scene_abi.mjs --check   writes nothing; fails if a generated file
//                                                      is out of date or a check fails
//
// Generated (committed, never edited by hand):
//   include/valdi_glass/scene_abi.hpp        enums, flag constants, the Wasm export structs
//   include/valdi_glass/scene_abi_check.hpp  static_asserts on every member of the instance structs
//   web/scene_abi.mjs                        word offsets, strides, enums and flags for the compositor
//   glass_kit/src/GlassAbi.generated.ts      the material flag layout for the component library
// Checked, not written:
//   include/valdi_glass/scene.hpp            instance structs: members, types and order
//   shaders/valdi_glass.wgsl                 buffer structs and the ABI constants it declares
//   web/scene_compositor.mjs, web/page_*.mjs     read Wasm memory through the generated names only
//   glass_kit, valdi_tsx_app                 material names and hand-written flag values
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const ABI_PATH = 'abi/scene_abi.json';
const GENERATOR = 'valdi_glass/tools/gen_scene_abi.mjs';
const checkOnly = process.argv.includes('--check');

const read = rel => readFileSync(join(root, rel), 'utf8');
const abi = JSON.parse(read(ABI_PATH));

const problems = [];
const problem = (where, what) => problems.push(`${where}: ${what}`);
// A mistake in the ABI file itself: nothing can be generated from it.
const abiError = what => {
  console.error(`${ABI_PATH}: ${what}`);
  process.exit(1);
};

// ---------------------------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------------------------

const SCALARS = {
  f32: { align: 4, size: 4, cpp: 'float', wgsl: 'f32' },
  u32: { align: 4, size: 4, cpp: 'uint32_t', wgsl: 'u32' },
};
const VECTORS = {
  vec2f: { align: 8, size: 8, count: 2, wgsl: 'vec2<f32>' },
  vec4f: { align: 16, size: 16, count: 4, wgsl: 'vec4<f32>' },
};
const roundUp = (n, to) => Math.ceil(n / to) * to;

// What a field type is, by the WGSL layout rules: alignment, size, the scalar it is made of and
// how many of them it holds.
function typeInfo(type) {
  if (SCALARS[type]) return { ...SCALARS[type], scalar: type, dims: [] };
  if (VECTORS[type]) return { ...VECTORS[type], scalar: 'f32', dims: [VECTORS[type].count] };
  const array = /^array<(\w+),(\d+)>$/.exec(type);
  if (array) {
    const element = typeInfo(array[1]);
    const length = Number(array[2]);
    if (roundUp(element.size, element.align) !== element.size) abiError(`array element ${array[1]} would be padded`);
    return {
      align: element.align, size: element.size * length, scalar: element.scalar,
      dims: [length, ...element.dims], wgsl: `array<${element.wgsl}, ${length}>`,
    };
  }
  return abiError(`unknown field type "${type}"`);
}

const upperSnake = name => name.replace(/([a-z0-9])([A-Z])/g, '$1_$2').toUpperCase();

function layOut(struct) {
  let offset = 0;
  let maxAlign = 4;
  const fields = struct.fields.map(field => {
    const info = typeInfo(field.type);
    if (offset % info.align !== 0) {
      abiError(`${struct.name}.${field.name} would be padded to ${roundUp(offset, info.align)}; add an explicit _pad field so every language sees it`);
    }
    // The C++ members the field covers, each with its own offset.
    let members;
    if (Array.isArray(field.cpp)) {
      if (field.cpp.length * 4 !== info.size) abiError(`${struct.name}.${field.name}: cpp lists ${field.cpp.length} members for ${info.size} bytes`);
      members = field.cpp.map((name, i) => ({ name, offset: offset + i * 4, cppType: 'float' }));
    } else if (info.dims.length === 0) {
      members = [{ name: field.name, offset, cppType: info.cpp }];
    } else {
      members = [{ name: field.name, offset, cppType: `float${info.dims.map(d => `[${d}]`).join('')}` }];
    }
    const laid = { ...field, info, offset, members };
    offset += info.size;
    maxAlign = Math.max(maxAlign, info.align);
    return laid;
  });
  // Instance structs are alignas(16) in C++, so that is their stride on every side.
  const align = struct.role === 'instance' ? 16 : Math.max(maxAlign, struct.cpp_alignas || 0);
  const size = roundUp(offset, align);
  if (roundUp(offset, maxAlign) !== size) abiError(`${struct.name}: WGSL would make it ${roundUp(offset, maxAlign)} bytes and C++ ${size}; add explicit _pad fields`);
  if (size !== struct.size) abiError(`${struct.name}: fields add up to ${size} bytes, "size" says ${struct.size}`);
  return { ...struct, fields, align };
}

const structs = abi.structs.map(layOut);
const byRole = role => structs.filter(s => s.role === role);
const enumByName = name => abi.enums.find(e => e.name === name) || abiError(`no enum ${name}`);

for (const bitfield of abi.bitfields) {
  let used = 0;
  for (const f of bitfield.fields) {
    const mask = (2 ** f.bits - 1) * 2 ** f.shift;
    if (f.shift + f.bits > 32 || (used & mask) !== 0) abiError(`${bitfield.name}.${f.name} overlaps another field or leaves 32 bits`);
    used = (used | mask) >>> 0;
    if (f.enum) {
      const tooBig = enumByName(f.enum).values.find(v => v.value >= 2 ** f.bits);
      if (tooBig) abiError(`${f.enum}.${tooBig.name} does not fit the ${f.bits} bits of ${bitfield.name}.${f.name}`);
    }
  }
  const [structName, member] = bitfield.carrier.split('.');
  const carrier = structs.find(s => s.name === structName)?.fields.find(f => f.name === member);
  if (!carrier || carrier.type !== 'u32') abiError(`${bitfield.name}: carrier ${bitfield.carrier} is not a u32 field`);
}
const fieldMask = f => 2 ** f.bits - 1;
// A constant is a u32 unless it says "type": "f32"; a float is written with a decimal point.
const floatLiteral = c => (Number.isInteger(c.value) ? `${c.value}.0` : `${c.value}`);
for (const c of abi.constants) {
  if (c.type !== undefined && c.type !== 'f32') abiError(`constant ${c.name}: type ${c.type} is not f32`);
  if (c.type === undefined && !Number.isInteger(c.value)) abiError(`constant ${c.name}: ${c.value} is not a u32; say "type": "f32"`);
}
const rangeMask = m => ((2 ** (m.last_bit - m.first_bit + 1) - 1) * 2 ** m.first_bit) >>> 0;
const hex = n => `0x${n.toString(16).toUpperCase()}`;

// Every instance that has bounds has them first, as x, y, w, h: the compositor reads the
// rectangle of an instance without knowing its kind.
for (const s of byRole('instance')) {
  const first = s.fields[0];
  if (first.type !== 'vec4f' || (first.cpp || []).join() !== 'x,y,w,h') abiError(`${s.name} must start with its x, y, w, h rectangle`);
}

const docLines = doc => (doc === undefined ? [] : Array.isArray(doc) ? doc : [doc]);
const comment = (doc, indent = '') => docLines(doc).map(line => `${indent}// ${line}`.trimEnd());
const banner = `Generated by ${GENERATOR} from valdi_glass/${ABI_PATH}. Do not edit.`;

// ---------------------------------------------------------------------------------------------
// C++: scene_abi.hpp
// ---------------------------------------------------------------------------------------------

function generateCppAbi() {
  const out = [
    `// ${banner}`,
    '// To change the scene ABI, edit that file and run the generator.',
    '#pragma once',
    '',
    '#include <cstddef>',
    '#include <cstdint>',
    '',
    'namespace valdi_glass {',
    '',
  ];
  for (const c of abi.constants) {
    out.push(...comment(c.doc), c.type === 'f32'
      ? `constexpr float k${c.name} = ${floatLiteral(c)}f;`
      : `constexpr uint32_t k${c.name} = ${c.value};`, '');
  }
  for (const e of abi.enums) {
    out.push(...comment(e.doc));
    if (e.cpp.underlying) {
      out.push(`enum class ${e.name} : ${e.cpp.underlying} {`);
      for (const v of e.values) out.push(`    ${v.name} = ${v.value},${v.doc ? ` // ${v.doc}` : ''}`);
      out.push('};');
    } else {
      for (const v of e.values) out.push(`constexpr uint32_t ${e.cpp.constants}${v.name} = ${v.value}u;${v.doc ? ` // ${v.doc}` : ''}`);
    }
    out.push('');
  }
  for (const b of abi.bitfields) {
    out.push(...comment(b.doc));
    for (const f of b.fields) {
      const last = f.shift + f.bits - 1;
      out.push(`//   ${(f.bits === 1 ? `bit ${f.shift}` : `bits ${f.shift}..${last}`).padEnd(12)} ${f.doc}`);
    }
    out.push('// A Shift and its Mask read a field as (flags >> Shift) & Mask; a Bit is the field in place.');
    for (const f of b.fields) {
      if (f.bits === 1) out.push(`constexpr uint32_t ${b.cpp_prefix}${f.name}Bit = ${hex(2 ** f.shift)}u;`);
      out.push(`constexpr uint32_t ${b.cpp_prefix}${f.name}Shift = ${f.shift};`);
      out.push(`constexpr uint32_t ${b.cpp_prefix}${f.name}Mask = ${hex(fieldMask(f))}u;`);
    }
    for (const m of b.masks || []) {
      out.push(`// In place, bits ${m.first_bit}..${m.last_bit}: ${m.doc}.`);
      out.push(`constexpr uint32_t ${b.cpp_prefix}${m.name}Mask = ${hex(rangeMask(m))}u;`);
    }
    out.push('');
  }
  out.push('// What the Wasm host exports to the Web compositor (web/scene_abi.mjs has the same layout as',
    '// word indices). Every member is one 32-bit word.', '');
  for (const s of byRole('wasm_export')) {
    out.push(...comment(s.doc));
    out.push(`struct ${s.cpp_alignas ? `alignas(${s.cpp_alignas}) ` : ''}${s.name} {`);
    for (const f of s.fields) {
      const { cppType } = f.members[0];
      const dims = cppType.indexOf('[');
      const decl = dims < 0 ? `    ${cppType} ${f.name};` : `    ${cppType.slice(0, dims)} ${f.name}${cppType.slice(dims)};`;
      out.push(`${decl.padEnd(36)}// [${f.offset / 4}]${f.doc ? ` ${f.doc}` : ''}`);
    }
    out.push('};');
    out.push(`static_assert(sizeof(${s.name}) == ${s.size}, "${s.name} is not the ${s.size / 4} words of ${ABI_PATH}");`);
    const last = s.fields[s.fields.length - 1];
    out.push(`static_assert(offsetof(${s.name}, ${last.name}) == ${last.offset}, "${s.name} has padding between its words");`);
    out.push('');
  }
  out.push('} // namespace valdi_glass', '');
  return out.join('\n');
}

// ---------------------------------------------------------------------------------------------
// C++: scene_abi_check.hpp
// ---------------------------------------------------------------------------------------------

function generateCppCheck() {
  const out = [
    `// ${banner}`,
    '// Included at the end of scene.hpp. Fails the build when an instance struct there is not laid out',
    `// as valdi_glass/${ABI_PATH} says, which is what the shader and the Web compositor assume.`,
    '// Change the struct and that file together, then run the generator.',
    '#pragma once',
    '',
    '#include <cstddef>',
    '#include <cstdint>',
    '#include <type_traits>',
    '',
    '#define VALDI_GLASS_ABI_STRUCT(S, size) \\',
    '    static_assert(std::is_standard_layout_v<S> && sizeof(S) == size, "valdi_glass::" #S " does not have the size given in ' + ABI_PATH + '")',
    '#define VALDI_GLASS_ABI_MEMBER(S, member, type, offset) \\',
    '    static_assert(offsetof(S, member) == offset && std::is_same_v<decltype(S::member), type>, \\',
    '                  "valdi_glass::" #S "::" #member " is not where, or what, ' + ABI_PATH + ' says")',
    '',
    'namespace valdi_glass {',
    '',
  ];
  for (const s of byRole('instance')) {
    out.push(`VALDI_GLASS_ABI_STRUCT(${s.name}, ${s.size});`);
    for (const f of s.fields) {
      for (const m of f.members) out.push(`VALDI_GLASS_ABI_MEMBER(${s.name}, ${m.name}, ${m.cppType}, ${m.offset});`);
    }
    out.push('');
  }
  out.push('} // namespace valdi_glass', '', '#undef VALDI_GLASS_ABI_STRUCT', '#undef VALDI_GLASS_ABI_MEMBER', '');
  return out.join('\n');
}

// ---------------------------------------------------------------------------------------------
// JS: web/scene_abi.mjs
// ---------------------------------------------------------------------------------------------

const jsStructName = s => s.js || s.name;

function generateJs() {
  const out = [
    `// ${banner}`,
    '// The scene as it lies in Wasm memory and in the GPU buffers. Offsets are in 32-bit words, to',
    '// index HEAPU32 / HEAPF32 (or a Float32Array / Uint32Array over a uniform block); BYTES is the',
    '// stride of one element.',
    '',
  ];
  // A limit a mode is decided by is the scene builder's alone ("builder_only"): the compositor
  // reads the decision from the flags, and is given no number to decide it again with.
  for (const c of abi.constants.filter(c => !c.builder_only)) {
    out.push(...comment(c.doc), `export const ${upperSnake(c.name)} = ${c.value};`, '');
  }
  for (const e of abi.enums) {
    out.push(...comment(e.doc), `export const ${e.name} = Object.freeze({`);
    for (const v of e.values) out.push(`  ${v.name}: ${v.value},${v.doc ? ` // ${v.doc}` : ''}`);
    out.push('});', '');
  }
  for (const b of abi.bitfields) {
    out.push(...comment(b.doc), `export const ${b.name} = Object.freeze({`);
    for (const f of b.fields) {
      if (f.bits === 1) out.push(`  ${upperSnake(f.name)}_BIT: ${hex(2 ** f.shift)},`);
      out.push(`  ${upperSnake(f.name)}_SHIFT: ${f.shift},`, `  ${upperSnake(f.name)}_MASK: ${hex(fieldMask(f))}, // ${f.doc}`);
    }
    for (const m of b.masks || []) out.push(`  ${upperSnake(m.name)}_MASK: ${hex(rangeMask(m))}, // in place: ${m.doc}`);
    out.push('});');
    const lower = b.name[0].toLowerCase() + b.name.slice(1);
    for (const f of b.fields) {
      const value = f.shift === 0 ? `flags & ${hex(fieldMask(f))}` : `(flags >>> ${f.shift}) & ${hex(fieldMask(f))}`;
      out.push(f.bits === 1
        ? `export const ${lower}${f.name} = flags => (${value}) !== 0;`
        : `export const ${lower}${f.name} = flags => ${value};`);
    }
    out.push('');
  }
  const groups = [
    ['wasm_export', 'What the Wasm host exports: the frame header and one batch descriptor.'],
    ['instance', 'The instance arrays, as the scene builder fills them and the shader reads them.'],
    ['uniform', 'The uniform blocks the compositor fills for the shader.'],
  ];
  for (const [role, title] of groups) {
    out.push(`// ${title}`, '');
    for (const s of byRole(role)) {
      out.push(...comment(s.doc), `export const ${jsStructName(s)} = Object.freeze({`, `  BYTES: ${s.size},`, `  WORDS: ${s.size / 4},`);
      const names = new Set(['BYTES', 'WORDS']);
      for (const f of s.fields) {
        if (f.name.startsWith('_pad')) continue;
        // A vector the C++ side spells out member by member is read member by member; one it
        // does not is addressed at its first word.
        const entries = Array.isArray(f.cpp) ? f.members : [{ name: f.name, offset: f.offset }];
        for (const m of entries) {
          const key = upperSnake(m.name);
          if (names.has(key)) abiError(`${s.name}: two members would both be ${key} in JS`);
          names.add(key);
          const note = !Array.isArray(f.cpp) && f.info.dims.length > 0 ? ` // ${f.info.wgsl}` : f.doc ? ` // ${f.doc}` : '';
          out.push(`  ${key}: ${m.offset / 4},${note}`);
        }
      }
      out.push('});');
    }
    out.push('');
  }
  out.push(
    '// Every instance starts with its rectangle in points, so it can be read without knowing the',
    '// kind of instance.',
    'export const InstanceBounds = Object.freeze({ X: 0, Y: 1, W: 2, H: 3 });',
    '');
  return out.join('\n');
}

// ---------------------------------------------------------------------------------------------
// TS: glass_kit/src/GlassAbi.generated.ts
// ---------------------------------------------------------------------------------------------

function generateTs() {
  const out = [
    `// ${banner}`,
    '/* eslint-disable */',
    '',
  ];
  for (const e of abi.enums.filter(e => e.ts_material_names)) {
    out.push('/**', ...docLines(e.doc).map(l => ` * ${l}`), ' */');
    for (const v of e.values) out.push(`export const ${e.wgsl_prefix}_${upperSnake(v.name)} = ${v.value};`);
    out.push('', `/** The profile of each \`glassMaterial\` name. */`, `export const ${e.wgsl_prefix}_BY_MATERIAL = {`);
    for (const v of e.values) out.push(`  ${v.name.toLowerCase()}: ${v.value},`);
    out.push('};', '', '/** Named material tiers understood by the backend\'s `glassMaterial` attribute. */',
      `export type GlassMaterial = keyof typeof ${e.wgsl_prefix}_BY_MATERIAL;`, '');
  }
  for (const e of abi.enums.filter(e => e.ts_attribute)) {
    const a = e.ts_attribute;
    out.push('/**', ...docLines(e.doc).map(l => ` * ${l}`), ' */', `export const ${e.wgsl_prefix}_BY_NAME = {`);
    for (const v of e.values.filter(v => a.values.includes(v.name))) out.push(`  ${v.name.toLowerCase()}: ${v.value}, // ${v.doc}`);
    out.push('};', '', `/** The values of the \`${a.name}\` attribute. */`,
      `export type ${a.type} = keyof typeof ${e.wgsl_prefix}_BY_NAME;`, '');
  }
  // Only a bit field with a mask the component library builds values for (`materialFlags`).
  for (const b of abi.bitfields.filter(b => (b.masks || []).length > 0)) {
    const materialFields = b.fields.filter(f => (b.masks || []).some(m => f.shift >= m.first_bit && f.shift + f.bits - 1 <= m.last_bit));
    out.push('/**', ` * The fields of \`materialFlags\`: read one as \`(flags >> SHIFT) & MASK\`.`);
    for (const f of materialFields) out.push(` *   ${f.name}: ${f.doc}`);
    out.push(' */');
    for (const f of materialFields) {
      out.push(`export const ${b.wgsl_prefix}_${upperSnake(f.name)}_SHIFT = ${f.shift};`);
      out.push(`export const ${b.wgsl_prefix}_${upperSnake(f.name)}_MASK = ${hex(fieldMask(f))};`);
    }
    out.push('');
  }
  return out.join('\n');
}

// ---------------------------------------------------------------------------------------------
// Checks of what stays hand-written
// ---------------------------------------------------------------------------------------------

const stripComments = code => code.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');

// scene.hpp: the same members, of the same types, in the same order. The compiler checks this
// too, through scene_abi_check.hpp; this is for the places that run the tool without compiling.
function checkCppScene() {
  const rel = 'include/valdi_glass/scene.hpp';
  const text = read(rel);
  const code = stripComments(text);
  if (!/#include "valdi_glass\/scene_abi\.hpp"/.test(code)) problem(rel, 'does not include valdi_glass/scene_abi.hpp');
  if (!/#include "valdi_glass\/scene_abi_check\.hpp"/.test(code)) problem(rel, 'does not include valdi_glass/scene_abi_check.hpp, so nothing checks its structs at build time');
  for (const e of abi.enums) {
    if (new RegExp(`enum\\s+(class\\s+)?${e.name}\\b`).test(code)) problem(rel, `declares enum ${e.name} itself; it comes from scene_abi.hpp`);
  }
  for (const s of byRole('instance')) {
    const body = new RegExp(`struct\\s+alignas\\(16\\)\\s+${s.name}\\s*\\{([^}]*)\\}`).exec(code);
    if (!body) { problem(rel, `no "struct alignas(16) ${s.name}"`); continue; }
    const declared = [];
    for (const statement of body[1].split(';').map(x => x.trim()).filter(Boolean)) {
      const m = /^(float|uint32_t)\s+(.*)$/s.exec(statement);
      if (!m) { problem(rel, `${s.name}: cannot read "${statement}"; members must be float or uint32_t`); continue; }
      for (const declarator of m[2].split(',')) {
        const d = /^\s*(\w+)((?:\[\d+\])*)/.exec(declarator);
        declared.push(`${m[1]}${d[2]} ${d[1]}`);
      }
    }
    const expected = s.fields.flatMap(f => f.members.map(m => {
      const base = /^(float|uint32_t)(.*)$/.exec(m.cppType);
      return `${base[1]}${base[2]} ${m.name}`;
    }));
    if (declared.join('; ') !== expected.join('; ')) {
      const at = expected.findIndex((x, i) => x !== declared[i]);
      const i = at === -1 ? expected.length : at;
      problem(rel, `${s.name} differs from ${ABI_PATH} at member ${i}: struct has "${declared[i] ?? 'nothing'}", ABI has "${expected[i] ?? 'nothing'}"`);
    }
  }
}

function checkWasmHost() {
  const rel = 'valdi_backend/wasm/neovaldi_wasm_host.cpp';
  const code = stripComments(read(rel));
  for (const s of byRole('wasm_export')) {
    if (new RegExp(`struct\\s+(alignas\\(\\d+\\)\\s+)?${s.name}\\b`).test(code)) problem(rel, `declares ${s.name} itself; it comes from scene_abi.hpp`);
  }
}

function parseWgslStructs(code) {
  const found = new Map();
  for (const m of code.matchAll(/struct\s+(\w+)\s*\{([^}]*)\}/g)) {
    const fields = m[2].split(',\n').map(x => x.trim()).filter(Boolean).map(line => {
      const f = /^((?:@\w+(?:\([^)]*\))?\s*)*)(\w+)\s*:\s*(.+?),?$/.exec(line);
      return f ? { attributes: f[1].trim(), name: f[2], type: f[3].replace(/\s+/g, ' ') } : { name: line, type: '?' };
    });
    found.set(m[1], fields);
  }
  return found;
}

function checkWgsl() {
  const rel = 'shaders/valdi_glass.wgsl';
  const code = stripComments(read(rel));
  const declared = parseWgslStructs(code);

  for (const s of structs.filter(s => s.role === 'instance' || s.role === 'uniform')) {
    const fields = declared.get(s.name);
    if (!fields) { problem(rel, `no struct ${s.name}`); continue; }
    const got = fields.map(f => `${f.name}: ${f.type}`);
    const expected = s.fields.map(f => `${f.name}: ${f.info.wgsl}`);
    if (got.join('; ') !== expected.join('; ')) {
      const at = expected.findIndex((x, i) => x !== got[i]);
      const i = at === -1 ? expected.length : at;
      problem(rel, `struct ${s.name} differs from ${ABI_PATH} at field ${i}: shader has "${got[i] ?? 'nothing'}", ABI has "${expected[i] ?? 'nothing'}"`);
    }
  }
  // Every struct the shader binds as a buffer is in the ABI: a new buffer cannot stay hand-copied.
  const bound = new Set();
  for (const m of code.matchAll(/var<\s*(uniform|storage)[^>]*>\s*\w+\s*:\s*(?:array<\s*(\w+)\s*>|(\w+))\s*;/g)) bound.add(m[2] || m[3]);
  for (const name of bound) {
    const s = structs.find(x => x.name === name);
    if (!s || s.role === 'wasm_export') problem(rel, `binds a buffer of ${name}, which ${ABI_PATH} does not describe`);
  }
  for (const s of structs.filter(s => s.role === 'instance' || s.role === 'uniform')) {
    if (declared.has(s.name) && !bound.has(s.name)) problem(rel, `struct ${s.name} is in ${ABI_PATH} but the shader binds no buffer of it`);
  }

  // The constants the shader must take from the ABI, by name.
  const expected = new Map();
  const prefixes = [];
  for (const c of abi.constants) if (c.wgsl) expected.set(c.wgsl, c.value);
  for (const e of abi.enums) {
    if (!e.wgsl_prefix) continue;
    prefixes.push(e.wgsl_prefix);
    for (const v of e.values) expected.set(`${e.wgsl_prefix}_${upperSnake(v.name)}`, v.value);
  }
  for (const b of abi.bitfields) {
    prefixes.push(b.wgsl_prefix);
    for (const f of b.fields) {
      if (f.bits === 1) expected.set(`${b.wgsl_prefix}_${upperSnake(f.name)}_BIT`, 2 ** f.shift);
      expected.set(`${b.wgsl_prefix}_${upperSnake(f.name)}_SHIFT`, f.shift);
      expected.set(`${b.wgsl_prefix}_${upperSnake(f.name)}_MASK`, fieldMask(f));
    }
  }
  // Float constants: declared once, with the value of the ABI, and never spelled out elsewhere.
  for (const c of abi.constants.filter(c => c.wgsl && c.type === 'f32')) {
    expected.delete(c.wgsl);
    const decl = new RegExp(`\\bconst\\s+${c.wgsl}\\s*:\\s*f32\\s*=\\s*([^;]+);`).exec(code);
    if (!decl) problem(rel, `does not declare const ${c.wgsl}: f32`);
    else if (Number(decl[1]) !== c.value) problem(rel, `const ${c.wgsl} = ${decl[1].trim()}, ${ABI_PATH} says ${floatLiteral(c)}`);
  }
  // How a glass is drawn is in its flags. A comparison of its blur or its specular gain with a
  // number would decide it a second time, and on another side of the limit for some value.
  for (const m of code.matchAll(/\.(blur_lod|edr_specular_gain)\s*(<=?|>=?|[!=]=)\s*[\d.]+/g)) {
    problem(rel, `"${m[0]}" decides a mode from a magnitude; read the SurfaceMode, PressBloom or Compact bits of the flags`);
  }
  for (const m of code.matchAll(/\.edr_specular_gain\s*-\s*[\d.]+/g)) {
    problem(rel, `"${m[0]}" spells out the press bloom onset; use PRESS_BLOOM_ONSET_GAIN`);
  }
  // What a quad draws is in its flags too. A width's sign, a curvature near some number or an
  // angle below some number would be a second, unwritten way to say it.
  for (const m of code.matchAll(/\b(?:q|in)\.(?:edge_width|squircle_n|rotation|radius|params\.[xyzw])\s*<\s*-?[\d.]+/g)) {
    problem(rel, `"${m[0]}" decides a quad's mode from a magnitude; read the Mode, DiagonalGradient or Keycap bits of its flags`);
  }
  for (const m of code.matchAll(/abs\(\s*(?:q|in)\.[\w.]+\s*-\s*[\d.]+\s*\)\s*<\s*[\d.]+/g)) {
    problem(rel, `"${m[0]}" recognises a mode by a magic value of a field; read the flags`);
  }
  const constants = new Map();
  for (const m of code.matchAll(/\bconst\s+(\w+)\s*:\s*u32\s*=\s*([^;]+);/g)) {
    if (constants.has(m[1])) problem(rel, `declares const ${m[1]} twice`);
    constants.set(m[1], m[2].trim());
  }
  for (const [name, value] of constants) {
    const ours = expected.has(name) || prefixes.some(p => name.startsWith(`${p}_`));
    if (!ours) continue;
    if (!expected.has(name)) { problem(rel, `const ${name} is not in ${ABI_PATH}`); continue; }
    const literal = /^(\d+|0x[0-9a-fA-F]+)u$/.exec(value);
    if (!literal || Number(literal[1]) !== expected.get(name)) problem(rel, `const ${name} = ${value}, ${ABI_PATH} says ${expected.get(name)}u`);
  }
  // A constant the shader does not use need not be declared, but one it needs must not be a literal.
  const literalUses = [];
  for (const b of abi.bitfields) {
    const member = b.carrier.split('.')[1];
    literalUses.push([new RegExp(`\\.${member}\\s*(>>|&)\\s*\\d\\w*`, 'g'), `${b.wgsl_prefix}_* constants`]);
  }
  for (const e of abi.enums) {
    for (const operand of e.wgsl_operands || []) {
      literalUses.push([new RegExp(`\\b${operand}\\s*[!=]=\\s*\\d\\w*`, 'g'), `${e.wgsl_prefix}_* constants`]);
    }
  }
  for (const [pattern, instead] of literalUses) {
    for (const m of code.matchAll(pattern)) problem(rel, `"${m[0]}" uses a literal; use the ${instead}`);
  }
  for (const name of code.match(new RegExp(`\\b(${prefixes.join('|')})_[A-Z0-9_]+\\b`, 'g')) || []) {
    if (!constants.has(name)) problem(rel, `uses ${name} without declaring it`);
  }
}

// The compositor and the page's modules that read the scene out of Wasm memory do so through the
// generated names.
function checkWebConsumers() {
  for (const rel of ['web/scene_compositor.mjs', 'web/page_appearance.mjs', 'web/page_debug.mjs']) {
    const code = stripComments(read(rel).replace(/https?:\/\//g, ''));
    if (!/from\s+'\.\/scene_abi\.mjs'/.test(code)) problem(rel, 'does not import ./scene_abi.mjs');
    for (const m of code.matchAll(/\b(?:hu|hf|HEAPU32|HEAPF32)\s*\[[^\]]*[+*]\s*\d+\s*\]/g)) {
      problem(rel, `"${m[0]}" indexes Wasm memory with a literal; use a name from scene_abi.mjs`);
    }
    for (const m of code.matchAll(/\b(kind|layer|shapeKind|profile)\s*[!=<>]=+\s*\d+/g)) {
      problem(rel, `"${m[0]}" compares a ${m[1]} with a literal; use the enum from scene_abi.mjs`);
    }
  }
}

// The component library takes the attribute value names and the flag layout from the generated
// file, and the engine maps each name to the enum value of the same name.
function checkTs() {
  const attributes = 'glass_kit/src/GlassAttributes.ts';
  const binder = 'skip_drawing/src/valdi/snap_drawing/Glass/SkipGlassLayers.cpp';
  const named = [
    ...abi.enums.filter(e => e.ts_material_names).map(e => ({ e, type: 'GlassMaterial', attribute: 'glassMaterial', fn: 'glassProfileFromTierName', values: e.values })),
    ...abi.enums.filter(e => e.ts_attribute).map(e => ({ e, type: e.ts_attribute.type, attribute: e.ts_attribute.name, fn: `${e.name[0].toLowerCase()}${e.name.slice(1)}FromName`,
      values: e.values.filter(v => e.ts_attribute.values.includes(v.name)) })),
  ];
  const declared = read(attributes);
  for (const { e, type, attribute, fn, values } of named) {
    if (new RegExp(`\\btype\\s+${type}\\s*=`).test(declared)) problem(attributes, `declares ${type} itself; it comes from GlassAbi.generated.ts`);
    if (!new RegExp(`import\\s*\\{[^}]*\\b${type}\\b[^}]*\\}\\s*from\\s*'\\./GlassAbi\\.generated'`).test(declared)) problem(attributes, `does not import ${type} from ./GlassAbi.generated`);
    if (!new RegExp(`\\b${attribute}\\?:\\s*${type};`).test(declared)) problem(attributes, `${attribute} is not declared as ${type}`);

    const mapping = new RegExp(`${fn}\\([^)]*\\)\\s*\\{([\\s\\S]*?)\\n\\}`).exec(read(binder));
    if (!mapping) { problem(binder, `no ${fn}`); continue; }
    const mapped = new Map();
    for (const m of mapping[1].matchAll(new RegExp(`if\\s*\\(([^)]*)\\)\\s*return\\s+valdi_glass::${e.name}::(\\w+);`, 'g'))) {
      for (const name of m[1].matchAll(/"(\w+)"/g)) mapped.set(name[1], m[2]);
    }
    const fallback = new RegExp(`\\n\\s*return\\s+valdi_glass::${e.name}::(\\w+);`).exec(mapping[1])?.[1];
    for (const v of values) {
      const to = mapped.get(v.name.toLowerCase()) ?? fallback;
      if (to !== v.name) problem(binder, `${attribute} "${v.name.toLowerCase()}" maps to ${e.name}::${to}`);
    }
    for (const [name, to] of mapped) {
      if (!values.some(v => v.name === to)) problem(binder, `${attribute} "${name}" maps to ${e.name}::${to}, which the attribute cannot ask for`);
    }
  }
  // A `materialFlags` value is built from the generated shifts, not from a number of bits.
  for (const rel of ['valdi_tsx_app/src/theme/GalleryOptics.ts']) {
    const code = stripComments(read(rel));
    for (const m of code.matchAll(/(\w*MATERIAL_FLAGS\w*)\s*=\s*([^;]+);/g)) {
      if (/<<\s*\d/.test(m[2]) || /^\s*(0x)?[0-9a-fA-F]+\s*$/.test(m[2])) problem(rel, `${m[1]} = ${m[2].trim()} spells out the bits; use the GLASS_FLAG_* shifts of GlassAbi.generated.ts`);
    }
  }
}

// ---------------------------------------------------------------------------------------------

const generated = [
  ['include/valdi_glass/scene_abi.hpp', generateCppAbi()],
  ['include/valdi_glass/scene_abi_check.hpp', generateCppCheck()],
  ['web/scene_abi.mjs', generateJs()],
  ['glass_kit/src/GlassAbi.generated.ts', generateTs()],
];
for (const [rel, content] of generated) {
  let current = null;
  try { current = read(rel); } catch { /* not there yet */ }
  if (current === content) continue;
  if (checkOnly) problem(rel, `out of date; run node ${GENERATOR}`);
  else { writeFileSync(join(root, rel), content); console.log(`wrote valdi_glass/${rel}`); }
}

checkCppScene();
checkWasmHost();
checkWgsl();
checkWebConsumers();
checkTs();

if (problems.length > 0) {
  console.error(`Scene ABI: ${problems.length} problem${problems.length === 1 ? '' : 's'}\n  ${problems.join('\n  ')}`);
  process.exit(1);
}
console.log(`Scene ABI: ${structs.length} structs, ${abi.enums.length} enums, ${abi.bitfields.length} bit field(s); generated files current, hand-written declarations match.`);
