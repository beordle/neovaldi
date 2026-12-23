// Runs the specs of the component library and the gallery in node.
//
//   node run_specs.cjs [--verbose] [name-filter]
//
// The specs are compiled with the pinned TypeScript into a temporary directory, then each spec
// file runs in a process of its own under the jasmine-core that the repository vendors for
// Valdi module tests (src/valdi_modules/src/valdi/jasmine), with the Valdi runtime modules stood
// in for by valdi_stubs.cjs. Exits 1 when a spec fails, when a file holds no spec, or when a
// spec is focused or skipped.
'use strict';

const childProcess = require('child_process');
const fs = require('fs');
const Module = require('module');
const os = require('os');
const path = require('path');

const { GLASS_ROOT, REPO_ROOT, loadTypeScript, parseProject, isOwned, reportedDiagnostics, formatDiagnostics } = require('./project.cjs');

/** Modules of valdi_glass that the specs and the code under test import by a rooted name. */
const OWNED_MODULE_ROOTS = ['glass_kit', 'valdi_tsx_app'];
const VALDI_MODULES = path.join(REPO_ROOT, 'src', 'valdi_modules', 'src', 'valdi');
const JASMINE_CORE = path.join(VALDI_MODULES, 'jasmine', 'src', 'jasmine.js');

function main() {
  const args = process.argv.slice(2);
  if (args[0] === '--run-one') {
    runOne(args[1], args[2], args[3] === 'verbose');
    return;
  }
  const verbose = args.includes('--verbose');
  const filter = args.find(arg => !arg.startsWith('--'));

  const ts = loadTypeScript();
  const outDir = fs.mkdtempSync(path.join(os.tmpdir(), 'kit_specs_'));
  let failed = false;
  try {
    const specs = compileSpecs(ts, outDir).filter(spec => filter === undefined || spec.includes(filter));
    if (specs.length === 0) {
      console.error('run_kit_specs: no spec file' + (filter === undefined ? '' : ` matches "${filter}"`));
      process.exit(1);
    }
    let total = 0;
    for (const spec of specs) {
      const result = childProcess.spawnSync(
        process.execPath,
        [__filename, '--run-one', outDir, spec, verbose ? 'verbose' : 'quiet'],
        { stdio: ['ignore', 'inherit', 'inherit', 'pipe'] },
      );
      // A file that ran to its end reports how many specs passed. One that did not is a failure
      // whatever its exit status: a process that ends early can end with 0.
      const report = String(result.output[3] || '').trim();
      const passed = report === '' ? NaN : Number(report);
      if (!Number.isFinite(passed)) {
        if (result.status === 0 || result.status === null) {
          console.log(`FAIL ${spec.replace(/\.js$/, '.ts')}: ended without a result`);
        }
        failed = true;
        continue;
      }
      total += passed;
      failed = failed || result.status !== 0;
    }
    console.log(`run_kit_specs: ${failed ? 'FAILED' : 'OK'}, ${total} specs passed in ${specs.length} files (TypeScript ${ts.version})`);
  } finally {
    fs.rmSync(outDir, { recursive: true, force: true });
  }
  process.exit(failed ? 1 : 0);
}

/**
 * Compiles every `*.spec.ts` of the project, with what it imports, into `outDir`, which mirrors
 * the repository. Returns the compiled spec files, relative to `outDir`.
 */
function compileSpecs(ts, outDir) {
  const overrides = {
    noEmit: false,
    outDir,
    rootDir: REPO_ROOT,
    declaration: false,
    sourceMap: false,
    // Helpers are written into each file, so that the output needs no tslib at run time.
    importHelpers: false,
  };
  const project = parseProject(ts, overrides);
  const specSources = project.fileNames.filter(fileName => fileName.endsWith('.spec.ts'));
  const program = ts.createProgram({ rootNames: specSources, options: project.options });

  const diagnostics = [...project.errors, ...reportedDiagnostics(ts, program)];
  if (diagnostics.length > 0) {
    process.stdout.write(formatDiagnostics(ts, diagnostics));
    console.error(`run_kit_specs: the specs do not compile (${diagnostics.length} error(s))`);
    process.exit(1);
  }

  for (const sourceFile of program.getSourceFiles()) {
    if (sourceFile.isDeclarationFile || !isOwned(sourceFile.fileName)) {
      continue;
    }
    if (sourceFile.fileName.endsWith('.tsx')) {
      const relative = path.relative(REPO_ROOT, sourceFile.fileName);
      console.error(`run_kit_specs: a spec imports ${relative}. A component cannot be run here: there is`);
      console.error('no renderer in node. Test the logic it uses from a .ts module, or test the component');
      console.error('in a Valdi module test (bazel test), which has the runtime.');
      process.exit(1);
    }
  }
  // The Valdi modules that are imported are written out as well: one that needs nothing of the
  // runtime runs as it is, and the others are stood in for by valdi_stubs.cjs.
  program.emit();
  return specSources.map(fileName => path.relative(REPO_ROOT, fileName).replace(/\.ts$/, '.js'));
}

/** Runs one compiled spec file in this process. Writes the number of specs passed to fd 3. */
function runOne(outDir, spec, verbose) {
  const stubs = require('./valdi_stubs.cjs');
  const load = Module._load;

  // A module asked for by a rooted name ("glass_kit/src/GlassStore", "valdi_core/src/Component")
  // is, in this order: a stand-in of valdi_stubs.cjs; this directory's compiled module; the
  // compiled source of the Valdi module, which runs when it needs nothing of the runtime.
  Module._load = function (request, parent, ...rest) {
    if (request.startsWith('.') || path.isAbsolute(request) || Module.builtinModules.includes(request)) {
      return load.call(this, request, parent, ...rest);
    }
    if (Object.prototype.hasOwnProperty.call(stubs, request)) {
      return stubs[request];
    }
    const owned = OWNED_MODULE_ROOTS.includes(request.split('/')[0]);
    const compiled = path.join(outDir, path.relative(REPO_ROOT, owned ? GLASS_ROOT : VALDI_MODULES), request + '.js');
    if (!fs.existsSync(compiled)) {
      throw new Error(`"${request}", imported by ${importerName(outDir, parent)}, is neither compiled source nor a stand-in of valdi_glass/tools/kit_specs/valdi_stubs.cjs.`);
    }
    try {
      return load.call(this, compiled, parent, ...rest);
    } catch (error) {
      if (owned || error.kitSpecsExplained === true) {
        throw error;
      }
      const explained = new Error(
        `"${request}", imported by ${importerName(outDir, parent)}, does not run in node: ${error.message}\n` +
          'If a spec needs it, add a stand-in with the members that are needed to valdi_glass/tools/kit_specs/valdi_stubs.cjs.',
      );
      explained.kitSpecsExplained = true;
      throw explained;
    }
  };

  const jasmineRequire = require(JASMINE_CORE);
  const jasmine = jasmineRequire.core(jasmineRequire);
  const env = jasmine.getEnv();
  Object.assign(global, jasmineRequire.interface(jasmine, env));
  env.configure({ random: false });

  const counts = { passed: 0, failed: 0, skipped: 0 };
  let overallStatus = 'failed';
  let incompleteReason;
  const failures = [];
  env.addReporter({
    specDone(result) {
      if (result.status === 'passed') {
        counts.passed += 1;
      } else if (result.status === 'failed') {
        counts.failed += 1;
        failures.push(result);
      } else {
        counts.skipped += 1;
      }
      if (verbose) {
        console.log(`  ${result.status === 'passed' ? 'ok  ' : result.status.toUpperCase()} ${result.fullName}`);
      }
    },
    suiteDone(result) {
      // An error thrown while a `describe` is read, or in a beforeAll or afterAll.
      if (result.failedExpectations.length > 0) {
        failures.push(result);
      }
    },
    jasmineDone(result) {
      overallStatus = result.overallStatus;
      incompleteReason = result.incompleteReason;
      if (result.failedExpectations.length > 0) {
        failures.push({ fullName: 'outside any spec', failedExpectations: result.failedExpectations });
      }
    },
  });

  // jasmine-core takes over uncaught errors once it is loaded, so an error while the spec file
  // is read has to be caught here to be seen.
  try {
    require(path.join(outDir, spec));
  } catch (error) {
    console.log(`FAIL ${spec.replace(/\.js$/, '.ts')}: could not be loaded`);
    console.log(`  ${String(error && error.stack ? error.stack : error).split('\n').slice(0, 6).join('\n  ').split(outDir + path.sep).join('')}`);
    process.exit(1);
  }

  env.execute().then(() => {
    for (const failure of failures) {
      console.log(`  FAILED ${failure.fullName}`);
      for (const expectation of failure.failedExpectations) {
        console.log(`    ${expectation.message}`);
        const frame = String(expectation.stack || '')
          .split('\n')
          .find(line => line.includes(outDir) && !line.includes('jasmine.js'));
        if (frame !== undefined) {
          console.log(`    ${frame.trim().replace(outDir + path.sep, '')}`);
        }
      }
    }
    const ok = overallStatus === 'passed' && counts.failed === 0 && counts.skipped === 0 && counts.passed > 0;
    const detail = [`${counts.passed} passed`];
    if (counts.failed > 0) {
      detail.push(`${counts.failed} failed`);
    }
    if (counts.skipped > 0) {
      detail.push(`${counts.skipped} skipped or focused away`);
    }
    if (!ok && overallStatus !== 'passed' && incompleteReason) {
      detail.push(incompleteReason);
    }
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${spec.replace(/\.js$/, '.ts')}: ${detail.join(', ')}`);
    try {
      fs.writeSync(3, String(counts.passed));
    } catch (error) {
      // Run by hand, without the parent that reads the count.
    }
    process.exit(ok ? 0 : 1);
  });
}

function importerName(outDir, parent) {
  return parent && parent.filename ? path.relative(outDir, parent.filename) : 'the spec';
}

main();
