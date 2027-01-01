# 交接：在 Mac 上接着做

写于 2027-01-01。分支 `claude/swiftui-compat`，从 main 的 `bd3916c5` 分出。这一批还没有人审查，也没有合入 main。做完后删掉这个文件。

先读 `AGENTS.md` 和 [`README.md`](README.md) 的「分工」「约定」。

## 做到哪了

| 内容 | 代码 | 本机测试 | 在网页里用过 |
| --- | --- | --- | --- |
| 标签放不下时：顶部的栏滚动，手机底部收进「更多」 | 完 | 过 | 只看了 320、390、620、744 点宽 |
| 底部的栏不和标签栏重叠；`additionalSafeAreaInsets` | 完 | 过 | 没有 |
| SwiftData（`Sources/SwiftData`，宏在 `Sources/SwiftUIMacros`） | 完 | 过 | 没有 |
| `#Predicate` 的文字搜索 | 完 | 过 | 没有 |
| Core Image：滤镜、二维码和条码 | 完 | 过 | 没有 |
| `UITextChecker`（词表在 `valdi_glass/web/words`，许可证在旁边） | 完 | 过 | 没有 |
| LocalAuthentication | 完 | 过 | 没有 |
| Combine 的几路合一 | 完 | 过 | 没有 |
| `UITextField`、`UITextView`、`UIScrollView`、`UIAlertController`、`UIActivityViewController`、弹出控制器、响应链 | **写到一半停下的**，能编，要通读一遍 | 过，但 `UIActivityViewController` 和网页键盘高度（`page_viewport.mjs`）没有 Swift 测试 | 没有 |

2027-01-01 在 Linux 上的结果：

- 本机测试 1232 条都过。整套跑时有 2 条失败，是测试里的假引擎不记得打进去的字；改好后重跑了有关的 5 组，没有再整套跑。
- 网页版编得过。Demo 的 `demo_journey`、`assisted`、`places`、`files`、`system`、`media`、`device` 都过，所以原来有的没有坏。`map`、`space`、`compositing`、`looks` 这次没有跑。
- 表里的新能力除了标签都还没有网页检查，上面那些也没有碰到它们。

## 在 Mac 上准备

1. 从 swift.org 装 **Swift 6.4.1 的工具链**，不能用 Xcode 自带的：wasm SDK 只配同一个版本。
   ```sh
   swift sdk install https://download.swift.org/swift-6.4.1-release/wasm-sdk/swift-6.4.1-RELEASE/swift-6.4.1-RELEASE_wasm.artifactbundle.tar.gz \
     --checksum 783e6128d174d9f975b4eda68be02a5960681b723ef372e6876a7c2543a365d8
   export SWIFT_WASM_SDK=swift-6.4.1-RELEASE_wasm
   ```
2. Node 22，然后 `cd valdi_glass && npm ci && npx playwright install chromium`。
3. `wasm-opt`（binaryen）可选，装了网页更小。

引擎的 `.wasm` 已经在仓库里，这一批没改 C++ 和着色器，不需要 Bazel。

### 没在 Mac 上试过的，先确认

- **`swift test`**：README 说 macOS 可以，但一直只在 Linux 上跑。模块和系统框架同名（`SwiftUI`、`UIKit`、`SwiftData`），Mac 上可能会拿错。如果拿错，在 Linux 容器里跑：`docker run --rm -v "$PWD":/w -w /w/valdi_swiftui swift:6.4.1-noble swift test`。编网页不受影响，那是交叉编译。
- **GPU**：检查脚本默认用软件渲染，好让各台机器的图一样。要用 Mac 的 GPU，加 `GPU=1`。先在页面里看 `(await navigator.gpu.requestAdapter()).info`，是 Apple 的才算用上了。颜色和逐像素的对比（`compositing`、`looks`）以不加 `GPU=1` 的为准。
- 脚本是在 Linux 上写的，`realpath -m` 是 GNU 的写法（`run_app.sh` 里有），缺的话 `brew install coreutils`，把它的 `gnubin` 放进 `PATH`。

## 按这个顺序做

1. **编 Demo 并跑一遍检查**
   ```sh
   valdi_swiftui/tools/stage_web.sh /tmp/site
   python3 valdi_glass/tools/serve_webgpu.py /tmp/site 8813 --isolated &
   GPU=1 node valdi_swiftui/tools/demo_journey.mjs http://localhost:8813 --out /tmp/shots
   for c in assisted places system media device map files space; do GPU=1 node valdi_swiftui/tools/${c}_check.mjs http://localhost:8813 /tmp/shots; done
   ```
   不加 `GPU=1` 的全套是 `tools/ci/swiftui_web_checks.sh`，CI 也跑它。
2. **写完 UIKit 那一块**：通读提交「Fields, pages and scroll views of UIKit…」，补 `UIActivityViewController` 和键盘高度的测试，在浏览器里真的打字、选字、滚动、弹出和收回。
3. **新能力进 Demo 的图库**，各配一个网页检查：SwiftData 存了刷新还在、二维码能被读出来、拼写检查、确认机主。
4. **把现有的 App 原样编成网页**（`tools/run_app.sh`），至少四个，横屏 1180×820、竖屏 820×1180 和手机各用一遍，深浅色都看。看到的问题改在框架里，按通用的规则改，不照着某一个 App 调。
5. **审查整个分支**（`git diff origin/main...HEAD`）：签名和苹果文档一致吗，有没有声明了却不起作用的，重建后会不会丢状态，窗口关掉后放不放手，读屏读得到吗，从右到左、大字号、中文怎么样。

## 还缺的

用一批现有的 App 试编出来的，大致按常见程度排：

- `WKWebView` / `WebView`：网页里只能用 `iframe`，不少网站不许被嵌，要老实说明。
- `UIWindow` 当作盖在上面的一层来用：`windowLevel`、`makeKeyAndVisible`、`rootViewController`。
- `UIEvent`、`UITouch` 和 `touchesEnded` 一类；`UITextView.appearance()`、`undoManager`；`UIView.areAnimationsEnabled`。
- `#selector`：没有 Objective-C 运行时，只能写 `Selector(...)`。看看能不能由 `tools/app_package.py` 改写。
- Core ML：网页上没有对应的东西，没有打算做。
- `monospacedDigit()`：英文字体的 `tnum` 要改引擎才能用上。

## 只有 Mac 能回答的

用 Xcode 在模拟器里跑真的 SwiftUI，截图（2 倍或 3 倍原图），和网页并排比：

- 三栏 `NavigationSplitView` 在 600 到 1024 点之间的各个宽度；
- 标签很多时的标签栏：iPad 刚过 600 点宽、iPhone 的「更多」页、带分组的边栏；
- `Table` 在窄窗口里长文字怎么换行；
- `safeAreaBar` 在标签页里面，和包在 `TabView` 外面；
- `Alignment Guide` 一类自定义对齐、`Spring` 动画里会出界的视图；
- 搜索栏、列表行高、面板阴影：现在分别差约 9 点、1 点，以及偏硬。

苹果系统应用的截图、设计资源、SF 字体和 SF Symbols 不进仓库，也不照着描。

## 规矩

- 改动先有一个会失败的测试。新的视图、修饰和状态加进 `RebuildTests` 的模型。
- 没实现的不声明。签名照苹果文档，不为编过某个 App 放宽。
- 提交、代码和文档里不提参考过或拿来试的别的项目。
- `MODULE.bazel.lock` 被 Bazel 改了不要提交。
