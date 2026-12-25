#!/usr/bin/env node
// Checks that the glass attributes the component library declares are the ones the engine binds.
// A name declared in TypeScript and not bound in C++ is silently ignored at run time; a name
// bound in C++ and not declared cannot be used from TSX.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const declared = readFileSync(join(root, 'glass_kit/src/GlassAttributes.ts'), 'utf8');
const bound = readFileSync(join(root, 'skip_drawing/src/valdi/snap_drawing/Glass/SkipGlassLayers.cpp'), 'utf8');

const declaredNames = new Set([...declared.matchAll(/^\s+([a-zA-Z]+)\??:/gm)].map(m => m[1]));
const boundNames = new Set([
  ...[...bound.matchAll(/STRING_LITERAL\("([A-Za-z]+)"\)/g)].map(m => m[1]),
  ...[...bound.matchAll(/bindAnim(?:atedFloat\(binder, |Float\()"([A-Za-z]+)"/g)].map(m => m[1]),
]);

// Properties of a kit component that it turns into attributes itself.
const COMPONENT_ONLY = new Set(['frozen']);

// Bound by the engine and deliberately not part of the component library's attributes.
const ENGINE_ONLY = new Set([
  'fontSize', // a standard Valdi label attribute the engine also reads
  'onTouchMove', // a standard Valdi gesture attribute
  'externalTextureId', // ExternalTextureView, driven by native hosts
  'flippedY', // ExternalTextureView
  'vibrancy', // set by the engine on text inside glass
  'springDuration', // per-view spring override, superseded by animate() options
  'springBounce',
]);

const notBound = [...declaredNames].filter(name => !boundNames.has(name) && !COMPONENT_ONLY.has(name)).sort();
const notDeclared = [...boundNames].filter(name => !declaredNames.has(name) && !ENGINE_ONLY.has(name)).sort();
const staleExceptions = [...ENGINE_ONLY].filter(name => !boundNames.has(name) || declaredNames.has(name)).sort();

let failed = false;
const report = (title, names) => {
  if (names.length === 0) return;
  failed = true;
  console.error(`${title}:\n  ${names.join('\n  ')}`);
};
report('Declared in GlassAttributes.ts but not bound in SkipGlassLayers.cpp', notBound);
report('Bound in SkipGlassLayers.cpp but not declared in GlassAttributes.ts', notDeclared);
report('Listed as engine-only here but no longer so', staleExceptions);
if (failed) process.exit(1);
console.log(`${declaredNames.size} glass attributes declared, all bound.`);
