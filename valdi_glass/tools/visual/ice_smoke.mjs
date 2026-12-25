/**
 * Clicks through the backgrounds under ice at `?screen=ice`, checks that ice changes each of them,
 * that thawing gives it back.
 *
 *   node tools/visual/ice_smoke.mjs [baseUrl] [outDir] [section...]
 */
import { trySections, sleep } from './smoke_lib.mjs';

const [baseUrl = 'http://localhost:8792', outDir = '/tmp/ice_smoke', ...only] = process.argv.slice(2);

const thawed = async (s, step) => {
  // The ice has come all the way over before it is looked at, and has gone all the way too.
  await s.find('化开');
  await s.settle();
  await step('frozen');
  await s.tap('化开');
  await s.find('冻上');
  await s.settle();
  await step('thawed');
};

await trySections(
  'ice_smoke',
  {
    图文: thawed,
    极光: async (s, step) => {
      await step('sky', () => s.find('极光'));
      await s.press(120, 330);
      await sleep(900);
      await step('drawn');
      await s.release();
    },
    渐变: thawed,
    照片: thawed,
  },
  { baseUrl, outDir, screen: 'ice', only, frameMs: 250 },
);
