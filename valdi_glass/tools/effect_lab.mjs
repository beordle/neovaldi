#!/usr/bin/env node
// The effect lab: a page that draws one effect package of effects/ as it is now, with a slider or a
// colour for each parameter of its effect.json. It reads the package itself, not what was generated
// from it, so saving effect.wgsl or effect.json shows at once. Needs a browser with WebGPU; no
// naga and no engine build.
//
//   node tools/effect_lab.mjs [port]      then open http://localhost:8790
//
// Before a package is used in an app, tools/gen_effects.mjs still has to pass: that translates it
// for every platform.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readPackages, tableCode } from './effect_packages.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const PACKAGES = path.join(root, 'effects');
const SHADER = path.join(root, 'shaders/valdi_glass.wgsl');
const port = Number(process.argv[2] ?? 8790);

const file = (rel, type) => () => ({ type, body: fs.readFileSync(path.join(root, rel)) });
const JS = 'text/javascript; charset=utf-8', JSON_TYPE = 'application/json';
const routes = {
  '/': file('tools/effect_lab/index.html', 'text/html; charset=utf-8'),
  '/lab.mjs': file('tools/effect_lab/lab.mjs', JS),
  '/engine/valdi_glass.wgsl': file('shaders/valdi_glass.wgsl', 'text/plain; charset=utf-8'),
  ...Object.fromEntries(['rhi_webgpu.mjs', 'shader_stages.mjs', 'scene_abi.mjs'].map((name) => [`/engine/${name}`, file(`web/${name}`, JS)])),
  // In place of the generated file the engine's modules import.
  '/engine/effects.generated.mjs': () => ({ type: JS, body: tableCode(readPackages(PACKAGES).packages) }),
  '/packages.json': () => ({ type: JSON_TYPE, body: JSON.stringify(readPackages(PACKAGES)) }),
  // The gallery's sample pictures, and a card and a wrapper of its packs.
  '/pictures.json': () => {
    const code = fs.readFileSync(path.join(root, 'valdi_tsx_app/src/theme/samplePictures.ts'), 'utf8');
    const pictures = [...code.matchAll(/name: '([^']+)',\s*url: '(data:[^']+)'/g)].map(([, name, url]) => ({ name, url }));
    const cards = fs.readFileSync(path.join(root, 'valdi_tsx_app/src/packs/cardPictures.ts'), 'utf8');
    for (const [name, key] of [['闪卡', 'cosmosRare'], ['卡包', 'stormPack']]) {
      pictures.push({ name, url: cards.match(new RegExp(`${key}: '(data:[^']+)'`))[1] });
    }
    return { type: JSON_TYPE, body: JSON.stringify(pictures) };
  },
};

const watching = new Set();
let pending = null;
function changed() {
  clearTimeout(pending); // An editor writes a file in several steps.
  pending = setTimeout(() => {
    for (const page of watching) page.write('data: changed\n\n');
  }, 100);
}
fs.watch(PACKAGES, { recursive: true }, changed);
fs.watch(SHADER, changed);

http.createServer((request, response) => {
  const { pathname } = new URL(request.url, 'http://localhost');
  if (pathname === '/changes') {
    response.writeHead(200, { 'content-type': 'text/event-stream', 'cache-control': 'no-store' });
    response.write(': watching\n\n');
    watching.add(response);
    request.on('close', () => watching.delete(response));
    return;
  }
  const route = Object.hasOwn(routes, pathname) ? routes[pathname] : null;
  if (!route) {
    response.writeHead(404).end();
    return;
  }
  try {
    const { type, body } = route();
    response.writeHead(200, { 'content-type': type, 'cache-control': 'no-store' }).end(body);
  } catch (error) {
    response.writeHead(500, { 'content-type': 'text/plain; charset=utf-8' }).end(error.message);
  }
}).listen(port, '127.0.0.1', () => console.log(`effect lab: http://localhost:${port}`));
