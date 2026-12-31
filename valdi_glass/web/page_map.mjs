// Maps, as a service of the page (page_services.mjs): it draws the ground of a map, from tiles, into a picture that the app shows under
// what it lays over it. The app says from where the map is seen, picture by picture; nothing here moves it, and it hears no finger.
//
//   new Maps(pictures, address)     `address` is where the map comes from; empty for OpenFreeMap. It may be
//                                     a description of tiles (TileJSON) in the OpenMapTiles schema,
//                                     a file with such tiles (its name ends in .pmtiles, see page_map_file.mjs),
//                                     or a whole style (it has `layers`), which is shown as it is.
//     open(look, call)                a map, for as long as the call goes on. Tells { state }, each time that it changes:
//                                       'ready'    with `attribution`, [{ text, url }], which must be seen on the map
//                                       'failed'   with `reason` and `message`: nothing can be shown. It tries again by itself, unless it is 'unable'
//                                       'credits'  with `attribution`: whose data it is, when more is known of that than there was at first
//                                       'slow'     the source has not answered for a while; 'whole' says that all is there
//                                       'partial'  with `reason`: some tiles did not come. They are asked for again by itself; 'whole' says that they are there
//                                       'changed'  there is more to draw than was drawn last
//                                       'idle'     all of it is drawn
//                                     `reason` is 'offline', 'refused' (the server answered something else than a map), 'address' (the page names no address
//                                     that can be asked) or 'unable' (this browser cannot)
//     draw({ map, width, height, scale, longitude, latitude, zoom, heading, pitch })   the picture, at once; without one until it is ready.
//                                     `map` is the number of the call, `zoom` counts from a world that is 512 points across, `heading` is where the top looks
//     dress({ map, ...look })         another look: { language, isDark, isMuted, hasHighBuildings, isStill, places } as in page_map_style.mjs
//     shapes({ map, steps })          what an app lays on the ground, from the lowest to the highest: { above: 'roads' | 'names', fill: { shapes } }
//                                     or { above, line: { cap, join, miter, dash, width, shapes } }, where `dash` counts in widths and all shapes of a line
//                                     with dashes have its `width`, each shape { color: [r, g, b, a] from 0 to 1, width, points: [[[longitude, latitude], …], …] }
//     feature({ map, x, y })          what of the map itself is at a point: { kind, name, longitude, latitude, category, color }, or null
//
// A browser lets a page have a few contexts of WebGL at a time, and takes the oldest away when there are more. So only so many maps have a renderer; one
// that rests gives its own to one that needs it, and is seen by its last picture until it is to look different.
//
// Drawn by MapLibre GL JS (maplibre/, BSD-3-Clause), which is loaded together with the first map: a page without one loads nothing.

import { MapFile } from './page_map_file.mjs';
import { Reply } from './page_services.mjs';
import { BUILDINGS, FIRST_NAME, SOURCE, TOUCHED, dot, layers, nameOf, placeOf } from './page_map_style.mjs';

/** Vector tiles of the whole world, for everybody and without a key: https://openfreemap.org */
export const OPEN_MAP = 'https://tiles.openfreemap.org/planet';
/** The renderer's own, which is as Apple's cameras see. */
const ANGLE = 30;
const RETRY_MS = [5000, 15000, 60000];
/** After so long without an answer the user is told that it takes its time, and then that nobody answers. */
const SLOW_MS = 4000;
const PATIENCE_MS = 20000;
/** How many maps have a renderer at a time. Browsers allow 16 contexts on a page, and the app's own picture is one too. */
export const RENDERERS = 8;
/** A picture is on the screen by then. */
const SHOWN_MS = 300;

/** Who has a renderer, and who waits for one. */
class Room {
  constructor() { Object.assign(this, { _in: new Set(), _waiting: new Map() }); }
  /** Resolves once there is one for the map. */
  enter(map) {
    return new Promise((go) => {
      this._waiting.set(map, go);
      this.serve();
    });
  }
  leave(map) {
    this._waiting.delete(map);
    if (this._in.delete(map)) this.serve();
  }
  serve() {
    clearTimeout(this._later);
    for (const [map, go] of this._waiting) {
      if (this._in.size >= RENDERERS) {
        const resting = [...this._in].filter((one) => one.isResting).sort((a, b) => a.drawnAt - b.drawnAt)[0];
        if (!resting) return;
        const left = resting.drawnAt + SHOWN_MS - performance.now();
        if (left > 0) {
          this._later = setTimeout(() => this.serve(), left);
          return;
        }
        this._in.delete(resting);
        resting.giveWay();
      }
      this._waiting.delete(map);
      this._in.add(map);
      go();
    }
  }
}

let renderer;
/** One of a kind for the page, and asked for again if it did not come. */
function loadRenderer() {
  renderer ??= import('./maplibre/maplibre-gl.mjs').catch((error) => {
    renderer = undefined;
    throw Object.assign(new Error(error.message), { reason: navigator.onLine === false ? 'offline' : 'refused' });
  });
  return renderer;
}

export class Maps {
  constructor(pictures, address = '') {
    Object.assign(this, { _pictures: pictures, _address: address.trim() || OPEN_MAP, _open: new Map(), _room: new Room() });
  }

  open(look, call) {
    const map = new Ground(this._address, this._room, look, (event) => call.tell(event));
    this._open.set(call.number, map);
    return new Promise((closed) => {
      call.signal.addEventListener('abort', () => {
        this._open.delete(call.number);
        map.close();
        closed(null);
      });
    });
  }
  draw({ map, ...view }) {
    const canvas = this._open.get(map)?.draw(view);
    // The canvas itself is the picture: it goes to the screen before anything else is drawn on it.
    return canvas ? new Reply({}, { picture: this._pictures.hold(canvas) }) : {};
  }
  dress({ map, ...look }) { this._open.get(map)?.dress(look); }
  shapes({ map, steps }) { this._open.get(map)?.lay(steps); }
  feature({ map, x, y }) { return this._open.get(map)?.feature(x, y) ?? null; }
}

const css = ([red, green, blue, opacity]) => `rgba(${[red, green, blue].map((one) => Math.round(one * 255)).join(',')},${opacity})`;
/** An answer with a number came from a server. Without one there was none: the renderer says 0 of that, and a browser throws a TypeError. */
export function reasonOf(error) {
  if (error?.reason) return error.reason;
  if (error?.status > 0) return 'refused';
  return error?.status === 0 || navigator.onLine === false || error instanceof TypeError || error?.name === 'TimeoutError' ? 'offline' : 'refused';
}
function urlOf(address) {
  let url;
  try { url = new URL(address, document.baseURI); } catch { /* It is none. */ }
  if (!/^(https?|blob|data):$/.test(url?.protocol)) throw Object.assign(new Error(`"${address}" is no address of a map`), { reason: 'address' });
  return url;
}
/** What it runs has only so long. */
async function within(ms, signal, run) {
  const end = new AbortController();
  const stop = () => end.abort(signal.reason);
  signal.addEventListener('abort', stop);
  const clock = setTimeout(() => end.abort(new DOMException('Nobody answers', 'TimeoutError')), ms);
  try {
    return await Promise.race([run(end.signal), new Promise((_, no) => { end.signal.addEventListener('abort', () => no(end.signal.reason)); })]);
  } finally {
    clearTimeout(clock);
    signal.removeEventListener('abort', stop);
  }
}
const sameView = (a, b) => Boolean(a && b) && Object.keys(b).every((key) => a[key] === b[key]);

/** What an attribution says and where its links go: it comes from a server, and is shown as text. */
export function readAttribution(html) {
  const parts = [];
  const add = (text, url) => { if (text.trim()) parts.push({ text: text.replace(/\s+/g, ' ').trim(), ...(url && { url }) }); };
  const visit = (node) => {
    if (node.nodeType === 3) return add(node.data);
    const url = node.nodeName === 'A' ? node.getAttribute('href') : '';
    if (/^https?:/.test(url ?? '')) return add(node.textContent, url);
    return node.childNodes.forEach(visit);
  };
  visit(new DOMParser().parseFromString(html, 'text/html').body);
  return parts;
}

class Ground {
  /** When it was drawn last, and whether that was all of it. */
  drawnAt = 0;
  isResting = false;
  _steps = [];
  _laid = [];
  _dashed = [];
  /** Tiles that did not come, by the names of their sources. */
  _missing = new Map();
  _missed = false;
  /** Of each source whether a tile has come, and which the server does not have. */
  _answers = new Map();
  _tries = 0;
  _end = new AbortController();

  constructor(address, room, look, tell) {
    Object.assign(this, { _address: address, _room: room, _look: look, _tell: tell });
    window.addEventListener('online', () => this._tryAgain(), { signal: this._end.signal });
    this._start();
  }
  close() {
    this._end.abort();
    clearTimeout(this._retry);
    this._dropRenderer();
    this._room.leave(this);
  }
  /** Another map needs the renderer. The app keeps the last picture. */
  giveWay() {
    this._dropRenderer();
    [this._isAway, this._isStale] = [true, false];
  }
  _dropRenderer() {
    clearTimeout(this._quiet);
    this._quiet = undefined;
    const map = this._map;
    this._map = undefined;
    map?.remove();
    this._box?.remove();
    Object.assign(this, { isResting: false, _isWanted: false, _size: undefined, _view: undefined, _laid: [], _dashed: [] });
  }

  // MARK: Where it comes from

  async _start() {
    if (this._isStarting) return;
    this._isStarting = true;
    this._hear();
    const { signal } = this._end;
    try {
      const url = urlOf(this._address);
      const [library, found] = await within(PATIENCE_MS, signal, (stop) => Promise.all([loadRenderer(), this._found ?? this._find(url, stop)]));
      this._found = found;
      await this._room.enter(this);
      if (signal.aborted) return void this._room.leave(this);
      this._show(library, found);
    } catch (error) {
      if (signal.aborted) return;
      this._room.leave(this);
      const reason = reasonOf(error);
      this._tell({ state: 'failed', reason, message: String(error?.message ?? error) });
      // It would be the same address, and the same browser. One that could before may again.
      if (reason !== 'address' && (reason !== 'unable' || this._wasShown)) this._later();
    } finally {
      this._isStarting = false;
      if (!signal.aborted) this._hear();
    }
  }
  _later() {
    clearTimeout(this._retry);
    this._retry = setTimeout(() => this._tryAgain(), RETRY_MS[Math.min(this._tries, RETRY_MS.length - 1)]);
    this._tries += 1;
  }
  _tryAgain() {
    clearTimeout(this._retry);
    if (!this._map) {
      if (!this._isAway) this._start();
    } else if (this._missed) {
      this._missed = false;
      for (const [id, tiles] of this._missing) {
        this._answers.delete(id);
        const source = this._map.getSource(id);
        // Each by its number: asked for all of a source, the renderer waits for those that did not come and asks nobody.
        if (source && tiles.length) this._map.refreshTiles(id, tiles);
        // It has not said yet where its tiles are.
        else if (source?.url) source.setUrl(source.url);
      }
      this._missing.clear();
      this._sayWhole = true;
      this._wantDraw();
    }
  }

  /** Whether all that was asked for has been answered. */
  _isAnswered() { return this._map ? Boolean(this._map.isStyleLoaded() && this._map.areTilesLoaded()) : !this._isStarting; }
  /** Counts the time without an answer from here on. */
  _hear() {
    clearTimeout(this._quiet);
    this._quiet = undefined;
    if (this._isAnswered()) return void this._sayIfWhole();
    const after = (ms, tell) => {
      this._quiet = setTimeout(() => {
        this._quiet = undefined;
        if (this._isAnswered()) return void this._sayIfWhole();
        if (this._missed) return;
        this._sayWhole = true;
        tell();
      }, ms);
    };
    after(SLOW_MS, () => {
      this._tell({ state: 'slow' });
      // Before there is a renderer, the time is up by itself, and one that waits for its turn waits for no server.
      if (this._map) after(PATIENCE_MS - SLOW_MS, () => this._tell({ state: 'partial', reason: 'offline' }));
    });
  }

  /** The style's source of tiles, or a whole style. */
  async _find({ href, pathname }, signal) {
    if (/\.pmtiles$/i.test(pathname)) {
      const file = new MapFile(href);
      const { attribution, minzoom, maxzoom, bounds } = await file.describe(signal);
      return { file, source: { type: 'vector', tiles: [`${protocolOf(file)}/{z}/{x}/{y}`], minzoom, maxzoom, bounds, attribution } };
    }
    const response = await fetch(href, { signal });
    if (!response.ok) throw Object.assign(new Error(`${href} answered ${response.status}`), { status: response.status });
    let found;
    try { found = await response.json(); } catch { throw Object.assign(new Error(`${href} describes no map`), { reason: 'refused' }); }
    if (Array.isArray(found.layers)) return { style: found };
    if (!Array.isArray(found.tiles)) throw Object.assign(new Error(`${href} describes no map`), { reason: 'refused' });
    const { minzoom, maxzoom, bounds, scheme, attribution } = found;
    const tiles = found.tiles.map((one) => new URL(one.replace(/[{}]/g, (brace) => (brace === '{' ? '%7B' : '%7D')), href).href.replace(/%7B/gi, '{').replace(/%7D/gi, '}'));
    return { source: Object.fromEntries(Object.entries({ type: 'vector', tiles, minzoom, maxzoom, bounds, scheme, attribution }).filter(([, value]) => value !== undefined)) };
  }

  // MARK: The renderer

  _sources() { return this._found.style ? this._found.style.sources ?? {} : { [SOURCE]: this._found.source }; }
  _style() {
    if (this._found.style) return this._found.style;
    return { version: 8, sources: this._sources(), layers: layers(this._look), transition: { duration: 0, delay: 0 } };
  }

  _show(library, found) {
    if (found.file) serve(library);
    // The renderer takes its size from an element. This one is there, and is never seen.
    this._box = document.createElement('div');
    this._box.setAttribute('aria-hidden', 'true');
    this._box.style.cssText = 'position:fixed;left:0;top:0;width:64px;height:64px;visibility:hidden;pointer-events:none;overflow:hidden';
    document.body.append(this._box);
    let map;
    try {
      map = new library.Map({ container: this._box, style: this._style(), interactive: false, attributionControl: false, trackResize: false, fadeDuration: this._look.isStill ? 0 : 200,
        maxPitch: 60, pixelRatio: 1, maxCanvasSize: [8192, 8192], canvasContextAttributes: { antialias: true, preserveDrawingBuffer: true },
        // The app keeps its camera within the world by itself.
        transformConstrain: (center, zoom) => ({ center, zoom }) });
    } catch (error) {
      this._box.remove();
      throw Object.assign(new Error(error.message), { reason: 'unable' });
    }
    map.setVerticalFieldOfView(ANGLE);
    // It draws when the app asks for a picture, and at no other time: what else it wants to draw, the app is told.
    map.triggerRepaint = () => this._wantDraw();
    map.on('error', ({ error, sourceId, tile }) => this._miss(error, sourceId, tile));
    map.on('sourcedata', ({ sourceId, sourceDataType, tile }) => {
      if (sourceDataType === 'metadata') this._sayCredits();
      if (tile) this._count(sourceId, tile);
    });
    map.on('idle', () => {
      this._sayIfWhole();
      if (!this._missed && !this._credits.length && !this._hasWarned) {
        this._hasWarned = true;
        console.warn(`[map] ${this._address} does not say whose data it is. If they are OpenStreetMap's, "© OpenStreetMap" must be seen on the map: put an attribution into its description.`);
      }
      this.isResting = !this._missed;
      // It may have taken long, and the app has yet to take the picture.
      this.drawnAt = performance.now();
      this._tell({ state: 'idle' });
      if (this.isResting) this._room.serve();
    });
    map.on('webglcontextlost', () => {
      if (this._map !== map) return;
      // The browser has taken it away, whatever for. What is on the screen stays, and is drawn anew as soon as there is another.
      this._dropRenderer();
      this._room.leave(this);
      this._later();
    });
    map.setMissingStyleImageResolver(async (id) => {
      const picture = dot(id);
      if (picture && !map.hasImage(id)) map.addImage(id, picture, { pixelRatio: 1 });
    });
    map.on('style.load', () => this._layAll());
    this._map = map;
    if (this._isAway) {
      this._isAway = false;
      this._tell({ state: 'changed' });
      return;
    }
    [this._tries, this._wasShown] = [0, true];
    this._credits = this._credit();
    this._tell({ state: 'ready', attribution: this._credits });
  }

  /** What the sources of the map say of whose data they are: in the style, or where that has them look for their tiles. */
  _credit() {
    const said = Object.entries(this._sources()).map(([id, source]) => this._map?.getSource(id)?.attribution ?? source.attribution);
    return [...new Set(said.filter(Boolean))].flatMap(readAttribution);
  }
  _sayCredits() {
    const credits = this._credit();
    if (JSON.stringify(credits) === JSON.stringify(this._credits)) return;
    this._credits = credits;
    this._tell({ state: 'credits', attribution: credits });
  }

  /** Several wishes for a picture are one, and none is told while one is being drawn: the app waits for that. */
  _wantDraw() {
    this.isResting = false;
    if (this._isWanted) return;
    this._isWanted = true;
    if (!this._isDrawing) queueMicrotask(() => this._tellWanted());
  }
  _tellWanted() { if (this._isWanted && (this._map || this._isAway)) this._tell({ state: 'changed' }); }

  _count(id, tile) {
    // What the app lays on the map comes from no server.
    if (this._laid.includes(id)) return;
    const answers = this._answers.get(id) ?? { hasCome: false, lacks: [] };
    this._answers.set(id, answers);
    // The renderer takes a tile that the server does not have for one with nothing in it. Only that has no index of what is in it.
    const isLoaded = tile.state === 'loaded';
    if (tile.state !== 'errored' && !isLoaded) return;
    if (!isLoaded || (this._map.getSource(id)?.type === 'vector' && !tile.latestFeatureIndex)) answers.lacks.push(tile.tileID.canonical);
    else answers.hasCome = true;
    this._hear();
  }
  /** A server that has nothing for a place where there is nothing says so. One that says it of every place has no map there. */
  _findsNothing() {
    const lacking = [...this._answers].filter(([, { hasCome, lacks }]) => !hasCome && lacks.length);
    for (const [id, { lacks }] of lacking) this._missing.set(id, lacks);
    return lacking.length > 0;
  }

  _miss(error, sourceId, tile) {
    if (error?.name === 'AbortError' || (tile && error?.status === 404)) return;
    if (sourceId === undefined && error?.status === undefined && !(error instanceof TypeError)) return void console.warn(`[map] ${error?.message}`);
    if (sourceId !== undefined) this._missing.set(sourceId, [...(this._missing.get(sourceId) ?? []), ...(tile ? [tile.tileID.canonical] : [])]);
    this._say(reasonOf(error));
  }
  _say(reason) {
    this._sayWhole = false;
    this.isResting = false;
    // Many tiles miss at once, which is one time that it tries again.
    if (this._missed) return;
    this._missed = true;
    this._tell({ state: 'partial', reason });
    this._later();
  }

  draw(view) {
    const { width, height, scale, longitude, latitude, zoom, heading, pitch } = view;
    const map = this._map;
    if (!map) {
      // Its picture is still right, or it is time for a renderer again.
      if (this._isAway && (this._isStale || !sameView(this._last, view))) this._start();
      return undefined;
    }
    if (!map.style || width < 1 || height < 1) return undefined;
    this._isDrawing = true;
    try {
      const size = `${width} ${height} ${scale}`;
      if (size !== this._size) {
        this._size = size;
        Object.assign(this._box.style, { width: `${width}px`, height: `${height}px` });
        map.setPixelRatio(scale);
        map.resize();
      }
      // The renderer has more to draw after each word about its camera, also when that is where it was.
      if (!sameView(this._view, view)) {
        [this._view, this._last, this.isResting] = [view, view, false];
        map.jumpTo({ center: [longitude, latitude], zoom, bearing: heading, pitch });
        this._measureDashes();
      }
      this._stand(pitch > 1);
      // All that was wished for is in this picture. What it leaves is wished for again.
      this._isWanted = false;
      map.redraw();
    } finally { this._isDrawing = false; }
    this.drawnAt = performance.now();
    if (this._quiet === undefined) this._hear();
    if (this._isWanted) queueMicrotask(() => this._tellWanted());
    return map.getCanvas();
  }
  _sayIfWhole() {
    if (this._missed || !this._map?.areTilesLoaded()) return;
    if (this._findsNothing()) return void this._say('refused');
    if (!this._sayWhole) return;
    [this._sayWhole, this._tries] = [false, 0];
    this._tell({ state: 'whole' });
  }
  /** Buildings stand up when the map is seen from the side. */
  _stand(isLeaning) {
    const stands = isLeaning && this._look.hasHighBuildings !== false;
    const map = this._map;
    if (this._found.style || !map.getLayer(BUILDINGS.high) || (map.getLayoutProperty(BUILDINGS.high, 'visibility') === 'visible') === stands) return;
    map.setLayoutProperty(BUILDINGS.high, 'visibility', stands ? 'visible' : 'none');
    map.setLayoutProperty(BUILDINGS.flat, 'visibility', stands ? 'none' : 'visible');
  }

  dress(look) {
    this._look = look;
    if (!this._map) return this._ask();
    if (this._found.style) return;
    // Another style takes away what it does not have.
    this._laid = [];
    this._map.setStyle(this._style(), { diff: true });
    this._layAll();
    this._wantDraw();
  }

  // MARK: What an app lays on it

  lay(steps) {
    this._steps = steps;
    if (!this._map) return this._ask();
    this._layAll();
  }
  /** Its last picture is not right any more. */
  _ask() {
    if (!this._isAway) return;
    this._isStale = true;
    this._wantDraw();
  }
  _layAll() {
    const map = this._map;
    if (!map?.style?._loaded) return;
    for (const id of this._laid ?? []) {
      if (map.getLayer(id)) map.removeLayer(id);
      if (map.getSource(id)) map.removeSource(id);
    }
    const first = map.getLayer(FIRST_NAME) ? FIRST_NAME : map.getStyle().layers.find(({ type }) => type === 'symbol')?.id;
    this._dashed = [];
    this._laid = this._steps.map(({ above, fill, line }, index) => {
      const id = `app-${index}`;
      const { shapes } = fill ?? line;
      map.addSource(id, { type: 'geojson', tolerance: 0.2, data: { type: 'FeatureCollection', features: shapes.map(({ points, color, width }) => ({ type: 'Feature',
        properties: { color: css(color), width }, geometry: fill ? { type: 'Polygon', coordinates: points } : { type: 'MultiLineString', coordinates: points } })) } });
      const isDashed = line?.dash?.length > 0;
      if (isDashed) this._dashed.push({ id, dash: line.dash, width: line.width });
      map.addLayer(fill ? { id, type: 'fill', source: id, paint: { 'fill-color': ['get', 'color'], 'fill-antialias': true } }
        : { id, type: 'line', source: id, layout: { 'line-cap': line.cap, 'line-join': line.join, 'line-miter-limit': line.miter },
          paint: { 'line-color': ['get', 'color'], 'line-width': isDashed ? line.width : ['get', 'width'], ...(isDashed && { 'line-dasharray': line.dash, 'line-width-transition': { duration: 0, delay: 0 } }) } }, above === 'names' ? undefined : first);
      return id;
    });
    this._measureDashes();
  }
  /** The renderer has dashes grow with the ground until the next whole zoom. It goes by the width that the line has at the whole zoom before, and by the
   *  dashes that it has there, a zoom less and a zoom more: said so, they are as long on the screen as the app wants them, at every zoom. */
  _measureDashes() {
    if (!this._view || !this._dashed.length) return;
    const { zoom } = this._view;
    const whole = Math.floor(zoom);
    const grown = 2 ** (zoom - Math.max(whole, 0));
    for (const { id, dash, width } of this._dashed) {
      const times = (by) => ['literal', dash.map((one) => one * by)];
      this._map.setPaintProperty(id, 'line-width', zoom === whole ? width : ['step', ['zoom'], width / grown, (whole + zoom) / 2, width], { validate: false });
      this._map.setPaintProperty(id, 'line-dasharray', ['step', ['zoom'], times(0.5), whole, times(1), whole + 1, times(2)], { validate: false });
    }
  }

  feature(x, y) {
    const map = this._map;
    // Whoever touches a map wants something of it.
    if (!map) this._ask();
    if (!map || this._found.style) return null;
    const reach = 12;
    const touched = TOUCHED.filter((id) => map.getLayer(id));
    for (const { layer, properties, geometry } of map.queryRenderedFeatures([[x - reach, y - reach], [x + reach, y + reach]], { layers: touched })) {
      const place = placeOf(layer.id, properties);
      const name = nameOf(properties, this._look.language);
      if (place && name && geometry.type === 'Point') return { ...place, name, longitude: geometry.coordinates[0], latitude: geometry.coordinates[1] };
    }
    return null;
  }
}

// The renderer asks for the tiles of a map file by an address of its own kind, and hears which file that is.
const files = [];
function protocolOf(file) {
  const known = files.findIndex(({ _url }) => _url === file._url);
  return `map-file://${known < 0 ? files.push(file) - 1 : known}`;
}
let isServing = false;
function serve(library) {
  if (isServing) return;
  isServing = true;
  library.addProtocol('map-file', async ({ url }, stop) => {
    const [, file, ...tile] = /^map-file:\/\/(\d+)\/(\d+)\/(\d+)\/(\d+)$/.exec(url).map(Number);
    return { data: await files[file].tile(...tile, stop.signal) };
  });
}
