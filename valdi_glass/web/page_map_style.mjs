// How a map looks: the layers that are drawn of tiles in the OpenMapTiles schema, light and dark, with the names in the user's language.
//
//   layers({ language, isDark, isMuted, places }) -> layers of a style for the renderer, on a source named SOURCE
//       `places` says which points of interest are there: { only: [names] }, or { without: [names] }, by the names of CATEGORIES
//   nameOf(properties, language)       of a feature, in that language
//   placeOf(layer, properties)         -> { kind: 'poi' | 'territory' | 'physical', category, color } of a feature that the user touched, or undefined
//   dot(id) -> ImageData               the picture that a layer asks for by this name
//
// No pictures, no fonts and nothing else is loaded for it: names are drawn in the fonts of the user's device.

export const SOURCE = 'map';
/** What an app lays over the roads goes before this layer, and what it lays over the names after all of them. */
export const FIRST_NAME = 'water-names';
/** Buildings as they lie on the ground, and as they stand. */
export const BUILDINGS = { flat: 'buildings', high: 'buildings-high' };

const LOOKS = {
  light: { land: '#f5f3ee', water: '#a8d4ee', green: '#cde8c3', wood: '#c0e0b6', sand: '#f3e9cd', ice: '#ffffff', town: '#efece5', health: '#f7e3e1', school: '#f1e9d8',
    building: '#e6e1d7', wall: '#d9d3c7', road: '#ffffff', edge: '#d8d3c8', main: '#ffeeb8', mainEdge: '#e4cb84', motorway: '#fbd27c', motorwayEdge: '#dcab4c', rail: '#b9b5ad', path: '#cfc8ba',
    runway: '#dcdde2', border: '#9a93a3', name: '#4a4a4f', faint: '#7d7b80', halo: '#ffffff', sea: '#3f7fa8', park: '#3f7a42', ref: '#6a5a2c' },
  dark: { land: '#23262b', water: '#14313f', green: '#24382b', wood: '#223628', sand: '#37342b', ice: '#39414a', town: '#282b31', health: '#38292b', school: '#322f29',
    building: '#30343b', wall: '#3a3f47', road: '#454a53', edge: '#1b1e22', main: '#5c5544', mainEdge: '#1d1c19', motorway: '#776644', motorwayEdge: '#1f1c16', rail: '#555a63', path: '#3e434b',
    runway: '#3b4048', border: '#8a8794', name: '#dcdde1', faint: '#a2a4ab', halo: '#1a1c20', sea: '#7fb2cf', park: '#8fc295', ref: '#e5d6a6' },
};
/** Of points of interest, by what they have in common. */
const COLORS = { food: '#e8833a', shop: '#d9a21b', culture: '#b0609a', learning: '#a0764f', health: '#e0524d', nature: '#4a9e4f', move: '#3a7fe0', sport: '#4a9e4f', sleep: '#8a63c9', service: '#7a828f' };

/** Kinds of places as Apple names them, by the classes and subclasses that the schema has. What it does not tell apart is in one of them. */
export const CATEGORIES = {
  Museum: ['culture', 'museum', 'art_gallery', 'gallery'], MusicVenue: ['culture', 'music_venue', 'concert_hall'], Theater: ['culture', 'theatre'], Library: ['learning', 'library'],
  Planetarium: ['culture', 'planetarium'], School: ['learning', 'school', 'kindergarten'], University: ['learning', 'college', 'university'], MovieTheater: ['culture', 'cinema'],
  Nightlife: ['food', 'bar', 'pub', 'nightclub', 'beer', 'biergarten'], FireStation: ['service', 'fire_station'], Hospital: ['health', 'hospital', 'clinic', 'doctors'],
  Pharmacy: ['health', 'pharmacy'], Police: ['service', 'police'], Castle: ['culture', 'castle'], Fortress: ['culture', 'fort'],
  Landmark: ['culture', 'attraction', 'viewpoint', 'artwork'], NationalMonument: ['culture', 'monument', 'memorial'], Bakery: ['food', 'bakery'], Brewery: ['food', 'brewery'],
  Cafe: ['food', 'cafe', 'ice_cream'], Distillery: ['food', 'distillery'], FoodMarket: ['shop', 'grocery', 'supermarket', 'convenience', 'marketplace', 'greengrocer', 'butcher'],
  Restaurant: ['food', 'restaurant', 'fast_food', 'food_court'], Winery: ['food', 'winery'], AnimalService: ['health', 'veterinary', 'pet'], ATM: ['service', 'atm'],
  AutomotiveRepair: ['service', 'car_repair'], Bank: ['service', 'bank'], Beauty: ['shop', 'hairdresser', 'beauty', 'cosmetics'], EVCharger: ['move', 'charging_station'],
  FitnessCenter: ['sport', 'fitness_centre', 'sports_centre', 'fitness'], Laundry: ['service', 'laundry', 'dry_cleaning'], Mailbox: ['service', 'post_box'],
  PostOffice: ['service', 'post', 'post_office'], Restroom: ['service', 'toilets'], Spa: ['health', 'spa', 'sauna'], Store: ['shop', 'shop', 'clothing_store', 'alcohol_shop', 'mall', 'department_store'],
  AmusementPark: ['nature', 'theme_park', 'water_park'], Aquarium: ['nature', 'aquarium'], Beach: ['nature', 'beach'], Campground: ['nature', 'campsite', 'camp_site'],
  Marina: ['move', 'harbor', 'marina'], NationalPark: ['nature', 'national_park'], Park: ['nature', 'park', 'garden', 'playground', 'dog_park', 'nature_reserve'], RVPark: ['nature', 'caravan_site'],
  Zoo: ['nature', 'zoo'], Baseball: ['sport', 'baseball'], Basketball: ['sport', 'basketball'], Bowling: ['sport', 'bowling_alley', '10pin', '9pin'], Golf: ['sport', 'golf', 'golf_course'],
  MiniGolf: ['sport', 'miniature_golf'], RockClimbing: ['sport', 'climbing'], SkatePark: ['sport', 'skateboard'], Skating: ['sport', 'ice_rink', 'ice_skating'], Skiing: ['sport', 'skiing'],
  Soccer: ['sport', 'soccer'], Stadium: ['sport', 'stadium'], Tennis: ['sport', 'tennis'], Volleyball: ['sport', 'volleyball', 'beachvolleyball'], Airport: ['move', 'aerodrome'],
  CarRental: ['move', 'car_rental'], GasStation: ['move', 'fuel'], Hotel: ['sleep', 'lodging', 'hotel', 'hostel', 'motel', 'guest_house'], Parking: ['move', 'parking'],
  PublicTransport: ['move', 'bus', 'railway', 'aerialway', 'ferry_terminal', 'station', 'halt', 'subway', 'tram_stop', 'bus_stop', 'bus_station'], Fishing: ['sport', 'fishing'],
  Kayaking: ['sport', 'canoe'], Surfing: ['sport', 'surfing'], Swimming: ['sport', 'swimming', 'swimming_pool', 'swimming_area'], AutomotiveDealership: ['shop', 'car'],
  MotorbikeDealership: ['shop', 'motorcycle'], InformationBooth: ['service', 'information'], PicnicArea: ['nature', 'picnic_site'], RangerStation: ['service', 'ranger_station'],
};
const KNOWN = new Map(Object.entries(CATEGORIES).flatMap(([name, [, ...classes]]) => classes.map((one) => [one, name])));
const categoryOf = (properties) => KNOWN.get(properties.subclass) ?? KNOWN.get(properties.class);
const colorOf = (category) => COLORS[CATEGORIES[category]?.[0] ?? 'service'];

/** The fields that a name is looked for in, the best first. Those who read Latin letters read a name in them rather than one in others. */
function fields(language) {
  const parts = String(language || 'en').split('-');
  const wanted = parts.map((_, index) => `name:${parts.slice(0, parts.length - index).join('-')}`);
  if (parts[0] === 'en' || parts[0] === 'de') wanted.push(`name_${parts[0]}`);
  let script = '';
  try { script = new Intl.Locale(language).maximize().script; } catch { /* It is no language that the browser knows. */ }
  if (script === 'Latn') wanted.push('name:latin');
  return [...new Set([...wanted, 'name'])];
}
export function nameOf(properties, language) { return fields(language).map((field) => properties[field]).find(Boolean); }

/** Layers of points of interest. */
const isPlaces = (layer) => layer === 'places' || layer === 'airports' || layer === 'park-names';
export function placeOf(layer, properties) {
  if (isPlaces(layer)) {
    const category = layer === 'airports' ? 'Airport' : categoryOf(properties) ?? (layer === 'park-names' ? 'Park' : undefined);
    return { kind: 'poi', category, color: colorOf(category) };
  }
  if (layer === 'countries' || layer === 'states' || layer === 'towns') return { kind: 'territory' };
  if (layer === 'water-names' || layer === 'river-names' || layer === 'peaks') return { kind: 'physical' };
  return undefined;
}
/** The layers that a finger finds something in. */
export const TOUCHED = ['places', 'airports', 'peaks', 'towns', 'states', 'countries', 'park-names', 'water-names'];

export function dot(id) {
  const color = /^dot-(#[0-9a-f]{6})-(#[0-9a-f]{6})$/.exec(id);
  if (!color) return undefined;
  const size = 28;
  const context = new OffscreenCanvas(size, size).getContext('2d');
  for (const [paint, radius] of [[color[2], 13], [color[1], 10]]) {
    context.fillStyle = paint;
    context.beginPath();
    context.arc(size / 2, size / 2, radius, 0, 2 * Math.PI);
    context.fill();
  }
  return context.getImageData(0, 0, size, size);
}

const isClass = (...classes) => ['match', ['get', 'class'], classes, true, false];
const not = (test) => ['!', test];
const all = (...tests) => ['all', ...tests];
/** A width that doubles with the zoom from one stop to the next, as the ground does. */
const wide = (...stops) => ['interpolate', ['exponential', 1.6], ['zoom'], ...stops];
const steps = (...stops) => ['interpolate', ['linear'], ['zoom'], ...stops];

/** Half way to gray, for a map that is only the ground for what an app shows on it. */
function muted(look) {
  return Object.fromEntries(Object.entries(look).map(([name, color]) => {
    const [r, g, b] = [1, 3, 5].map((at) => parseInt(color.slice(at, at + 2), 16));
    const gray = 0.3 * r + 0.59 * g + 0.11 * b;
    return [name, `#${[r, g, b].map((one) => Math.round(one * 0.4 + gray * 0.6).toString(16).padStart(2, '0')).join('')}`];
  }));
}

export function layers({ language = 'en', isDark = false, isMuted = false, places = { without: [] } } = {}) {
  const look = isMuted ? muted(LOOKS[isDark ? 'dark' : 'light']) : LOOKS[isDark ? 'dark' : 'light'];
  const name = ['coalesce', ...fields(language).map((field) => ['get', field])];
  const of = (id, type, layer, more) => ({ id, type, source: SOURCE, 'source-layer': layer, ...more });
  const fill = (id, layer, color, filter, more = {}) => of(id, 'fill', layer, { ...(filter && { filter }), ...more, paint: { 'fill-color': color, ...more.paint } });
  const line = (id, layer, color, width, filter, more = {}) => of(id, 'line', layer, { ...(filter && { filter }), ...more,
    layout: { 'line-cap': 'round', 'line-join': 'round', ...more.layout }, paint: { 'line-color': color, 'line-width': width, ...more.paint } });
  const text = (id, layer, color, size, more = {}) => of(id, 'symbol', layer, { ...more,
    layout: { 'text-field': name, 'text-font': [more.isBold ? 'Names Bold' : 'sans-serif'], 'text-size': size, 'text-max-width': 8, ...more.layout },
    paint: { 'text-color': color, 'text-halo-color': look.halo, 'text-halo-width': 1.4, ...more.paint }, isBold: undefined });

  const roads = 'transportation';
  const kinds = [
    ['paths', isClass('path', 'track'), 14, look.path, undefined, [14, 0.8, 20, 6]],
    ['small', isClass('service', 'minor', 'raceway', 'busway'), 13, look.road, look.edge, [13, 0.6, 15, 3, 20, 26]],
    ['middle', isClass('tertiary', 'secondary'), 9, look.road, look.edge, [9, 0.4, 12, 1.6, 15, 6, 20, 38]],
    ['main', isClass('primary', 'trunk'), 7, look.main, look.mainEdge, [7, 0.6, 12, 2.6, 15, 8, 20, 46]],
    ['motorways', isClass('motorway'), 5, look.motorway, look.motorwayEdge, [5, 0.7, 10, 2, 15, 9, 20, 52]],
  ];
  const wider = (stops, by) => stops.map((value, index) => (index % 2 ? value + by : value));
  const lines = ['LineString', 'MultiLineString'];
  // Tunnels under everything, then what lies on the ground, then bridges.
  const levels = [['tunnel', ['==', ['get', 'brunnel'], 'tunnel'], 0.45], ['ground', ['match', ['get', 'brunnel'], ['tunnel', 'bridge'], false, true], 1], ['bridge', ['==', ['get', 'brunnel'], 'bridge'], 1]];
  const streets = levels.flatMap(([level, isThere, opacity]) => {
    const filter = (kind) => all(isThere, kind, ['match', ['geometry-type'], lines, true, false]);
    return [
      ...kinds.filter(([, , , , edge]) => edge).map(([id, kind, minzoom, , edge, stops]) => line(`${id}-${level}-edge`, roads, edge, wide(...wider(stops, 1.6)), filter(kind),
        { minzoom: Math.max(minzoom, 8), layout: { 'line-cap': level === 'ground' ? 'round' : 'butt' }, paint: { 'line-opacity': opacity } })),
      ...kinds.map(([id, kind, minzoom, color, , stops]) => line(`${id}-${level}`, roads, color, wide(...stops), filter(kind), { minzoom, paint: { 'line-opacity': opacity } })),
      line(`rail-${level}`, roads, look.rail, wide(10, 0.4, 14, 1, 20, 4), filter(isClass('rail', 'transit')), { minzoom: 10, paint: { 'line-opacity': opacity } }),
    ];
  });

  const category = ['match', ['get', 'subclass'], ...pairs(), ['match', ['get', 'class'], ...pairs(), '']];
  // Every layer of points of interest shows those that the app wants. What the tiles do not tell of one is of the kind that the layer is of.
  const wanted = (kind) => (places.only ? ['in', kind, ['literal', places.only]] : not(['in', kind, ['literal', places.without ?? []]]));
  const kindOf = (kind) => ['case', ['==', category, ''], kind, category];
  const picture = ['concat', 'dot-', ['match', category, ...Object.keys(CATEGORIES).flatMap((one) => [one, colorOf(one)]), COLORS.service], `-${look.halo}`];
  // Names of things that lie on the ground end where another one is more important.
  const point = { 'icon-image': picture, 'icon-size': 0.5, 'text-anchor': 'top', 'text-offset': [0, 0.7], 'text-optional': false, 'icon-padding': 3 };

  return [
    { id: 'land', type: 'background', paint: { 'background-color': look.land } },
    fill('towns-ground', 'landuse', look.town, isClass('residential', 'suburb', 'neighbourhood', 'commercial', 'retail', 'industrial'), { paint: { 'fill-opacity': steps(6, 0.4, 12, 1) } }),
    fill('ice', 'landcover', look.ice, isClass('ice')),
    fill('sand', 'landcover', look.sand, isClass('sand')),
    fill('grass', 'landcover', look.green, isClass('grass', 'farmland', 'wetland'), { paint: { 'fill-opacity': steps(6, 0.3, 14, 0.7) } }),
    fill('wood', 'landcover', look.wood, isClass('wood'), { paint: { 'fill-opacity': steps(4, 0.4, 10, 0.8) } }),
    fill('parks', 'park', look.green, undefined, { paint: { 'fill-opacity': steps(5, 0.3, 10, 0.7) } }),
    fill('health', 'landuse', look.health, isClass('hospital')),
    fill('school', 'landuse', look.school, isClass('school', 'university', 'kindergarten', 'college')),
    fill('sport', 'landuse', look.green, isClass('stadium', 'pitch', 'playground', 'cemetery', 'theme_park', 'zoo')),
    line('rivers', 'waterway', look.water, wide(8, 0.6, 14, 2, 20, 14), not(['==', ['get', 'brunnel'], 'tunnel'])),
    fill('water', 'water', look.water, not(['==', ['get', 'brunnel'], 'tunnel'])),
    fill('airfields', 'aeroway', look.runway, ['match', ['geometry-type'], ['Polygon', 'MultiPolygon'], true, false], { paint: { 'fill-opacity': 0.6 } }),
    line('runways', 'aeroway', look.runway, wide(11, 1.5, 14, 14, 20, 200), all(['match', ['geometry-type'], lines, true, false], isClass('runway')), { layout: { 'line-cap': 'butt' } }),
    line('taxiways', 'aeroway', look.runway, wide(12, 0.6, 14, 3, 20, 50), all(['match', ['geometry-type'], lines, true, false], isClass('taxiway')), { minzoom: 12 }),
    fill('squares', roads, look.road, all(isClass('path', 'pier', 'service', 'minor'), ['match', ['geometry-type'], ['Polygon', 'MultiPolygon'], true, false]), { minzoom: 13 }),
    fill(BUILDINGS.flat, 'building', look.building, undefined, { minzoom: 14, paint: { 'fill-outline-color': look.wall, 'fill-opacity': steps(14, 0, 15, 1) } }),
    ...streets,
    line('states-border', 'boundary', look.border, steps(3, 0.4, 10, 1.2), all(['==', ['get', 'admin_level'], 4], ['!=', ['get', 'maritime'], 1]),
      { minzoom: 3, paint: { 'line-dasharray': [3, 2], 'line-opacity': 0.7 } }),
    line('countries-border', 'boundary', look.border, steps(0, 0.6, 5, 1.2, 12, 2.6), all(['==', ['get', 'admin_level'], 2], ['!=', ['get', 'maritime'], 1], ['!=', ['get', 'disputed'], 1])),
    // Where two countries do not agree.
    line('countries-border-open', 'boundary', look.border, steps(0, 0.6, 5, 1.2, 12, 2.6), all(['==', ['get', 'admin_level'], 2], ['!=', ['get', 'maritime'], 1], ['==', ['get', 'disputed'], 1]),
      { layout: { 'line-cap': 'butt' }, paint: { 'line-dasharray': [2, 2] } }),
    of(BUILDINGS.high, 'fill-extrusion', 'building', { minzoom: 14, filter: ['!=', ['get', 'hide_3d'], true], layout: { visibility: 'none' },
      paint: { 'fill-extrusion-color': look.building, 'fill-extrusion-height': steps(14, 0, 15, ['coalesce', ['get', 'render_height'], 0]),
        'fill-extrusion-base': steps(14, 0, 15, ['coalesce', ['get', 'render_min_height'], 0]), 'fill-extrusion-opacity': 0.85 } }),

    text('water-names', 'water_name', look.sea, steps(2, 11, 10, 14), { layout: { 'symbol-placement': 'point', 'text-letter-spacing': 0.08 }, filter: ['==', ['geometry-type'], 'Point'] }),
    text('river-names', 'waterway', look.sea, 12, { minzoom: 12, layout: { 'symbol-placement': 'line', 'symbol-spacing': 400 } }),
    text('street-names', 'transportation_name', look.name, steps(12, 10, 18, 14), { minzoom: 12, filter: not(isClass('rail', 'transit')), layout: { 'symbol-placement': 'line', 'symbol-spacing': 300 },
      paint: { 'text-halo-width': 1.6 } }),
    text('house-numbers', 'housenumber', look.faint, 10, { minzoom: 17, layout: { 'text-field': ['get', 'housenumber'] } }),
    text('park-names', 'park', look.park, 12, { minzoom: 10, filter: all(['==', ['geometry-type'], 'Point'], wanted(kindOf('Park'))), layout: { 'symbol-sort-key': ['coalesce', ['get', 'rank'], 9] } }),
    text('peaks', 'mountain_peak', look.faint, 11, { minzoom: 10, filter: ['<=', ['coalesce', ['get', 'rank'], 9], ['step', ['zoom'], 1, 12, 3, 14, 9]], layout: {
      'text-field': ['concat', name, ['case', ['has', 'ele'], ['concat', '\n', ['to-string', ['get', 'ele']], ' m'], '']] } }),
    text('places', 'poi', look.name, 11, { minzoom: 14, layout: { ...point, 'symbol-sort-key': ['coalesce', ['get', 'rank'], 99] },
      filter: all(wanted(category), ['<=', ['coalesce', ['get', 'rank'], 99], ['step', ['zoom'], 5, 15, 14, 16, 30, 17, 1000]]) }),
    ...(isWanted(places, 'Airport') ? [text('airports', 'aerodrome_label', look.name, 12, { minzoom: 9, layout: { ...point, 'icon-image': `dot-${COLORS.move}-${look.halo}` },
      filter: ['has', 'iata'] })] : []),
    text('districts', 'place', look.faint, steps(11, 10, 16, 14), { minzoom: 11, filter: isClass('suburb', 'quarter', 'neighbourhood', 'hamlet', 'isolated_dwelling', 'island', 'islet'),
      layout: { 'symbol-sort-key': ['coalesce', ['get', 'rank'], 99] } }),
    text('states', 'place', look.faint, steps(4, 10, 8, 14), { minzoom: 4, maxzoom: 9, filter: isClass('state', 'province'), layout: { 'text-letter-spacing': 0.05, 'symbol-sort-key': ['coalesce', ['get', 'rank'], 9] } }),
    text('towns', 'place', look.name, ['interpolate', ['linear'], ['zoom'], 4, ['match', ['get', 'class'], 'city', 12, 10], 12, ['match', ['get', 'class'], 'city', 20, 'town', 16, 13]],
      { isBold: true, minzoom: 3, maxzoom: 15, filter: all(isClass('city', 'town', 'village'), ['any', ['!=', ['get', 'class'], 'village'], ['>=', ['zoom'], 10]]),
        layout: { 'symbol-sort-key': ['coalesce', ['get', 'rank'], 99] } }),
    text('countries', 'place', look.name, steps(1, 10, 6, 18), { isBold: true, maxzoom: 9, filter: isClass('country'), layout: { 'symbol-sort-key': ['coalesce', ['get', 'rank'], 9] } }),
  ].filter(({ id }) => !(places.only?.length === 0 && isPlaces(id))).map(({ isBold, ...layer }) => layer);
}
const pairs = () => Object.entries(CATEGORIES).map(([name, [, ...classes]]) => [classes, name]).flat();
const isWanted = (places, category) => (places.only ? places.only.includes(category) : !places.without?.includes(category));
