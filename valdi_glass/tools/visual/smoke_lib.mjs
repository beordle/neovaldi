// What the scripts that drive the gallery in a browser share: the browser itself, the page's
// accessibility mirror as a way to find a control, taps that are checked, and screenshots that
// can be compared.
//
// The page is one canvas, so a control has no element of its own to click. It has one in the
// accessibility mirror though (web/page_accessibility.mjs): a hidden tree over the canvas with
// each control's role, name and frame. The mirror takes no pointer events, so a control is
// found there by name and the canvas is tapped at the centre of its frame. A tap made that way
// follows the layout; a coordinate written into a script does not, and goes on "working" on
// whatever is there after the layout has moved.
import { createRequire } from 'node:module';
import fs from 'node:fs';
import zlib from 'node:zlib';

export const { chromium } = createRequire(import.meta.url)('playwright');

/**
 * Chromium with WebGPU on SwiftShader: no GPU is needed, every frame is slow, and a picture is the same on every machine.
 * With GPU=1 in the environment it draws on the GPU of the machine, which is quick; its pixels are that GPU's.
 */
export const CHROMIUM_ARGS = process.env.GPU === '1'
  ? ['--enable-unsafe-webgpu', '--enable-gpu', '--ignore-gpu-blocklist', ...(process.platform === 'darwin' ? ['--use-angle=metal'] : [])]
  : ['--enable-unsafe-webgpu', '--enable-features=Vulkan,WebGPU', '--use-vulkan=swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'];

export const PHONE = { name: 'phone', width: 393, height: 852, touch: true };
export const DESKTOP = { name: 'desktop', width: 1100, height: 720, touch: false };

/** A page whose time goes by its frames is given this much longer, in real time, before it is taken to have stopped. */
const STALLED_MS = 300000;

/** A line the page logs when something went wrong that it survived. */
export const BAD_LOG = /Failed to render|destroyed component|Uncaught JS error/;

/** `channel` 'chromium' is the browser that has a window, without it: it also shows notifications. */
export const launchBrowser = (more = [], channel) => chromium.launch({ channel, args: [...CHROMIUM_ARGS, ...more] });

export const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

// --- Screenshots as pixels ---

/** Decodes an 8-bit RGB or RGBA PNG that is not interlaced, which is what a screenshot is. */
export function decodePng(buffer) {
  let offset = 8;
  let width = 0, height = 0, channels = 0;
  const idat = [];
  while (offset < buffer.length) {
    const length = buffer.readUInt32BE(offset);
    const type = buffer.toString('latin1', offset + 4, offset + 8);
    const data = buffer.subarray(offset + 8, offset + 8 + length);
    if (type === 'IHDR') {
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      const colorType = data[9];
      if (data[8] !== 8 || (colorType !== 2 && colorType !== 6) || data[12] !== 0) {
        throw new Error(`decodePng: unsupported PNG (depth ${data[8]}, colour type ${colorType}, interlace ${data[12]})`);
      }
      channels = colorType === 6 ? 4 : 3;
    } else if (type === 'IDAT') {
      idat.push(data);
    }
    offset += 12 + length;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const stride = width * channels;
  const pixels = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const line = y * (stride + 1) + 1;
    const out = y * stride;
    for (let x = 0; x < stride; x++) {
      const left = x >= channels ? pixels[out + x - channels] : 0;
      const up = y > 0 ? pixels[out + x - stride] : 0;
      const upLeft = y > 0 && x >= channels ? pixels[out + x - stride - channels] : 0;
      let predicted = 0;
      if (filter === 1) predicted = left;
      else if (filter === 2) predicted = up;
      else if (filter === 3) predicted = (left + up) >> 1;
      else if (filter === 4) {
        const p = left + up - upLeft;
        const pa = Math.abs(p - left), pb = Math.abs(p - up), pc = Math.abs(p - upLeft);
        predicted = pa <= pb && pa <= pc ? left : pb <= pc ? up : upLeft;
      }
      pixels[out + x] = (raw[line + x] + predicted) & 255;
    }
  }
  return { width, height, channels, pixels };
}

/** How far a channel may differ before a pixel counts as changed: under it is dither and blending noise. */
const CHANNEL_TOLERANCE = 12;

/**
 * The share of the pixels of `rect` ({ x, y, w, h }; the whole picture if left out) that differ
 * between two screenshots of the same size, from 0 to 1.
 */
export function changedShare(a, b, rect) {
  if (a.width !== b.width || a.height !== b.height) {
    return 1;
  }
  const x0 = Math.max(0, Math.floor(rect?.x ?? 0));
  const y0 = Math.max(0, Math.floor(rect?.y ?? 0));
  const x1 = Math.min(a.width, Math.ceil((rect?.x ?? 0) + (rect?.w ?? a.width)));
  const y1 = Math.min(a.height, Math.ceil((rect?.y ?? 0) + (rect?.h ?? a.height)));
  if (x1 <= x0 || y1 <= y0) {
    return 0;
  }
  let changed = 0;
  for (let y = y0; y < y1; y++) {
    for (let x = x0; x < x1; x++) {
      const i = (y * a.width + x) * a.channels;
      const j = (y * b.width + x) * b.channels;
      if (
        Math.abs(a.pixels[i] - b.pixels[j]) > CHANNEL_TOLERANCE ||
        Math.abs(a.pixels[i + 1] - b.pixels[j + 1]) > CHANNEL_TOLERANCE ||
        Math.abs(a.pixels[i + 2] - b.pixels[j + 2]) > CHANNEL_TOLERANCE
      ) {
        changed++;
      }
    }
  }
  return changed / ((x1 - x0) * (y1 - y0));
}

/** The rectangle around `nodes`, `pad` wider on every side. */
export function boundsOf(nodes, pad = 0) {
  const x0 = Math.min(...nodes.map(node => node.x)) - pad;
  const y0 = Math.min(...nodes.map(node => node.y)) - pad;
  const x1 = Math.max(...nodes.map(node => node.x + node.w)) + pad;
  const y1 = Math.max(...nodes.map(node => node.y + node.h)) + pad;
  return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
}

const percent = share => `${(share * 100).toFixed(1)}%`;
const describeRect = rect => `(${Math.round(rect.x)},${Math.round(rect.y)} ${Math.round(rect.w)}x${Math.round(rect.h)})`;
/** Whether `node` is called `name`: a string is matched whole, a RegExp tested. `{ id }` is what the app calls it, in every language. */
export const named = (node, name) =>
  name.id !== undefined ? node.id === name.id : typeof name === 'string' ? node.name === name : name.test(node.name);
const isNode = target => target.w !== undefined;

// --- A page of the gallery ---

/** Runs in the page before its own scripts: replaces its clock and timers by ones that go on with each frame. */
function runByFrames(frameMs) {
  const requestFrame = window.requestAnimationFrame.bind(window);
  const epoch = Date.now();
  let now = 0;
  let last;
  let nextId = 1;
  const timers = new Map();
  performance.now = () => now;
  Date.now = () => epoch + now;
  Object.defineProperty(Event.prototype, 'timeStamp', { get: () => now });
  window.setTimeout = (work, delay = 0, ...args) => {
    timers.set(nextId, { at: now + Math.max(0, delay), run: () => work(...args) });
    return nextId++;
  };
  window.clearTimeout = id => timers.delete(id);
  window.requestAnimationFrame = work => requestFrame(() => work(now));
  const tick = real => {
    requestFrame(tick);
    now += Math.min(frameMs, real - (last ?? real));
    last = real;
    const due = [...timers].filter(([, timer]) => timer.at <= now).sort(([, a], [, b]) => a.at - b.at);
    for (const [id, timer] of due) {
      if (timers.delete(id)) {
        timer.run();
      }
    }
  };
  requestFrame(tick);
}

/**
 * One page of the gallery in one viewport, with everything it logged.
 *
 *   const session = await Session.open(browser, baseUrl, PHONE, { outDir });
 *   await session.tap('弹窗');                       // by accessible name; throws if there is none
 *   const shot = await session.settle('modals');     // waits for the picture to stop changing
 */
export class Session {
  constructor(context, page, cdp, viewport, outDir) {
    this.context = context;
    this.page = page;
    this.cdp = cdp;
    this.viewport = viewport;
    this.outDir = outDir;
    /** Everything the page logged: { type, text }. Page errors have type 'pageerror'. */
    this.logs = [];
    /** The controls seen without an accessible name. */
    this.unnamed = new Set();
    this.holding = false;
  }

  /**
   * Opens the gallery and waits until it has drawn and stopped changing. `query` is the page's
   * query string. `settleName` names the screenshot of the page at rest, if one is wanted.
   */
  /**
   * With `frameMs`, the page's time goes by its frames, each at most that long, so that nothing is
   * over before it could be seen however long a frame takes to draw. What is waited for is then
   * waited for by the page's time too. `appLaunch` ({ options, contents }) is what an app that
   * brings its own program is started with. Without `settles` it does not wait for the page to
   * come to rest. `prepare(page)` is done before the page loads. With
   * `drawsOnlyWhenAsked` the page draws nothing until draw(): the elements are where they would be,
   * and its frames come as fast as on a real GPU. With `context`, which is the caller's to close, the page finds what earlier pages of it
   * kept; it otherwise has one of its own.
   */
  static async open(browser, baseUrl, viewport, { outDir, query = '', settleName, frameMs, appLaunch, settles = true, prepare, drawsOnlyWhenAsked = false, context: given } = {}) {
    const context = given ?? await Session.context(browser, viewport);
    const page = await context.newPage();
    // The engine itself, for the steps that put a touch in from inside the page (touchesInPage).
    await page.addInitScript(([launch, drawsOnlyWhenAsked]) => {
      const engineLoaded = ({ mod, rhi }) => {
        window.__smokeEngine = mod;
        if (!drawsOnlyWhenAsked) return;
        const render = rhi.renderWasmScene.bind(rhi);
        let drawn = null;
        rhi.renderWasmScene = (...scene) => {
          if (drawn === null) return;
          render(...scene);
          drawn();
          drawn = null;
        };
        // What the engine handed out meanwhile was not shown: it comes again, with all its pictures.
        window.__smokeDraw = () => new Promise(resolve => {
          drawn = resolve;
          mod._neovaldi_invalidate_presentation();
          mod.requestFrame();
        });
      };
      window.__neovaldiHooks = { engineLoaded, appLaunch: launch };
    }, [appLaunch, drawsOnlyWhenAsked]);
    if (frameMs !== undefined) {
      await page.addInitScript(runByFrames, frameMs);
    }
    const cdp = await context.newCDPSession(page);
    const session = new Session(context, page, cdp, viewport, outDir);
    session.hasOwnContext = !given;
    session.byFrames = frameMs !== undefined;
    // A picture is taken after the frames that are due, and those may each take seconds to draw.
    if (session.byFrames) page.setDefaultTimeout(STALLED_MS);
    page.on('console', message => session.logs.push({ type: message.type(), text: message.text() }));
    page.on('pageerror', error => session.logs.push({ type: 'pageerror', text: String(error) }));
    await prepare?.(page);
    await page.goto(`${baseUrl.replace(/\/$/, '')}/index.html${query ? `?${query}` : ''}`);
    // The frame statistics change every frame; no picture with them in it ever comes to rest.
    await page.addStyleTag({ content: '#telemetry{opacity:0 !important}' });
    // The mirror has elements once the engine has run its first frames.
    await session.waitFor(async () => (await session.tree()).length > 0, 90000, 500, 'the page to draw its first frame');
    if (settles) await session.settle(settleName, { atLeastMs: 4000 });
    return session;
  }

  /** A browser that has kept nothing yet. */
  static context(browser, viewport) {
    return browser.newContext({
      viewport: { width: viewport.width, height: viewport.height },
      deviceScaleFactor: viewport.scale ?? 1,
      hasTouch: viewport.touch,
      locale: viewport.locale,
      timezoneId: viewport.timeZone,
    });
  }

  /** Starts a wait, and returns whether `ms` of it have gone by, in the time the page goes by. */
  async deadline(ms) {
    const pageNow = () => this.page.evaluate(() => performance.now());
    const real = Date.now();
    const start = this.byFrames ? await pageNow() : real;
    return async () =>
      this.byFrames
        ? (await pageNow()) - start > ms || Date.now() - real > ms + STALLED_MS
        : Date.now() - real > ms;
  }

  async close() {
    await (this.hasOwnContext === false ? this.page : this.context).close();
  }

  /** The log lines that mean a failure, from `from` on: console errors, page errors, and lines matching BAD_LOG. */
  badLogs(from = 0) {
    return this.logs
      .slice(from)
      .filter(entry => entry.type === 'error' || entry.type === 'pageerror' || BAD_LOG.test(entry.text))
      .map(entry => `${entry.type}: ${entry.text.slice(0, 400)}`);
  }

  // --- The accessibility mirror ---

  /**
   * Every element of the mirror, in reading order: { tag, role, name, value, description,
   * selected, disabled, x, y, w, h }. Controls that have no name are noted in `unnamed` as they
   * are seen, by the named element before them.
   */
  async tree() {
    const nodes = await this.page.evaluate(() =>
      [...document.querySelectorAll('#accessibility > *')].map(el => {
        const rect = el.getBoundingClientRect();
        return {
          tag: el.tagName.toLowerCase(),
          id: el.dataset.testid ?? '',
          givenValue: el.dataset.value ?? '',
          node: el.dataset.node, container: el.dataset.container, hittable: el.dataset.hittable === 'true',
          role: el.getAttribute('role') ?? (el.tagName === 'BUTTON' ? 'button' : el.tagName === 'INPUT' ? 'textbox' : 'text'),
          name: el.getAttribute('aria-label') ?? el.textContent ?? '',
          value: el.value ?? '',
          valueText: el.getAttribute('aria-valuetext') ?? '',
          description: el.getAttribute('aria-description') ?? '',
          selected: (el.getAttribute('aria-pressed') ?? el.getAttribute('aria-checked')) === 'true',
          disabled: el.getAttribute('aria-disabled') === 'true',
          x: rect.x, y: rect.y, w: rect.width, h: rect.height,
        };
      }),
    );
    let lastName = '(the start of the page)';
    for (const node of nodes) {
      if (node.name !== '') {
        lastName = node.name;
      } else if (node.tag !== 'div') {
        this.unnamed.add(`a ${node.role} after "${lastName}"`);
      }
    }
    return nodes;
  }

  /** Whether `node` is laid out where a finger could reach its centre. An element the list has not shown yet is 1 by 1. */
  onScreen(node) {
    const cx = node.x + node.w / 2, cy = node.y + node.h / 2;
    return node.w > 1 && node.h > 1 && cx >= 0 && cy >= 0 && cx <= this.viewport.width && cy <= this.viewport.height;
  }

  /**
   * The elements on screen called `name` (a string, matched whole, or a RegExp), from a tree
   * already read or from the page.
   */
  async all(name, tree) {
    const nodes = tree ?? (await this.tree());
    return nodes.filter(node => named(node, name) && this.onScreen(node));
  }

  /**
   * The `index`th element on screen called `name`; throws, naming what is there, if there is
   * none within `withinMs`. It waits that long because the mirror follows the engine's tree a
   * moment behind: the tree is read at most every 120 ms.
   */
  async find(name, { index = 0, tree, withinMs = 3000 } = {}) {
    const isOver = await this.deadline(withinMs);
    for (let nodes = tree ?? (await this.tree()); ; nodes = await this.tree()) {
      const found = await this.all(name, nodes);
      if (found.length > index) {
        return found[index];
      }
      if (tree !== undefined || (await isOver())) {
        const visible = nodes.filter(node => this.onScreen(node) && node.name !== '').map(node => node.name);
        throw new Error(`no element called ${name.id ?? name} on screen (index ${index}); on screen are: ${visible.join(' | ').slice(0, 400)}`);
      }
      await sleep(150);
    }
  }

  /**
   * Scrolls the page under `at` until the element called `name` is between `top` and `bottom`,
   * where nothing floating covers it, and returns it. For an element under the dock or off the
   * end of a list.
   */
  async reveal(name, { top = 110, bottom = this.viewport.height - 110, at, index = 0 } = {}) {
    const point = at ?? { x: this.viewport.width / 2, y: this.viewport.height / 2 };
    for (let attempt = 0; attempt < 8; attempt++) {
      const nodes = (await this.tree()).filter(node => named(node, name));
      const node = nodes[index];
      if (!node) {
        throw new Error(`no element called ${name.id ?? name} to scroll to`);
      }
      const centre = node.y + node.h / 2;
      if (node.w > 1 && centre >= top && centre <= bottom) {
        return node;
      }
      await this.wheel(point.x, point.y, centre - (top + bottom) / 2);
      await sleep(1500);
    }
    throw new Error(`could not scroll ${name} into reach`);
  }

  async has(name) {
    return (await this.all(name)).length > 0;
  }

  /** Polls `condition` until it returns something truthy, which is returned; throws after `timeoutMs`. */
  async waitFor(condition, timeoutMs, intervalMs, what) {
    const isOver = await this.deadline(timeoutMs);
    for (;;) {
      const value = await condition();
      if (value) {
        return value;
      }
      if (await isOver()) {
        throw new Error(`timed out after ${timeoutMs} ms waiting for ${what}`);
      }
      await sleep(intervalMs);
    }
  }

  // --- Input ---

  /** A tap at a point: a finger where the viewport has touch, a click otherwise. */
  async tapAt(x, y) {
    if (this.viewport.touch) {
      await this.page.touchscreen.tap(x, y);
    } else {
      await this.page.mouse.click(x, y);
      // A mouse left where it clicked hovers what is there, and the hover is in every later picture.
      await this.parkMouse();
    }
  }

  /**
   * Puts the mouse where it hovers nothing: the top right corner. In a touch viewport too, where
   * the wheel is still a mouse's and leaves the mouse over what it scrolled.
   */
  async parkMouse() {
    await this.page.mouse.move(this.viewport.width - 2, 2);
  }

  /** Taps the element called `name` (or a node from the tree) at its centre, and returns it. */
  async tap(target, options) {
    const node = isNode(target) ? target : await this.find(target, options);
    await this.tapAt(node.x + node.w / 2, node.y + node.h / 2);
    return node;
  }

  /** Puts a finger (or the mouse button) down at a point and leaves it there until release(). */
  async press(x, y) {
    if (this.viewport.touch) {
      await this.cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
    } else {
      await this.page.mouse.move(x, y);
      await this.page.mouse.down();
    }
    this.holding = true;
  }

  async moveTo(x, y) {
    if (this.viewport.touch) {
      await this.cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x, y }] });
    } else {
      await this.page.mouse.move(x, y);
    }
  }

  async release() {
    if (!this.holding) {
      return;
    }
    this.holding = false;
    if (this.viewport.touch) {
      await this.cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    } else {
      await this.page.mouse.up();
      await this.parkMouse();
    }
  }

  /** A drag from one point to another in `steps` moves, `stepMs` apart. */
  async drag(x0, y0, x1, y1, { steps = 10, stepMs = 60 } = {}) {
    await this.press(x0, y0);
    for (let i = 1; i <= steps; i++) {
      await sleep(stepMs);
      await this.moveTo(x0 + ((x1 - x0) * i) / steps, y0 + ((y1 - y0) * i) / steps);
    }
    await sleep(stepMs * 2);
    await this.release();
  }

  /**
   * Gives the engine a row of touch events from inside the page, a frame apart: each is
   * [action, x, y] with action 'down', 'move' or 'up'. An event the browser delivers takes
   * hundreds of milliseconds on a software renderer; this is for what a finger does in the
   * moment after a tap, which those cannot show. Leaves the finger as the last event leaves it.
   */
  async touchesInPage(events) {
    await this.page.evaluate(async events => {
      const engine = window.__smokeEngine;
      const ACTION = { down: 0, up: 1, move: 2 };
      for (const [action, x, y] of events) {
        engine._neovaldi_pointer_event(ACTION[action], x, y, performance.now());
        await new Promise(resolve => requestAnimationFrame(resolve));
      }
    }, events);
  }

  /** Turns the wheel by `dy`, and sideways by `dx`, over a point. The page takes a wheel in a touch viewport too. */
  async wheel(x, y, dy, dx = 0) {
    await this.page.mouse.move(x, y);
    await this.page.mouse.wheel(dx, dy);
    await this.parkMouse();
  }

  // --- Screenshots ---

  /** Has a page that `drawsOnlyWhenAsked` draw what it shows now. */
  async draw() {
    await this.page.evaluate(() => window.__smokeDraw());
  }

  /** A screenshot now, decoded; written to `name`.png if a name and an output directory are given. */
  async shot(name) {
    const png = await this.page.screenshot();
    if (name && this.outDir) {
      fs.mkdirSync(this.outDir, { recursive: true });
      fs.writeFileSync(`${this.outDir}/${name}.png`, png);
    }
    return { png, name, ...decodePng(png) };
  }

  /**
   * Waits for the picture to stop changing: screenshots `everyMs` apart until two are the same,
   * for at most `timeoutMs`. Returns the last, written to `name`.png. `settled` on the result
   * says whether it stopped; a caller that needs it to checks.
   */
  async settle(name, { everyMs = 900, timeoutMs = 30000, atLeastMs = 0 } = {}) {
    if (atLeastMs > 0) {
      await sleep(atLeastMs);
    }
    let previous = await this.page.screenshot();
    let settled = false;
    const isOver = await this.deadline(timeoutMs);
    while (!(await isOver())) {
      await sleep(everyMs);
      const current = await this.page.screenshot();
      const same = current.equals(previous);
      previous = current;
      if (same) {
        settled = true;
        break;
      }
    }
    if (name && this.outDir) {
      fs.mkdirSync(this.outDir, { recursive: true });
      fs.writeFileSync(`${this.outDir}/${name}.png`, previous);
    }
    return { png: previous, name, settled, ...decodePng(previous) };
  }
}

// --- Checks ---

/** What a tap must change on screen for it to count: this share of the region it should change. */
export const APPEARED_SHARE = 0.03;
/** What may still differ once something has gone again: a tab bar's lens lands a pixel off from run to run. */
export const GONE_SHARE = 0.01;

/**
 * Checks that something `open` does shows, and that `close` takes it away again.
 *
 *   expect   accessible names that must be on screen once it is open and were not before, and
 *            must be gone once it is closed
 *   region   where the picture must change; by default the rectangle around the new elements
 *   sameAfter  whether the region must look as it did before once it is closed. False for what
 *            leaves the page changed on purpose.
 *
 * Throws with what it saw if the tap changed nothing, changed the wrong place, or the thing
 * stayed. Returns a line of evidence.
 */
export async function checkOpensAndCloses(session, id, { open, close, expect, region, sameAfter = true }) {
  const before = await session.settle(`${id}-0-before`);
  const treeBefore = await session.tree();
  const namesBefore = new Set(treeBefore.filter(node => session.onScreen(node)).map(node => node.name));
  const isNew = node => session.onScreen(node) && !namesBefore.has(node.name);

  await open();
  const opened = await session.settle(`${id}-1-open`);
  const treeOpen = await session.tree();
  const fresh = treeOpen.filter(isNew);
  const missing = expect.filter(name => !fresh.some(node => named(node, name)));
  const wholeChange = changedShare(before, opened);
  if (missing.length > 0) {
    throw new Error(
      `did not open: ${missing.join(', ')} not on screen after the tap (the picture changed by ${percent(wholeChange)}; ` +
        `new elements: ${fresh.map(node => node.name).filter(Boolean).join(' | ').slice(0, 300) || 'none'})`,
    );
  }
  const where = region ?? boundsOf(fresh.filter(node => expect.some(name => named(node, name))), 12);
  const openChange = changedShare(before, opened, where);
  if (openChange < APPEARED_SHARE) {
    throw new Error(`did not show: only ${percent(openChange)} of the region ${describeRect(where)} changed after the tap`);
  }

  await close(treeOpen);
  const closed = await session.settle(`${id}-2-closed`);
  const left = (await session.tree()).filter(isNew).filter(node => expect.some(name => named(node, name)));
  if (left.length > 0) {
    throw new Error(`did not close: ${left.map(node => node.name).join(', ')} still on screen`);
  }
  const closedChange = changedShare(before, closed, where);
  if (sameAfter && closedChange > GONE_SHARE) {
    throw new Error(`did not go: ${percent(closedChange)} of the region ${describeRect(where)} still differs from before it opened`);
  }
  if (!sameAfter && changedShare(opened, closed, where) < APPEARED_SHARE) {
    throw new Error(`did not go: the region ${describeRect(where)} looks as it did while open`);
  }
  return `opened: ${percent(openChange)} of ${describeRect(where)} changed, ${fresh.length} new elements; closed: ${percent(closedChange)} differs from before`;
}

/**
 * Checks something that shows and then goes by itself, such as a toast: `expect` must come on
 * screen within `showWithinMs` of `open`, the pixels where it is must change, and it must be
 * gone within `goneWithinMs` with the pixels back. Returns a line of evidence with how long it
 * stayed.
 */
export async function checkShowsAndGoes(session, id, { open, expect, showWithinMs = 5000, goneWithinMs = 20000 }) {
  const before = await session.settle(`${id}-0-before`);
  await open();
  const shownAt = Date.now();
  const shown = await session.waitFor(
    async () => {
      const found = (await session.tree()).filter(node => session.onScreen(node) && expect.some(name => named(node, name)));
      return found.length >= expect.length ? found : undefined;
    },
    showWithinMs, 100, `${expect.join(', ')} to show`);
  // What shows arrives on a spring; the picture is taken once it has had time to land.
  await sleep(900);
  const opened = await session.shot(`${id}-1-open`);
  const where = boundsOf(shown, 12);
  const openChange = changedShare(before, opened, where);
  if (openChange < APPEARED_SHARE) {
    throw new Error(`did not show: only ${percent(openChange)} of the region ${describeRect(where)} changed`);
  }
  await session.waitFor(async () => (await session.all(expect[0])).length === 0, goneWithinMs, 100, `${expect[0]} to go by itself`);
  const stayed = Date.now() - shownAt;
  const closed = await session.settle(`${id}-2-closed`);
  const closedChange = changedShare(before, closed, where);
  if (closedChange > GONE_SHARE) {
    throw new Error(`did not go: ${percent(closedChange)} of the region ${describeRect(where)} still differs from before it showed`);
  }
  return `showed: ${percent(openChange)} of ${describeRect(where)} changed; went by itself after ${(stayed / 1000).toFixed(1)} s; ${percent(closedChange)} differs from before`;
}

// --- The table ---

/** Collects the steps of a run and prints them. */
export class Report {
  constructor() {
    this.rows = [];
  }

  /**
   * Runs `body` as the step `name` of `group`. It passes if `body` returns and the page logged
   * nothing bad meanwhile; what `body` returns is the evidence. A failed step leaves a
   * screenshot `<id>-FAILED.png`.
   */
  async step(session, group, name, id, body) {
    const logMark = session.logs.length;
    const start = Date.now();
    let status = 'PASS';
    let detail = '';
    try {
      detail = (await body()) ?? '';
    } catch (error) {
      status = 'FAIL';
      detail = String(error.message ?? error);
      try {
        await session.release();
        await session.shot(`${id}-FAILED`);
      } catch {
        // The page is gone; the row says what happened before it went.
      }
    }
    const bad = session.badLogs(logMark);
    if (bad.length > 0) {
      status = 'FAIL';
      detail = `${detail}${detail ? '; ' : ''}the page logged: ${bad.slice(0, 3).join(' || ')}`;
    }
    const row = { viewport: session.viewport.name, group, name, id, status, detail, seconds: (Date.now() - start) / 1000 };
    this.rows.push(row);
    console.log(`${status}  ${row.viewport.padEnd(7)} ${group.padEnd(10)} ${name}  [${row.seconds.toFixed(1)} s]${detail ? `\n      ${detail}` : ''}`);
    return status === 'PASS';
  }

  /** A row for something that is not a step: a note, or a failure outside any step. */
  add(viewport, group, name, status, detail) {
    this.rows.push({ viewport, group, name, id: '', status, detail, seconds: 0 });
    console.log(`${status}  ${viewport.padEnd(7)} ${group.padEnd(10)} ${name}${detail ? `\n      ${detail}` : ''}`);
  }

  get failed() {
    return this.rows.filter(row => row.status === 'FAIL');
  }

  print() {
    console.log('\n| viewport | group | step | result | seconds |');
    console.log('|---|---|---|---|---|');
    for (const row of this.rows) {
      console.log(`| ${row.viewport} | ${row.group} | ${row.name} | ${row.status} | ${row.seconds.toFixed(1)} |`);
    }
    const failed = this.failed;
    console.log(`\n${this.rows.filter(row => row.status === 'PASS').length} passed, ${failed.length} failed`);
    for (const row of failed) {
      console.log(`  FAIL ${row.viewport} / ${row.group} / ${row.name}: ${row.detail}`);
    }
  }
}

// --- Screens of sections ---

/**
 * Tries a screen that has a segmented control of sections, each section in a page of its own.
 * `sections` holds, by the label that chooses it and in the control's order, what to do there:
 * `(session, step)`, where `step(what, check)` runs the check and leaves a picture. `only`, if it
 * has any, are the ones to try. `frameMs` is the time the page thinks passes from frame to frame: a
 * screen that takes long to draw is tried with fewer of them. Ends the process with 1 if any step fails.
 */
export async function trySections(script, sections, { baseUrl, outDir, screen, only, frameMs = 34, query = '' }) {
  const failures = [];
  const browser = await launchBrowser();
  // One at a time: the software renderer takes every core there is.
  for (const [index, name] of Object.keys(sections).entries()) {
    if (only.length > 0 && !only.includes(name)) {
      continue;
    }
    const session = await Session.open(browser, baseUrl, PHONE, { outDir, query: `screen=${screen}${query}`, frameMs });
    let count = 0;
    let last = 'opening';
    try {
      if (index > 0) {
        await session.tap(name);
        await sleep(700);
      }
      await sections[name](session, async (what, check) => {
        last = what;
        await check?.();
        await session.shot(`${index + 1}-${++count}-${what}`);
        console.log('ok  ', name, what);
      });
    } catch (error) {
      failures.push(`${name}, ${last}: ${error.message}`);
      console.log('FAIL', name, last, error.message);
      await session.shot(`${index + 1}-FAILED-${last}`);
    }
    failures.push(...session.badLogs().map(line => `${name}: ${line}`));
    await session.close();
  }
  await browser.close();
  if (failures.length > 0) {
    console.error(failures.join('\n'));
    process.exit(1);
  }
  console.log(`${script}: OK`);
}
