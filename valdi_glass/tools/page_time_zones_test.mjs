// The files that valdi_glass/web/page_time_zones.mjs makes, read by this system's C library and compared with its own.
//   node --test valdi_glass/tools/page_time_zones_test.mjs
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import test from 'node:test';
import { readersTimeZone, timeZoneFile, timeZoneNames } from '../web/page_time_zones.mjs';

const ZONES = ['Asia/Shanghai', 'America/New_York', 'Europe/London', 'Australia/Lord_Howe', 'Asia/Kathmandu', 'America/Sao_Paulo', 'UTC'];
// Every ten days since 1970, at an odd hour; the rules of both sources are the same up to now.
const MOMENTS = Array.from({ length: 2040 }, (_, i) => i * 10 * 86400 + 12345);
const say = (zone) => execFileSync('date', ['-f', '-', '+%F %T %z'], { env: { TZ: zone }, input: MOMENTS.map((at) => `@${at}`).join('\n') }).toString();

test('a system reads the same times from them as from its own', () => {
  const folder = mkdtempSync(`${tmpdir()}/zones-`);
  try {
    for (const zone of ZONES) {
      const path = `${folder}/${zone.replaceAll('/', '-')}`;
      writeFileSync(path, timeZoneFile(zone));
      assert.equal(say(`:${path}`), say(zone), zone);
    }
  } finally { rmSync(folder, { recursive: true }); }
});

test('summer time is told from the time of the rest of the year', () => {
  const folder = mkdtempSync(`${tmpdir()}/zones-`);
  try {
    writeFileSync(`${folder}/zone`, timeZoneFile('America/New_York'));
    const names = execFileSync('date', ['-f', '-', '+%Z'], { env: { TZ: `:${folder}/zone` }, input: '@1766000000\n@1782000000' }).toString();
    assert.equal(names, 'EST\nEDT\n');
  } finally { rmSync(folder, { recursive: true }); }
});

test("the reader's own zone is among them", () => assert.ok(timeZoneNames().includes(readersTimeZone())));
