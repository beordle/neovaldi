// What the two checks of the component library share: the pinned TypeScript, the project in
// tsconfig.json beside this file, and which of the compiler's findings are reported.
'use strict';

const fs = require('fs');
const path = require('path');

const GLASS_ROOT = path.resolve(__dirname, '..', '..');
const REPO_ROOT = path.resolve(GLASS_ROOT, '..');
const TSCONFIG = path.join(__dirname, 'tsconfig.json');

/**
 * The TypeScript that valdi_glass/package-lock.json pins. `npm ci` in valdi_glass installs it. It is the version that
 * the compiler of the runtime builds the modules with (bzl/valdi/npm/pnpm-lock.yaml): a later one infers types that
 * this one asks for (TS7022, for a property initialised with a callback that refers to it). Change both together.
 */
function loadTypeScript() {
  const entry = path.join(GLASS_ROOT, 'node_modules', 'typescript');
  if (!fs.existsSync(entry)) {
    console.error('TypeScript is not installed. Run `npm ci` in valdi_glass/ (it installs the');
    console.error('version pinned by valdi_glass/package-lock.json), then run this again.');
    process.exit(2);
  }
  return require(entry);
}

/** The project of tsconfig.json beside this file, with `overrides` laid over its options. */
function parseProject(ts, overrides) {
  const host = {
    ...ts.sys,
    onUnRecoverableConfigFileDiagnostic: diagnostic => {
      console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
      process.exit(2);
    },
  };
  return ts.getParsedCommandLineOfConfigFile(TSCONFIG, overrides || {}, host);
}

/** Whether a source file is the component library's or the gallery's, and not a dependency's. */
function isOwned(fileName) {
  const relative = path.relative(GLASS_ROOT, fileName);
  return !relative.startsWith('..') && !path.isAbsolute(relative) && !relative.includes('node_modules');
}

/**
 * The findings of a program that count.
 *
 * The Valdi modules are compiled from source (the paths of tsconfig.base.json lead to their .ts
 * files, not to declarations), so every rule of this project is applied to them as well, and
 * `skipLibCheck` does not exempt them. `noUnusedLocals` is a rule this directory keeps for its
 * own files: a local that a dependency leaves unused is not a finding here. Every other error
 * counts wherever it is, since a type error in a dependency under these options is an error in
 * what the library is built on.
 */
function reportedDiagnostics(ts, program) {
  return ts.getPreEmitDiagnostics(program).filter(diagnostic => {
    if (diagnostic.category !== ts.DiagnosticCategory.Error) {
      return false;
    }
    const unusedOutsideOwned =
      diagnostic.reportsUnnecessary === true && diagnostic.file !== undefined && !isOwned(diagnostic.file.fileName);
    return !unusedOutsideOwned;
  });
}

function formatDiagnostics(ts, diagnostics) {
  return ts.formatDiagnostics(diagnostics, {
    getCanonicalFileName: fileName => fileName,
    getCurrentDirectory: () => REPO_ROOT,
    getNewLine: () => '\n',
  });
}

module.exports = { GLASS_ROOT, REPO_ROOT, loadTypeScript, parseProject, isOwned, reportedDiagnostics, formatDiagnostics };
