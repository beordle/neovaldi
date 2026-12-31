# valdi_swiftui：在 NeoValdi 上跑 SwiftUI

一个自己实现的 `SwiftUI` 模块。App 照常 `import SwiftUI`，画面由 NeoValdi 的引擎画。

```
TSX 应用     JS 渲染器 + Yoga 布局  ─┐
                                    ├─ 同一个 Valdi 内核：元素树、手势、滚动、输入、无障碍 ─ 玻璃渲染
SwiftUI 应用  本模块（状态 + 布局）  ─┘
```

两边发给内核的是同一种渲染请求，内核不知道是谁发的，所以手势、输入法、无障碍这些只有一份。

## 分工

- **`Sources/SwiftUI`**：声明和运行时。只通过 `ElementBackend` 认识引擎，所以测试不需要引擎，在 Linux 上就能跑。
  - `Runtime/ViewNode.swift`：视图树上的位置。视图的值每次重算，位置上的状态、子节点、元素一直在。
  - `Runtime/PropertyStorage.swift`：把 `@State` 这类属性接到它所在位置的存储上。
  - `Runtime/LayoutItem.swift`、`API/Stacks.swift`、`API/LayoutModifiers.swift`：布局。父级给建议尺寸，子级回答实际尺寸，和 SwiftUI 的规则一样；不用 flexbox，引擎拿到的都是算好的绝对位置。
  - `Runtime/Pieces.swift`、`API/LazyContainers.swift`：一个位置交给容器的东西：一个布局项、一个分组，或「要用时再建」的一个视图。懒加载的容器只建看得见的和上下各半屏，其余的按同类的平均长度估；估得不准时在同一次更新里再排一遍，画面上看不到中间状态。
  - `API/Preferences.swift`、`API/GeometryReader.swift`：偏好值、锚点、坐标空间，各只有一套。横坐标从一行开始的那边算起，所以从右到左时所有数字不变，只由引擎的 `direction` 镜像；在窗口里的位置（`Runtime/LayoutItem.swift` 的 `Coordinates`）总从左边算起，换了方向的部分也对得上。
  - 建了但没显示的视图（滚出去的行、`ViewThatFits` 没选中的、容器没放出来的）由容器用 `note(_:shown:)` 标明：它们不算出现，不报偏好值，也不弹出东西。自己选择显示哪些子视图的新容器也要这样标。
  - `Runtime/Motion.swift`、`Runtime/ElementTree.swift`、`API/Motion`：动画。一次改动带着一个 `Transaction`，`Runtime/Scopes.swift` 让它对树的每个部分不同。引擎会的动画（一段曲线或弹簧，移动它认识的属性）交给引擎；延迟、重复、自定义曲线、路径和 `Animatable` 的视图在这里逐帧算。离开的视图由 `Runtime/Ghosts.swift` 留到转场结束；框架自己拿走的（页面、弹出的东西）不再有视图，只留下最后画出的元素，按 `Element.leaving` 退场。运行 App 代码的节点要用 `reading` 包住那段代码，否则它读的对象变了没人知道。
  - `API/Gestures`：手势。单个的手势由引擎识别，它也裁决滚动视图和手势谁得到手指；先后、同时的组合从手指的位置自己算。
  - `Runtime/Elements.swift`：和上一次的元素比较，只把变化编成 `valdi_glass_host/NativeTree.hpp` 定义的编辑指令。
  - `API/Path*.swift`、`API/ShapeDrawing.swift`、`API/Paint.swift`：形状和颜料。形状都化成 `Path`；系统样式、渐变、图片、内外阴影都化成 `Paint`，由同一处画到形状、文字、图标和画布上。
  - `API/Effects`：对一块内容整体做的事（模糊、调色、混合、遮罩、立体旋转、玻璃相融）。它们都是引擎里一个元素组的属性；引擎没有的写在声明旁边。
  - `Runtime/ResolvedText.swift`、`Typesetter.swift`、`TextNode.swift`：文字。`Text` 先变成一段段带样式的字，只有一种样式时交给引擎自己排，有几种样式、链接或图时再分段。会走的时间（计时、倒数）由 `API/Text/LiveText.swift` 说下一次什么时候变。
  - `Runtime/Drags.swift`：拖放。手指下的东西、能放的地方都在这里；放的地方在布局时登记，位置按滚动后的算，滚出去看不见的不算。只在 App 里面拖。
  - `HostPreferences`：系统里的「减弱动态效果」「降低透明度」「增强对比度」「反转颜色」，由宿主用 `swiftui_set_preferences` 告诉。
- **`Sources/SwiftUIMacros`**：`@Entry`、`#Preview` 的编译器插件，自己说编译器的 JSON 协议，不依赖 swift-syntax。预览在 App 里不留下东西。
- **`Sources/CoreTransferable`**：`Transferable`、各种表示和 `NSItemProvider`，分享和拖放共用。
- **`Sources/CoreGraphics`**、**`Sources/UIKit`**：SwiftUI 的 App 直接用到的那部分：颜色、画图（记成步骤，由页面画出来）、JPEG 和 PNG 图片（显示时由页面解码）、`UIView`、点按和拖动手势。`UIViewRepresentable` 把它们放进 SwiftUI。
- **`Sources/SceneKit`**：三维场景：节点、几何体、材质（含着色器片段）、灯、点选、动画、手指转动镜头。它只算出「画哪些网格、用什么参数」，交给 `UIKit/MeshRenderer.swift` 的 `_MeshRenderer`；网页上由 `valdi_glass/web/page_mesh_renderer.mjs` 用 WebGPU 画成一张图，引擎把这张图放在视图的位置。浏览器没有 WebGPU 时三维部分和图片不画。`Image(decorative:scale:)` 走同一条路：换一张图只换纹理，不重新布局，所以可以放实时画面。
- **视频**：`UIKit/Video.swift` 的 `_VideoDecoder`，网页上由 `valdi_glass/web/page_video.mjs` 用浏览器的解码器做。解出来的画面留在页面，App 里只有它的编号（`_HeldPicture`），没人用了就还回去。
- **`Sources/NeoValdiHost`**、**`Sources/CNeoValdi`**：和引擎之间的 C 接口。网页上由 `valdi_glass/web/page_native_app.mjs` 接起来。
- **`web_system`**：Swift 在网页的 wasm 里缺的系统部分，单独一个包，只在为网页编译时用。`WebTasks` 让 Swift 的任务在网页的事件循环里轮流跑（网页只有一个线程，不许等待）；`Dispatch` 是同一条线程上的 `DispatchQueue`、定时器等，等不到结果的等待会带着说明停下；`FoundationNetworking` 是苹果开源的原版，传输由浏览器的 `fetch` 和 `WebSocket` 来做；`LanguageData` 让 App 不带 Foundation 的语言数据（见下）。检查：`tools/check_web_system.sh`。
- **`Sources/XCUITest`**：苹果的界面测试接口（`XCUIApplication`、查询、点按、滑动、打字、截图），给没有它的 Linux 用。测试在本机跑，由 `tools/ui_test_page.mjs` 打开 App 的网页，靠无障碍镜像找控件，用真的触摸和键盘操作。
- **`Sources/Demo`**：示例应用。

## 用法

```sh
swift test                       # Linux 或 macOS，不需要引擎
valdi_swiftui/tools/stage_web.sh <输出目录>   # 编 Demo 并放进一份网页，需要 Swift 的 wasm SDK
tools/ci/swiftui_web_checks.sh   # 在仓库根目录：检查网页上的系统模块，再编 Demo、在 Chromium 里用一遍；CI 里也跑它
```

### 在网页上跑 App 现有的界面测试

测试目标依赖 `XCUITest`，照常 `import XCTest` 和 `XCUITest`。`UI_TEST_PAGE` 是 App 网页的地址，`NODE_PATH` 要能找到 Playwright；App 用到共享内存时，用 `valdi_glass/tools/serve_webgpu.py --isolated` 提供网页。

```sh
UI_TEST_PAGE=http://localhost:8794 swift test --filter MyUITests/testOne   # 一次一条：Linux 的 XCTest 失败后停不下一条测试，这里失败就结束进程
```

- 启动参数、环境变量和测试给的本地文件会带进网页；App 退出时的文件留给下一次启动，和设备上一样。
- 每次操作前后都等画面停下来：滚动中的列表停下时才报新的位置。
- 画面只在截图时真画，所以测试不受软件渲染的速度拖累。

App 自带的文件放在网页旁边，用 `<meta name="neovaldi-app-files">` 指出清单，App 里从 `Bundle.main` 读。读者的语言在 `UserDefaults` 的 `AppleLanguages` 里。wasm 版的 Foundation 有三处不同：`Bundle.main` 的文字总取英文，要自己选 `.lproj`；列目录时会丢掉 `Localizable.strings` 的最后一个字母，要另放一份 `Localizable.string`；往 `UserDefaults` 里存数组会停下。

### 网页版的大小和语言数据

Foundation 自带约 34 MB 各国语言的数据（日期、数字、排序、地区名等），比 App 的其余部分还大。网页版的 App 不带它：`stage_web.sh` 用 `tools/language_packs.py` 从 SDK 里取出来，拆成网页旁边的 `languages/`，`valdi_glass/web/page_languages.mjs` 在 App 启动前下载公共部分和读者的语言，交给 Foundation。结果和带着完整数据时一样，没下载的语言会写成英文或通用格式。

- App 不管读者是谁都要写的语言，在 `<meta name="neovaldi-app-languages">` 里写出来，用空格分开。
- 同一处还能写另外两包：`encodings`（Unicode 以外的编码）、`transforms`（文字转写，如汉字转拼音）。它们大，用到的 App 少，所以默认不下载。
- 一次最多十包，公共部分算一包。先算 App 写明的，再算读者的。
- 依赖 `NeoValdiHost` 的 App 都是这样，自己放网页的要带上 `languages/`：`tools/sdk_language_packs.sh`。
- 装了 Binaryen 的 `wasm-opt` 时，`stage_web.sh` 会再压一遍代码，约小四分之一。

## 约定

- 签名照苹果的文档写，不为了让某个 App 通过而放宽。没做的就不声明，让它编译不过，不要写一个什么也不做的空壳。
- 布局的行为用 `Tests/SwiftUITests/LayoutTests.swift` 里的数字锁住，测量次数随嵌套深度怎么涨由 `CostTests` 锁住。
- 新的视图、修饰符或状态加进 `RebuildTests` 的模型：它随机改状态，每一步都要求画面和「同样状态从零建」的一样。改运行时之后用 `REBUILD_SEEDS=200` 多跑一些。
- `python3 tools/api_coverage.py --missing` 按苹果文档的目录说出还缺哪些声明；iPhone App 用不到的（别的系统、别的框架、小组件）和理由写在 `tools/api_scope.json`。
- 自动化测试靠无障碍信息找控件：`accessibilityIdentifier`、名称、值、选中和禁用都要到网页的镜像上（`data-testid`、`aria-label`、`data-value`、`aria-pressed`、`aria-disabled`）。新控件要有名称，只有图标的按钮由 `SymbolNames` 命名。
- 控件的外观照 iOS 26：系统颜色、标签栏、导航栏按钮、面板的尺寸和深浅是从真机截图上量的（402×874 的窗口，深色）。浅色的面板和标签栏还没有对过真机。
- 菜单从点开它的控件里展开、盖住它（控件的玻璃这时就是菜单的玻璃），菜单里的菜单盖在它那一行上，尺寸和深浅量自真机的截图和录屏。弹窗的排法还没有对过真机。
- 从真机截图上量来的颜色、玻璃的边和图标的大小由 `node tools/looks.mjs <网址>` 守着：它打开 Demo 的 `--looks` 页，按像素和真机的数字比，差得多就报错。改了玻璃、颜色或图标之后要跑；量到了新的数字，在 `Sources/Demo/LooksView.swift` 里加一样东西，再在那里加一行。
- 网页上的文字：苹果的系统上用它自己的字体，其他系统上的英文用 Inter（和苹果的字体宽窄、行高最接近），中文总是由浏览器画，页面不带中文字体。
- 图标只有一份，在 `valdi_glass/glass_kit/src/GlassIconOutlines.ts`；改了之后跑 `tools/generate_icon_outlines.py`。SF Symbols 的图形只许在苹果系统上用，这里只用它的名字。
