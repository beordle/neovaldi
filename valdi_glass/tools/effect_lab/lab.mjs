// The page of tools/effect_lab.mjs. It draws the effect with the engine's own WebGPU device and
// shader, as one instance that fills the canvas.
import { WebGpuDevice } from '/engine/rhi_webgpu.mjs';
import { ClipRect, EffectInstance, FrameUniforms } from '/engine/scene_abi.mjs';
import { effectProgram } from '/engine/shader_stages.mjs';

const $ = (id) => document.getElementById(id);
const WIDTH = 360, HEIGHT = 240, RADIUS = 24, SCALE = 2; // points, and pixels to one
const PICTURE_SIDE = 1024;
const json = async (url) => {
  const response = await fetch(url);
  if (!response.ok) throw new Error(await response.text());
  return response.json();
};
const linear = (v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
const tidy = (v) => Number(v.toFixed(3));

// What is set lives through the reloads that a saved file causes.
const kept = JSON.parse(sessionStorage.getItem('effect-lab') ?? '{}');
const keep = () => sessionStorage.setItem('effect-lab', JSON.stringify(kept));

async function pixelsOf(url) {
  const image = new Image();
  image.src = url;
  await image.decode();
  const scale = Math.min(1, PICTURE_SIDE / Math.max(image.naturalWidth, image.naturalHeight));
  const width = Math.max(1, Math.round(image.naturalWidth * scale)), height = Math.max(1, Math.round(image.naturalHeight * scale));
  const canvas = new OffscreenCanvas(width, height);
  const context = canvas.getContext('2d');
  context.drawImage(image, 0, 0, width, height);
  return { width, height, bytes: new Uint8Array(context.getImageData(0, 0, width, height).data.buffer) };
}

class Lab {
  constructor(device, pictures) {
    this.device = device;
    this.pictures = pictures;
    this.textures = [null, null];
    this.time = 0;
    this.playing = false;
    this.target = device.createTarget(WIDTH * SCALE, HEIGHT * SCALE, { format: 'rgba16float' });
    this.blank = device.createTexture(1, 1, 'rgba8unorm-srgb');
    device.writeTexture(this.blank, 0, 1, new Uint8Array(4), 0);
  }

  get values() {
    return (kept.values[this.effect.name] ??= {});
  }
  valueOf(param) {
    return this.values[param.name] ?? param.default;
  }

  async show(effect) {
    this.effect = effect;
    kept.effect = effect.name;
    keep();
    this.time = effect.about.reducedMotion?.time ?? 0;
    this.playing = effect.about.animated;
    this.lastFrame = null;
    $('summary').textContent = effect.about.summary;
    this.buildControls();
    await Promise.all(effect.images.map((_, slot) => this.usePicture(slot, this.pictures[slot % this.pictures.length].url)));
    await this.reportCompilation();
    this.changed();
  }

  // The errors of the author's own file, by its lines.
  async reportCompilation() {
    const code = this.device.modulesCode[effectProgram(this.effect.name)];
    const info = await this.device.device.createShaderModule({ code }).getCompilationInfo();
    const above = code.slice(0, code.lastIndexOf(this.effect.source)).split('\n').length - 1;
    this.broken = info.messages.some(({ type }) => type === 'error');
    const lines = info.messages.filter(({ type }) => type === 'error').map(({ lineNum, linePos, message }) =>
      `effect.wgsl:${lineNum - above}:${linePos} ${message}`);
    if (lines.length > 0) $('problems').append(`${lines.join('\n')}\n`);
  }

  async usePicture(slot, url) {
    if (this.textures[slot]) this.device.destroyTexture(this.textures[slot].texture);
    this.textures[slot] = null;
    if (!url) return this.changed();
    const { width, height, bytes } = await pixelsOf(url);
    const texture = this.device.createTexture(width, height, 'rgba8unorm-srgb');
    this.device.writeTexture(texture, 0, height, bytes, 0);
    // It covers the effect, as in the engine (SceneWriter::drawEffect).
    const scale = Math.max(WIDTH / width, HEIGHT / height);
    const u = WIDTH / (width * scale) / 2, v = HEIGHT / (height * scale) / 2;
    this.textures[slot] = { texture, place: [0.5 - u, 0.5 - v, 0.5 + u, 0.5 + v] };
    this.changed();
  }

  buildControls() {
    const controls = $('controls');
    controls.replaceChildren();
    const row = (label, input, output) => {
      const element = document.createElement('label');
      const head = document.createElement('span');
      head.className = 'row';
      head.append(label);
      if (output) head.append(output);
      element.append(head, input);
      controls.append(element);
    };
    for (const param of this.effect.params) {
      const input = document.createElement('input');
      const output = document.createElement('output');
      input.name = param.name;
      if (param.type === 'color') {
        input.type = 'color';
      } else {
        Object.assign(input, { type: 'range', min: param.min, max: param.max, step: (param.max - param.min) / 200 });
      }
      input.value = output.value = this.valueOf(param);
      input.addEventListener('input', () => {
        this.values[param.name] = param.type === 'color' ? input.value.toUpperCase() : tidy(Number(input.value));
        output.value = this.values[param.name];
        keep();
        this.changed();
      });
      row(param.label, input, output);
    }
    this.effect.images.forEach((name, slot) => {
      const select = document.createElement('select');
      select.name = name;
      this.pictures.forEach((picture, i) => select.add(new Option(picture.name, String(i))));
      select.add(new Option('不放图片', 'none'));
      select.add(new Option('选择本地图片…', 'file'));
      select.value = String(slot % this.pictures.length);
      select.addEventListener('change', () => {
        if (select.value === 'file') {
          const input = document.createElement('input');
          input.type = 'file';
          input.accept = 'image/*';
          input.addEventListener('change', () => {
            const url = URL.createObjectURL(input.files[0]);
            void this.usePicture(slot, url).finally(() => URL.revokeObjectURL(url));
          });
          input.click();
        } else {
          void this.usePicture(slot, this.pictures[Number(select.value)]?.url);
        }
      });
      row(slot === 0 ? '图片' : '第二张图片', select);
    });
    if (this.effect.about.animated) {
      const button = document.createElement('button');
      const say = () => (button.textContent = this.playing ? '暂停' : '播放');
      button.addEventListener('click', () => {
        this.playing = !this.playing;
        this.lastFrame = null;
        say();
        this.changed();
      });
      say();
      controls.append(button);
    }
  }

  code() {
    const { name, params, images } = this.effect;
    const title = name.replace(/(^|_)(\w)/g, (_, __, c) => c.toUpperCase());
    const set = params.filter((p) => this.valueOf(p) !== p.default)
      .map((p) => (p.type === 'color' ? `${p.name}="${this.valueOf(p)}"` : `${p.name}={${this.valueOf(p)}}`));
    return `<${[title, 'width="100%"', `height={${HEIGHT}}`, `borderRadius={${RADIUS}}`, ...images.map((image) => `${image}={${image}}`), ...set].join(' ')} />`;
  }

  instance() {
    const f32 = new Float32Array(EffectInstance.WORDS), u32 = new Uint32Array(f32.buffer);
    f32.set([0, 0, WIDTH, HEIGHT]);
    for (const param of this.effect.params) {
      const value = this.valueOf(param);
      const at = EffectInstance.PARAMS + param.slot;
      if (param.type === 'color') f32.set([1, 3, 5].map((i) => linear(parseInt(value.slice(i, i + 2), 16) / 255)).concat(1), at);
      else f32[at] = value;
    }
    f32[EffectInstance.RADIUS] = RADIUS;
    f32[EffectInstance.SQUIRCLE_N] = 4;
    f32[EffectInstance.OPACITY] = 1;
    f32[EffectInstance.TIME_SEC] = this.time;
    u32[EffectInstance.EFFECT] = this.effect.id;
    this.textures.forEach((picture, slot) => {
      if (!picture) return;
      f32.set(picture.place, EffectInstance.IMAGE_PLACES + slot * 4);
      u32[slot === 0 ? EffectInstance.IMAGE_SERIAL : EffectInstance.IMAGE2_SERIAL] = 1;
    });
    return new Uint8Array(f32.buffer);
  }

  draw(times = 1) {
    const { device } = this;
    const frame = new Float32Array(FrameUniforms.WORDS);
    frame.set([WIDTH, HEIGHT, 1 / WIDTH, 1 / HEIGHT, SCALE]);
    const clip = new Float32Array(ClipRect.WORDS);
    clip.set([0, 0, WIDTH, HEIGHT, 0, 4]);
    device.beginFrame();
    const bindings = {
      uniforms: device.uniforms(frame),
      instances: device.instances(this.instance()),
      clips: device.instances(new Uint8Array(clip.buffer)),
      tex0: this.textures[0]?.texture ?? this.blank,
      tex1: this.textures[1]?.texture ?? this.blank,
    };
    device.beginPass(this.target, [0.2, 0.2, 0.22, 1]);
    for (let i = 0; i < times; ++i) device.draw(effectProgram(this.effect.name), bindings, 6);
    device.endPass();
    device.present(this.target);
    device.submit();
  }

  changed() {
    if (!this.effect) return;
    $('code').textContent = this.code();
    if (this.broken) return;
    this.wanted ??= requestAnimationFrame((now) => this.frame(now));
    clearTimeout(this.measuring);
    this.measuring = setTimeout(() => this.measure(), 400);
  }

  frame(now) {
    this.wanted = null;
    if (this.playing) {
      if (this.lastFrame !== null) this.time += Math.min((now - this.lastFrame) / 1000, 0.1);
      this.lastFrame = now;
      this.wanted = requestAnimationFrame((next) => this.frame(next));
    }
    this.draw();
  }

  // What one drawing of it takes this GPU: the difference between one and many.
  async measure() {
    const MANY = 40;
    const { queue } = this.device.device;
    const took = async (times) => {
      await queue.onSubmittedWorkDone();
      const start = performance.now();
      this.draw(times);
      await queue.onSubmittedWorkDone();
      return performance.now() - start;
    };
    const one = await took(1), many = await took(1 + MANY);
    const ms = Math.max(0, many - one) / MANY;
    $('cost').textContent = `这台电脑上画一次约 ${ms.toFixed(2)} 毫秒（${WIDTH * SCALE}×${HEIGHT * SCALE} 像素）；手机要以真机为准`;
  }
}

async function start() {
  new EventSource('/changes').addEventListener('message', () => location.reload());
  const [{ packages, problems }, pictures] = await Promise.all([json('/packages.json'), json('/pictures.json')]);
  if (problems.length > 0) $('problems').append(`${problems.join('\n')}\n`);
  if (packages.length === 0) throw new Error('effects/ 里没有能读的特效包');
  const canvas = $('canvas');
  canvas.width = WIDTH * SCALE;
  canvas.height = HEIGHT * SCALE;
  canvas.style.width = `${WIDTH}px`;
  const device = await WebGpuDevice.open(canvas, '/engine/valdi_glass.wgsl');
  if (!device) throw new Error('这个浏览器没有 WebGPU，请用新版 Chrome 或 Edge 打开');

  kept.values ??= {};
  const lab = new Lab(device, pictures);
  const select = $('effect');
  for (const { name } of packages) select.add(new Option(name, name));
  const first = packages.find(({ name }) => name === kept.effect) ?? packages[0];
  select.value = first.name;
  select.addEventListener('change', () => {
    kept.effect = select.value;
    keep();
    location.reload(); // What is wrong with one effect is not said of another.
  });
  $('reset').addEventListener('click', () => {
    delete kept.values[lab.effect.name];
    keep();
    lab.buildControls();
    lab.changed();
  });
  $('copy').addEventListener('click', () => void navigator.clipboard.writeText(lab.code()));
  await lab.show(first);
  document.documentElement.dataset.ready = 'true';
}

start().catch((error) => {
  $('problems').append(`${error.message}\n`);
  document.documentElement.dataset.ready = 'failed';
});
