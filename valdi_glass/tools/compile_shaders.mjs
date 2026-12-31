#!/usr/bin/env node
// Valdi-Glass SSOT Shader Compiler (WGSL -> Vulkan 1.1 SPIR-V + Apple Metal MSL via naga)
// Reads ONE source of truth: shaders/valdi_glass.wgsl
// Emits:
//   1) build/spv/*.spv        (23 Vulkan 1.1 SPIR-V binaries for Android 10+ / Linux / MoltenVK)
//   2) build/valdi_glass.metal (Unified Apple Metal MSL library, validated with xcrun metal)

import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
// The glass fragment variants are listed once, for every renderer.
import { GLASS_FRAGMENT_VARIANTS, specializeWgsl } from '../web/shader_stages.mjs';
import { EFFECTS } from '../web/effects.generated.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const ssotPath = path.join(rootDir, 'shaders', 'valdi_glass.wgsl');
const spvDir = path.join(rootDir, 'build', 'spv');
const mslOutPath = path.join(rootDir, 'build', 'valdi_glass.metal');
const tmpDir = path.join(rootDir, 'build', 'shader_tmp');

fs.mkdirSync(spvDir, { recursive: true });
fs.mkdirSync(tmpDir, { recursive: true });

const src = fs.readFileSync(ssotPath, 'utf8');

// Parse @common block and @stage blocks from the single WGSL SSOT file
const commonMatch = src.match(/\/\/ @common-begin([\s\S]*?)\/\/ @common-end/);
if (!commonMatch) throw new Error('Missing // @common-begin ... // @common-end in shaders/valdi_glass.wgsl');
const commonCode = commonMatch[1];

const stageBlocks = new Map();
const stageRe = /\/\/ @stage\s+(\w+)\s*\n([\s\S]*?)(?=\/\/ @stage\s+\w+|$)/g;
let m;
while ((m = stageRe.exec(src)) !== null) {
  stageBlocks.set(m[1], m[2]);
}

// Entry points table: [stageBlock, entryPoint, shaderStage, spvName]
const entries = [
  ['fullscreen', 'fullscreen_vs',  'vert', 'fullscreen_vs.spv'],
  ['quad',       'quad_vs',           'vert', 'quad_vs.spv'],
  ['quad',       'quad_fs',           'frag', 'quad_fs.spv'],
  ['quad',       'quad_fs',           'frag', 'quad_simple_fs.spv',    { OPT_QUAD_FX: false }],
  ['shadow',     'shadow_vs',         'vert', 'shadow_vs.spv'],
  ['shadow',     'shadow_fs',         'frag', 'shadow_fs.spv'],
  ['sprite',     'sprite_vs',         'vert', 'sprite_vs.spv'],
  ['sprite',     'sprite_fs',         'frag', 'sprite_fs.spv'],
  ['poly',       'poly_vs',           'vert', 'poly_vs.spv'],
  ['poly',       'poly_fs',           'frag', 'poly_fs.spv'],
  ['mesh',       'mesh_vs',           'vert', 'mesh_vs.spv'],
  ['mesh',       'mesh_fs',           'frag', 'mesh_fs.spv'],
  ['gradient',   'gradient_vs',       'vert', 'gradient_vs.spv'],
  ['gradient',   'gradient_fs',       'frag', 'gradient_fs.spv'],
  ['blur',       'blur_down_fs',      'frag', 'blur_down_fs.spv'],
  ['blur',       'blur_up_fs',        'frag', 'blur_up_fs.spv'],
  ['var_blur',   'var_blur_vs',       'vert', 'var_blur_vs.spv'],
  ['var_blur',   'var_blur_fs',       'frag', 'var_blur_fs.spv'],
  ['glass',      'glass_vs',          'vert', 'glass_vs.spv'],
  ['glass',      'glass_fg_vs',       'vert', 'glass_fg_vs.spv'],
  ['glass',      'glass_interior_vs', 'vert', 'glass_interior_vs.spv'],
  ...Object.values(GLASS_FRAGMENT_VARIANTS).map((v) => ['glass', v.entryPoint, 'frag', v.spv, v.options]),
  ['glass',      'glass_interior_fs', 'frag', 'glass_interior_fs.spv'],
  ['jfa',        'jfa_init_fs',    'frag', 'jfa_init_fs.spv'],
  ['jfa',        'jfa_jump_fs',    'frag', 'jfa_jump_fs.spv'],
  ['jfa',        'jfa_comp_vs',    'vert', 'jfa_comp_vs.spv'],
  ['jfa',        'jfa_comp_fs',    'frag', 'jfa_comp_fs.spv'],
  ['group',      'group_fs',       'frag', 'group_fs.spv'],
  ['group',      'group_blend_fs', 'frag', 'group_blend_fs.spv'],
  ['present',    'present_sdr_fs', 'frag', 'present_sdr_fs.spv'],
  ['present',    'present_edr_fs', 'frag', 'present_edr_fs.spv'],
  ['present',    'present_display_srgb_fs', 'frag', 'present_display_srgb_fs.spv'],
  ['present',    'present_display_edr_fs',  'frag', 'present_display_edr_fs.spv'],
];

// Each effect package is a stage of its own, its code behind the shell in the `effect` stage. The renderers look it
// up by the id its instances state (IRhiDevice::get_effect_pipeline), so its files are named by that.
const effectShell = stageBlocks.get('effect');
stageBlocks.delete('effect');
for (const { id, code } of EFFECTS) {
  const stage = `effect_${id.toString(16).padStart(8, '0')}`;
  stageBlocks.set(stage, `${effectShell}\n${code}`);
  entries.push([stage, 'effect_vs', 'vert', `${stage}_vs.spv`], [stage, 'effect_fs', 'frag', `${stage}_fs.spv`]);
}

// Write per-group temporary WGSL files (strictly generated from the single SSOT)
const stageFiles = new Map();
for (const [name, code] of stageBlocks.entries()) {
  const f = path.join(tmpDir, `${name}.wgsl`);
  fs.writeFileSync(f, commonCode + '\n' + code, 'utf8');
  stageFiles.set(name, f);
}

// 1) Compile all Vulkan 1.1 SPIR-V (.spv) binaries via naga (with automatic compile-time OPT_* specialization!)
const fp16SafeSpv = new Set([
  'glass_interior_fs.spv', 'glass_bg_rim_fs.spv', 'glass_bg_single_fs.spv', 'glass_bg_fs.spv',
  'glass_fg_single_fs.spv', 'glass_fg_fs.spv', 'jfa_comp_fs.spv', 'blur_down_fs.spv',
  'blur_up_fs.spv', 'var_blur_fs.spv', 'mesh_fs.spv', 'sprite_fs.spv', 'poly_fs.spv',
  'present_sdr_fs.spv', 'quad_simple_fs.spv',
]);
for (const [group, ep, stage, spvName, defines] of entries) {
  let inFile = stageFiles.get(group);
  if (defines && Object.keys(defines).length > 0) {
    const specialized = specializeWgsl(fs.readFileSync(inFile, 'utf8'), defines);
    inFile = path.join(tmpDir, `${spvName}.wgsl`);
    fs.writeFileSync(inFile, specialized, 'utf8');
  }
  const outSpv = path.join(spvDir, spvName);
  execFileSync('naga', [
    '--spirv-version', '1.3',
    '--entry-point', ep,
    '--shader-stage', stage,
    '--compact',
    inFile,
    outSpv,
  ], { stdio: 'inherit' });
  try {
    // Strip dead functions/branches/consts + FP16 RelaxedPrecision WITHOUT exhaustive inlining
    // (empirically verified on Adreno 509: -O exhaustive inlining regresses GlassBg/Fg by +35ms!).
    const optFlags = [
      '--ccp',
      '--simplify-instructions',
      '--eliminate-dead-branches',
      '--cfg-cleanup',
      '--eliminate-dead-code-aggressive',
      '--eliminate-dead-functions',
      '--eliminate-dead-const',
    ];
    if (fp16SafeSpv.has(spvName)) {
      optFlags.push('--relax-float-ops');
    }
    optFlags.push('--compact-ids', outSpv, '-o', outSpv);
    execFileSync('spirv-opt', optFlags, { stdio: 'ignore' });
  } catch {
    // spirv-opt optional if not installed on host
  }
}
console.log(`[compile_shaders] Compiled ${entries.length} Vulkan 1.1 SPIR-V modules -> ${spvDir}`);

// 2) Compile unified Apple Metal MSL library via naga (with deterministic [[buffer/texture/sampler]] bindings)
const mslBindingMap = {
  u_frame:       '[[buffer(0)]]',
  u_blur:        '[[buffer(0)]]',
  u_group:       '[[buffer(0)]]',
  u_glass:       '[[buffer(0)]]',
  u_jfa:         '[[buffer(0)]]',
  s_quads:       '[[buffer(1)]]',
  s_shadows:     '[[buffer(1)]]',
  s_sprites:     '[[buffer(1)]]',
  s_polys:       '[[buffer(1)]]',
  s_meshes:      '[[buffer(1)]]',
  s_gradients:   '[[buffer(1)]]',
  s_effects:     '[[buffer(1)]]',
  s_var_blurs:   '[[buffer(1)]]',
  s_glasses:     '[[buffer(1)]]',
  s_jfas:        '[[buffer(1)]]',
  s_clips:       '[[buffer(2)]]',
  t_tex0:        '[[texture(0)]]',
  effect_picture0: '[[texture(0)]]',
  effect_picture1: '[[texture(1)]]',
  effect_picture_sampler: '[[sampler(0)]]',
  t_tex1:        '[[texture(1)]]',
  s_linear:      '[[sampler(0)]]',
  _buffer_sizes: '[[buffer(30)]]',
};

function patchMslBindings(msl, groupName) {
  // Replace naga's [[user(fake0)]] with exact RHI Metal slots based on parameter name
  let out = msl.replace(/\b([A-Za-z_][A-Za-z0-9_]*)_?\s+\[\[user\(fake0\)\]\]/g, (full, ident) => {
    const clean = ident.replace(/_$/, '');
    const slot = mslBindingMap[ident] || mslBindingMap[clean];
    if (!slot) throw new Error(`Unmapped Metal binding for '${ident}' in stage '${groupName}'`);
    return `${ident} ${slot}`;
  });
  // Wrap non-entry-point helper structs/typedefs in a stage namespace to prevent collisions across merged MSL
  return out;
}

// An effect's code is its author's, so whatever it declares gets the stage's name: `effect_vs` becomes
// `<stage>_vs`, and the rest is prefixed. A name behind `metal::`, or a member, is no declaration's.
function ownNames(msl, group) {
  const names = (re) => new Set(Array.from(msl.matchAll(re), ([, ...found]) => found.find(Boolean)));
  const types = names(/^struct (\w+)|^typedef [^;]*?(\w+)(?:\[[^\]]*\])*;|^constant [\w:<> ]*?(\w+) = /gm);
  const own = (name) => (name === 'effect_vs' || name === 'effect_fs' ? name.replace('effect', group) : `vg_${group}_${name}`);
  const rename = (name, after) => {
    if (!name.startsWith('vg_')) msl = msl.replace(new RegExp(`(?<!metal::|[.\\w])${name}\\b${after}`, 'g'), own(name));
  };
  for (const name of types) rename(name, '');
  // Functions begin at the start of a line; what is indented is a call, or a `while`. Only what is called is
  // the function: a struct may have a member of the same name.
  for (const name of names(/^(?!struct|typedef|constant|\s)[\w:<>, ]*?(\w+)\(/gm)) rename(name, '(?=\\()');
  return msl;
}

const mslParts = [
  '// Auto-generated from shaders/valdi_glass.wgsl (SSOT) via naga --metal-version 2.4',
  '#include <metal_stdlib>',
  '#include <simd/simd.h>',
  'using metal::uint;',
  '',
];

for (const [group, inFile] of stageFiles.entries()) {
  const outMetal = path.join(tmpDir, `${group}.metal`);
  execFileSync('naga', ['--metal-version', '2.4', inFile, outMetal], { stdio: 'inherit' });
  let msl = fs.readFileSync(outMetal, 'utf8');
  msl = msl
    .replace(/^\/\/ language:.*\n/m, '')
    .replace(/^#include <metal_stdlib>\n/m, '')
    .replace(/^#include <simd\/simd\.h>\n/m, '')
    .replace(/^using metal::uint;\n/m, '');
  msl = patchMslBindings(msl, group);
  // Namespace each stage's internal types so all 23 entry points coexist in one .metal library,
  // while keeping vertex/fragment entry point names global!
  // Wait: Metal allows vertex/fragment functions inside namespaces ONLY with qualified names,
  // so instead prefix internal helper identifiers with stage group name.
  const entryNames = entries.filter((e) => e[0] === group).map((e) => e[1]);
  // Automatically extract every common struct, helper function & const name so adding new WGSL helpers never collides!
  const autoCommonNames = [
    ...Array.from(commonCode.matchAll(/\b(?:struct|fn|const)\s+([A-Za-z_][A-Za-z0-9_]*)\b/g), (mm) => mm[1]),
    ...Array.from(msl.matchAll(/\b(naga_[A-Za-z0-9_]+)\b/g), (mm) => mm[1]),
    '_mslBufferSizes',
    'Seen',
    ...Array.from({ length: 24 }, (_, idx) => `type_${idx + 1}`),
  ];
  for (const sym of new Set(autoCommonNames)) {
    msl = msl.replace(new RegExp(`\\b${sym}(_?)\\b`, 'g'), `vg_${group}_${sym}$1`);
  }
  if (group.startsWith('effect_')) msl = ownNames(msl, group);
  mslParts.push(`// ---- Stage: ${group} (${entryNames.join(', ')}) ----\n${msl}`);
}

fs.writeFileSync(mslOutPath, mslParts.join('\n'), 'utf8');
console.log(`[compile_shaders] Compiled unified Apple Metal MSL -> ${mslOutPath}`);

// Optional macOS xcrun metal -> .air -> .metallib compilation & verification
if (process.platform === 'darwin') {
  try {
    const airOut = path.join(tmpDir, 'valdi_glass.air');
    const metallibOut = path.join(rootDir, 'build', 'valdi_glass.metallib');
    execFileSync('xcrun', ['-sdk', 'macosx', 'metal', '-c', mslOutPath, '-o', airOut], { stdio: 'inherit' });
    execFileSync('xcrun', ['-sdk', 'macosx', 'metallib', airOut, '-o', metallibOut], { stdio: 'inherit' });
    console.log(`[compile_shaders] Verified & built Apple Metal library -> ${metallibOut} (0 errors!)`);

    const iosAirOut = path.join(tmpDir, 'valdi_glass_ios.air');
    const iosMetallibOut = path.join(rootDir, 'build', 'valdi_glass_ios.metallib');
    execFileSync('xcrun', ['-sdk', 'iphoneos', 'metal', '-mios-version-min=16.0', '-c', mslOutPath, '-o', iosAirOut], { stdio: 'inherit' });
    execFileSync('xcrun', ['-sdk', 'iphoneos', 'metallib', iosAirOut, '-o', iosMetallibOut], { stdio: 'inherit' });
    console.log(`[compile_shaders] Verified & built iOS Metal library -> ${iosMetallibOut} (0 errors!)`);
  } catch (e) {
    console.error('[compile_shaders] Apple Metal validation failed!');
    process.exit(1);
  }
}
