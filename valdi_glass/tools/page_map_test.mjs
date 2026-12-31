// How the page reads a map from one file, what it draws of tiles, and what it tells an app of a map that does not come.
//   node --test valdi_glass/tools/page_map_test.mjs

import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { ATTRIBUTION, mapFile, serve, tileOf } from '../../valdi_swiftui/tools/map_tiles.mjs';
import { MapFile, tileNumber } from '../web/page_map_file.mjs';
import { CATEGORIES, FIRST_NAME, TOUCHED, layers, nameOf, placeOf } from '../web/page_map_style.mjs';

test('tiles are numbered along the curve of the format', () => {
  // The numbers that the specification gives.
  assert.deepEqual([[0, 0, 0], [1, 0, 0], [1, 0, 1], [1, 1, 1], [1, 1, 0], [2, 0, 0]].map((tile) => tileNumber(...tile)), [0, 1, 2, 3, 4, 5]);
  assert.equal(tileNumber(12, 3423, 1763), 19078479);
  for (const z of [3, 5]) assert.equal(new Set(Array.from({ length: 4 ** z }, (_, index) => tileNumber(z, index % 2 ** z, Math.floor(index / 2 ** z)))).size, 4 ** z);
});

test('a map file gives its tiles by ranges, with and without directories below the first', async () => {
  for (const perLeaf of [0, 7]) {
    const bytes = mapFile(tileNumber, perLeaf);
    const ranges = [];
    const file = new MapFile('https://maps.example/town.pmtiles', async (url, { headers }) => {
      const [from, to] = /bytes=(\d+)-(\d+)/.exec(headers.range).slice(1).map(Number);
      ranges.push(to - from + 1);
      return new Response(bytes.subarray(from, to + 1), { status: 206 });
    });
    const about = await file.describe();
    assert.deepEqual([about.minzoom, about.maxzoom, about.attribution], [0, 14, ATTRIBUTION]);
    assert.ok(Math.abs(about.bounds[0] - 13.375) < 1e-6);
    for (const tile of [[0, 0, 0], [9, 275, 167], [14, 8802, 5373]]) assert.deepEqual(await file.tile(...tile), tileOf(...tile), `${tile}`);
    // Nothing is there, which is no mistake.
    assert.equal((await file.tile(14, 0, 0)).length, 0);
    assert.ok(ranges.reduce((sum, one) => sum + one, 0) < bytes.length + 16384 * 2, 'reads no more than it needs');
  }
});

test('what is no map file says so, and is asked for again', async () => {
  let count = 0;
  const answers = [new Response('<html>', { status: 206 }), new Response('no', { status: 403 }), new Response('all of it', { status: 200 }), new Response(mapFile(tileNumber).subarray(0, 16384), { status: 206 })];
  const file = new MapFile('https://maps.example/x.pmtiles', async () => answers[count++]);
  await assert.rejects(file.describe(), /no map file/);
  await assert.rejects(file.describe(), (error) => error.status === 403);
  await assert.rejects(file.describe(), /no parts/);
  assert.equal((await file.describe()).maxzoom, 14);
});

test('names are in the language of the user, else in letters that they read', () => {
  const beijing = { name: '北京市', 'name:zh': '北京市', 'name:zh-Hant': '北京', 'name:en': 'Beijing', name_en: 'Beijing', 'name:latin': 'Beijing' };
  assert.equal(nameOf(beijing, 'zh-Hans-CN'), '北京市');
  assert.equal(nameOf(beijing, 'zh-Hant-TW'), '北京');
  assert.equal(nameOf(beijing, 'en-GB'), 'Beijing');
  assert.equal(nameOf(beijing, 'fr'), 'Beijing');
  assert.equal(nameOf({ name: 'Αθήνα' }, 'fr'), 'Αθήνα');
});

test('every look has the same layers, and points of interest are those that the app wants', () => {
  const ids = (look) => layers(look).map(({ id }) => id);
  const all = ids({ language: 'zh' });
  assert.equal(new Set(all).size, all.length);
  assert.ok(all.includes(FIRST_NAME));
  assert.deepEqual(ids({ isDark: true, isMuted: true }), all);
  assert.notDeepEqual(layers({ isDark: true }), layers({}));
  assert.ok(!ids({ places: { only: [] } }).includes('places') && !ids({ places: { only: ['Museum'] } }).includes('airports'));
  const classes = Object.values(CATEGORIES).flatMap(([, ...one]) => one);
  assert.equal(new Set(classes).size, classes.length, 'no class is of two kinds');
  assert.deepEqual(placeOf('places', { class: 'museum' }), { kind: 'poi', category: 'Museum', color: '#b0609a' });
  assert.equal(placeOf('towns', {}).kind, 'territory');
  assert.equal(placeOf('water', {}), undefined);
});

/** What the renderer makes of an expression of a layer's, near by, for a point with these properties. */
function value(expression, properties) {
  if (!Array.isArray(expression)) return expression;
  const [name, ...rest] = expression;
  const of = (one) => value(one, properties);
  switch (name) {
    case 'literal': return rest[0];
    case 'get': return properties[rest[0]] ?? null;
    case 'has': return rest[0] in properties;
    case 'geometry-type': return 'Point';
    case 'zoom': return 20;
    case 'all': return rest.every(of);
    case '!': return !of(rest[0]);
    case '==': return of(rest[0]) === of(rest[1]);
    case '<=': return of(rest[0]) <= of(rest[1]);
    case 'in': return of(rest[1]).includes(of(rest[0]));
    case 'coalesce': return rest.map(of).find((one) => one !== null) ?? null;
    case 'case': return of(rest.find((_, index) => index % 2 === 1 && of(rest[index - 1])) ?? rest.at(-1));
    case 'match': {
      const given = of(rest[0]);
      for (let at = 1; at < rest.length - 1; at += 2) if ([rest[at]].flat().includes(given)) return of(rest[at + 1]);
      return of(rest.at(-1));
    }
    case 'step': {
      const given = of(rest[0]);
      let found = rest[1];
      for (let at = 2; at < rest.length; at += 2) if (given >= rest[at]) found = rest[at + 1];
      return of(found);
    }
    default: throw new Error(`What is ${name}?`);
  }
}

test('what is told as a point of interest is one that the app wants', () => {
  const points = [{}, { class: 'museum' }, { class: 'park' }, { subclass: 'library' }, { class: 'national_park' }].map((one) => ({ ...one, rank: 1, iata: 'TST' }));
  const looks = [{}, { only: [] }, { only: ['Museum'] }, { only: ['Park', 'Airport'] }, { without: ['Park'] }, { without: ['Airport', 'Library'] }];
  const seen = new Set();
  for (const places of looks) {
    for (const { id, filter } of layers({ places }).filter((layer) => TOUCHED.includes(layer.id))) {
      for (const point of points) {
        const told = placeOf(id, point);
        if (told?.kind !== 'poi' || !value(filter, point)) continue;
        seen.add(id);
        assert.ok(places.only ? places.only.includes(told.category) : !places.without?.includes(told.category), `${id} shows ${told.category} for ${JSON.stringify(places)}`);
      }
    }
  }
  assert.deepEqual(seen, new Set(['places', 'airports', 'park-names']));
  assert.ok(value(layers({ places: { only: ['Park'] } }).find(({ id }) => id === 'park-names').filter, points[0]));
});

test('the licenses of all that the map\'s library has in it go with it', async () => {
  const text = await readFile(new URL('../web/maplibre/THIRD_PARTY.txt', import.meta.url), 'utf8');
  for (const name of ['gl-matrix', 'bidi-js', 'zustand', 'murmurhash-js', 'earcut', 'kdbush', 'potpack', 'tinyqueue', 'pbf']) assert.ok(text.includes(name), name);
  assert.match(await readFile(new URL('../../valdi_swiftui/tools/stage_web.sh', import.meta.url), 'utf8'), /THIRD_PARTY\.txt/);
});

test('why there is no map is what happened, and not what the browser thinks of its network', async () => {
  Object.defineProperty(globalThis, 'navigator', { configurable: true, value: { onLine: true } });
  globalThis.document = { baseURI: 'https://app.example/' };
  const { reasonOf } = await import('../web/page_map.mjs');
  assert.equal(reasonOf(new TypeError('Failed to fetch')), 'offline');
  assert.equal(reasonOf({ status: 0 }), 'offline');
  for (const status of [403, 404, 500, 503]) assert.equal(reasonOf({ status }), 'refused', `${status}`);
});

test('a page loads nothing for its maps before there is one, and tells why one did not come', async () => {
  const page = new EventTarget();
  globalThis.window = page;
  Object.defineProperty(globalThis, 'navigator', { configurable: true, value: { onLine: true } });
  const { server, asked, answer, port } = await serve(0);
  globalThis.document = { baseURI: `http://127.0.0.1:${port}/app/` };
  const { Maps } = await import('../web/page_map.mjs');
  try {
    const maps = new Maps({ hold: () => 1 }, '/tiles.json');
    assert.deepEqual(asked, []);
    const open = async () => {
      const told = [];
      const end = new AbortController();
      const closed = maps.open({ language: 'en' }, { number: 5, signal: end.signal, tell: (event) => told.push(event) });
      for (let turn = 0; turn < 200 && !told.length; turn += 1) await new Promise((next) => { setTimeout(next, 10); });
      end.abort();
      await closed;
      return told[0];
    };
    answer.status = 503;
    assert.deepEqual([(await open()).state, (await open()).reason], ['failed', 'refused']);
    assert.deepEqual(new Set(asked), new Set(['/tiles.json']));
    assert.deepEqual(maps.draw({ map: 5, width: 10, height: 10 }), {});
    server.close();
    server.closeAllConnections();
    assert.equal((await open()).reason, 'offline');
  } finally { server.close(); }
});
