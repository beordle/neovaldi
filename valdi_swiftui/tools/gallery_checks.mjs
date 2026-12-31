// What the scripts have in common that use a page of the demo's gallery in a browser (system_check.mjs, media_check.mjs,
// device_check.mjs, places_check.mjs).
//
//   const checks = new Checks('system_check.mjs', 'system')     the script's name and the page's; it is started with the address of a folder made
//                                                    by stage_web.sh and served (valdi_glass/tools/serve_webgpu.py), and a folder for pictures
//   await checks.open(flags, permissions, channel, baseUrl, more)   another browser with the page; `permissions` are those that are given before the app asks, and
//                                                    `channel` is that of `launchBrowser`, and the page may have another address than the script's;
//                                                    `more` is what else the browser is like, and `prepare(page)`, done before the page loads; with
//                                                    `drawsOnlyWhenAsked` time goes as fast as with a graphics card, and only pictures are drawn
//   await checks.step(name, run)                     tells whether it went well, and that the page logged nothing bad
//   await checks.end()                               ends the script
import { mkdirSync } from 'node:fs';
import { PHONE, Session, decodePng, launchBrowser } from '../../valdi_glass/tools/visual/smoke_lib.mjs';

export class Checks {
  /** `scale` is how many points of the screen one of the page is. */
  constructor(script, gallery, scale) {
    const [, , baseUrl, outDir] = process.argv;
    if (!baseUrl) {
      console.error(`usage: node ${script} <baseUrl> [folder for pictures]`);
      process.exit(2);
    }
    if (outDir) mkdirSync(outDir, { recursive: true });
    Object.assign(this, { gallery, scale, baseUrl, outDir, failed: 0 });
    for (const name of ['open', 'step', 'shot', 'shows', 'names', 'give', 'middle']) this[name] = this[name].bind(this);
  }

  async open(flags, permissions, channel, baseUrl = this.baseUrl, { prepare, drawsOnlyWhenAsked, ...more } = {}) {
    this.drawsOnlyWhenAsked = drawsOnlyWhenAsked;
    await this.browser?.close();
    this.browser = await launchBrowser(flags, channel);
    this.session = await Session.open(this.browser, baseUrl, { ...PHONE, scale: this.scale, locale: 'en-US', ...more }, {
      appLaunch: { options: ['--gallery', this.gallery], contents: {} }, drawsOnlyWhenAsked, prepare: async (page) => {
        // A machine without a graphics card takes its time.
        page.setDefaultTimeout(120000);
        if (permissions) await page.context().grantPermissions(permissions);
        await prepare?.(page);
      },
    });
  }
  async end() {
    await this.browser.close();
    console.log(this.failed === 0 ? 'All steps passed.' : `${this.failed} failed`);
    process.exit(this.failed === 0 ? 0 : 1);
  }

  async step(name, run) {
    try {
      await run();
      const bad = this.session.badLogs();
      if (bad.length > 0) throw new Error(`the page logged: ${bad[0]}`);
      console.log(`ok    ${name}`);
    } catch (error) {
      this.failed += 1;
      console.log(`FAIL  ${name}: ${String(error.message).slice(0, 600)}`);
      await this.shot(`FAILED ${name}`);
    }
  }
  async shot(name) {
    if (!this.outDir) return;
    if (this.drawsOnlyWhenAsked) await this.session.draw();
    await this.session.page.screenshot({ path: `${this.outDir}/${name}.png` });
  }
  async names() { return (await this.session.tree()).map((node) => node.name); }
  shows(text, patience = 15000) {
    return this.session.waitFor(async () => (await this.names()).some((name) => (text instanceof RegExp ? text.test(name) : name.includes(text))), patience, 100, `"${text}" to show`);
  }
  /** Chooses files when a button asks for them. */
  async give(button, files) {
    const chooser = this.session.page.waitForEvent('filechooser');
    await this.session.tap(button);
    await (await chooser).setFiles(files);
  }
  /** The colors at some places of the screen. */
  async pixels(places) {
    const png = decodePng(await this.session.page.screenshot({ scale: 'css' }));
    const depth = png.pixels.length / png.width / png.height;
    return places.map(([x, y]) => [...png.pixels.slice((Math.round(y) * png.width + Math.round(x)) * depth).slice(0, 3)]);
  }
  /** The color in the middle of a view on the screen. */
  async middle(name) {
    const { x, y, w, h } = await this.session.find(name);
    return (await this.pixels([[x + w / 2, y + h / 2]]))[0];
  }
}
