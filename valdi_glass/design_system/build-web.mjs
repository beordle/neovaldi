import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { chmodSync, cpSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const source = path.dirname(fileURLToPath(import.meta.url));
const workspace = process.env.VALDI_WORKSPACE;
if (!workspace) throw new Error('Set VALDI_WORKSPACE to a configured Valdi checkout.');

const [destination = path.join(tmpdir(), 'opencraft-style-lab'), ...bazelArgs] = process.argv.slice(2);
const output = path.resolve(destination);
const checkout = path.resolve(workspace);
const packageName = 'apps/opencraft_design_gallery';
const stage = path.join(checkout, packageName);

mkdirSync(stage, { recursive: true });
for (const name of ['BUILD.bazel', 'tsconfig.json', 'src']) {
  cpSync(path.join(source, name), path.join(stage, name), { recursive: true });
}

execFileSync(process.env.VALDI_BAZEL || 'bazel', [
  'build', `//${packageName}:gallery_web`,
  '--snap_flavor=platform_development',
  '--define=enable_web=true',
  '--@valdi//bzl/valdi:assets_mode=inline',
  ...bazelArgs,
], { cwd: checkout, stdio: 'inherit' });

const archive = path.join(checkout, 'bazel-bin', packageName, 'gallery_web.zip');
mkdirSync(output, { recursive: true });
execFileSync('unzip', ['-oq', archive, '-d', output], { stdio: 'inherit' });
for (const name of ['accessibility.js', 'segmented-gesture.js', 'focus.css']) {
  cpSync(path.join(source, 'web', name), path.join(output, name));
}
const index = path.join(output, 'index.html');
const html = readFileSync(index, 'utf8');
const version = createHash('sha256');
for (const name of ['bundle.js', 'accessibility.js', 'segmented-gesture.js', 'focus.css']) {
  version.update(readFileSync(path.join(output, name)));
}
const revision = version.digest('hex').slice(0, 12);
chmodSync(index, 0o644);
writeFileSync(index, html.replace('<html>', '<html lang="zh-CN">')
  .replace('./bundle.js', `./bundle.js?v=${revision}`)
  .replace('</head>', [
    `  <script defer src="./accessibility.js?v=${revision}"></script>`,
    `  <script type="module" src="./segmented-gesture.js?v=${revision}"></script>`,
    '</head>',
  ].join('\n')));
console.log(`OpenCraft Style Lab web build: ${output}`);
