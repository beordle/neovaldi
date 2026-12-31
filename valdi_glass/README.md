# valdi_glass

Valdi 运行时之上的液态玻璃渲染后端、它的组件库和展馆应用。这份文档是目录地图和操作手册；设计与规格在别处：

- [`SPEC.md`](./SPEC.md)：架构规格。第 2 节是当前实现，第 3 节起是最初的设计意图。
- [`PLAN.md`](./PLAN.md)：进行中的迁移（帧规划进原生渲染器、`skip_drawing` 分叉回收、宿主核心）。
- [`STYLE_CONSTITUTION.md`](./STYLE_CONSTITUTION.md)：光学上的不变量。
- [`glass_kit/README.md`](./glass_kit/README.md)：组件库的使用指南，要写新界面的人从这里开始。
- [`docs/coordinates.md`](./docs/coordinates.md)：坐标空间，两个空间之间唯一的换算，以及每一处用到坐标的地方。

## 一帧是怎么来的

```
TSX（valdi_tsx_app + glass_kit）
  → Valdi 运行时（JS 引擎 + Yoga 布局）
  → 上游 snap_drawing 图层树，以 glass 绘图后端构建
  → SkipGlassSceneBuilder 每帧把图层树拍扁成一份 GlassScene
  → FramePlanner 把场景排成一串步骤（FramePlan）
  → 渲染器执行：Web 是 web/scene_compositor.mjs（WebGPU，没有时用 WebGL 2），原生是 src/glass_renderer.cpp + RHI（Metal / Vulkan）
```

场景、帧计划和着色器之间的二进制布局只写在一处：`abi/scene_abi.json`。

## 目录

| 路径 | 内容 |
|---|---|
| `abi/scene_abi.json` | 场景 ABI 的唯一来源：实例结构、枚举、标志位、Wasm 导出的头。C++、WGSL、JS、TS 各自用的常量由它生成或对它核对 |
| `include/valdi_glass/`、`src/` | 引擎核心。`scene.hpp` / `scene.cpp`：场景（实例、批次、内容哈希）；`layer_space.hpp`：图层的缩放与旋转怎样落到实例上（见 `docs/coordinates.md`）；`frame_plan.hpp` / `frame_plan.cpp`：帧规划器；`renderer.hpp` / `glass_renderer.cpp`：原生渲染器；`rhi.hpp`、`rhi_metal.mm`、`rhi_vulkan.cpp`：RHI；`text_atlas.hpp`、`text_atlas.cpp`：字形与图片的图集（条目、位置、淘汰），`image_textures.*`：自己有纹理的大图片，`text_atlas_macos.mm`、`text_atlas_wasm.cpp`：各平台自己的文字光栅化；`emoji_clusters.*`、`emoji_sprites.*`：彩色表情（哪些字符簇是表情，以及平台画出的位图的缓存，见下）；`scene_abi.hpp`、`scene_abi_check.hpp`：生成的 ABI 常量与静态断言 |
| `tests/` | `scene_test.cpp`、`frame_plan_test.cpp`、`emoji_test.cpp` |
| `shaders/valdi_glass.wgsl` | 着色器的唯一来源。`web/valdi_glass.wgsl` 是指向它的符号链接 |
| `host/` | 与平台无关的宿主核心：`EngineSession`（一个运行中的 Valdi 应用，画成 Glass 场景）、`IHostPlatform`（会话对平台的全部要求）、`SurfaceMetrics`、`PointerTimeline`、`RootSpec`、`AppRoot`（应用交给宿主的东西：根组件、属性、事件）。没有 Emscripten，没有 JNI。Web、Android、iOS 三个宿主都建在它上面 |
| `valdi_backend/` | 各平台宿主。`wasm/neovaldi_wasm_host.cpp`：Web 宿主（经 `EngineSession`）；`android/official_valdi_android_jni.cpp`：Android 宿主。除了 Web 宿主直接带着展馆，宿主都不认识具体应用，见「把应用接进宿主」 |
| `skip_drawing/` | 分叉剩下的部分：`skia_shim/`（Skia 垫片）、`src/`（玻璃专属文件，以及替换上游同名文件的覆盖文件）、`glass_backend.bzl`（告诉上游 BUILD 文件 glass 后端下换掉哪些文件） |
| `glass_kit/` | 组件库（Valdi 模块 `//valdi_glass/glass_kit`），规格在 `test/` |
| `valdi_tsx_app/` | 展馆应用（Valdi 模块 `//valdi_glass/valdi_tsx_app`），根组件 `src/TahoeGlassApp.tsx`，规格在 `test/`。另有几个独立的屏幕：`src/play/PlayScreen.tsx`（`?screen=play`，六种离开输入框的手势）、`src/liquid/LiquidScreen.tsx`（`?screen=liquid`）并排比较六种用玻璃融合做的 agent 交互，`src/console/ConsoleScreen.tsx`（`?screen=console`）是手机上的 agent 控制台：权限、力度、审批、停止等控件都从输入框长出来，标签栏在往回翻时融进输入框（名字表在 `src/showroom/Showrooms.ts`） |
| `web/` | 浏览器端：`index.html`（标记、样式，以及一段启动脚本：从本构建的目录加载 `main.mjs`，启动失败时显示原因并提供「重新加载」）、`main.mjs` 与 `page_*.mjs`（页面逻辑，按职责分模块：加载引擎、帧循环、输入、文本输入、视口、外观、调试面板、service worker）、`rhi_webgpu.mjs`（WebGPU 合成器）、`emoji_raster.mjs`（用浏览器的表情字体画表情）、`scene_abi.mjs`（生成的 ABI 常量）、`sw.js`（离线启动的 service worker）、`manifest.webmanifest`、`icons/`、`fonts/`、`wasm/`（入库的 `neovaldi_wasm_bin.{js,wasm}`） |
| `android/` | 宿主的视图 `ValdiGlassSurfaceView`（`host/`）、`neovaldi_android_library.bzl`、展馆的应用壳（`app/`）、字形图集的 JNI（`jni/`）、打包脚本 `build_official_valdi_apk.sh` |
| `ios/` | iOS 宿主 `NeoValdiMetalView`、`neovaldi_xcframework.bzl`，展馆的 framework（`gallery/`） |
| `deploy/` | Cloudflare 部署配置（`cloudflare.config.ts`，站点 `design.wisp.me`） |
| `tools/` | 构建、生成与检查脚本，见下 |
| `package.json`、`package-lock.json` | 钉住检查用的 TypeScript（5.8.3）；`npm ci` 只装它 |
| `tsconfig.base.json` | 两个 TS 模块共用的编译选项与路径映射 |
| `BUILD.bazel` | 引擎核心的目标：`:valdi_glass_scene`、`:valdi_glass_renderer`、`:valdi_glass_wasm`、`:valdi_glass_android_vulkan`、`:valdi_glass_apple`，测试 `:scene_test`、`:frame_plan_test`、`:emoji_test` |

### 引擎里的几个部件

- **场景**（`:valdi_glass_scene`）：没有依赖的纯数据层。`scene.hpp` 里的实例结构是手写的，成员、类型和次序由 `gen_scene_abi.mjs --check` 对 `scene_abi.json` 核对。一个实例怎么画写在它的标志字里，由建场景的一方说一次：玻璃是 `GlassFlags`（材质、表面模式），矩形是 `QuadFlags`（`QuadMode`：填充、辉光、流光；对角渐变；键帽）。规划器、渲染器和着色器只读标志，不从宽度的正负、曲率或角度去猜；`--check` 会拒绝着色器里这样的比较。裁剪不在标志字里：八种实例各有一个 32 位的 `clip_id` 字段（0 是不裁剪，否则是 `clips` 里的下标加一），距离场玻璃也一样。
- **帧规划器**（`FramePlanner`，`frame_plan.hpp`）：对每个渲染器只做一次的决定都在这里：批次的绘制次序，何时把已画的内容截取为后面玻璃的背景、截取屏幕的哪一部分，哪些模糊通道构成这次截取，哪个批次读哪次截取，背景是重画还是沿用上一帧，建哪些 JFA 距离场。结果是一串步骤，渲染器持有步骤里点名的 GPU 资源并按次序执行。Web 端的合成器每帧通过 Wasm 导出的 `neovaldi_plan_frame` 取得计划并执行；原生渲染器默认也执行计划（`execute_plan`）。两端默认都保留 `Content`、`Composite` 两层，只重画变了的部分；回退开关：原生 `VALDI_GLASS_FRAME_PLAN=0`（旧路径 `encode_scene`）、`VALDI_GLASS_FRAME_PLAN_RETAIN=0`（计划路径但每帧整帧重画），Web 页面加 `?retain=0`。见 `tools/native_golden/README.md` 与 `PLAN.md` A4。
- **图集**（`TextAtlas`，`text_atlas.hpp`）：两张固定大小的纹理，单色 R8 2048²（字形、矢量路径）与彩色 RGBA8 1024²（图片、表情），各 4 MB，不会增长。纹理从上到下分成搁板，搁板从左到右分成位置；没有空位时，最久没用过的一段相邻位置或相邻搁板让出来，够用为止，本帧用过的永远不让。所以每次使用都要告诉图集（`use`、`touch`）；自己留着条目指针的，`eviction_epoch()` 变了就得重新取。位置会换主人，条目的序号（`serial`）不会重复：`set_atlas_place` 把坐标和序号一起写进实例的 `atlas_serial`，序号参与实例哈希，所以保留层、保留的背景和距离场里凡是画过旧主人的地方都会重画，别处不受影响。长边超过 512 像素的图片按光强平均缩到 508 像素，显示得比这更大时改用自己的纹理（见下一条）。本帧要用的东西真的放不下时，缺了什么记在 `shortfall()` 里，由宿主报错；如果只是摆放零碎造成的（面积够），下一帧整张重排一次（`wants_frame()`）。
- **大图片**（`ImageTextures`，`image_textures.hpp`；由 `TextAtlas` 持有）：图片用图集里的精灵还是自己的纹理，只在 `TextAtlas::place_image` 决定一次，依据是图片在屏幕上占多少像素（含图层的变换和密度），所以缩略图不会上传原图，被变换放大的图片会换成更细的。纹理是源图对半缩若干次，不小于显示的大小，长边不超过 4096；显示大小在某个界限附近来回时不换纹理。所有这类纹理合计不超过 64 MB（`kDefaultMaxBytes`），放不下时最久没用的让出来，本帧用过的不让；仍放不下就画得糙一级，直到退回图集。纹理的 id 与图集条目的序号同一个计数，不重复，既在批次上（`image_texture`，执行端按它绑定）又在实例的 `atlas_serial` 上，所以保留层照常保留——这与外部纹理（视频，`texture_id`）不同，后者每帧都算变了。像素上传后就释放；丢了设备的渲染器经 `mark_all_dirty()` 让它们重做。
- **图片从哪来**（`EngineSession::registerImageLoading`）：`<image src>` 接受应用自带的图片、`file://`、`data:`（base64 与百分号编码）和 `http(s)://`。下载、取消、解码后的缓存（64 MB，两分钟没用就丢）都是上游的 `ImageLoader`；平台只提供两样：`httpRequestManager()`（`valdi_http` 模块也用它）和 `decodeImage()`（引擎自己只解 PNG）。
- **宿主核心**（`//valdi_glass/host:host_core`）：`EngineSession` 按约定是单线程的，创建它的线程就是它的引擎线程。宿主给它表面的尺寸和输入，每帧推进一次，把返回的场景呈现出来（`FrameResult::changed` 为假时不必呈现）。
- **彩色表情**：平台实现 `IHostPlatform::rasterizeEmoji` 就有彩色表情（不实现时表情按普通文字处理）。排版把每个表情簇单独成段，场景把它画成彩色图集里的一个精灵，位图每个簇每个字号只向平台要一次。目前 Web 宿主实现了它（`web/emoji_raster.mjs`）。
- **绘图后端开关**：`--valdi_drawing_backend=glass`（`//bzl/valdi:drawing_backend`，默认 `skia`）让 `//snap_drawing:snap_drawing_cc` 与 `//valdi:valdi_snap_drawing` 把上游源码编译在 Skia 垫片上，并按 `skip_drawing/glass_backend.bzl` 换入 `skip_drawing/src/` 下的文件。

## 构建配置

定义在仓库根的 `.bazelrc`：

| 配置 | 作用 |
|---|---|
| `--valdi_drawing_backend=glass` | 选择 glass 绘图后端（默认 `skia`） |
| `--config=glass` | 各平台发布的引擎：QuickJS 加 glass 后端，测试也用它 |
| `--config=glass_android`、`--config=glass_ios` | 上面的配置，为 arm64 的 Android、iOS 优化构建 |
| `--config=glass_wasm` | Wasm 展馆的完整参数：QuickJS、glass 后端、Emscripten 需要的警告与异常开关、`--compilation_mode=opt`。发布用的 Wasm 是优化构建 |
| `--config=glass_wasm_dbg` | 同上但 `--compilation_mode=fastbuild`：带断言，编译更快 |

## 构建、运行、部署 Web 展馆

```bash
# 1. 构建 Wasm，并把 neovaldi_wasm_bin.{js,wasm} 拷进 valdi_glass/web/wasm/
#    等价于 bazel build --config=glass_wasm //valdi_glass/valdi_backend:neovaldi_wasm 再拷贝产物。
#    用环境变量 BAZEL 指定 bazel 可执行文件。
bash valdi_glass/tools/build_wasm_webgpu.sh

# 2. 本地起服务（不缓存），用浏览器打开；加 ?gpu=webgl2 强制用 WebGL 2；加 ?debug 显示帧统计
python3 valdi_glass/tools/serve_webgpu.py                 # 默认 valdi_glass/web，端口 8765
python3 valdi_glass/tools/serve_webgpu.py <目录> <端口>

# 3. 生成要部署的静态站点（默认输出到 .cloudflare/web-dist）
bash valdi_glass/tools/stage_web_dist.sh [输出目录] [web 源目录]
```

`stage_web_dist.sh` 做的事：先跑 `gen_scene_abi.mjs --check`、`gen_effects.mjs --check`（合成器、着色器或引擎源码与 ABI 不一致时什么都不生成）；把 `web/` 拷出来并把符号链接换成实体文件；核对必需的文件都在且非空；算出本次构建的标识（所有文件的哈希），把整个构建放进 `b/<标识>/`，并给 `index.html` 和 `sw.js` 盖上这个标识。

生成的站点：

```
index.html  manifest.webmanifest  icons/   入口：浏览器按固定名字来取的文件，是 b/<标识>/ 里同名文件的副本
sw.js                                      service worker，盖有构建标识与文件清单
b/<标识>/                                  整个构建：index.html、main.mjs、page_*.mjs、wasm/、fonts/、着色器……
_headers                                   缓存时长（Cloudflare 的格式，本身不对外提供）
```

**一个页面加载的所有文件都来自同一个构建。** `index.html` 里只有一处写着构建标识，页面从 `b/<标识>/main.mjs` 起步，之后每个文件（模块、Wasm、着色器、字体）都相对于需要它的那个模块去取，所以全在 `b/<标识>/` 里。标识是内容的哈希，`b/` 下的一个路径永远只对应一份内容：发布进行到一半、HTTP 或 CDN 缓存、service worker，都不可能把另一个构建的文件交给这个页面。service worker 只从自己构建的目录取文件，放进以标识命名的缓存，接管时删掉其他构建的缓存；它回答导航用的也是 `b/<标识>/index.html` 这一份。

主机要做的（`_headers` 已写好，`cf deploy` 会读它）：`/b/*` 发 `Cache-Control: public, max-age=31536000, immutable`；`/`、`/index.html`、`/sw.js`、`/manifest.webmanifest`、`/icons/*` 发 `no-cache`（每次都向源站确认）。入口文档一旦被长期缓存，浏览器会一直指向一个已经不存在的构建。

主机只保留最新一次发布。发布时正加载到一半的旧页面会发现自己的文件没了（404）：它向主机问一次现在的构建是哪个，不是自己就整页重新加载到新构建，每个构建只这样做一次；其他启动失败（断网等）显示「启动失败」和「重新加载」按钮，不会停在「正在加载」。本地直接用 `serve_webgpu.py` 打开 `web/` 时标识是 `dev`，文件就在 `index.html` 旁边，不需要这一步。

部署的是 `web/` 里**入库**的内容，包括 `web/wasm/` 下的 Wasm：改了 TSX 或 C++ 之后，要重新构建并提交新的 `neovaldi_wasm_bin.{js,wasm}`，线上才会变。`.github/workflows/deploy-design.yml` 是手动触发的部署（`stage_web_dist.sh` 后 `cf deploy`）；按该文件的注释，推送后的自动部署由 Cloudflare Workers Builds 直接接在仓库上。

只改了 TSX 时不需要动 C++，但仍要走第 1 步：TSX 被编译成 `.valdimodule` 并嵌进 Wasm。

## 其他平台

```bash
# Android：交叉编译 .so（--config=glass_android，NDK 由 Bazel 下载）、编译着色器、打包签名 APK 并安装
ANDROID_SERIAL=<设备序列号> bash valdi_glass/android/build_official_valdi_apk.sh

```

iOS 宿主在 `ios/`（`NeoValdiMetalView`），展馆的 framework 是 `//valdi_glass/ios/gallery:NeoValdi`，只能在 Mac 上构建；`tools/ci/glass_ios.sh` 会先编着色器再编 framework。macOS 目前没有宿主：旧的那个只画一帧静态画面，已删除，待基于 `host/` 重写（`PLAN.md` 的 H5）。

### 把应用接进宿主

应用依赖宿主，宿主不依赖任何应用。应用做两件事：

1. **把自己的模块和宿主链接成一个库**，写在应用自己的 BUILD 文件里。模块把自己注册进与它链接在一起的引擎，所以两者必须在同一个二进制里。

   ```python
   load("@valdi//valdi_glass/ios:neovaldi_xcframework.bzl", "neovaldi_xcframework")
   load("@valdi//valdi_glass/android:neovaldi_android_library.bzl", "neovaldi_android_library")

   # NeoValdi.xcframework
   neovaldi_xcframework(
       name = "NeoValdi",
       bundle_id = "com.example.my_app.neovaldi",
       modules = [":my_module_native_desktop"],
   )

   # :libvaldi_glass_android.so
   neovaldi_android_library(modules = [":my_module_native_desktop"])
   ```

2. **创建宿主的视图时说出根组件**，连同它的属性（一个 JSON 对象）：

   ```objc
   NeoValdiMetalView *view = [[NeoValdiMetalView alloc] initWithFrame:frame
                                                   rootComponentPath:@"App@my_module/src/App"
                                                      propertiesJson:@"{\"title\":\"Hello\"}"
                                                        metallibPath:nil];
   view.onEvent = ^(NSString *type, NSString *value) { /* … */ };
   ```

   ```java
   ValdiGlassSurfaceView view =
       new ValdiGlassSurfaceView(context, "App@my_module/src/App", "{\"title\":\"Hello\"}");
   view.setOnEventListener((type, value) -> { /* … */ });
   ```

   Web 上是 `_neovaldi_init_root(宽, 高, 密度, 根组件路径, 属性)`，事件到 `Module.onRootEvent`。之后用 `setPropertiesJson`（Web 是 `_neovaldi_set_root_json`）整份替换属性。

根组件的视图模型是应用的属性，加上宿主知道的几项：`viewportWidth`、`viewportHeight`、四条 `safeArea*`、`keyboardInset`、`editingFieldBottom` 和 `onEvent(type, value)`；同名时以宿主的为准。清单和规则写在 `host/include/valdi_glass_host/AppRoot.hpp`，三个平台共用这一份实现。应用自己的事（手机布局还是桌面布局、震动、收起键盘的时机）由应用决定，宿主不认识这些事件名。展馆就是这样接进来的：`android/app/`、`ios/gallery/`。

`tools/compile_shaders.mjs` 用 `naga` 把 `shaders/valdi_glass.wgsl` 编成 Vulkan SPIR-V（`build/spv/`）和 Metal MSL（`build/valdi_glass.metal`）。WebGPU 直接用 WGSL，不需要这一步。

`tools/gen_webgl_shaders.mjs` 用同一个 `naga` 把同一份 WGSL 译成 WebGL 2 的 GLSL，写进 `web/shaders_webgl2.mjs`（提交进仓库，不要手改）。改了 WGSL 或 `web/shader_stages.mjs` 后要重跑；`--check` 不需要 `naga`，只核对它是不是由现在的源码生成的，发布脚本和 CI 都会查。

特效包（`effects/`）改了以后，先跑 `tools/gen_effects.mjs` 再跑上面这个；格式见 `docs/effects.md`；边改边看用 `node valdi_glass/tools/effect_lab.mjs`。

## 检查

| 检查 | 怎么跑（仓库根目录） | 在 CI 里 | 管什么 |
|---|---|---|---|
| 引擎的全部测试 | `tools/ci/glass_engine_tests.sh engine` | 是 | `//valdi_glass/...` 里的测试（新加的自动算进来），加上只有 glass 后端才能编的两个，都用发布时的配置（`--config=glass`）：场景、帧规划、图集、表情、光；宿主的度量、指针时钟、线程队列、根组件；场景构建器对真实的图层树（祖先的缩放与旋转作用于每一种图元）；上游图层树的用例 |
| 组件库规格（Valdi 运行时） | `tools/ci/glass_engine_tests.sh kit` | 是 | 下一项的同一批规格，在真正的运行时里，用网页版的 JS 引擎。默认的 Hermes 在 Linux 上不转换含非 ASCII 字符的字符串的大小写，`GlassCommands` 的排序规格在它上面不过 |
| 属性契约 | `node valdi_glass/tools/check_glass_attributes.mjs` | 是 | `glass_kit/src/GlassAttributes.ts` 声明的属性名与 `SkipGlassLayers.cpp` 绑定的一致 |
| WebGL 着色器 | `node valdi_glass/tools/gen_webgl_shaders.mjs --check` | 是 | `web/shaders_webgl2.mjs` 由现在的 WGSL 译出 |
| 特效包 | `node valdi_glass/tools/gen_effects.mjs --check` | 是 | 特效表和组件由现在的 `effects/` 生成；包的格式、参数和循环合规 |
| 场景 ABI | `node valdi_glass/tools/gen_scene_abi.mjs --check` | 是 | 生成的文件没有过期；手写的声明（C++ 实例结构、WGSL 结构）与 `scene_abi.json` 一致 |
| 分叉防漂移 | `valdi_glass/tools/check_skip_drawing_drift.sh` | 是 | `skip_drawing/src/` 里的文件与 `tools/skip_drawing_drift.allowlist` 记录的一致：不得有与上游相同的副本，覆盖文件与上游的差的大小也在记录里，变了就报。有意改动分叉时用 `--update` 重写记录 |
| 组件库类型 | `valdi_glass/tools/check_kit_types.sh` | 是 | `glass_kit` 与 `valdi_tsx_app` 的源码和规格通过类型检查，含 `noUnusedLocals` |
| 组件库规格（node） | `valdi_glass/tools/run_kit_specs.sh` | 是 | `glass_kit/test/*.spec.ts` 与 `valdi_tsx_app/test/*.spec.ts`，几秒出结果 |
| 网页的模块 | `node --test valdi_glass/tools/page_*_test.mjs` | 是 | 网页版 App 的文件和它们的保存、时区、按键、文字输入、页面的系统服务（相机、声音、设备、地图等），画布的像素数 |
| 原生渲染器基准图 | `tools/ci/glass_native_golden.sh`；细节见 `tools/native_golden/README.md` | 是（默认的计划路径加保留层，两个档） | 固定场景经原生渲染器离屏渲染，与入库的记录比较；不经过 Bazel |
| 展馆像素对比 | 见 `tools/visual/README.md` | 否 | 两份 `web/` 目录各截十个状态逐像素比较，用来证明一次重构没有改变画面；`emoji_input.js` 另查输入框里的表情（光标与退格不落在表情中间） |
| Web 保留层 | `node valdi_glass/tools/web_retain_check.mjs <index.html 的地址>`（需要 Playwright，用法见文件头） | 否 | 同一串交互下，Web 合成器带保留层与每帧整帧重画（`?retain=0`）显示的像素相同 |
| 发布的页面 | `tools/ci/glass_web_checks.sh`（需要 `npm ci` 和 Playwright 的 Chromium） | 是，用刚编出来的引擎 | 生成要部署的站点再检查：service worker 缓存里正好是本构建目录的全部文件，断网能启动（`pwa_offline_check.mjs`）；静止时不画、滚动时每帧的工作量不超预算（`visual/work_smoke.mjs`）；控制台输入框平滑移动（`visual/passage_smoke.mjs`） |
| Android 应用 | `valdi_glass/android/build_official_valdi_apk.sh` | 是 | 展馆的 `.so`、Java 宿主、SPIR-V 能编出来并打成 APK；不运行 |
| iOS framework | `tools/ci/glass_ios.sh`（只能在 Mac 上） | 是 | Metal 着色器、iOS 宿主和展馆能编出来；不运行 |
| 发布切换 | `node valdi_glass/tools/release_switch_check.mjs <站点A> <站点B>`（需要 Playwright，自带服务器；两个站点由 `stage_web_dist.sh <目录> <web 源目录>` 从不同的源生成，用法见文件头） | 否 | 加载途中主机从构建 A 换成 B（在加载的多个位置上切换，含 Wasm 的 `.js` 与 `.wasm` 之间）：页面最后在运行，且用到的文件只属于一个构建；请求中断时显示失败并能重新加载；已安装的 service worker 从 A 升到 B 后只提供 B，A 的缓存被删掉，断网可启动 |

CI 是 `.github/workflows/glass-checks.yml`，每个作业跑上面的一两行；`swiftui-checks.yml` 管 `valdi_swiftui`。用 Bazel 的每个作业各有一份磁盘缓存，由 main 上的构建更新，PR 从它开始编；MODULE.bazel 或工具链变了，那一次接近全量编译。网页引擎和 APK 留在每次运行的产物里（`neovaldi-wasm`、`gallery-apk`）。

### 组件库的两个检查

```bash
(cd valdi_glass && npm ci)                # 一次：装 package-lock.json 钉住的 TypeScript 和 Playwright
valdi_glass/tools/check_kit_types.sh
valdi_glass/tools/run_kit_specs.sh [--verbose] [文件名里的子串]
```

实现在 `tools/kit_specs/`：

- `tsconfig.json`：两个模块的源码与规格，继承 `tsconfig.base.json`，加 `noUnusedLocals`。
- `check_types.cjs`：用 TypeScript 的编译器 API 检查这个项目。Valdi 模块经路径映射以**源码**形式编译进来（不是声明文件），所以项目的每条规则也落到它们头上，`skipLibCheck` 豁免不了。`noUnusedLocals` 是本目录给自己文件定的规则：`valdi_glass/` 之外的文件里未使用的局部变量不报，其余错误不论在哪个文件都报。
- `run_specs.cjs`：把每个 `*.spec.ts` 连同它导入的文件编译到临时目录，每个规格文件各起一个进程，在仓库自带的 jasmine-core（`src/valdi_modules/src/valdi/jasmine`，Valdi 模块测试用的同一份）下运行。规格失败、文件里没有规格、有被聚焦或跳过的规格、或进程没有给出结果，都算失败。
- `valdi_stubs.cjs`：node 里没有 Valdi 运行时。规格导入的 Valdi 模块，不依赖运行时的直接跑它自己编译出的源码（如 `valdi_core/src/Component`、`valdi_core/src/SystemFont`）；跑不了的在这里按名字给替身，只带用到的成员（目前只有 `valdi_core/src/provider/createProvider`）。两者都不是的模块会让运行以它的名字失败，所以规格开始依赖更多运行时时会说出来，而不是悄悄通过。

规格不能导入 `.tsx` 组件：node 里没有渲染器。要测的逻辑放进 `.ts` 模块。

## 生成的文件

不要手改；改 `abi/scene_abi.json` 后运行 `node valdi_glass/tools/gen_scene_abi.mjs`：

- `include/valdi_glass/scene_abi.hpp`、`include/valdi_glass/scene_abi_check.hpp`
- `web/scene_abi.mjs`
- `glass_kit/src/GlassAbi.generated.ts`
