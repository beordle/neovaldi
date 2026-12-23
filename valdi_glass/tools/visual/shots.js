// node tools/visual/shots.js <baseUrl> <outDir>   (see README.md here)
const { chromium } = require('playwright');
const fs = require('fs');
const [url, out, query = 'debug'] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const DOCK_Y = 805, TAB_X = [47, 97, 147, 197, 247];
(async () => {
  const b = await chromium.launch({ args: ['--enable-unsafe-webgpu', '--enable-features=Vulkan,WebGPU', '--use-vulkan=swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const errs = [];
  const open = async (w = 393, h = 852) => {
    const p = await b.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: 1 });
    p.on('console', m => { if (m.type() === 'error') errs.push(m.text().slice(0, 300)); });
    p.on('pageerror', e => errs.push('PAGEERR ' + String(e).slice(0, 300)));
    await p.goto(url + '/index.html?' + query);
    await p.addStyleTag({ content: '#telemetry{opacity:0 !important}' });
    await p.waitForTimeout(9000);
    return p;
  };
  // Screenshots 1.5 s apart until two are identical.
  const settle = async (p, name) => {
    let prev = await p.screenshot();
    for (let i = 0; i < 12; i++) {
      await p.waitForTimeout(1500);
      const cur = await p.screenshot();
      if (cur.equals(prev)) break;
      prev = cur;
      if (i === 11) errs.push('UNSETTLED ' + name);
    }
    fs.writeFileSync(`${out}/${name}.png`, prev);
    const tele = await p.evaluate(() => document.getElementById('telemetry')?.textContent || '');
    const planNow = await p.evaluate(() => globalThis.__planNow || '');
    if (planNow) console.log('  PLAN', name, planNow);
    console.log(name, 'ok', JSON.stringify(tele.split('\n')[0].replace(/rAF.*?Wasm [\d.]+ms · /, '')));
  };
  const click = async (p, x, y) => { await p.mouse.click(x, y); await p.waitForTimeout(5000); };
  let p = await open();
  await settle(p, 'tab0');
  await p.mouse.move(196, 400); await p.mouse.wheel(0, 160); await p.waitForTimeout(5000);
  await settle(p, 'scrolled');
  await p.close();
  p = await open(); await click(p, 350, DOCK_Y); await settle(p, 'sheet'); await p.close();
  p = await open(); await click(p, TAB_X[1], DOCK_Y); await settle(p, 'tab1');
  // The popover card: 48 pt lower than before the 控件演示 / 组件目录 switch, which takes
  // height.compact (36) + spacing.cardGap (12) under the header (CATALOGUE_SWITCH_HEIGHT).
  await click(p, 290, 563); await settle(p, 'popover'); await p.close();
  p = await open(); await click(p, TAB_X[2], DOCK_Y); await settle(p, 'tab2');
  await click(p, 100, 565); await settle(p, 'alert'); await p.close();
  p = await open(); await click(p, TAB_X[3], DOCK_Y); await settle(p, 'tab3');
  await click(p, TAB_X[4], DOCK_Y); await settle(p, 'tab4'); await p.close();
  p = await open(1100, 720); await settle(p, 'desktop'); await p.close();
  console.log('ERRS', JSON.stringify(errs.slice(0, 8)));
  await b.close();
})();
