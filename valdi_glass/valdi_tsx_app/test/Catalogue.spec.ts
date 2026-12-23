import 'jasmine/src/jasmine';
import {
  CATALOGUE_ENTRIES,
  CATALOGUE_TYPE_COUNT,
  COMPONENT_ENTRIES,
  CatalogueEntry,
  CatalogueKind,
  INDEX_ENTRIES,
  INDEX_LAYERS,
  VISUAL_LAYERS,
  entriesOfLayer,
  entryMatches,
} from 'valdi_tsx_app/src/catalogue/CatalogueEntries';
import { sectionAt, sectionTop, stackSections } from 'valdi_tsx_app/src/catalogue/CatalogueLayout';

// The catalogue's registry against what the component library exports. The registry's own
// consistency is checked wherever the spec runs. What the library exports is read from its
// sources, which only node can do (valdi_glass/tools/run_kit_specs.sh): the module's test
// target runs in the Valdi runtime, which has no file system, and there those specs are not
// defined.

/** What a declaration in the kit's sources is. A type is not a `CatalogueKind`: it has no entry of its own. */
type DeclaredKind = CatalogueKind | 'type';

interface KitExport {
  name: string;
  kind: DeclaredKind;
}

/** The files of a directory by name, as text. */
type Sources = { [fileName: string]: string | undefined };

const COMPONENT_ROOTS = ['Component', 'StatefulComponent'];

function withoutComments(source: string): string {
  return source.replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/.*$/gm, '');
}

/**
 * The base of each class the sources declare, exported or not, and whether it is abstract.
 * The type parameters of a class may themselves say `extends`, so they are stepped over.
 */
function classesOf(sources: Sources): { [name: string]: { base?: string; abstract: boolean } | undefined } {
  const classes: { [name: string]: { base?: string; abstract: boolean } | undefined } = {};
  for (const fileName of Object.keys(sources)) {
    const source = withoutComments(sources[fileName] ?? '');
    const declaration = /(abstract\s+)?class\s+([A-Za-z_]\w*)/g;
    let match = declaration.exec(source);
    while (match !== null) {
      let index = declaration.lastIndex;
      if (source[index] === '<') {
        let depth = 0;
        do {
          if (source[index] === '<') {
            depth += 1;
          } else if (source[index] === '>') {
            depth -= 1;
          }
          index += 1;
        } while (depth > 0 && index < source.length);
      }
      const base = /^\s+extends\s+([A-Za-z_]\w*)/.exec(source.slice(index));
      classes[match[2]] = { base: base === null ? undefined : base[1], abstract: match[1] !== undefined };
      match = declaration.exec(source);
    }
  }
  return classes;
}

/** Whether the class `name` extends `Component` or `StatefulComponent`, directly or through classes of the sources. */
function isComponentClass(name: string, classes: ReturnType<typeof classesOf>): boolean {
  let current: string | undefined = name;
  for (let depth = 0; current !== undefined && depth < 16; depth += 1) {
    if (COMPONENT_ROOTS.indexOf(current) >= 0) {
      return true;
    }
    current = classes[current]?.base;
  }
  return false;
}

/** What `name` is, as `source` declares it; undefined when `source` does not export it. */
function declaredKind(name: string, source: string, classes: ReturnType<typeof classesOf>): DeclaredKind | undefined {
  const text = withoutComments(source);
  const declares = (pattern: string): RegExpExecArray | null => new RegExp(`export\\s+${pattern}\\s+${name}\\b`).exec(text);
  if (declares('(?:interface|type)') !== null) {
    return 'type';
  }
  const asClass = declares('(?:abstract\\s+)?class');
  if (asClass !== null) {
    if (!isComponentClass(name, classes)) {
      return 'class';
    }
    return classes[name]?.abstract ? 'base' : 'component';
  }
  if (declares('function') !== null) {
    return 'function';
  }
  const asConstant = new RegExp(`export\\s+const\\s+${name}\\b[^=]*=\\s*(\\w*)`).exec(text);
  if (asConstant !== null) {
    return asConstant[1] === 'createProviderComponentWithKeyName' ? 'provider' : 'constant';
  }
  return undefined;
}

/**
 * Everything `index` exports, with what each is. `index` may only re-export by name from the
 * files beside it, `export { A, B } from './File'` or `export type { ... }`: anything else is
 * reported in `unread`, since an export this cannot read would go unaccounted for.
 */
function exportsOf(index: string, sources: Sources): { exports: KitExport[]; unread: string[] } {
  const classes = classesOf(sources);
  const exports: KitExport[] = [];
  const unread: string[] = [];
  const text = withoutComments(index);
  const statement = /export\s+(type\s+)?\{([^}]*)\}\s*from\s*'\.\/([\w.]+)'\s*;/g;
  let match = statement.exec(text);
  while (match !== null) {
    const source = sources[`${match[3]}.ts`] ?? sources[`${match[3]}.tsx`];
    for (const part of match[2].split(',')) {
      const [declared, exported = declared] = part.trim().split(/\s+as\s+/);
      if (declared.length === 0) {
        continue;
      }
      const kind = match[1] !== undefined ? 'type' : source === undefined ? undefined : declaredKind(declared, source, classes);
      if (kind === undefined) {
        unread.push(`${exported} of ./${match[3]}`);
      } else {
        exports.push({ name: exported, kind });
      }
    }
    match = statement.exec(text);
  }
  const rest = text.replace(statement, '').trim();
  if (rest.length > 0) {
    unread.push(rest.split('\n')[0]);
  }
  return { exports, unread };
}

/** What stands between a registry and a list of exports. Every list is empty when they agree. */
interface Accounting {
  /** Exported values without an entry. */
  missing: string[];
  /** Entries that name nothing exported. */
  unknown: string[];
  /** Entries whose kind is not what the source declares. */
  wrongKind: string[];
  /** Exported types that no entry lists, or that more than one does. */
  typesNotListedOnce: string[];
  /** Types an entry lists that are not exported types. */
  unknownTypes: string[];
}

function account(exports: readonly KitExport[], entries: readonly CatalogueEntry[]): Accounting {
  const kindOf: { [name: string]: DeclaredKind | undefined } = {};
  exports.forEach(exported => {
    kindOf[exported.name] = exported.kind;
  });
  const entryNames = entries.map(entry => entry.name);
  const listed = entries.reduce<string[]>((types, entry) => types.concat(entry.types), []);
  const values = exports.filter(exported => exported.kind !== 'type').map(exported => exported.name);
  const types = exports.filter(exported => exported.kind === 'type').map(exported => exported.name);
  return {
    missing: values.filter(name => entryNames.indexOf(name) < 0),
    unknown: entryNames.filter(name => values.indexOf(name) < 0),
    wrongKind: entries
      .filter(entry => kindOf[entry.name] !== undefined && kindOf[entry.name] !== 'type' && kindOf[entry.name] !== entry.kind)
      .map(entry => `${entry.name} is declared as ${kindOf[entry.name]}, entered as ${entry.kind}`),
    typesNotListedOnce: types.filter(name => listed.filter(type => type === name).length !== 1),
    unknownTypes: listed.filter(name => types.indexOf(name) < 0),
  };
}

const AGREED: Accounting = { missing: [], unknown: [], wrongKind: [], typesNotListedOnce: [], unknownTypes: [] };

describe('the catalogue registry', () => {
  it('names each entry once', () => {
    const names = CATALOGUE_ENTRIES.map(entry => entry.name);
    expect(names.filter((name, index) => names.indexOf(name) !== index)).toEqual([]);
  });

  it('puts every entry in a layer of its own kind, and leaves no layer empty', () => {
    const visual = VISUAL_LAYERS.map(layer => layer.id as string);
    const index = INDEX_LAYERS.map(layer => layer.id as string);
    expect(COMPONENT_ENTRIES.filter(entry => visual.indexOf(entry.layer) < 0).map(entry => entry.name)).toEqual([]);
    expect(INDEX_ENTRIES.filter(entry => index.indexOf(entry.layer) < 0).map(entry => entry.name)).toEqual([]);
    expect(visual.filter(id => entriesOfLayer(COMPONENT_ENTRIES, id).length === 0)).toEqual([]);
    expect(index.filter(id => entriesOfLayer(INDEX_ENTRIES, id).length === 0)).toEqual([]);
    expect(visual.concat(index).filter((id, at, all) => all.indexOf(id) !== at)).toEqual([]);
  });

  it('describes every entry in one line that fits a narrow screen', () => {
    // A summary is drawn on one line of a card that is 264 points wide on a 320 point screen,
    // in an 11 point face: 24 full-width characters, a Latin one taking a little over half of one.
    const width = (text: string): number =>
      text.split('').reduce((sum, character) => sum + (character.charCodeAt(0) > 0x2e7f ? 1 : 0.56), 0);
    const tooLong = CATALOGUE_ENTRIES.filter(entry => entry.summary.length === 0 || width(entry.summary) > 23);
    expect(tooLong.map(entry => `${entry.name}: ${width(entry.summary).toFixed(1)}`)).toEqual([]);
  });

  it('labels every layer with two characters for the category index', () => {
    const labels = [...VISUAL_LAYERS, ...INDEX_LAYERS].filter(layer => layer.label.length !== 2);
    expect(labels.map(layer => layer.id)).toEqual([]);
  });

  it('finds an entry by a part of its name or of one of its types, whatever the case', () => {
    const matching = (query: string): string[] => CATALOGUE_ENTRIES.filter(entry => entryMatches(entry, query)).map(entry => entry.name);
    expect(matching('').length).toBe(CATALOGUE_ENTRIES.length);
    expect(matching('  ').length).toBe(CATALOGUE_ENTRIES.length);
    expect(matching('rangeslider')).toEqual(['GlassRangeSlider']);
    expect(matching('TabBarItem')).toEqual(['GlassTabBar']);
    expect(matching('no such export')).toEqual([]);
  });
});

describe('the accounting of exports', () => {
  const sources: Sources = {
    'Button.tsx': [
      "import { Component } from 'valdi_core/src/Component';",
      'export interface ButtonViewModel { label: string }',
      'export abstract class Pressable<ViewModel extends object> extends StatefulComponent<ViewModel, {}> {}',
      '// export class Commented extends Component {}',
      'export class Button extends Pressable<ButtonViewModel> {}',
      'class Inner extends Component<{}> {}',
      'export class Wrapped extends Inner {}',
    ].join('\n'),
    'Store.ts': [
      'export class Store<T, Other extends Store<T> = Store<T>> {}',
      'export class Derived extends Store<number> {}',
      "export const Provider = createProviderComponentWithKeyName<Store<number>>('Store');",
      'export const LIMIT: number = 4;',
      'export function clamp(value: number): number { return value; }',
      'export interface Keyboard { top: number }',
    ].join('\n'),
  };
  const index = [
    "export { Button, Pressable, Wrapped } from './Button';",
    "export type { ButtonViewModel } from './Button';",
    'export {',
    '  Derived,',
    '  Keyboard,',
    '  LIMIT,',
    '  Provider,',
    '  Store,',
    '  clamp,',
    "} from './Store';",
  ].join('\n');

  it('reads what each export is from its declaration', () => {
    const { exports, unread } = exportsOf(index, sources);
    expect(unread).toEqual([]);
    expect(exports.map(exported => `${exported.name}:${exported.kind}`)).toEqual([
      'Button:component',
      'Pressable:base',
      'Wrapped:component',
      'ButtonViewModel:type',
      'Derived:class',
      'Keyboard:type',
      'LIMIT:constant',
      'Provider:provider',
      'Store:class',
      'clamp:function',
    ]);
  });

  it('reports an export it cannot read rather than passing over it', () => {
    expect(exportsOf("export * from './Button';", sources).unread).toEqual(["export * from './Button';"]);
    expect(exportsOf("export { Absent } from './Button';", sources).unread).toEqual(['Absent of ./Button']);
    expect(exportsOf("export { Button } from './Nowhere';", sources).unread).toEqual(['Button of ./Nowhere']);
  });

  const entry = (name: string, kind: CatalogueKind, ...types: string[]): CatalogueEntry => ({
    name,
    kind,
    layer: 'surface',
    summary: name,
    types,
  });

  it('fails a component without an entry, an entry without an export, and a component entered as something else', () => {
    const { exports } = exportsOf(index, sources);
    const complete = [
      entry('Button', 'component', 'ButtonViewModel'),
      entry('Pressable', 'base'),
      entry('Wrapped', 'component'),
      entry('Derived', 'class'),
      entry('LIMIT', 'constant'),
      entry('Provider', 'provider'),
      entry('Store', 'class', 'Keyboard'),
      entry('clamp', 'function'),
    ];
    expect(account(exports, complete)).toEqual(AGREED);
    expect(account(exports, complete.slice(1)).missing).toEqual(['Button']);
    expect(account(exports, [...complete, entry('Gone', 'component')]).unknown).toEqual(['Gone']);
    expect(account(exports, [entry('Button', 'class', 'ButtonViewModel'), ...complete.slice(1)]).wrongKind).toEqual([
      'Button is declared as component, entered as class',
    ]);
    expect(account(exports, [entry('Button', 'component'), ...complete.slice(1)]).typesNotListedOnce).toEqual(['ButtonViewModel']);
    expect(account(exports, [...complete, entry('Keyboard', 'class')]).unknown).toEqual(['Keyboard']);
    expect(account(exports, [entry('Button', 'component', 'ButtonViewModel', 'Invented'), ...complete.slice(1)]).unknownTypes).toEqual([
      'Invented',
    ]);
  });
});

describe('the catalogue layout', () => {
  const blocks = [
    { section: 'a', height: 28 },
    { section: 'a', height: 100 },
    { section: 'b', height: 28 },
    { section: 'b', height: 60 },
    { section: 'b', height: 40 },
    { section: 'c', height: 28 },
  ];

  it('starts each category where the blocks before it end', () => {
    expect(stackSections(blocks, 8)).toEqual([
      { id: 'a', top: 8, height: 128 },
      { id: 'b', top: 136, height: 128 },
      { id: 'c', top: 264, height: 28 },
    ]);
    expect(stackSections([])).toEqual([]);
  });

  it('says which category shows at the top of the list, and where to scroll for one', () => {
    const sections = stackSections(blocks, 8);
    expect(sectionAt(sections, 0)).toBe('a');
    expect(sectionAt(sections, 100)).toBe('a');
    expect(sectionAt(sections, 136)).toBe('b');
    expect(sectionAt(sections, 5000)).toBe('c');
    expect(sectionAt([], 0)).toBeUndefined();
    expect(sectionTop(sections, 'b')).toBe(136);
    expect(sectionTop(sections, 'z')).toBeUndefined();
    // Scrolled to where a category starts, that category is the one showing.
    sections.forEach(section => expect(sectionAt(sections, sectionTop(sections, section.id)!)).toBe(section.id));
  });
});

// --- What the kit exports, read from its sources (node only) ---

interface NodeFs {
  existsSync(path: string): boolean;
  readFileSync(path: string, encoding: 'utf8'): string;
  readdirSync(path: string): string[];
}

interface NodeProcess {
  argv: string[];
  cwd(): string;
  getBuiltinModule?(name: string): unknown;
}

declare const process: NodeProcess | undefined;

function parentOf(path: string): string {
  return path.replace(/[\\/][^\\/]*$/, '');
}

/** The kit's directory and node's file system, where there is one. */
function kitOnDisk(): { fs: NodeFs; kit: string } | undefined {
  if (typeof process === 'undefined' || process === undefined || process.getBuiltinModule === undefined) {
    return undefined;
  }
  const fs = process.getBuiltinModule('fs') as NodeFs;
  // The runner is valdi_glass/tools/kit_specs/run_specs.cjs; it may be started from anywhere.
  const runner = process.argv[1] ?? '';
  const candidates = [parentOf(parentOf(parentOf(runner))), process.cwd(), `${process.cwd()}/valdi_glass`];
  for (const candidate of candidates) {
    if (fs.existsSync(`${candidate}/glass_kit/src/index.ts`)) {
      return { fs, kit: `${candidate}/glass_kit` };
    }
  }
  throw new Error(`glass_kit/src/index.ts was not found from ${candidates.join(', ')}`);
}

const disk = kitOnDisk();
if (disk !== undefined) {
  const { fs, kit } = disk;
  const sources: Sources = {};
  fs.readdirSync(`${kit}/src`).forEach(fileName => {
    if (/\.tsx?$/.test(fileName)) {
      sources[fileName] = fs.readFileSync(`${kit}/src/${fileName}`, 'utf8');
    }
  });
  const { exports, unread } = exportsOf(sources['index.ts'] ?? '', sources);

  describe('the catalogue against glass_kit/src/index.ts', () => {
    it('can read every export of the kit', () => {
      expect(unread).toEqual([]);
      expect(exports.length).toBeGreaterThan(100);
    });

    it('has an entry for every component the kit exports, and no entry for one it does not', () => {
      const components = exports.filter(exported => exported.kind === 'component').map(exported => exported.name);
      const entered = COMPONENT_ENTRIES.map(entry => entry.name as string);
      expect(components.filter(name => entered.indexOf(name) < 0)).toEqual([]);
      expect(entered.filter(name => components.indexOf(name) < 0)).toEqual([]);
    });

    it('accounts for every export once: a value by an entry of its kind, a type in the types of one entry', () => {
      expect(account(exports, CATALOGUE_ENTRIES)).toEqual(AGREED);
      expect(CATALOGUE_ENTRIES.length + CATALOGUE_TYPE_COUNT).toBe(exports.length);
    });

    it('lists only what the kit guide documents', () => {
      const guide = fs.readFileSync(`${kit}/README.md`, 'utf8');
      const undocumented = exports.filter(exported => !new RegExp(`\\b${exported.name}\\b`).test(guide));
      expect(undocumented.map(exported => exported.name)).toEqual([]);
    });
  });
}
