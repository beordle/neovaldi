// Type-checks the component library and the gallery, sources and specs, with the options of
// tsconfig.json beside this file. Exits 1 when there is a finding.
'use strict';

const { loadTypeScript, parseProject, isOwned, reportedDiagnostics, formatDiagnostics } = require('./project.cjs');

const ts = loadTypeScript();
const project = parseProject(ts);
const program = ts.createProgram({ rootNames: project.fileNames, options: project.options });
const diagnostics = [...project.errors, ...reportedDiagnostics(ts, program)];
const owned = program.getSourceFiles().filter(file => isOwned(file.fileName)).length;

if (diagnostics.length > 0) {
  process.stdout.write(formatDiagnostics(ts, diagnostics));
  console.log(`check_kit_types: ${diagnostics.length} error(s) in ${owned} files (TypeScript ${ts.version})`);
  process.exit(1);
}
console.log(`check_kit_types: OK, ${owned} files, 0 errors (TypeScript ${ts.version})`);
