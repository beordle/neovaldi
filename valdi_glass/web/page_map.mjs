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
//                                       'partial'  with `reason`: some tiles did not come. They are asked for again by itself; 'whole' says that they are there
//                                       'changed'  there is more to draw than was drawn last
//                                       'idle'     all of it is drawn
//                                     `reason` is 'offline', 'refused' (the server answered something else than a map) or 'unable' (this browser cannot)
//     draw({ map, width, height, scale, longitude, latitude, zoom, heading, pitch })   the picture, at once; without one until it is ready.
//                                     `map` is the number of the call, `zoom` counts from a world that is 512 points across, `heading` is where the top looks
//     dress({ map, ...look })         another look: { language, isDark, isMuted, hasHighBuildings, isStill, places } as in page_map_style.mjs
//     shapes({ map, steps })          what an app lays on the ground, from the lowest to the highest: { above: 'roads' | 'names', fill: { shapes } }
//                                     or { above, line: { cap, join, miter, dash, shapes } }, each shape { color: [r, g, b, a] from 0 to 1, width, points: [[[longitude, latitude], …], …] }
//     feature({ map, x, y })          what of the map itself is at a point: { kind, name, longitude, latitude, category, color }, or null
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
    Object.assign(this, { _pictures: pictures, _address: address.trim() || OPEN_MAP, _open: new Map() });
  }

  open(look, call) {
    const map = new Ground(this._address, look, (event) => call.tell(event));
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
const reasonOf = (error) => error?.reason ?? (error?.status ? 'refused' : navigator.onLine === false || error instanceof TypeError ? 'offline' : 'refused');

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
  constructor(address, look, tell) {
    Object.assign(this, { _address: new URL(address, document.baseURI).href, _look: look, _tell: tell, _steps: [], _missed: false, _missing: new Map(), _tries: 0, _end: new AbortController() });
    window.addEventListener('online', () => this._tryAgain(), { signal: this._end.signal });
    this._start();
  }
  close() {
    this._end.abort();
    clearTimeout(this._retry);
    this._map?.remove();
    this._box?.remove();
    this._map = undefined;
  }

  // MARK: Where it comes from

  async _start() {
    this._isStarting = true;
    try {
      const [library, found] = await Promise.all([loadRenderer(), this._find()]);
      if (this._end.signal.aborted) return;
      this._show(library, found);
    } catch (error) {
      if (this._end.signal.aborted) return;
      const reason = reasonOf(error);
      this._tell({ state: 'failed', reason, message: String(error?.message ?? error) });
      if (reason !== 'unable') this._later();
    } finally { this._isStarting = false; }
  }
  _later() {
    clearTimeout(this._retry);
    this._retry = setTimeout(() => this._tryAgain(), RETRY_MS[Math.min(this._tries, RETRY_MS.length - 1)]);
    this._tries += 1;
  }
  _tryAgain() {
    clearTimeout(this._retry);
    if (!this._map) {
      if (!this._isStarting) this._start();
    } else if (this._missed) {
      this._missed = false;
      // Each by its number: asked for all of a source, the renderer waits for those that did not come and asks nobody.
      for (const [id, tiles] of this._missing) if (this._map.getSource(id)) this._map.refreshTiles(id, tiles);
      this._missing.clear();
      this._sayWhole = true;
      this._wantDraw();
    }
  }

  /** The style's source of tiles, or a whole style. */
  async _find() {
    const { signal } = this._end;
    if (/\.pmtiles$/i.test(new URL(this._address).pathname)) {
      const file = new MapFile(this._address);
      const { attribution, minzoom, maxzoom, bounds } = await file.describe(signal);
      return { file, source: { type: 'vector', tiles: [`${protocolOf(file)}/{z}/{x}/{y}`], minzoom, maxzoom, bounds, attribution } };
    }
    const response = await fetch(this._address, { signal });
    if (!response.ok) throw Object.assign(new Error(`${this._address} answered ${response.status}`), { status: response.status });
    let found;
    try { found = await response.json(); } catch { throw Object.assign(new Error(`${this._address} describes no map`), { reason: 'refused' }); }
    if (Array.isArray(found.layers)) return { style: found };
    if (!Array.isArray(found.tiles)) throw Object.assign(new Error(`${this._address} describes no map`), { reason: 'refused' });
    const { minzoom, maxzoom, bounds, scheme, attribution } = found;
    const tiles = found.tiles.map((one) => new URL(one.replace(/[{}]/g, (brace) => (brace === '{' ? '%7B' : '%7D')), this._address).href.replace(/%7B/gi, '{').replace(/%7D/gi, '}'));
    return { source: Object.fromEntries(Object.entries({ type: 'vector', tiles, minzoom, maxzoom, bounds, scheme, attribution }).filter(([, value]) => value !== undefined)) };
  }

  // MARK: The renderer

  _style() {
    if (this._found.style) return this._found.style;
    return { version: 8, sources: { [SOURCE]: this._found.source }, layers: layers(this._look), transition: { duration: 0, delay: 0 } };
  }

  _show(library, found) {
    this._found = found;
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
    map.on('idle', () => {
      this._sayIfWhole();
      this._tell({ state: 'idle' });
    });
    map.setMissingStyleImageResolver(async (id) => {
      const picture = dot(id);
      if (picture && !map.hasImage(id)) map.addImage(id, picture, { pixelRatio: 1 });
    });
    map.on('style.load', () => this._layAll());
    this._map = map;
    this._tries = 0;
    const said = found.style ? Object.values(found.style.sources ?? {}).map((source) => source.attribution) : [found.source.attribution];
    const attribution = [...new Set(said.filter(Boolean))].flatMap(readAttribution);
    if (attribution.length === 0) console.warn(`[map] ${this._address} does not say whose data it is. If they are OpenStreetMap's, "© OpenStreetMap" must be seen on the map: put an attribution into its description.`);
    this._tell({ state: 'ready', attribution });
  }

  /** Several wishes for a picture are one, and none is told while one is being drawn: the app waits for that. */
  _wantDraw() {
    if (this._isWanted) return;
    this._isWanted = true;
    if (!this._isDrawing) queueMicrotask(() => this._tellWanted());
  }
  _tellWanted() { if (this._isWanted && this._map) this._tell({ state: 'changed' }); }

  _miss(error, sourceId, tile) {
    // A server that has nothing for a place where there is nothing says so. That is an answer.
    if (error?.status === 404 || error?.name === 'AbortError') return;
    if (sourceId === undefined && !error?.status && !(error instanceof TypeError)) return void console.warn(`[map] ${error?.message}`);
    if (tile) this._missing.set(sourceId, [...(this._missing.get(sourceId) ?? []), tile.tileID.canonical]);
    this._sayWhole = false;
    // Many tiles miss at once, which is one time that it tries again.
    if (this._missed) return;
    this._missed = true;
    this._tell({ state: 'partial', reason: reasonOf(error) });
    this._later();
  }

  draw({ width, height, scale, longitude, latitude, zoom, heading, pitch }) {
    const map = this._map;
    if (!map || width < 1 || height < 1) return undefined;
    this._isWanted = false;
    this._isDrawing = true;
    try {
      const size = `${width} ${height} ${scale}`;
      if (size !== this._size) {
        this._size = size;
        Object.assign(this._box.style, { width: `${width}px`, height: `${height}px` });
        map.setPixelRatio(scale);
        map.resize();
      }
      this._stand(pitch > 1);
      map.jumpTo({ center: [longitude, latitude], zoom, bearing: heading, pitch });
      map.redraw();
    } finally { this._isDrawing = false; }
    this._sayIfWhole();
    if (this._isWanted) queueMicrotask(() => this._tellWanted());
    return map.getCanvas();
  }
  _sayIfWhole() {
    if (!this._sayWhole || this._missed || !this._map?.areTilesLoaded()) return;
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
    if (!this._map || this._found.style) return;
    // Another style takes away what it does not have.
    this._laid = [];
    this._map.setStyle(this._style(), { diff: true });
    this._layAll();
    this._wantDraw();
  }

  // MARK: What an app lays on it

  lay(steps) {
    this._steps = steps;
    this._layAll();
  }
  _layAll() {
    const map = this._map;
    if (!map?.style?._loaded) return;
    for (const id of this._laid ?? []) {
      if (map.getLayer(id)) map.removeLayer(id);
      if (map.getSource(id)) map.removeSource(id);
    }
    const first = map.getLayer(FIRST_NAME) ? FIRST_NAME : map.getStyle().layers.find(({ type }) => type === 'symbol')?.id;
    this._laid = this._steps.map(({ above, fill, line }, index) => {
      const id = `app-${index}`;
      const { shapes } = fill ?? line;
      map.addSource(id, { type: 'geojson', tolerance: 0.2, data: { type: 'FeatureCollection', features: shapes.map(({ points, color, width }) => ({ type: 'Feature',
        properties: { color: css(color), width }, geometry: fill ? { type: 'Polygon', coordinates: points } : { type: 'MultiLineString', coordinates: points } })) } });
      map.addLayer(fill ? { id, type: 'fill', source: id, paint: { 'fill-color': ['get', 'color'], 'fill-antialias': true } }
        : { id, type: 'line', source: id, layout: { 'line-cap': line.cap, 'line-join': line.join, 'line-miter-limit': line.miter },
          paint: { 'line-color': ['get', 'color'], 'line-width': ['get', 'width'], ...(line.dash?.length && { 'line-dasharray': line.dash }) } }, above === 'names' ? undefined : first);
      return id;
    });
  }

  feature(x, y) {
    const map = this._map;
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
