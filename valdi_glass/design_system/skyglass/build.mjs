import { execFileSync } from 'node:child_process';
import { chmodSync, copyFileSync, cpSync, existsSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.dirname(fileURLToPath(import.meta.url));
const platform = process.argv[2] ?? 'all';
if (!['ios', 'android', 'all'].includes(platform)) throw new Error('Pass ios, android or all.');
const workspace = process.env.VALDI_WORKSPACE;
if (!workspace) throw new Error('Set VALDI_WORKSPACE to the configured Valdi checkout used to build VelaValdi.');
const output = process.argv[3] ? path.resolve(process.argv[3]) : mkdtempSync(path.join(os.tmpdir(), 'skyglass-valdi-'));
const bazel = process.env.VALDI_BAZEL ?? 'bazel';
const vendor = path.resolve(root, '../../../app/native/valdi-model/modules/vela-valdi-model');
const wantIOS = platform !== 'android';
const wantAndroid = platform !== 'ios';
const flags = ['--jobs=7', '--snap_flavor=production', '-c', 'opt'];
const packagePath = 'apps/skyglass_preview';
const stage = path.join(workspace, packagePath);

function run(command, args, cwd = root) {
  execFileSync(command, args, { cwd, stdio: 'inherit' });
}

mkdirSync(output, { recursive: true });
mkdirSync(stage, { recursive: true });
for (const entry of ['BUILD.bazel', 'tsconfig.json', 'src']) {
  cpSync(path.join(root, entry), path.join(stage, entry), { recursive: true });
}
const design = path.join(workspace, 'apps/opencraft_design_gallery');
if (!existsSync(path.join(design, 'BUILD.bazel'))) {
  mkdirSync(design, { recursive: true });
  for (const entry of ['BUILD.bazel', 'tsconfig.json', 'src']) {
    cpSync(path.resolve(root, '..', entry), path.join(design, entry), { recursive: true });
  }
}
const target = system => `//${packagePath}:${system}.release.valdimodule`;
run(bazel, ['build', ...flags, ...(wantIOS ? [target('ios')] : []), ...(wantAndroid ? [target('android')] : [])], workspace);
const generated = path.join(output, 'shaders');
run(process.execPath, [path.join(root, 'shaders/generate.mjs'), generated]);

function moduleFile(system) {
  const relative = execFileSync(bazel, ['cquery', ...flags, '--output=files', target(system)], { cwd: workspace, encoding: 'utf8' })
    .trim().split(/\r?\n/).find(line => line.endsWith('.valdimodule'));
  if (!relative) throw new Error(`Valdi module for ${system} was not produced`);
  return path.resolve(workspace, relative);
}

if (wantAndroid) {
  const runtime = process.env.VALDI_ANDROID_AAR ?? path.join(vendor, 'android/vendor/VelaValdi_android.aar');
  const assets = path.join(output, 'assets/skyglass');
  mkdirSync(assets, { recursive: true });
  for (const shader of ['fullscreen.vert', 'sky.frag', 'glass.frag']) {
    copyFileSync(path.join(generated, shader), path.join(assets, shader));
  }
  const androidModule = path.join(output, 'assets/skyglass_preview.valdimodule');
  if (existsSync(androidModule)) chmodSync(androidModule, 0o644);
  copyFileSync(moduleFile('android'), androidModule);
  chmodSync(androidModule, 0o644);
  copyFileSync(runtime, path.join(output, 'VelaValdi_android.aar'));
  const project = path.join(output, 'android-host');
  mkdirSync(project, { recursive: true });
  for (const entry of ['settings.gradle.kts', 'gradle.properties', 'gradlew', 'gradle']) {
    cpSync(path.join(root, 'android', entry), path.join(project, entry), { recursive: true });
  }
  mkdirSync(path.join(project, 'app'), { recursive: true });
  for (const entry of ['src', 'build.gradle.kts']) {
    cpSync(path.join(root, 'android/app', entry), path.join(project, 'app', entry), { recursive: true });
  }
  run(path.join(project, 'gradlew'), [`-PskyglassPreview=${output}`, ':app:assembleDebug'], project);
  copyFileSync(path.join(project, 'app/build/outputs/apk/debug/app-debug.apk'), path.join(output, 'Skyglass-Valdi.apk'));
}

if (wantIOS) {
  const slice = process.env.VALDI_IOS_FRAMEWORKS ??
    path.join(vendor, 'ios/vendor/VelaValdi.xcframework/ios-arm64-simulator');
  const app = path.join(output, 'SkyglassValdi.app');
  const ios = path.join(root, 'ios');
  const frameworks = path.join(app, 'Frameworks');
  const sdk = execFileSync('xcrun', ['--sdk', 'iphonesimulator', '--show-sdk-path'], { encoding: 'utf8' }).trim();
  const triple = 'arm64-apple-ios15.0-simulator';
  const invoke = (tool, args) => run('xcrun', ['--sdk', 'iphonesimulator', tool, ...args]);
  mkdirSync(frameworks, { recursive: true });
  const framework = path.join(frameworks, 'VelaValdi.framework');
  rmSync(framework, { recursive: true, force: true });
  cpSync(path.join(slice, 'VelaValdi.framework'), framework, { recursive: true, verbatimSymlinks: true });
  copyFileSync(moduleFile('ios'), path.join(framework, 'skyglass_preview.valdimodule'));
  const air = path.join(output, 'Skyglass.air');
  invoke('metal', ['-target', 'air64-apple-ios15.0-simulator', '-c', path.join(generated, 'Skyglass.metal'), '-o', air]);
  invoke('metallib', [air, '-o', path.join(app, 'default.metallib')]);
  const wrapper = path.join(output, 'ValdiHost.o');
  invoke('clang', ['-isysroot', sdk, '-target', triple, '-fobjc-arc', '-fblocks', '-F', slice,
    '-c', path.join(ios, 'ValdiHost.m'), '-o', wrapper]);
  invoke('swiftc', ['-sdk', sdk, '-target', triple, '-import-objc-header', path.join(ios, 'ValdiHost.h'),
    '-F', slice, '-framework', 'VelaValdi', '-Xlinker', '-rpath', '-Xlinker', '@executable_path/Frameworks',
    path.join(ios, 'SkyRenderer.swift'), path.join(ios, 'SkyglassApp.swift'), wrapper, '-o', path.join(app, 'SkyglassValdi')]);
  copyFileSync(path.join(ios, 'Info.plist'), path.join(app, 'Info.plist'));
  run('codesign', ['--force', '--sign', '-', framework]);
  run('codesign', ['--force', '--sign', '-', app]);
}
console.log(`Skyglass previews: ${output}`);
