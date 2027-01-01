# Third-Party Software

Valdi includes or interacts with third-party software. A detailed report of the third-party software used, including their respective licenses, can be found at the following link.

https://portal.fossa.com/p/snap/release/2857/23669

Third-party code vendored in this repository keeps its original license, which can be found alongside that code (for example, under `third-party/`).

We aim to maintain transparency and compliance with all third-party license requirements. If you spot an issue or believe attribution is missing, please reach out to us at opensource@snap.com.

## Code adapted from third-party projects

The terminal renderer (`//valdi:valdi_terminal`, under `valdi/src/valdi/terminal/`) and the `valdi_tui` module (under `src/valdi_modules/src/valdi/valdi_tui/`) contain code adapted from the following projects. They are distributed under the MIT license reproduced below, and the same notice is kept in the source files that carry the adapted code.

| Project | Source | What is adapted | Where |
|---------|--------|-----------------|-------|
| ansi-regex | https://github.com/chalk/ansi-regex | Escape sequence matcher | `valdi/src/valdi/terminal/Paint/Ansi.hpp`, `Ansi.cpp`; `src/valdi_modules/src/valdi/valdi_tui/src/ansi.ts` |
| ansi-styles | https://github.com/chalk/ansi-styles | RGB to ANSI 256 / ANSI 16 conversions, color names and levels | `valdi/src/valdi/terminal/Paint/Ansi.hpp`, `Ansi.cpp`; `src/valdi_modules/src/valdi/valdi_tui/src/ansi.ts` |
| cli-boxes | https://github.com/sindresorhus/cli-boxes | Border character sets | `valdi/src/valdi/terminal/Paint/Borders.hpp`, `Borders.cpp` |
| log-update, ansi-escapes | https://github.com/sindresorhus/log-update, https://github.com/sindresorhus/ansi-escapes | Erase and redraw pattern for the live frame | `valdi/src/valdi/terminal/Paint/FrameWriter.hpp`, `FrameWriter.cpp` |

```
MIT License

Copyright (c) Sindre Sorhus <sindresorhus@gmail.com> (https://sindresorhus.com)

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
associated documentation files (the "Software"), to deal in the Software without restriction,
including without limitation the rights to use, copy, modify, merge, publish, distribute,
sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or
substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

The effect package `valdi_glass/effects/fluid_gradient` contains a shader adapted from Paper Shaders, distributed under the Apache License 2.0. The license and the notice of that project are kept beside it, and the source file says what was changed. The generated files `valdi_glass/web/effects.generated.mjs` and `valdi_glass/web/shaders_webgl2.mjs` carry the same shader.

| Project | Source | What is adapted | Where |
|---------|--------|-----------------|-------|
| Paper Shaders | https://github.com/paper-design/shaders | Mesh gradient fragment shader | `valdi_glass/effects/fluid_gradient/effect.wgsl` |

The effect package `valdi_glass/effects/dissolve` contains a shader adapted from GL Transitions, distributed under the MIT License. The license is kept beside it, the source file names the author and says what was changed, and the same generated files carry it.

| Project | Source | What is adapted | Where |
|---------|--------|-----------------|-------|
| GL Transitions | https://github.com/gl-transitions/gl-transitions | `PerlinDissolve` by Rich Harris | `valdi_glass/effects/dissolve/effect.wgsl` |

The library `valdi_swiftui/Sources/CPictures` contains the file `stb_image.h` unchanged. Its license, MIT or public domain, is kept beside it, and a copy for whoever publishes a program is in `valdi_swiftui/licenses`.

| Project | Source | What is used | Where |
|---------|--------|--------------|-------|
| stb | https://github.com/nothings/stb | Decoder of JPEG, PNG and GIF | `valdi_swiftui/Sources/CPictures/stb_image.h` |

## Swift programs

A program built with `valdi_swiftui` for the web contains these libraries of the Swift toolchain. They are not copied into this repository; whoever publishes such a program passes their licenses on, which are in `valdi_swiftui/licenses`.

| Project | Source | License |
|---------|--------|---------|
| Swift standard library and runtime | https://github.com/swiftlang/swift | Apache License 2.0 with Runtime Library Exception (`Swift.txt`) |
| Foundation | https://github.com/swiftlang/swift-foundation, https://github.com/swiftlang/swift-corelibs-foundation | Apache License 2.0 (`Foundation.txt`) |
| ICU, which Foundation contains | https://github.com/swiftlang/swift-foundation-icu | Unicode License V3 and those of its data (`ICU.txt`) |

The folder `valdi_glass/web/maplibre` contains the published build of MapLibre GL JS unchanged. Its license (BSD-3-Clause) and those of the packages that the build contains are kept beside it, and go out with every site that has a map.

| Project | Source | What is used | Where |
|---------|--------|--------------|-------|
| MapLibre GL JS | https://github.com/maplibre/maplibre-gl-js | Drawing of the ground of maps | `valdi_glass/web/maplibre/` |

The folder `valdi_glass/web/words` contains a dictionary of American English unchanged. Its license (BSD and MIT like) is kept beside it, and goes out with every app that checks how words are spelled.

| Project | Source | What is used | Where |
|---------|--------|--------------|-------|
| SCOWL, English Hunspell dictionaries | http://wordlist.sourceforge.net, as packed by https://github.com/wooorm/dictionaries | Words and endings of American English | `valdi_glass/web/words/` |
