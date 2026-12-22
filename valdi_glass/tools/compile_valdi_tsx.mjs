// Compiles real Valdi imperative TSX (design_system/src/*.tsx) into clean ES modules
// that run directly on Valdi-Glass's zero-DOM WebGPU runtime.
//
// Why a custom TS transformer?
// Valdi TSX is *imperative*: `onRender(): void { <view>{items.forEach(x => { <label .../>; })}</view>; }`.
// Standard React JSX evaluates children *before* calling the parent factory, which breaks
// `.forEach(...)` children. This transformer emits:
//   __v(Tag, props, () => { ...children... })
// so children execute *inside* the parent's element stack frame — 100% faithful to Valdi!

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const ts = require('typescript');

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const srcDir = path.join(rootDir, 'design_system', 'src');
const outDir = path.join(rootDir, 'web', 'design_system_dist');

function createValdiJsxTransformer() {
  return (context) => {
    const f = context.factory;

    function tagNameToExpr(tagName) {
      if (ts.isIdentifier(tagName)) {
        const name = tagName.text;
        // Lowercase intrinsic Valdi tags (<view>, <label>, <glass>, <scroll>, <slot>, <image>, <textfield>)
        if (name[0] >= 'a' && name[0] <= 'z') {
          return f.createStringLiteral(name);
        }
        return f.createIdentifier(name);
      }
      if (ts.isPropertyAccessExpression(tagName)) {
        return tagName;
      }
      return f.createStringLiteral(tagName.getText());
    }

    function attributesToObj(attrs) {
      if (!attrs || attrs.properties.length === 0) {
        return f.createObjectLiteralExpression([]);
      }
      const props = [];
      for (const attr of attrs.properties) {
        if (ts.isJsxAttribute(attr)) {
          const name = attr.name.text;
          const key = /^[a-zA-Z_$][a-zA-Z0-9_$]*$/.test(name)
            ? f.createIdentifier(name)
            : f.createStringLiteral(name);
          let val;
          if (!attr.initializer) {
            val = f.createTrue();
          } else if (ts.isStringLiteral(attr.initializer)) {
            val = f.createStringLiteral(attr.initializer.text);
          } else if (ts.isJsxExpression(attr.initializer)) {
            val = attr.initializer.expression
              ? ts.visitNode(attr.initializer.expression, visit)
              : f.createTrue();
          } else {
            val = f.createTrue();
          }
          props.push(f.createPropertyAssignment(key, val));
        } else if (ts.isJsxSpreadAttribute(attr)) {
          props.push(f.createSpreadAssignment(ts.visitNode(attr.expression, visit)));
        }
      }
      return f.createObjectLiteralExpression(props);
    }

    function childrenToArrow(children) {
      const stmts = [];
      for (const child of children) {
        if (ts.isJsxText(child)) {
          const text = child.getText().trim();
          if (text) {
            stmts.push(
              f.createExpressionStatement(
                f.createCallExpression(f.createIdentifier('__v'), undefined, [
                  f.createStringLiteral('label'),
                  f.createObjectLiteralExpression([
                    f.createPropertyAssignment('value', f.createStringLiteral(text)),
                  ]),
                ])
              )
            );
          }
        } else if (ts.isJsxExpression(child)) {
          if (child.expression) {
            const expr = ts.visitNode(child.expression, visit);
            stmts.push(f.createExpressionStatement(expr));
          }
        } else if (
          ts.isJsxElement(child) ||
          ts.isJsxSelfClosingElement(child) ||
          ts.isJsxFragment(child)
        ) {
          const expr = ts.visitNode(child, visit);
          stmts.push(f.createExpressionStatement(expr));
        }
      }
      if (stmts.length === 0) return null;
      return f.createArrowFunction(
        undefined,
        undefined,
        [],
        undefined,
        f.createToken(ts.SyntaxKind.EqualsGreaterThanToken),
        f.createBlock(stmts, true)
      );
    }

    function visit(node) {
      if (ts.isJsxSelfClosingElement(node)) {
        const tagExpr = tagNameToExpr(node.tagName);
        const propsObj = attributesToObj(node.attributes);
        return f.createCallExpression(f.createIdentifier('__v'), undefined, [tagExpr, propsObj]);
      }
      if (ts.isJsxElement(node)) {
        const tagExpr = tagNameToExpr(node.openingElement.tagName);
        const propsObj = attributesToObj(node.openingElement.attributes);
        const childFn = childrenToArrow(node.children);
        const args = childFn ? [tagExpr, propsObj, childFn] : [tagExpr, propsObj];
        return f.createCallExpression(f.createIdentifier('__v'), undefined, args);
      }
      if (ts.isJsxFragment(node)) {
        const childFn = childrenToArrow(node.children);
        if (!childFn) return f.createVoidZero();
        return f.createCallExpression(childFn, undefined, []);
      }
      return ts.visitEachChild(node, visit, context);
    }

    return (sourceFile) => ts.visitNode(sourceFile, visit);
  };
}

function rewriteImports(code, hasJsx) {
  let out = code;
  // Rewrite valdi_core/src/* -> ../valdi_core_shim.mjs
  out = out.replace(
    /from\s+['"]valdi_core\/src\/[^'"]+['"]/g,
    "from '../valdi_core_shim.mjs'"
  );
  // Add .js extension to relative imports './Foo' -> './Foo.js'
  out = out.replace(
    /(from\s+['"])(\.\/[^'"]+)(['"])/g,
    (m, pre, spec, post) => (spec.endsWith('.js') || spec.endsWith('.mjs') ? m : `${pre}${spec}.js${post}`)
  );
  if (hasJsx || out.includes('__v(')) {
    out = `import { __v } from '../valdi_core_shim.mjs';\n` + out;
  }
  return out;
}

fs.mkdirSync(outDir, { recursive: true });

const files = fs.readdirSync(srcDir).filter((f) => f.endsWith('.ts') || f.endsWith('.tsx'));
let compiled = 0;

for (const file of files) {
  const fullPath = path.join(srcDir, file);
  const src = fs.readFileSync(fullPath, 'utf8');
  const isTsx = file.endsWith('.tsx');

  const result = ts.transpileModule(src, {
    fileName: file,
    compilerOptions: {
      target: ts.ScriptTarget.ES2022,
      module: ts.ModuleKind.ESNext,
      jsx: ts.JsxEmit.Preserve,
      experimentalDecorators: false,
      useDefineForClassFields: true,
    },
    transformers: isTsx ? { before: [createValdiJsxTransformer()] } : undefined,
  });

  const outCode = rewriteImports(result.outputText, isTsx);
  const outName = file.replace(/\.tsx?$/, '.js');
  fs.writeFileSync(path.join(outDir, outName), outCode, 'utf8');
  compiled++;
}

console.log(`[compile_valdi_tsx] Compiled ${compiled} Valdi modules -> ${outDir}`);
