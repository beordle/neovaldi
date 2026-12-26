// node tools/visual/shots.js <baseUrl> <outDir> [query]   (see README.md here)
//
// Ten pictures of the gallery at rest, for compare.py: the five pages, the first one scrolled,
// the material sheet, the popover menu, the alert, and the wide layout.
//
// The phone's pictures are taken with a finger, not a mouse: a mouse left where it clicked
// hovers what is under it, and the hover would be in the picture. The one wheel turn, which is
// a mouse's, leaves the mouse parked in a corner over nothing. The wide layout's picture is
// taken before the mouse has moved at all.
//
// Controls are found by their accessible names (smoke_lib.mjs), and each overlay is checked to
// be open before its picture is taken. The script exits with 1 if a control is missing, an
// overlay did not open, a picture never came to rest, the page logged an error, or any of the
// ten pictures was not taken: pictures of the wrong thing, and pictures that are not there,
// compare equal run after run and prove nothing.
const [url, out, query = 'debug'] = process.argv.slice(2);
if (!url || !out) {
  console.error('usage: node tools/visual/shots.js <baseUrl> <outDir> [query]');
  process.exit(2);
}

(async () => {
  const { DESKTOP, PHONE, Session, launchBrowser } = await import('./smoke_lib.mjs');
  const browser = await launchBrowser();
  const errors = [];
  /** The pictures compare.py is given. Each must have been taken by the end. */
  const PICTURES = ['tab0', 'scrolled', 'sheet', 'tab1', 'popover', 'tab2', 'alert', 'tab3', 'tab4', 'desktop'];
  const taken = new Set();

  /** Runs `body` on a newly loaded page; whatever it throws or the page logs is an error of this run. */
  const onPage = async (viewport, body) => {
    const session = await Session.open(browser, url, viewport, { outDir: out, query });
    try {
      await body(session);
    } catch (error) {
      errors.push(String(error.message ?? error));
    }
    errors.push(...session.badLogs());
    await session.close();
  };
  const rest = async (session, name) => {
    const shot = await session.settle(name, { everyMs: 1500 });
    taken.add(name);
    if (!shot.settled) {
      errors.push(`UNSETTLED ${name}`);
    }
    console.log(name, shot.settled ? 'ok' : 'UNSETTLED');
  };
  /** Selects a dock tab and takes its picture. */
  const tab = async (session, label, name) => {
    await session.tap(label);
    await session.waitFor(async () => (await session.find(label)).selected, 15000, 300, `the ${label} tab to be selected`);
    await rest(session, name);
  };
  /** Taps `control`, checks that `opened` is then on screen, and takes the picture. */
  const open = async (session, control, opened, name) => {
    await session.tap(control);
    await session.waitFor(() => session.has(opened), 15000, 300, `${opened} after tapping ${control}`);
    await rest(session, name);
  };

  await onPage(PHONE, async session => {
    await rest(session, 'tab0');
    await session.wheel(196, 400, 160);
    await rest(session, 'scrolled');
  });
  await onPage(PHONE, session => open(session, '材质面板', 'Apple Glass 材质实验室', 'sheet'));
  await onPage(PHONE, async session => {
    await tab(session, '控件', 'tab1');
    await open(session, '打开液态菜单', '关闭浮层菜单', 'popover');
  });
  await onPage(PHONE, async session => {
    await tab(session, '弹窗', 'tab2');
    await open(session, /^液态弹窗/, '确认启用', 'alert');
  });
  await onPage(PHONE, async session => {
    await tab(session, '列表', 'tab3');
    await tab(session, '互动', 'tab4');
  });
  await onPage(DESKTOP, session => rest(session, 'desktop'));

  await browser.close();
  const untaken = PICTURES.filter(name => !taken.has(name));
  if (untaken.length > 0) {
    errors.push(`NOT TAKEN ${untaken.join(' ')}`);
  }
  console.log(`${taken.size} of ${PICTURES.length} pictures taken`);
  console.log('ERRS', JSON.stringify(errors.slice(0, 8)));
  process.exit(errors.length === 0 ? 0 : 1);
})();
