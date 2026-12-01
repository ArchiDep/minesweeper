// Builds the frontend into "../priv/static" with esbuild:
//
// * "js/app.js", which imports the Elm program, compiled with the plugin below.
// * "css/app.css", the stylesheet.
// * The files in "static", copied as they are. The stylesheet refers to some of
//   them, such as fonts, by their absolute path, which is left as it is.
//
// Usage: node build.mjs [--production] [--watch]
import { execFile } from 'node:child_process';
import { cpSync, readFileSync, rmSync } from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

import * as esbuild from 'esbuild';

const production = process.argv.includes('--production');
const watch = process.argv.includes('--watch');

const root = path.dirname(fileURLToPath(import.meta.url));
const outdir = path.resolve(root, '../priv/static');
const elmBinary = createRequire(import.meta.url).resolve('elm/bin/elm');

// Compiles the imported ".elm" file with the Elm compiler. Its output is a
// script that defines the "Elm" object on "this", so it is wrapped in a module
// that exports it instead.
const elmPlugin = {
  name: 'elm',
  setup(build) {
    build.onResolve({ filter: /\.elm$/ }, args => ({
      path: path.resolve(args.resolveDir, args.path),
      namespace: 'elm'
    }));

    build.onLoad({ filter: /.*/, namespace: 'elm' }, async args => {
      const output = path.join(root, 'elm-stuff', 'esbuild', 'main.js');
      const watchDirs = [path.join(root, 'elm')];
      const watchFiles = [path.join(root, 'elm.json')];

      try {
        await promisify(execFile)(
          elmBinary,
          ['make', args.path, `--output=${output}`, ...(production ? ['--optimize'] : [])],
          { cwd: root }
        );
      } catch (err) {
        return {
          errors: [{ text: `Elm compilation failed\n\n${err.stderr || err.message}` }],
          watchDirs,
          watchFiles
        };
      }

      const compiled = readFileSync(output, 'utf8');
      return {
        contents: `const scope = {};\n(function () {\n${compiled}\n}).call(scope);\nexport const Elm = scope.Elm;\n`,
        loader: 'js',
        resolveDir: root,
        watchDirs,
        watchFiles
      };
    });
  }
};

const options = {
  absWorkingDir: root,
  entryPoints: ['js/app.js', 'css/app.css'],
  outbase: '.',
  outdir,
  bundle: true,
  minify: production,
  sourcemap: production ? false : 'linked',
  target: ['es2020'],
  // Elm's compiled code calls these helpers for every function application.
  // Marking them as pure lets the minifier drop unused code, as recommended in
  // Elm's guide (https://guide.elm-lang.org/optimization/asset_size).
  pure: production ? ['F2', 'F3', 'F4', 'F5', 'F6', 'F7', 'F8', 'F9', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8', 'A9'] : [],
  external: ['/fonts/*', '/images/*'],
  plugins: [elmPlugin],
  logLevel: 'info'
};

cpSync(path.join(root, 'static'), outdir, { recursive: true });

// Production builds have no source maps: remove those of an earlier development
// build, so that they are not published along with the production files.
if (production) {
  for (const map of ['js/app.js.map', 'css/app.css.map']) {
    rmSync(path.join(outdir, map), { force: true });
  }
}

if (watch) {
  const context = await esbuild.context(options);
  await context.watch();
} else {
  await esbuild.build(options);
}
