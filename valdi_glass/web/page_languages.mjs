// What Foundation knows of languages, for an app module that is linked without it (valdi_swiftui's
// LanguageData): packs beside the document, made by valdi_swiftui/tools/language_packs.py.
//
//   fetchLanguagePacks(address, asked) -> Promise<[Uint8Array]>
//       `address` is the directory of the packs. Those that every language needs, those of the reader's
//       languages, and `asked`: other languages or packs by their names, for what the app writes
//       whoever reads it.
//   addLanguagePacks(app, packs)     gives them to the module, before anything else runs in it

// ICU holds ten at a time.
const MOST = 10;

const languageOf = (tag) => new Intl.Locale(tag).language;

/** The names of the packs, the most needed first. `index` has those of each language. */
export function packNames(index, asked, readers) {
  const named = asked.flatMap((name) => index[name] ?? [name]);
  // One that there is no pack for is written as ICU's root has it, as on any system.
  const read = readers.flatMap((tag) => index[languageOf(tag)] ?? []);
  return [...new Set(['base', ...named, ...read])].slice(0, MOST);
}

export async function fetchLanguagePacks(address, asked) {
  const load = async (name) => {
    const url = new URL(name, address);
    const response = await fetch(url);
    if (!response.ok) throw new Error(`Language data fetch failed: ${url} (${response.status})`);
    return response;
  };
  const index = await (await load('index.json')).json();
  const readers = navigator.languages?.length ? navigator.languages : [navigator.language];
  return Promise.all(packNames(index, asked, readers).map(async (name) => {
    const { body } = await load(`${name}.pack`);
    return new Uint8Array(await new Response(body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer());
  }));
}

export function addLanguagePacks(app, packs) {
  for (const pack of packs) {
    const at = app.language_data_room(pack.length);
    if (!at) throw new Error('No memory for the language data');
    new Uint8Array(app.memory.buffer, at, pack.length).set(pack);
    const error = app.language_data_add(at);
    if (error) throw new Error(`The language data was refused (ICU error ${error})`);
  }
}
