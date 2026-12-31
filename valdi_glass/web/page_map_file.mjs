// A map in one file (PMTiles, version 3): all tiles of an area, of which a page reads the few that it shows, by ranges of bytes. Whoever
// has such a file on a server of their own needs no other for their maps.
//
//   const file = new MapFile(url, fetch)
//     await describe(signal) -> { tiles, minzoom, maxzoom, bounds, attribution }   like TileJSON
//     await tile(z, x, y, signal) -> Uint8Array                                    unpacked; empty where the file has none
//     tileNumber(z, x, y)                                                          along the curve that the file is laid out by

const HEADER = 127;
/** What a file begins with: its header, and mostly the first directory. */
const START = 16384;
const VECTOR = 1;
/** Of directories that lead to tiles. The file of the whole world has thousands. */
const KEPT = 64;

export class MapFile {
  constructor(url, get = (...all) => fetch(...all)) {
    Object.assign(this, { _url: url, _get: get, _head: undefined, _directories: new Map() });
  }

  async describe(signal) {
    const head = await this._begin(signal);
    const about = JSON.parse(new TextDecoder().decode(await unpack(await this._part(head.meta, signal), head.packing)));
    return { minzoom: head.least, maxzoom: head.most, bounds: head.bounds, attribution: about.attribution, vector_layers: about.vector_layers };
  }

  async tile(z, x, y, signal) {
    const head = await this._begin(signal);
    const number = tileNumber(z, x, y);
    let where = head.root;
    // A directory leads to a tile or to a directory of a part of them, three deep at most.
    for (let depth = 0; depth < 4; depth += 1) {
      const entry = find(await this._directory(where, signal), number);
      if (!entry) return new Uint8Array();
      if (entry.run > 0) return unpack(await this._part({ offset: head.data.offset + entry.offset, length: entry.length }, signal), head.tilePacking);
      where = { offset: head.leaves.offset + entry.offset, length: entry.length };
    }
    throw new Error(`${this._url} is damaged`);
  }

  _begin(signal) {
    // One that failed is asked for again.
    this._head ??= this._readHead(signal).catch((error) => { this._head = undefined; throw error; });
    return this._head;
  }
  async _readHead(signal) {
    const start = await this._range(0, START, signal);
    if (start.length < HEADER || new TextDecoder().decode(start.subarray(0, 7)) !== 'PMTiles' || start[7] !== 3) throw new Error(`${this._url} is no map file (PMTiles 3)`);
    const view = new DataView(start.buffer, start.byteOffset, start.byteLength);
    const part = (at) => ({ offset: Number(view.getBigUint64(at, true)), length: Number(view.getBigUint64(at + 8, true)) });
    if (view.getUint8(99) !== VECTOR) throw new Error(`${this._url} has pictures and no vector tiles`);
    this._start = start;
    return { root: part(8), meta: part(24), leaves: part(40), data: part(56), packing: view.getUint8(97), tilePacking: view.getUint8(98),
      least: view.getUint8(100), most: view.getUint8(101), bounds: [102, 106, 110, 114].map((at) => view.getInt32(at, true) / 1e7) };
  }

  _directory(where, signal) {
    const known = this._directories.get(where.offset);
    if (known) return known;
    const reading = this._begin(signal).then(async (head) => entries(await unpack(await this._part(where, signal), head.packing)));
    this._directories.set(where.offset, reading);
    reading.catch(() => this._directories.delete(where.offset));
    if (this._directories.size > KEPT) this._directories.delete(this._directories.keys().next().value);
    return reading;
  }

  async _part({ offset, length }, signal) {
    if (this._start && offset + length <= this._start.length) return this._start.subarray(offset, offset + length);
    return this._range(offset, length, signal);
  }
  async _range(offset, length, signal) {
    if (length === 0) return new Uint8Array();
    const response = await this._get(this._url, { headers: { range: `bytes=${offset}-${offset + length - 1}` }, signal });
    if (response.status === 206) return new Uint8Array(await response.arrayBuffer());
    if (response.ok) {
      response.body?.cancel?.();
      throw new Error(`The server of ${this._url} gives no parts of a file`);
    }
    throw Object.assign(new Error(`${this._url} answered ${response.status}`), { status: response.status });
  }
}

/** Every tile of every zoom has a number: those of a zoom follow a Hilbert curve, after all of the zooms before. */
export function tileNumber(z, x, y) {
  let number = 0;
  for (let level = 0; level < z; level += 1) number += 4 ** level;
  let [column, row] = [x, y];
  for (let side = 2 ** (z - 1); side >= 1; side /= 2) {
    const right = Math.floor(column / side) % 2;
    const down = Math.floor(row / side) % 2;
    number += side * side * ((3 * right) ^ down);
    // Each quarter is the curve once more, turned.
    [column, row] = [column % side, row % side];
    if (down === 0) {
      if (right === 1) [column, row] = [side - 1 - column, side - 1 - row];
      [column, row] = [row, column];
    }
  }
  return number;
}

function entries(bytes) {
  let at = 0;
  const next = () => {
    let [value, scale] = [0, 1];
    for (;;) {
      const byte = bytes[at];
      if (byte === undefined) throw new Error('A directory of the map file is cut off');
      at += 1;
      value += (byte & 127) * scale;
      if (byte < 128) return value;
      scale *= 128;
    }
  };
  const all = Array.from({ length: next() }, () => ({}));
  let number = 0;
  for (const entry of all) entry.number = number += next();
  for (const entry of all) entry.run = next();
  for (const entry of all) entry.length = next();
  all.forEach((entry, index) => {
    const offset = next();
    // None is said for one that follows the one before.
    entry.offset = offset === 0 && index > 0 ? all[index - 1].offset + all[index - 1].length : offset - 1;
  });
  return all;
}

/** The last entry that begins at the number or before, if the number is in it. */
function find(all, number) {
  let [low, high] = [0, all.length];
  while (low < high) {
    const middle = (low + high) >> 1;
    if (all[middle].number <= number) low = middle + 1;
    else high = middle;
  }
  const entry = all[low - 1];
  return entry && (entry.run === 0 || number < entry.number + entry.run) ? entry : undefined;
}

async function unpack(bytes, packing) {
  if (packing <= 1 || bytes.length === 0) return bytes;
  if (packing !== 2) throw new Error('The map file is packed in a way that browsers do not know: only gzip is one that they do');
  return new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer());
}
