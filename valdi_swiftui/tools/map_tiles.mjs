// A small world of our own as a source of maps, in the format that the web's maps have: for checks that ask nobody else for tiles, and to show that a page
// may have its maps from anywhere.
//
//   node valdi_swiftui/tools/map_tiles.mjs [port]          serves it until it is stopped:
//       /tiles.json      a description (TileJSON) of vector tiles in the OpenMapTiles schema, at /<z>/<x>/<y>.pbf
//       /map.pmtiles     the same in one file, read by ranges
//       /linked.json     a whole style whose tiles are described elsewhere
//       /style.json      a whole style with nothing but the marks of MARKS in it, each a round spot of 12 points
//
//   tileOf(z, x, y) -> bytes; mapFile() -> bytes of the PMTiles file; serve(port) -> { server, asked, answer }
//       `answer.status` other than 200 is what the server says to everything, `answer.tiles` what it says to tiles, and `isMute` and `tilesAreMute` have
//       it say nothing at all

import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { gzipSync } from 'node:zlib';

/** What a check looks for: the same places are in the demo's page. */
export const MARKS = [[13.405, 52.52], [13.399, 52.517], [13.412, 52.524]];
const BOUNDS = [13.375, 52.5, 13.435, 52.54];
const LAST = 14;
export const ATTRIBUTION = '<a href="https://example.com/rights">&copy; Testland Survey</a> &amp; <script>alert(1)</script><b>friends</b>';

// MARK: The tile format: Mapbox Vector Tile 2, a protocol buffer

const varint = (value) => {
  const bytes = [];
  let rest = BigInt(value);
  do {
    bytes.push(Number(rest & 127n) | (rest > 127n ? 128 : 0));
    rest >>= 7n;
  } while (rest > 0n);
  return bytes;
};
const field = (number, bytes) => [...varint((number << 3) | 2), ...varint(bytes.length), ...bytes];
const zigzag = (value) => (value < 0 ? -2 * value - 1 : 2 * value);
const utf8 = (text) => [...new TextEncoder().encode(text)];
const EXTENT = 4096;

/** `kind` is 1 for points, 2 for lines, 3 for areas; paths are in the units of the tile. */
function geometry(kind, paths) {
  const commands = [];
  let [x, y] = [0, 0];
  const to = ([a, b]) => {
    commands.push(zigzag(a - x), zigzag(b - y));
    [x, y] = [a, b];
  };
  for (const path of paths) {
    commands.push(1 | (1 << 3));
    to(path[0]);
    if (kind === 1) continue;
    commands.push(2 | ((path.length - 1) << 3));
    path.slice(1).forEach(to);
    if (kind === 3) commands.push(7 | (1 << 3));
  }
  return commands.flatMap(varint);
}
export function encode(layers) {
  return Uint8Array.from(Object.entries(layers).filter(([, features]) => features.length).flatMap(([name, features]) => {
    const [keys, values] = [[], []];
    const index = (list, value) => (list.includes(value) ? list.indexOf(value) : list.push(value) - 1);
    const encoded = features.flatMap(({ kind, paths, properties }) => {
      const tags = Object.entries(properties).flatMap(([key, value]) => [index(keys, key), index(values, value)]);
      return field(2, [...field(2, tags.flatMap(varint)), ...varint(3 << 3), kind, ...field(4, geometry(kind, paths))]);
    });
    const value = (one) => field(4, typeof one === 'string' ? field(1, utf8(one)) : [...varint(5 << 3), ...varint(one)]);
    return field(3, [...varint(15 << 3), 2, ...field(1, utf8(name)), ...encoded, ...keys.flatMap((key) => field(3, utf8(key))), ...values.flatMap(value), ...varint(5 << 3), ...varint(EXTENT)]);
  }));
}

// MARK: The world

const y01 = (latitude) => 0.5 - Math.asinh(Math.tan((latitude * Math.PI) / 180)) / (2 * Math.PI);
const x01 = (longitude) => (longitude + 180) / 360;

const names = (zh, en, de = en) => ({ name: de, 'name:zh': zh, 'name:en': en, name_en: en, 'name:de': de, 'name:latin': de });
const box = (w, s, e, n) => [[w, n], [e, n], [e, s], [w, s]];

/** Of the whole world: { layer, kind, at (longitude and latitude), properties, minzoom }. Areas are boxes. */
function world() {
  const all = [];
  const add = (layer, kind, at, properties = {}, minzoom = 0) => all.push({ layer, kind, at, properties, minzoom });
  add('water', 3, box(-180, -85, -10, 85), { class: 'ocean' });
  add('water', 3, box(40, -85, 180, 85), { class: 'ocean' });
  add('water', 3, box(-10, -85, 40, 36), { class: 'ocean' });
  add('water_name', 1, [[-40, 20]], { class: 'ocean', ...names('西大洋', 'Western Ocean', 'Westmeer') });
  add('boundary', 2, [[20, 36], [20, 85]], { admin_level: 2, maritime: 0, disputed: 0 });
  add('place', 1, [[10, 50]], { class: 'country', rank: 1, ...names('测试国', 'Testland') });
  add('place', 1, [[30, 50]], { class: 'country', rank: 1, ...names('东邻国', 'Eastland') });
  add('place', 1, [[13.405, 52.5185]], { class: 'city', rank: 1, ...names('测试城', 'Testville', 'Teststadt') });
  add('landuse', 3, box(13.36, 52.49, 13.45, 52.55), { class: 'residential' }, 4);
  // A river through the town, a park, streets, and houses between them.
  add('water', 3, box(13.33, 52.5205, 13.48, 52.5215), { class: 'river' }, 9);
  add('park', 3, box(13.3885, 52.5145, 13.3965, 52.5195), { class: 'park' }, 9);
  add('park', 1, [[13.3925, 52.517]], { class: 'park', rank: 1, ...names('中央公园', 'Central Park', 'Stadtpark') }, 9);
  const zh = '零一二三四五六七八九';
  for (let i = 0; i <= 16; i += 1) {
    const [x, y] = [13.381 + i * 0.003, 52.504 + i * 0.002];
    const kind = i === 8 ? 'motorway' : i % 4 === 0 ? 'primary' : i % 2 === 0 ? 'secondary' : 'minor';
    const from = { motorway: 5, primary: 7, secondary: 9, minor: 12 }[kind];
    if (y < 52.5205 || y > 52.5215) {
      add('transportation', 2, [[13.375, y], [13.435, y]], { class: kind }, from);
      add('transportation_name', 2, [[13.375, y], [13.435, y]], { class: kind, ...names(`${zh[i % 10]}号大街`, `Street ${i}`, `Straße ${i}`) }, 13);
    }
    add('transportation', 2, [[x, 52.5], [x, 52.54]], { class: kind, ...(kind !== 'minor' && { brunnel: '' }) }, from);
    add('transportation_name', 2, [[x, 52.5], [x, 52.54]], { class: kind, ...names(`${zh[i % 10]}号路`, `Avenue ${i}`, `Allee ${i}`) }, 13);
    for (let j = 0; j < 17; j += 1) {
      const south = 52.504 + j * 0.002;
      if (i === 16 || (south > 52.518 && south < 52.522) || (x > 13.386 && x < 13.396 && south > 52.513 && south < 52.519)) continue;
      add('building', 3, box(x + 0.0005, south + 0.0004, x + 0.0013, south + 0.0016), { render_height: 12 + ((i * 7 + j * 5) % 6) * 9, render_min_height: 0 }, 13);
      add('building', 3, box(x + 0.0017, south + 0.0004, x + 0.0026, south + 0.0012), { render_height: 9 + ((i * 3 + j * 11) % 5) * 7, render_min_height: 0 }, 13);
    }
  }
  add('transportation', 2, [[13.33, 52.5125], [13.48, 52.5285]], { class: 'rail' }, 9);
  add('poi', 1, [[13.4082, 52.5172]], { class: 'museum', subclass: 'museum', rank: 1, ...names('测试博物馆', 'Test Museum', 'Testmuseum') }, 12);
  add('poi', 1, [[13.4015, 52.5232]], { class: 'cafe', subclass: 'cafe', rank: 2, ...names('河边咖啡', 'River Café') }, 12);
  add('poi', 1, [[13.4115, 52.5192]], { class: 'railway', subclass: 'station', rank: 1, ...names('中央车站', 'Central Station', 'Hauptbahnhof') }, 12);
  add('poi', 1, [[13.4022, 52.5148]], { class: 'lodging', subclass: 'hotel', rank: 3, ...names('大酒店', 'Grand Hotel') }, 12);
  return all;
}
let everything;

/** The tile as a map's server gives it. */
export function tileOf(z, x, y) {
  everything ??= world();
  const layers = {};
  const count = 2 ** z;
  const place = ([longitude, latitude]) => [(x01(longitude) * count - x) * EXTENT, (y01(latitude) * count - y) * EXTENT];
  // A little more than the tile, so that nothing ends at its edge.
  const [low, high] = [-64, EXTENT + 64];
  const into = (value) => Math.round(Math.min(Math.max(value, low), high));
  for (const { layer, kind, at, properties, minzoom } of everything) {
    if (z < Math.min(minzoom, LAST)) continue;
    const points = at.map(place);
    const [across, down] = [points.map(([a]) => a), points.map(([, b]) => b)];
    if (Math.max(...across) < low || Math.min(...across) > high || Math.max(...down) < low || Math.min(...down) > high) continue;
    let paths;
    if (kind === 1) {
      if (points[0].some((value) => value < 0 || value >= EXTENT)) continue;
      paths = [points[0].map(Math.round)].map((point) => [point]);
    } else if (kind === 3) {
      paths = [points.map((point) => point.map(into))];
      if (new Set(paths[0].map(([a]) => a)).size < 2 || new Set(paths[0].map(([, b]) => b)).size < 2) continue;
    } else {
      paths = clip(points, low, high);
      if (!paths) continue;
    }
    (layers[layer] ??= []).push({ kind, paths, properties });
  }
  return encode(layers);
}
/** A line of two points, as much of it as is in the box. */
function clip([a, b], low, high) {
  let [from, to] = [0, 1];
  for (const axis of [0, 1]) {
    const way = b[axis] - a[axis];
    if (way === 0) continue;
    const ends = [(low - a[axis]) / way, (high - a[axis]) / way].sort((one, other) => one - other);
    [from, to] = [Math.max(from, ends[0]), Math.min(to, ends[1])];
  }
  if (from >= to) return undefined;
  const at = (part) => [0, 1].map((axis) => Math.round(a[axis] + (b[axis] - a[axis]) * part));
  return [[at(from), at(to)]];
}

// MARK: One file

/** All tiles of the town, and those above it. `perLeaf` entries are in a directory of their own; without it all are in the first. */
export function mapFile(tileNumber, perLeaf = 0) {
  const tiles = [];
  for (let z = 0; z <= LAST; z += 1) {
    const [west, north, east, south] = [x01(BOUNDS[0]), y01(BOUNDS[3]), x01(BOUNDS[2]), y01(BOUNDS[1])].map((value) => Math.floor(value * 2 ** z));
    for (let x = west; x <= east; x += 1) for (let y = north; y <= south; y += 1) tiles.push({ number: tileNumber(z, x, y), bytes: gzipSync(tileOf(z, x, y)) });
  }
  tiles.sort((a, b) => a.number - b.number);
  let offset = 0;
  const entries = tiles.map(({ number, bytes }) => {
    offset += bytes.length;
    return { number, run: 1, length: bytes.length, offset: offset - bytes.length };
  });
  const directory = (list) => gzipSync(Uint8Array.from([
    ...varint(list.length), ...list.flatMap(({ number }, index) => varint(number - (list[index - 1]?.number ?? 0))), ...list.flatMap(({ run }) => varint(run)), ...list.flatMap(({ length }) => varint(length)),
    ...list.flatMap((entry, index) => varint(index > 0 && entry.offset === list[index - 1].offset + list[index - 1].length ? 0 : entry.offset + 1)),
  ]));
  const leaves = [];
  let root = entries;
  if (perLeaf) {
    root = [];
    let at = 0;
    for (let index = 0; index < entries.length; index += perLeaf) {
      const leaf = directory(entries.slice(index, index + perLeaf));
      root.push({ number: entries[index].number, run: 0, length: leaf.length, offset: at });
      leaves.push(leaf);
      at += leaf.length;
    }
  }
  const parts = [directory(root), gzipSync(JSON.stringify({ attribution: ATTRIBUTION, vector_layers: [] })), Buffer.concat(leaves), Buffer.concat(tiles.map(({ bytes }) => bytes))];
  const header = Buffer.alloc(127);
  header.write('PMTiles', 0, 'latin1');
  header[7] = 3;
  let at = 127;
  parts.forEach((part, index) => {
    header.writeBigUInt64LE(BigInt(at), 8 + index * 16);
    header.writeBigUInt64LE(BigInt(part.length), 16 + index * 16);
    at += part.length;
  });
  [header[97], header[98], header[99], header[100], header[101]] = [2, 2, 1, 0, LAST];
  BOUNDS.forEach((value, index) => header.writeInt32LE(Math.round(value * 1e7), 102 + index * 4));
  return Buffer.concat([header, ...parts]);
}

// MARK: Its server

export async function serve(port = 0, tileNumber = undefined) {
  const asked = [];
  // `isMute`: it takes what it is asked for, and says nothing. `tilesAreMute`: of tiles alone.
  const answer = { status: 200, tiles: 200, isMute: false, tilesAreMute: false };
  const file = tileNumber && mapFile(tileNumber, 20);
  const server = createServer((request, response) => {
    const path = new URL(request.url, 'http://x').pathname;
    const say = (status, type, body = '', more = {}) => {
      response.writeHead(status, { 'access-control-allow-origin': '*', 'access-control-allow-headers': 'range', 'access-control-expose-headers': 'content-range', 'cache-control': 'no-store', 'content-type': type, ...more });
      response.end(body);
    };
    if (request.method === 'OPTIONS') return say(204, 'text/plain');
    asked.push(path);
    if (answer.isMute) return undefined;
    if (answer.status !== 200) return say(answer.status, 'text/plain', 'no');
    const base = `http://${request.headers.host}`;
    const tile = /^\/(\d+)\/(\d+)\/(\d+)\.pbf$/.exec(path)?.slice(1).map(Number);
    if (tile && answer.tilesAreMute) return undefined;
    if (tile) return answer.tiles === 200 ? say(200, 'application/x-protobuf', tileOf(...tile)) : say(answer.tiles, 'text/plain', 'no');
    // The renderer asks for the tiles of a whole style as they are written there, so those have the server's name.
    if (path === '/tiles.json' || path === '/named.json') return say(200, 'application/json', JSON.stringify({ tilejson: '3.0.0', tiles: [`${path === '/named.json' ? base : ''}/{z}/{x}/{y}.pbf`], minzoom: 0, maxzoom: LAST, attribution: ATTRIBUTION }));
    // A style that says where to ask for its tiles, and whose they are is said there.
    if (path === '/linked.json') {
      return say(200, 'application/json', JSON.stringify({ version: 8, sources: { town: { type: 'vector', url: `${base}/named.json` } }, layers: [{ id: 'ground', type: 'background', paint: { 'background-color': '#ffffff' } },
        { id: 'water', type: 'fill', source: 'town', 'source-layer': 'water', paint: { 'fill-color': '#0000ff' } }] }));
    }
    if (path === '/style.json') {
      const data = { type: 'FeatureCollection', features: MARKS.map((coordinates) => ({ type: 'Feature', properties: {}, geometry: { type: 'Point', coordinates } })) };
      return say(200, 'application/json', JSON.stringify({ version: 8, sources: { marks: { type: 'geojson', data, attribution: 'Marks' } }, layers: [{ id: 'ground', type: 'background', paint: { 'background-color': '#ffffff' } },
        { id: 'marks', type: 'circle', source: 'marks', paint: { 'circle-radius': 6, 'circle-color': '#ff00ff', 'circle-pitch-scale': 'viewport' } }] }), { base });
    }
    const range = /^bytes=(\d+)-(\d+)$/.exec(request.headers.range ?? '');
    if (path === '/map.pmtiles' && file) return range ? say(206, 'application/octet-stream', file.subarray(+range[1], +range[2] + 1), { 'content-range': `bytes ${range[1]}-${range[2]}/${file.length}` }) : say(200, 'application/octet-stream', file);
    return say(404, 'text/plain', 'nothing');
  });
  await new Promise((ready) => server.listen(port, '127.0.0.1', ready));
  return { server, asked, answer, port: server.address().port };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { tileNumber } = await import('../../valdi_glass/web/page_map_file.mjs');
  const { port } = await serve(+process.argv[2] || 8790, tileNumber);
  console.log(`http://127.0.0.1:${port}/tiles.json`);
}
