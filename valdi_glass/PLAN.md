# Valdi-Glass 后续工程规划

本文是给接手团队的工作说明，覆盖两件在云端容器里无法编译验证的事：

- **A. 原生渲染器改用帧规划器**（Android Vulkan、macOS Metal）
- **B. 收回 `skip_drawing` 分叉、宿主共用核心**

行号取自撰写时的工作区，可能有几行偏移。标注「推断」的结论来自读代码时的推理，没有运行验证，动手前请先复核。路径均相对 `valdi_glass/`，以 `/` 开头的相对仓库根。

## 0. 已经定下的方向

- 持续跟随 Snap 上游 Valdi。`skip_drawing` 要并回上游目录，由构建配置切换后端，不做成独立替代品。
- 只保留官方运行时这条线：TSX 展馆 → Valdi 运行时 → 图层树 → `SkipGlassSceneBuilder` → `GlassScene` → 渲染器。更早的桥接实现删除，不维护。
- 同一个决定只写一处。出现两份实现时，选单一来源那条路。
- 视觉不妥协：任何阶段都要有像素对比作为验收。

## 1. 现状速览

| 层 | 位置 | 状态 |
|---|---|---|
| 内存布局、枚举、标志位 | `abi/scene_abi.json` + `tools/gen_scene_abi.mjs` | 单一来源，`--check` 在 CI 里 |
| 帧的编排 | `src/frame_plan.cpp`、`include/valdi_glass/frame_plan.hpp`（`FramePlanner`） | Web 与原生都由它决定；原生的旧路径还在，默认关闭，等真机确认后删除 |
| Web 合成器 | `web/scene_compositor.mjs` | 只执行计划 |
| 原生渲染器 | `src/glass_renderer.cpp`（2245 行） | 默认执行计划（`execute_plan`）；旧路径 `encode_scene` 仍在同一文件里。下面 A1、A2 的行号与「原生」一栏说的是旧路径 |
| 坐标换算 | `docs/coordinates.md` | 哪几个坐标系、谁负责换算、上游哪处还不对 |
| 字形与图片图集 | `src/text_atlas.cpp`、`src/image_textures.cpp` | 一份实现，淘汰最久没用的；大图片各有纹理，合计有上限；各平台文件只负责光栅化 |
| 测试 | `tests/`（CPU 逻辑）、`tools/native_golden/`（原生渲染器，软件 Vulkan 离屏）、`tools/visual/`（浏览器里的交互与截图） | **真机、Metal 后端与动效没有自动检查** |

---

# A. 原生渲染器改用帧规划器

## A1. 原生端清单

| 文件 | 行数 | 作用 | 使用方 |
|---|---|---|---|
| `src/glass_renderer.cpp` | 1732 | `RhiGlassRenderer`。`encode_scene`（1423–1663）做所有帧决定；`execute_layer_batches`（983–1328）画一层；`capture_and_blur_into`（316–380）；`present_final_texture`（1331–1402） | Android、macOS |
| `include/valdi_glass/rhi.hpp` | 191 | `IRhiDevice` / `IRhiCommandEncoder`，20 条管线 | 渲染器与后端 |
| `src/rhi_vulkan.cpp` | 1805 | Vulkan 1.1：交换链、增量呈现（505–565）、离屏 PNG（576–625）、GPU 时间戳 | 目前只有 Android 构建它 |
| `src/rhi_metal.mm` | 561 | Metal：RGBA16F EDR、离屏 PNG（240–296）。没有呈现脏区，`render_area` 只是裁剪矩形 | macOS |
| `tools/compile_shaders.mjs` | 207 | WGSL →（`naga`）SPIR-V 与 MSL | Android、macOS |

没有 GLES 后端。`rhi.hpp` 和 `SPEC.md` 提到的其他平台没有对应代码。

宿主：

| 宿主 | 入口 | 是否在官方线上 | 备注 |
|---|---|---|---|
| Android | `valdi_backend/android/official_valdi_android_jni.cpp`（850 行）+ `android/host/`、`android/app/` | 是 | 唯一在官方线上的原生宿主。保留层、脏区、增量呈现只在这里真正运行 |
| Web | `valdi_backend/wasm/neovaldi_wasm_host.cpp` + `web/scene_compositor.mjs` | 是 | 已用规划器 |
| macOS | 无 | — | 旧宿主（走旧桥，只画一帧静态画面）已删除，待基于核心重写 |

构建：只有 Bazel。Android 打包脚本 `android/build_official_valdi_apk.sh` 写死了 macOS 上的 NDK 路径。`rhi_vulkan.cpp` 没有非 Android 的构建目标。

## A2. 原生与计划的差异

计划等于线上 Web 的行为，已经过像素验证。下表每条都已在两侧代码里核实。

| # | 差异 | 原生（`glass_renderer.cpp`） | 计划（`frame_plan.cpp`） | 用户可见的后果 | 结论 |
|---|---|---|---|---|---|
| 1 | 绘制顺序 | 先按层分成三组再画（1434–1450） | 保持场景顺序（341） | 层按 背景→内容→浮层 出现时相同；交错时原生把浮层提到最上，Web 让后面的内容盖住它 | 以计划为准，另见决定 E1 |
| 2 | 屏外剔除 | `batch_is_visible`（412–466） | 没有 | 像素相同，原生省绘制 | **已搬进规划器**，两个执行端都生效：一个批次的所有实例按各自顶点着色器实际画到的范围（`FramePlanner::instance_bounds`，阴影是 模糊×2.5+4 点加偏移）都落在目标之外时，计划里没有它的步骤（JFA 玻璃逐个判）；没有被画出来的读取者不触发截取。被剔除的批次照常参与「顺序相关」的判断（浮层段、重叠玻璃），所以画面不变 |
| 3 | 截取范围 | 36 点留边；只算 GlassBg / JFA / VarBlur；对齐 16 像素（825–865） | 40 点；另含 GlassFg 和活力文字（95–154） | 见下 | 以计划为准；16 像素对齐可留在执行端做向外取整 |
| 4 | 模糊留边 | 16/16/12/8（328–367） | 16/50/23/9/6/2，由卷积核作用范围推出（`frame_plan.hpp:49–61`） | 局部截取边缘约 24 像素宽的一圈可能带着上一帧的模糊（推断，未观察） | 以计划为准 |
| 5 | 重叠玻璃的截取 | 每层都做，范围只含那一块（1074–1095） | 只在内容层，范围含整段读取者（372–393） | 见下 | 先以计划为准，再把「浮层内重叠」做成规划器功能，见 E2 |
| 6 | 着色器变体的选择 | 模式位 | 模式位 | 无 | 已不是差异。`glass_renderer.cpp:1416` 的注释过时 |
| 7 | 背景复用的键 | `hash_layer_batches`（759–823） | `GlassScene::background_hash()`（`scene.cpp:398–446`） | 原生不含裁剪矩形：背景的裁剪变了仍用旧壁纸。原生不含纹理内容：背景里的视频会冻结 | 以计划为准 |
| 8 | 距离场缓存 | 1 格，键为（宽，高，类型）（942） | 8 格，键含字形 UV 与图集条目的序号（`atlas_serial`） | 两个同尺寸的字形玻璃共用一个场，第二个画成第一个的形状 | 以计划为准。8 格约 2.1 MB |
| 9 | 原生独有的能力 | 见 A3 | — | — | 见 A3 |

**第 3 条在原生上的三个后果**

- 浮层只有活力文字、没有玻璃时，文字读的是壁纸金字塔（1593），被壁纸而不是下方内容着色。**已确认是缺陷。**
- 有玻璃时，玻璃 36 点范围之外的浮层活力文字读到的是没刷新的区域（推断）。
- 36 与 40 点之间的折射和阴影读取落在旧像素上。

**第 5 条在原生上的后果**

- 截取范围只含重叠的那一块，范围外的嵌套玻璃、活力文字读同一个金字塔的旧内容。
- 浮层里截取的目标就是该层自己的背景金字塔，之后的浮层批次读到的背景里混进了前面的浮层玻璃（推断）。
- Web 的规则由 `frame_plan_test.cpp:495` 钉住：浮层玻璃压着另一块浮层玻璃时看不到它。磨砂玻璃几乎看不出，透镜压在面板或底栏上能看出来。

**顺带发现，需要单独处理**

- **Metal 上着色器变体全是空壳**：`rhi_metal.mm:379–391` 把 `GlassBgSingle`、`GlassBgRim`、`GlassFgSingle`、`QuadSimple` 都映射到未特化的入口，因为 `compile_shaders.mjs` 没有对 MSL 做特化。BgRim 会把玻璃内部画两遍。
- **QuadSimple 的判定漏了透明度**：原生只比较 RGB，同色但透明度渐变的矩形会被画成纯色。*已修（`quad_batch_is_simple`，两条路径共用），默认路径因此变了一帧基准图。*
- **规划器可能的缺陷**：浮层截取之后 `layer_backdrop` 停在 `Local`（`frame_plan.cpp:362`），如果之后还有内容层玻璃，会读到浮层的局部截取。现有应用不会触发，没有测试覆盖（推断）。定下 E1 时一并修。
- **Android 的模糊金字塔只有下采样**（338–363）：第 1、2 级比 Web 和 macOS 糊得轻、更块状（推断，未测）。这是观感差异，不是执行端可以私下决定的优化，见 E4。
- CI 不构建任何原生目标，也不编译着色器。

## A3. 原生独有的能力怎么进计划

| 能力 | 位置 | 省什么 | 放哪 |
|---|---|---|---|
| 无变化帧直接跳过 | 1471–1477 | 全部 GPU 工作 | 规划器必须知道 |
| 保留的内容层 / 合成层目标 | 1535–1640 | 只有浮层动时不重画内容；内容没变时不重做浮层模糊 | 计划 |
| 脏区 | 564–757 | 分块渲染的 GPU 只加载和写回脏的块 | 计划：绘制步骤带矩形 |
| 增量呈现 | 1331–1402，`rhi_vulkan.cpp:540–561` | 全屏呈现拷贝 | 执行端，由计划提供本帧脏区 |
| 四分之一分辨率壁纸 | 1002–1022 | 壁纸片元减少 16 倍 | **已进计划**：能力 `FramePlanInputs::quarter_res_wallpaper`，步骤 `DrawBatchQuarterRes` 取代 `ClearScene` |
| 只下采样的金字塔 | 338–363 | 每次截取少 2 次模糊、3 次拷贝 | **已进计划**：`down_only_pyramid`；能把金字塔各级当渲染目标的执行端再声明 `pyramid_levels_are_targets`，模糊步骤直接写 `PyramidLevel1..3`，没有逐级拷贝 |
| QuadSimple | 1254–1264 | 更便宜的矩形着色器 | **已进计划**：能力 `simple_quad_pipeline`，Quad 步骤的 `variant` 是 `QuadVariant`；Web 没有这条管线，不声明，计划里恒为 `Full` |
| 浮层紧致绘制范围 | 868–935 | 浮层通道只覆盖包围盒 | 绘制步骤的矩形 |

**保留层和脏区为什么不能留在执行端**

- 规划器记着渲染器手里有什么（现有的 `held_background_`、距离场槽位）。执行端如果私自跳过规划器以为执行了的步骤，这份记录就错了，违反 `frame_plan.hpp:34–36` 的约定。
- 脏区必须和截取范围一致（原生的 `content_touched_overlay_blur`，1573–1582）。两处各管一半，正是规划器要消灭的那类问题。
- 原生现有的层哈希有和第 7 条相同的漏洞。

**计划需要新增**

- `FrameTarget` 增加 `Content`、`Composite`；`DrawBatch` / `DrawJfaGlass` 增加目标与矩形。
- 新步骤 `CopyTarget`（带矩形）；`Present` 带来源和脏区。
- 规划器状态：持有的内容层哈希、浮层哈希、浮层截取矩形；`FrameResourceLoss` 增加对应位。
- `GlassScene::content_hash()` / `overlay_hash()`，规则与 `background_hash()` 一致（裁剪按值计入，有纹理则拒绝复用）。
- 快照比对（564–757）搬进规划器或同库的 `FrameDamage`，可在 CPU 上单测。
- Web 执行端遇到未知步骤会抛错（`scene_compositor.mjs`），至少要能接受新步骤，可以忽略矩形整块画。

## A4. 分阶段迁移

每个阶段结束时原生都能发布。旧路径用运行时开关保留到阶段 5。

**阶段 0：原生基准图工具（中）**
*Vulkan 一半已有：`tools/native_golden/`（SwiftShader 离屏，19 组场景含 4 组多帧，桌面档与 Android 档，统计行入库）。它在现有原生上看到了 A2 的第 1、3、5、7、8 条和 QuadSimple 透明度缺陷，另有两处多帧残影（换字形后沿用旧距离场；浮层磨砂玻璃下的内容改变时只重画脏框，框外的模糊是旧的，仅桌面档）；浮层移开再移回逐位相同。未做：Metal、展馆十个状态、CI。*
- 新增一个测试程序：用 `GlassScene` 的 push 接口造固定场景（`frame_plan_test.cpp:13–60` 的辅助函数可以起步），经 `render_to_png` 在 Metal 离屏和 Vulkan 离屏（lavapipe 或 SwiftShader）出图。
- 要有多帧模式：同一个渲染器连续渲染 N 个场景并逐帧导出，否则保留层和脏区覆盖不到。
- 基准状态：Web 用过的 10 个（五个页面、材质面板、提示框、弹出菜单、滚动后、桌面布局），加上每条差异一个合成场景：只有活力文字的浮层；浮层玻璃压浮层玻璃；内容玻璃压内容玻璃且含嵌套；两个同尺寸字形玻璃；透明度渐变矩形；带裁剪的背景。
- 把 `frame_plan_test` 加进 CI。
- 风险：`rhi_vulkan.cpp` 从未在 Android 之外构建过；Linux 上的文字图集要走 Wasm 那条 FreeType 路径。
- Web 侧可复用的对比脚本见 A6。

*阶段 1–3 的执行端已有：`glass_renderer.cpp` 的 `execute_plan`，开关 `IGlassRenderer::set_use_frame_plan`（或环境变量 `VALDI_GLASS_FRAME_PLAN`），当时默认关（现在默认开，见阶段 4 之后的说明）。它与 `encode_scene` 共用逐批绘制（`draw_batch`、`draw_jfa_glass`、`build_jfa_field`、`draw_quarter_res_wallpaper`），RHI 没有改。`native_golden --planned` 在两个档上：A2 第 1、3、5、7、8 条全部不再出现，多帧序列与从零画逐位相同，与默认路径的逐帧差见 `tools/native_golden/README.md`。Android 档的计划用 `FramePlanInputs::down_only_pyramid`（E4 的「显式能力」那一支，默认关，Web 的计划不变）。旧决定代码还没删（要等阶段 5）。未做：Metal 上运行、真机。（屏外剔除、QuadSimple、四分之一壁纸后来都进了计划，见阶段 4 之后的说明。）*

**阶段 1：规划器决定顺序、变体、剔除（中）**
- `glass_renderer.cpp` 新增 `execute_plan`，与 `encode_scene` 并存，开关切换。规划器加剔除和矩形变体，ABI 同步。
- 验收：层按序的场景与旧原生像素一致；像 Web 的 `Plan steps/captures`（`web/page_debug.mjs:41`，`?debug` 面板）那样输出步骤数和截取数。
- 风险：Vulkan 上按步骤开关渲染通道。执行端要像 Web 的 `ensureScenePass`（`scene_compositor.mjs`）那样让连续绘制共用一个通道。

**阶段 2：截取、范围、留边（中）**
- 从计划路径删掉 `compute_glass_roi_px`、重叠逻辑（1067–1140）。RHI 不动。
- 修掉第 3、5 条在原生上的缺陷。
- 验收：合成场景与 Web 在容差内一致；用 Vulkan 的 GPU 时间戳（`rhi_vulkan.cpp:1592` 的 `rp_*` 标签）看截取成本变化。
- 风险：留边变大后 Adreno 上变慢。16 像素向外取整留在执行端。

**阶段 3：背景复用与距离场槽位（小）**
- 删 `bg_hash`、`ensure_jfa_sdf`、`jfa_cached_*`；建 8 张场纹理；`destroy_targets`（186–214）上报资源丢失。
- 验收：双字形与背景裁剪的基准图；滚动 300 帧，热身后 `BuildJfaField` 应为 0。
- 风险：改尺寸时漏报丢失，导致恢复出旧画面。

**阶段 4：保留层、脏区、呈现脏区进计划（大）**
- 涉及 `frame_plan.*`、`scene.*`、ABI 与生成器、`scene_compositor.mjs`、`glass_renderer.cpp`、`frame_plan_test.cpp`。
- **在此之前，计划路径在 Android 上每帧全量重画**，所以阶段 1–3 在 Android 上应默认关闭，见 E3。
- 验收：多帧基准图满足「经脏区得到的第 N 帧 = 从零画的第 N 帧」；`Compositor3L: hits(...)`（1652）与 `VG_TRACE … gpu=`（jni:838）在滚动和静止场景下前后对比。
- 风险最高，残影类问题都出在这里。回退：计划输入 `retain=0` 即阶段 3 的行为。

*阶段 4 的规划器与原生执行端已有（真机没有跑；默认状态见下一段：保留层现在在原生与 Web 上都默认打开）。模型：执行端在 `FramePlanInputs::retained_layers` 里声明「我保留 `Content`、`Composite` 两个目标」（结构体的默认值是否，原生执行端与 Wasm 宿主默认传是）。规划器记住每层上一帧画了什么（每个实例一条：`GlassScene::instance_hash`、它能画到的像素框、它读背景的像素框），本帧只在有差异的矩形内重画：`RestoreBackground{dst=Content, 矩形}` → 画到该矩形的批次 → `CopyTarget Content→Composite` → 浮层。浮层玻璃只要它读的范围与「内容脏区外扩一次截取能带到的距离」（`capture_reach_px`：桌面链 108 px，只降链 52 px）相交就整个重画，所以阶段 0 记下的那处残影（浮层磨砂玻璃下内容改变，框外模糊是旧的）不会出现；背景键含裁剪矩形（A2 #7）。`Damage` 步骤给出被呈现目标上变了的矩形（最多 4 个），`Present.src` 指明呈现哪个目标；场景没变时计划只有一条 `Present`（没有 `Damage`，执行端照常呈现；宿主若自己知道场景没变，可以不要这一帧）。新的丢失位 `kFrameLostLayers`；金字塔丢失、目标尺寸变化、只降链开关变化、任何一帧不带保留层的计划，都会让规划器忘掉两层。层不按序的场景退回整帧（画进 `Scene`）。执行端在计划路径上不再算任何哈希或脏区。验证：`native_golden --retained`，两个档各 55 帧「保留 = 从零画」逐位相同（含切换路径、改尺寸、图集换代、玻璃连续移动 7 帧）；工作量对比见 `tools/native_golden/README.md` 与 `work_*.txt`：全部序列合计，批次绘制 245 对 245（旧路径），截取 63 对 64，渲染通道像素基本相等，拷贝像素少约两成。*

*阶段 4 之后补上的（执行端不再做的决定）。* 屏外剔除、QuadSimple、四分之一壁纸、直写金字塔各级都由计划给出（上表与 A2 #2），执行端只声明能力；能力变化时规划器忘掉保留的一切。规划器现在看得见的两处执行端状态：没有外部纹理的彩色精灵换了取样纹理（第一个彩色字形出现时，`kFrameLostSpriteTexture`：保留的两层重画，背景里有这种精灵时背景也重画）；图集里的一个位置换了主人不是执行端状态，而是场景的一部分：实例带着图集条目的序号（`atlas_serial`），序号变了的实例按「有差异」重画，背景与距离场同理。`quad_fs` 的 `time_sec` 两个执行端都恒传 0，不建模（ABI 里已注明；着色器没改）。浮层压在「还没有任何内容画上去的背景」上时不再另做一次局部截取，直接读背景金字塔。脏区可按 `FramePlanInputs::damage_tile_px` 向外取整到整块（默认 0 = 不取整，没有猜默认值）；超过 64 个脏矩形先按 8×8 网格归并再两两合并。留边与 `capture_reach_px` 由具名的模糊偏移常量推出并用 `static_assert` 钉住，`scene_test` 核对着色器里的卷积核形状；玻璃读背景的留边随 `refract_strength` 增长（约 25 以下仍是 40 点）。**保留层现在在所有路径上默认打开**：原生默认走 `execute_plan`（`VALDI_GLASS_FRAME_PLAN=0` 回到旧路径，`VALDI_GLASS_FRAME_PLAN_RETAIN=0` 关掉保留层，`set_use_frame_plan` / `set_frame_plan_retained` 同义）；Web 的 `rhi_webgpu.mjs` 执行带保留层的计划（`Content`、`Composite` 是它自己的纹理，每个呈现帧整张画到画布上——画布的当前纹理不跨帧保留），Wasm 宿主默认 `retained_layers=true`，`neovaldi_set_retained_layers(0)` / `rhi.retainedLayers = false` 关掉。验证：`native_golden` 六种模式的像素哈希一条未变，「保留 = 从零画」全部相同；新增序列见 `tools/native_golden/README.md`；Web 用 `tools/web_retain_check.mjs`。**没有在真机上验证的**：`__ANDROID__` 分支里的增量呈现（`Damage` 矩形交给交换链）与预旋转下的矩形换算——出问题时先用上面两个环境变量回退。

*重叠内容玻璃的截取没有设上限（D 部分那条）。* 每块压着更早内容玻璃的非嵌套玻璃各做一次截取。共用一次截取只有在下面的条件下才逐位相同：后一块玻璃这一段的读取范围已经包含在那次截取的范围里，并且从那次截取到它之间画过的任何东西都不碰「它的读取范围外扩 `capture_reach_px`」。链式重叠（每块压着前一块）永远不满足——后一块必须看见前一块；只有「几块互不相邻的玻璃压在同一块大玻璃上」满足，而且要把第一次截取扩大到并集，面积可能比两次小截取还大。这种布局在现有应用里是嵌套玻璃（本来就不截取），所以没有实现；`native_golden` 的 `ab_overlapping_*` 记录了 2/3/6 块链式与 5 块星形的工作量。

**阶段 5：删除重复的决定代码（小到中）**
- 删 `encode_scene` 旧实现、`execute_layer_batches`、哈希、快照和开关。预计 1732 行里去掉约 900 行（估计）。
- 它还缺的（都不能在 SwiftShader 离屏上证明）：(1) 真机跑一遍默认已打开的计划路径：交换链增量呈现的 `__ANDROID__` 分支与预旋转（见上，未编译运行过）；(2) 真机 GPU 时间：用 `VG_TRACE … gpu=` 比较 `damage_tile_px` = 0 / 16，以及 24 点的合并间距（沿用旧值）；(3) Metal 上从未运行过计划路径；(4) Web 重新构建 Wasm 后跑 `tools/web_retain_check.mjs`。这四条过了就可以删旧路径；规划器这边已经没有只存在于执行端的决定。

**并行的一条线：把 macOS 宿主迁到图层树路径。** 不做这件事，Metal 永远只能在旧桥的单帧场景上验证。它同时属于 B 部分。

## A5. 开工前需要定的事

| # | 问题 | 建议 |
|---|---|---|
| E1 | 层交错时按场景顺序还是按层顺序？ | 场景构建器保证批次按层有序，规划器断言，并在层回落时重置背景来源。成本最低，与现有应用在两端的表现一致 |
| E2 | 浮层玻璃压浮层玻璃，上面那块要不要看到下面那块？ | 先采用 Web 的规则求一致；之后把「浮层内重叠截取」做成所有平台共有的规划器功能 |
| E3 | 阶段 1–4 之间能否接受 Android 暂时变慢？ | 不接受。用系统属性开关，默认关，阶段 4 完成后打开 |
| E4 | Android 较弱的只下采样模糊：保留还是与 Web 对齐？ | 先在目标 Adreno 上测多出的两次模糊。负担得起就对齐；否则作为规划器输入里的显式能力，不用 `#ifdef` |
| E5 | 四分之一分辨率壁纸和 QuadSimple 是否保留？ | QuadSimple 保留，做成计划变体并修透明度判定；低分辨率壁纸做成规划器标志，基准图对背景放宽容差 |
| E6 | 基准图以谁为准、容差多少？ | 观感以 Web（SwiftShader）为准；每个后端各有一套基准图，允许很小的单通道最大差（Android 是 RGBA8 sRGB，其余是 RGBA16F，不可能逐位相同） |
| E7 | macOS 在这项工作之前还是期间迁移？ | 阶段 2 之前 |
| E8 | Metal 要不要真正的着色器变体？ | 要，改动小：在 `compile_shaders.mjs` 的 MSL 步骤里按入口特化 |

## A6. 现成的验证资源

- **Metal 离屏**：`RhiMetal` 的 `render_to_png`，可用空图层；旧宿主的 `--headless` 已随它删除。
- **Vulkan 离屏**：`tools/native_golden/`（用法见该目录的 README）在 Linux 上用 SwiftShader 跑通，`rhi_vulkan.cpp` 不用改就能在 Android 之外编译，RGBA16F / RGBA32F 目标可用。`end_offscreen_frame_to_png` 在非 Apple 平台写出的是 `<路径>.ppm`，不是 PNG，工具自己转。没有 Bazel 目标（仓库里没有可依赖的 Vulkan 头文件），用 `build.sh`。
- **Web 像素对比**：`tools/visual/`（`shots.js` 用 Playwright 截 10 个状态并等待动画稳定；`compare.py` 逐通道最大差，另给出屏蔽底栏抖动几行后的结果）。用法见该目录的 README。
- **性能计数**：Android 的 `VG_TRACE`（`build=` / `gpu=` 毫秒）、`Compositor3L: hits(...)`、Vulkan 每通道 GPU 时间戳、ATrace 段 `VG.BuildScene` / `VG.VulkanSubmitPresent`；Web 的 `?debug` 显示 `Plan steps/captures`。
- **CI**：`/.github/workflows/glass-checks.yml` 跑 `scene_test`、`check_glass_attributes.mjs`、`gen_scene_abi.mjs --check`。

---

# B. 收回分叉、宿主共用核心

## B1. 分叉的真实形状

| 分叉目录 | 对应上游 | 文件数（分叉 / 上游） | 完全相同 | 有差异 | 仅分叉 | 仅上游 |
|---|---|---|---|---|---|---|
| `skip_drawing/src/snap_drawing/` | `/snap_drawing/src/snap_drawing/` | 276 / 305 | 246 | 28 | 2 | 31 |
| `skip_drawing/src/valdi/snap_drawing/` | `/valdi/src/valdi/snap_drawing/` | 71 / 75 | 60 | 7 | 4（`Glass/`） | 8（`Modules/`） |
| `skip_drawing/skia_shim/` | 替代 `@skia` | 47 个头文件 + 1 个 cpp，4018 行 | — | — | — | — |

要点：

- **347 个分叉文件里 306 个与上游逐字节相同。** 全部差异是 35 个文件、1306 行 diff 输出。
- *S1a、S2 之后的现状*：相同副本已删除，`skip_drawing/src/` 剩 38 个文件：28 个覆盖文件（与上游同路径、内容不同）、4 个 `_glass.cpp` 同级文件、6 个玻璃专属文件；与上游的差异共 1265 行 diff 输出（覆盖 934，同级 331），由 `tools/skip_drawing_drift.allowlist` 逐文件记录。上表与下面的分类是回收前的数字。
- 垫片的头文件放在**与真 Skia 相同的相对路径**上（`include/core/SkPath.h` 等），所以那 306 个文件不改就能编译。这也意味着后端可以用 Bazel `select()` 切换，不需要源码副本。
- 垫片不只是空实现：`SkCanvas` / `SkPicture` 录制命令列表供场景构建器回放；`skia_shim.cpp`（855 行）在 FreeType 上实现字体；路径、矩阵、轮廓测量在头文件里实现。
- 仅分叉的文件共 2350 行，全是玻璃专属：`SkipGlassOptical.hpp`、`SkipGlassGeometry.hpp`、`Glass/SkipGlassLayers.*`、`Glass/SkipGlassSceneBuilder.*`。

35 个差异文件按性质分四类：

| 类别 | 约行数 | 文件 | 处理 |
|---|---|---|---|
| 垫片缺 Skia 模块 | 330 | `Utils/SVGUtils.cpp`（162）、`Utils/Image.cpp`（74）、`Utils/AnimatedImage.cpp`（54）、`Text/SkFontMgrSingleton.cpp`（41） | 做成 `_glass.cpp` 同级文件，由构建选择，上游文件不动 |
| 玻璃钩子与访问器 | 300 | `Layers/LayerRoot.{cpp,hpp}`（130 / 13）、`Layers/Layer.{cpp,hpp}`（68 / 24）、`Layers/Classes/LayerClass.{cpp,hpp}`、`SnapDrawingViewManager.cpp`、`SnapDrawingViewTransaction.cpp` 的一部分，以及 `ImageLayer` / `BoxShadow` / `LinearGradient` 的只读访问器 | 见 B3 |
| **与 Skia 和玻璃都无关的行为改动** | 600 | `Layers/ScrollLayer.{cpp,hpp}`（126 / 20）、`Scroll/SpringScrollPhysics.cpp`（101）、`Utils/VelocityTracker.cpp`（86）、`Animations/SpringAnimation.{cpp,hpp}`（58 / 19）、`Scroll/IOSScroller.cpp`（24）、`Text/TextLayoutBuilder.cpp`（18）、`Classes/ScrollLayerClass.cpp`（48）等 14 个文件 | 最难的一块，见 F1 |
| 可以直接提给上游的修复 | 60 | `SpringForce`（时间用 `long` 改 `double`）、`FontManager.cpp`（对非字面量用了字面量构造）、`LayerClass.cpp:478` 空指针保护与 `:111` 函数值属性、`IOSScroller` 被忽略的 `fast` 参数、`TouchDispatcher.cpp:117` 下标 | 带测试进上游目录 |

两处**静默的行为分叉**，回收时要显式处理：

- `TextLayer`：默认垂直对齐从 Top 改成了 Center（已收回上游，由 `TextLayer.cpp` 里的 `SNAP_DRAWING_BACKEND_GLASS` 分支设置，玻璃版的头文件不再单独存在）。
- `SnapDrawingViewManager.cpp:362`：所有平台强制使用 iOS 风格的滚动器。

已经手工同步进两棵树、目前两边相同的：`EditableTextLayer.*`、`ITextInputHost.hpp`、`TextLayer.*`、`TouchDispatcher.cpp` 的「更深的手势优先」规则、`EditableTextLayerClass.*`、`ValdiUtils.cpp` 的 `quadTo` 参数顺序。对应测试只在上游目录里。

为 Wasm 改过的其他上游文件：`/valdi/BUILD.bazel`、`/valdi_core/BUILD.bazel`、`/valdi_protobuf/BUILD.bazel`、`third-party/{quickjs,djinni-support-lib,boost}`（`//bzl/conditions:wasm` 下的异常开关与宏）、`ThreadedDispatchQueue.*`（`wasmFlushAllQueues`）。

## B2. 上游目前是怎么同步的

- 仓库第一个提交 `779b17e0` 是 Valdi 连同分叉的一次性平铺导入（8903 个文件）。
- **没有上游远端、没有 subtree 元数据、没有合并历史、没有同步脚本、没有记录导入自哪个上游提交。**
- 后果：现在要更新上游，只能在没有共同基点的情况下手工三方合并，而且镜像目录要做两遍。

「持续跟随上游」在机制上要成立，必须先补这一步（阶段 S0）。

## B3. 玻璃钩子的接缝

目标是上游目录里的永久差异降到 150–200 行加 BUILD 里的 `select`（现在是约 1300 行 diff，外加手工镜像的 600 多行）。玻璃专属文件搬出上游源码目录，例如 `valdi_glass/drawing/`。

| 钩子 | 位置 | 建议的接缝 | 上游永久差异 |
|---|---|---|---|
| 每层的光学状态 `Layer::optical()` | `Layer.hpp:255,327`，回收时重置 `Layer.cpp:1281` | `Layer` 上一个不透明槽位（`Ref<RefCountable>`，回收时清空），玻璃状态是 `valdi_glass` 自己的子类。同时去掉「绘图库依赖玻璃场景库」这条反向依赖（`SkipGlassOptical.hpp:3-4`） | 约 10 行 |
| 按光学类型穿透点击 | `Layer.cpp:368-379` 与 `TouchDispatcher.cpp:145-161`，**同一规则两份** | 通用的 `Layer::setHitTestPassthrough(bool)`，由玻璃图层类设置；只留一份实现。「透明的普通图层穿透触摸」现在对所有图层生效，要改成显式开启 | 约 15 行 |
| 不绘制的帧推进 `stepFrameDirect`、`acknowledgeDisplay` | `LayerRoot.cpp:400-436`、`Layer.cpp:654` | 改成中性名字 `LayerRoot::processFrameWithoutDrawing()`。除了调用玻璃形变那一行，里面没有玻璃的东西 | 约 45 行 |
| 玻璃形变推进 `advanceGlassMotion`、`_glassInMotion` | `LayerRoot.cpp:33-95, 482-500` | 树遍历搬进玻璃扩展，由宿主核心在推进和构建之间调用；「还在动」改为宿主侧的标志 | 0 |
| 只读访问器 | 多处 | 保留为普通访问器 | 约 40 行 |
| 注册玻璃图层类 | `SnapDrawingViewManager.cpp:370` | `registerLayerClass` 本来就是公开的（`SnapDrawingViewManager.hpp:63`），由宿主核心在构造后调用 | 0 |
| 基类附加光学属性 | `LayerClass.cpp:197` + `friend` | 视图管理器上一个「附加基础属性绑定器」回调列表 | 约 12 行 |
| 首帧不做动画的判断 | `SnapDrawingViewTransaction.cpp:126-168`，依赖 `optical().has_layout_frame` | 不依赖光学状态：`Layer` 上一个中性的「已布局过」标志，或把规则本身提给上游 | 约 15 行 |

## B4. 构建：后端由配置选择

仓库里已有先例：`//bzl/valdi:js_engine`（`--valdi_js_engine`）、`lottie_enabled`、`//bzl/conditions:wasm`。

- 新增 `string_flag //bzl/valdi:drawing_backend`，取值 `skia`（默认）和 `glass`，别名 `--valdi_drawing_backend`。
- `/snap_drawing/BUILD.bazel` 的 `snap_drawing_cc`（36–103）：`deps` 在 glass 下换成垫片，`srcs` 在 glass 下排除 18 个仅上游的文件并加入 `_glass.cpp` 同级文件，定义 `SNAP_DRAWING_BACKEND_GLASS`。
- 外层按平台的 `select` 在 glass 下必须一律走 `:snap_drawing_cc`（Android / Apple 的变体需要真 Skia 的 GPU 上下文）。
- `/valdi/BUILD.bazel` 的 `valdi_snap_drawing`（185–201）同样处理；`Modules/` 的 8 个文件要么能在垫片上编译，要么排除。
- 默认值不变，所以上游的 Skia 目标和测试不受影响。
- 分叉现在用 `-fno-exceptions`，Wasm 构建又靠命令行上两个 `--per_file_copt` 打开异常，且每次构建后都要还原 `MODULE.bazel.lock`。把这些折进 BUILD 的 `select`，让构建命令不带特殊参数。
- 新增一个用 glass 后端构建的 `cc_test`，跑上游同一批测试源（去掉 Skia 光栅相关的）。现在没有任何测试让垫片接受上游的手势、滚动、文本测试。

## B5. 分叉回收的阶段

| 阶段 | 内容 | 规模 | 风险 | 验收 |
|---|---|---|---|---|
| S0 | 盘点与防漂移：脚本跑两次 `diff -rq`，对照入库的白名单，新增差异或已列差异变大即失败，接入 `glass-checks.yml`。找出导入所基于的上游提交，把 Snap 仓库加为远端，重建为「上游快照分支 → 合入 main」，记录基点 | 小 | 无 | 在当前提交上得到与 B1 一致的数字 |
| | *S0 的防漂移部分已完成*：`tools/check_skip_drawing_drift.sh` 与 `tools/skip_drawing_drift.allowlist`（记录每个差异文件及其差异行数），已接入 `glass-checks.yml`；`frame_plan_test` 也已加入 CI。上游基点与历史重建尚未做 | | | |
| S1a | 可提给上游的修复进上游目录，逐个带测试，再从分叉差异里删除 | 小 | 低 | `bazel test //snap_drawing:test //valdi:test_snap_drawing`（Linux 与 macOS） |
| | *S1a 已完成（一项除外）*：`SpringForce` 的毫秒与精度、`IOSScroller` 被忽略的 `fast` 参数与 `base<=0` 保护、`TouchDispatcher` 的下标、`LayerClass` 的空视图节点保护已进上游目录并各带测试（去掉修复后 6 个新用例失败、1 个崩溃）；`FontManager.cpp` 上游写法在功能上等价，分叉改回上游。`LayerClass.cpp` 的「属性值直接是函数」是扩展而非修复，留在覆盖文件里。`IOSScroller` 的 `velocityLength <= kThreshold` 保护与 `TouchDispatcher::cancelGestureRecognizersBeforeIndex` 的改写未取，归 S1b | | | |
| S1b | 600 行行为改动逐项定夺（F1） | 大 | **高**：改变所有 Valdi 使用方的滚动手感 | 上游测试，加上展馆滚动在改动前后的轨迹与像素对比 |
| S2 | 后端由构建配置选择（B4），删除 306 个相同副本，宿主依赖改指上游目标 | 中 | 中 | 默认配置下上游测试不变；glass 配置下 `scene_test`、`frame_plan_test`、Wasm 构建、展馆像素对比、Android `.so` 能链接 |
| | *S2 已完成*：`//bzl/valdi:drawing_backend`（`--valdi_drawing_backend`，默认 `skia`）；glass 下 `//snap_drawing:snap_drawing_cc` 与 `//valdi:valdi_snap_drawing` 按 `skip_drawing/glass_backend.bzl` 的清单编译上游源码加分叉目录里的文件，被覆盖的上游头文件不进 `hdrs`，所以只有一份可被包含；工具链二进制经 `valdi_toolchain_transition` 固定用 Skia（Bazel 8.2 会把 Starlark 标志带进 exec 配置）；Wasm 的完整参数是 `.bazelrc` 的 `glass_wasm` 配置；防漂移检查改为「分叉目录里不得有与上游相同的文件，清单与目录一致」。展馆十个状态像素相同。`bazel test --valdi_drawing_backend=glass //snap_drawing:test_glass` 跑上游用例，全部通过；覆盖文件有意改动的两处行为（透明图层穿透点击、滚动动画第一帧就移动）写在用例里：盖在上面的图层给了底色，帧数按后端分开断言。收回这两处仍是 S1b、S3 的事。未做：全局 `-Wno-…` 与两个 `--per_file_copt=…-fexceptions` 仍在 `glass_wasm` 配置里，没有折进 BUILD（改全局编译参数会重编全部目标）；Android `.so` 只做了分析，未在本机编译 | | | |
| S3 | 玻璃钩子换成 B3 的接缝，玻璃文件搬到 `valdi_glass/drawing/` | 中到大 | 中：场景构建器大量使用 `optical()`，回收重置的语义要保住 | 同 S2，另加穿透标志与无绘制帧推进的上游测试 |
| S4 | 删除 `skip_drawing/`，防漂移检查改为「该目录不得存在」，更新 `README.md` 与 `SPEC.md` | 小 | 低 | 全量 CI |

供参考：`//snap_drawing:test` 在云端容器里构建并通过过，手势、文本、滚动相关的 101 个用例全过。`valdi/test/snap_drawing/` 下的监听器测试没有跑过。

## B6. 宿主现状

| 宿主 | 文件 | 结论 |
|---|---|---|
| Web | `valdi_backend/wasm/neovaldi_wasm_host.cpp`（H1 前 825 行，现 418 行；下表 W 行号指 H1 前的版本）、核心 `host/`（`EngineSession.cpp` 651 行，头文件 394 行） | 保留 |
| Android | `valdi_backend/android/official_valdi_android_jni.cpp`（850 行）、`android/host/java/com/valdiglass/ValdiGlassSurfaceView.java`（296 行） | 保留 |
| macOS | 无 | 旧宿主不显示 TSX 展馆，已删除；基于核心重写（H5） |
| 旧桥 | — | 只被 macOS 旧宿主使用，已随它一起删除 |

Web 与 Android 两个宿主逐项对比（W / A 后是各自文件的行号）：

| 职责 | Web | Android | 说明 |
|---|---|---|---|
| 模块加载器 | W107-137 | A233-266 | 除日志外完全相同 |
| 运行时启动 | W480-501 | A464-485 | 逐个参数相同 |
| 字体、资源、视图管理器 | W447-451 | A422-427 | 重复。**Web 注册成了 Android 平台（W451）** |
| JS 引擎 | QuickJS，有空指针检查（W442） | Hermes，无检查（A419） | 不一致 |
| 运行时监听器 | 回调里同步重新布局（W458-478） | 推迟到主队列并去重（A432-462） | 不一致；两边都捕获裸的会话指针 |
| 根视图模型 | 标题、紧凑、安全区、键盘高度、输入框底边（W308-316） | 标题、紧凑、安全区（A307-313） | **Android 从不上报键盘高度和输入框位置** |
| 视口与密度 | W507-536 | A509-545 | 密度存在五处。**两个宿主在改尺寸时都不更新运行时的密度。** Android 在取锁前写 `density` / `width_pts`（A513-515） |
| 触摸转事件 | W625-693 | A573-705，帧里还有一份 A755-788 | 时钟偏移与位移的计算**共有 5 份** |
| 滚轮 | W696-731 | **没有** | 缺口 |
| 文本输入 | `WasmTextInputHost`（W164-226） | **没有**：`nativeIme*`、`nativeEditCommand` 是空函数（A707-717） | 缺口：Android 上输入框无法输入 |
| 帧推进 | W737-762 | A792-814 | 结构相同 |
| 无变化跳过 | 场景哈希加图集脏标记（W771-776） | 宿主里没有 | 不一致 |
| 帧规划 | 宿主里调用规划器（W807-813） | 没有 | 即 A 部分 |
| 设备丢失恢复 | `neovaldi_invalidate_presentation`（W794-800） | 没有 | 缺口 |
| 销毁 | **没有**：再次初始化直接替换会话，不销毁 | 析构 A344-364 | 见下 |

Android 的线程与销毁（读代码得出的推断，需上机确认）：

- 所有 JNI 入口都来自 UI 线程，排队的任务也在 UI 线程的 looper 上执行。`tree_mutex` 唯一的跨线程用途是 A213-215「正在销毁时在调用线程上内联执行」这个分支。
- 先检查后入队的竞争：线程在 A213 读到「未在销毁」，在析构函数唯一一次排空（A349）之后才入队（A219），之后会永远阻塞在 A223；`fullTeardown()`（A355）又在等这个线程。
- `wake_fd_` 在 UI 线程关闭（A144），`signalWake`（A195-199）可能在别的线程读它，有描述符被复用的隐患。
- 每次 `surfaceCreated` / `surfaceDestroyed` 都会重建整个运行时（Java 122-203）。

## B7. 宿主核心的设计

新建平台无关的库 `valdi_glass/host/`（依赖运行时、绘图、场景；不含 JNI，不含 Emscripten），核心类型暂名 `EngineSession`。

**进核心的**

- 模块加载器、日志适配、运行时启动。
- 运行时监听器，统一一种策略：重新布局一律推迟到主队列。
- 根组件挂载。
- 视口、密度、安全区、键盘合成**一个** `SurfaceMetrics`，由唯一的 `apply()` 推给资源、图层根、视图树，并在密度变化时更新运行时。
- 指针管线：`pointer(action, x, y, timeMs)`、`wheel(...)`、`hover(u, v)`，时钟偏移和位移只实现一次。
- 实现 `ITextInputHost` 的适配器，持有唯一的活动输入会话（W164-226 几乎原样搬过来）。
- 脏标记，以及 `stepAndBuild(now)`，返回「是否变化、场景、图集」，含场景哈希跳过。
- 调用帧规划器；`invalidatePresentation()`。
- 有序销毁：停止接收、排空、销毁图层根、`fullTeardown()`、释放队列。

**平台接口 `IHostPlatform`（要窄）**

- 主线程调度器与排空
- JS 引擎类型
- 平台类型（显式选择，修掉 Web 注册成 Android 的问题）
- 时钟
- 文本输入：开始、结束、设置选区、设置文本
- 请求下一帧（可选）

呈现留在宿主：拿到帧结果后，Web 导出头部给页面，Android 调渲染器。

**所有权与线程**

- 会话按约定单线程，创建它的线程即引擎线程，每个公开方法断言线程。
- 其他线程只能经调度器进入。Android 的调度器保留 eventfd 与 ALooper，去掉「销毁时内联执行」分支。
- 销毁由会话自己完成，期间持续排空自己的队列直到运行时关闭。竞争随之消失，`tree_mutex` 可以删除。
- 监听器不捕获裸的会话指针，用弱引用或在销毁时取消。

**展馆不进核心**

- 会话接收 `RootSpec { 组件路径, 由 SurfaceMetrics 生成视图模型的函数 }`。
- `host/` 的 `AppRoot` 由应用给的根组件路径和属性做出这个函数，三个宿主共用。核心和 Android、iOS 宿主不认识任何应用；「紧凑」由展馆自己按宽度决定（`Showroom.tsx`）。Web 宿主仍直接带着展馆。

## B8. 宿主核心的阶段

| 阶段 | 内容 | 规模 | 风险 | 验收 |
|---|---|---|---|---|
| H0 | 锁定现有行为：一个脱离 Emscripten 链接会话代码的无头测试（Wasm 宿主本来就能不带 Emscripten 编译，W39-44），喂入固定的输入序列，记录每帧的场景哈希；另存一组当前 Wasm 构建的软件渲染截图 | 中 | 低 | 基准连续 3 次运行稳定 |
| H1 | 从 Wasm 宿主抽出核心。Wasm 文件只剩导出函数、文本输入的 JS 胶水、头部同步、计划导出（估计从 825 行降到约 300 行） | 中 | 中：排空时机、挂载顺序 | H0 的哈希序列不变；截图逐像素不变；页面里走一遍文本输入、滚轮、键盘高度、设备丢失 |
| H2 | 在核心里一次性修：显式平台类型、密度更新、Wasm 销毁、推迟布局 | 小 | 低到中：平台类型会影响滚动器与类名解析（`SnapDrawingViewManager.cpp:378`） | 同一组基准，逐项审查预期内的差异 |
| H3 | Android 接入核心。JNI 文件只剩表面与渲染器、调度器、像素到点的换算、移动事件合并（估计从 850 行降到约 350 行）；删 `tree_mutex` | 中 | **高：必须有 NDK 和真机** | `.so` 能构建；真机上用 systrace 的 `VG.*` 段；表面销毁重建 50 次、负载下旋转，验证销毁竞争；前后帧耗时对比 |
| H4 | 补 Android 的缺口：文本输入（Java `InputConnection` ↔ `nativeIme*`）、键盘高度（`WindowInsets`）、滚轮与悬停、哈希跳过、帧规划器（依赖 A 部分）、系统栏颜色（现在写死 `#F2F2F7`；改为每帧变化时取 `GlassScene::edge_colors()`，Web 页面已经这样做） | 中到大 | 中 | 手工输入法测试（中文组字、密文）、输入框避让键盘 |
| H5 | macOS 宿主基于核心和 `rhi_metal.mm` 重写；~~删除旧宿主与旧桥~~（已做） | 中 | 低 | macOS 上运行；与 Wasm 软件渲染截图做像素对比 |
| | *H0 部分完成*：`//valdi_glass/host:host_types_test` 覆盖指针时钟偏移、位移与 `SurfaceMetrics`；13 个页面状态的软件渲染截图基准连续两次逐像素一致。脱离 Emscripten 的会话无头测试未做（原生链接整套运行时在云端容器里要重建约一万个动作） | | | |
| | *H1 已完成*：`host/` 下的 `EngineSession` 与 `IHostPlatform`，Wasm 宿主 825 → 418 行（比估计多出的是场景头部同步和调度队列）；13 个页面状态与抽取前逐像素相同 | | | |
| | *H2 部分完成*：Wasm 有了有序销毁（再次 `neovaldi_init` 先销毁旧会话）；平台类型成为 `IHostPlatform::platformType()` 的显式选择，取值未变（等 F5）。密度更新未做。推迟布局不再需要：树保留尺寸、自己排版（`setRetainsLayoutSpecsOnInvalidateLayout`，与上游的根视图相同），宿主不再在回调里排版 | | | |

**H1 做完后已知、H3 必须处理的不合之处**（核心现在的行为沿用 Web 宿主）：

1. 重新布局的时机：Android 推迟并合并，核心在回调里同步布局。`onContextLayoutBecameDirty` 在视图事务结束前触发，推迟会把布局移出创建视图的那个事务。H3 要么选定一种策略，要么上机验证。
2. ~~销毁：`fullTeardown()` 期间，正在做同步派发的 JS 线程会死锁~~（已做）。三个宿主共用 `host/EngineThreadQueue`：同步任务在引擎线程上就地执行，从别的线程来则等到执行完；`EngineSession::teardown()` 在关运行时之前先 `shutdownDispatcher()`，丢弃余下的任务并放行等待者。`engine_thread_queue_test` 覆盖这些情形，Android 与 iOS 上未实机确认。
3. 核心在每个指针事件之后排空队列，Android 现在只在之前排空，输入回调里的工作会变多。
4. 哈希跳过对 Android 是新行为：表面或渲染器重建后必须调用 `invalidatePresentation()`。
5. 根未挂载时 Android 提前返回，核心照常推进。
6. 线程断言是普通 `assert`，发布构建里不生效。
7. 密度在改尺寸时仍不更新运行时（`boot()` 里有待办）。

留在 JNI 里且与接口相容的：像素到点的换算、移动事件合并（在 `stepAndBuild` 前用一次 `pointer(Move)` 冲刷）、动作 6 映射为抬起、陀螺仪死区、线程工厂。

H0–H2 不依赖分叉回收，可以并行。H1 里对 `snap_drawing/...` 头文件只按路径包含（两个宿主现在就是这样），这样 S2 换依赖时宿主只需改 BUILD。

## B9. 开工前需要定的事

| # | 问题 | 建议 |
|---|---|---|
| F1 | 600 行滚动、弹簧、速度、文本排版的行为改动：改上游默认值、做成可选档位、还是放弃？ | 做成宿主选择的运行时档位，默认是上游行为；其中 Snap 可能接受的单项另行提给上游。否则每次合并上游都要重打一遍，上游的滚动测试也无法作为验收 |
| F2 | 缺 Skia 模块的四个文件：在上游文件里加 `#if`，还是 `_glass.cpp` 同级文件？ | 同级文件，上游源码零差异 |
| F3 | 每层的玻璃状态：不透明槽位、`#if` 成员、还是旁路表？ | 不透明槽位 |
| F4 | glass 配置下图片解码、SVG、Lottie 是否永久关闭？ | S2 之前必须定，它决定同级文件要做多少。展馆至少需要 PNG / JPEG 解码。图片已定：引擎自己解 PNG，其余格式交给平台（`IHostPlatform::decodeImage`）。SVG 与 Lottie 仍不支持 |
| F5 | Web 的平台类型：Android（现状）、iOS、还是新增？ | 先传 iOS（与强制 iOS 滚动器、macOS 的惯例一致），并去掉写死的滚动器选择。新增平台类型是上游范围的改动 |
| F6 | 是否重建上游历史（快照分支加记录基点）？ | 是，放在 S0。没有基点，跟随上游在机制上做不到 |
| F7 | Android 宿主是产品还是演示？ | 是产品则 H3、H4 都必须做；是演示则只做 H3，把 H4 列为已知缺口 |
| F8 | ~~macOS 旧宿主在替代品出来之前就删吗？~~ | 已定：删，已删 |
| F9 | 防漂移检查（S0）是否立刻拦截合并？ | 是 |

---

# C. 建议的总顺序

1. **S0 与 H0、阶段 0 同时做。** 三者都是「先能量，再动手」：防漂移检查与上游基点、宿主行为基准、原生基准图。
2. **H1、H2**（Web 宿主抽核心）与 **S1a**（上游修复）并行，都能在没有真机的环境里验证。
3. **H5（macOS 迁到图层树路径）** 提前到 A 部分阶段 2 之前，否则 Metal 没有真实场景可测。
4. **A 部分阶段 1–3** 在 Android 上默认关闭地推进。
5. **S2、S3** 回收分叉。F1 定不下来不影响 S2，但会让 S4 删不掉目录。
6. **H3、H4** 与 **A 部分阶段 4** 需要真机，放在一起做。
7. **A 部分阶段 5、S4** 收尾删除。

---

# D. 其他已知遗留（规模较小，可穿插）

- **~~矩形只有一个圆角半径~~（已做）。** 矩形、阴影、裁剪、玻璃、精灵和渐变的四个角各有半径：实例里仍是最大的那个，另有一个字 `corners` 记每个角小多少（0 表示都一样，所以原来的画面逐位不变）。四角不同、而连续曲率的角在边中点还没转完时，着色器改用圆弧（`sd_box_grad`），否则两个半径在边中点会错开约一个像素。网格渐变和渐变模糊仍只有一个半径。
- **`gradAngle` 只有两个方向。** 大于 0.5 的任何值都是对角渐变（展馆写的是 45、90），其余是竖直。要按角度画需要着色器支持。
- **~~长边超过 512 像素的图片缩到 508 像素画，显示得更大时发软~~（已做）。** 显示得比图集里的精灵大的图片有自己的纹理：`TextAtlas::place_image` 按显示的像素大小决定，`ImageTextures`（`include/valdi_glass/image_textures.hpp`）管细节、上限（合计 64 MB）和淘汰，批次的 `DrawBatch::image_texture` 点名，原生与 Web 执行端按 id 建、传、删。剩下三处：
  - **~~上游加载器给的源图可能已经糙了~~（已做）。** `SkImage::scalePixels` 改为按预乘颜色做 Mitchell 插值，缩小时把核放宽到覆盖全部源像素。变换放大的图片，细节仍以加载器给的为限（它不知道变换）。
  - **Android 上广色域照片按 sRGB 显示会偏淡。** `AndroidPlatformServices.cpp` 复制出像素时没有转换色彩空间；网页与 iOS 转换了。
  - **缩小在建场景的线程上做**，4000² 缩到 2000² 约 130 毫秒（开发机）。一张图片每显示大一倍做一次；真成问题时移到解码线程。
  - **没有 mip。** 一张纹理最多被缩小到 0.4 倍显示，图集里的精灵没有下限（和以前一样），很小的缩略图会有摩尔纹。
- **Metal 的图集上传不在命令流里**（`rhi_metal.mm` 的 `upload_texture_rows` 用 `replaceRegion`）：图集的位置现在会换主人，上一帧若还在 GPU 上执行，可能读到新主人的像素。Vulkan 与 WebGPU 按命令次序上传，没有这个问题。随 H5 改成 blit 拷贝，需要在 macOS 上验证。
- **每个图层都带着七种光学图层的全部状态**（`SkipOpticalState`）：九个网格色、九个控制点、外部纹理、渐变模糊……一个普通矩形也有。应按种类分成各自的载荷；`LayerRoot` 的位移跟踪（`prev_abs_*`、`motion_pass`）和 `has_layout_frame` 也不属于光学状态。
- **`EngineSession` 一个类管了会话、指针、焦点、无障碍树、文字输入和出帧**（`host/src/EngineSession.cpp`，2000 行）。先拆无障碍树的遍历与焦点（各自的状态已经成组），再拆 `HostBridge`：它现在是几件不相干的事共用的信箱。
- **网页字库是常用字子集，缺的字画成空白**（例如「檐」）。表情已经由宿主画好再贴进图集（`EmojiAdapter`），缺字可以走同一条路，不必把字库做大。
- **场景构建器自己算光标和滚动条的几何**，应由图层提供。
- **材质面板打开到约 24% 之前是透镜**（`valdi_tsx_app/src/overlays/MaterialSheet.tsx:70`，模糊值随进度从 0.15 起），看起来是无意的。显式声明为磨砂会改变打开过程的观感，需要在真机上看过再定。
- 多行输入框的光标定位、长文本在输入框里的横向滚动。
- **内容层的重叠截取没有上限**（`src/frame_plan.cpp` 的 `plan()`）：内容层里每一块压在更早玻璃上的玻璃都各截取一次（区域截取，5 个模糊通道加 4 次拷贝），浮层每次在别的层之后重新出现也截取一次，一帧里的次数只取决于场景。今天的页面每帧 0–2 次；一列互相层叠的玻璃卡片会让它随卡片数增长。要限制就得定超出之后读什么（上一次截取，还是背景），规划器测试里目前没有这种场景。

# E. 对照 Skia：还没有的能力

按 `SkipGlassSceneBuilder` 与垫片的实际代码核对（2026-12-24）。前两组是**会画错**的；后两组是没有这项能力。

**第一组：画得和 Skia 不一样，而且不报错**

| | 现在 | Skia | 怎么做 |
|---|---|---|---|
| 整组透明度 | **已做。** `GlassScene::begin_group` / `end_group`；有重叠的组先画进离屏目标 `Groups`，再整体变淡（`FrameStepKind::DrawGroup`），没有重叠的组仍把透明度分给每个图元，不付代价。玻璃和读背景的活力文字不进组，照旧各自变淡，否则会失去背景。原生的旧路径 `encode_scene` 没有离屏目标，仍按图元分 | 先合成一张再整体变淡 | |
| 录制内容里的裁剪 | **已做**：矩形、四角各异的圆角矩形、圆；其他路径裁到外框，日志里报一次 | 任意路径裁剪 | 任意路径用图集里的覆盖率蒙版 |
| 渐变 | **已做**：线性、径向，最多 8 个色标，用在图层背景、矩形、路径和文字上（`GradientInstance`） | 另有扫描渐变 | 扫描渐变没有入口能产生，需要时在着色器加一种 |
| 混合模式 | `SkPaint` 收下混合模式，没有人读 | 29 种 | 先做加亮、正片叠底、滤色三种固定管线能表达的；其余要读背景，随离屏目标一起做 |
| 文字阴影、文字渐变 | **已做**：阴影是同一批字形的模糊副本，进图集 | 有 | |

**第二组：已有图元的精度**

- ~~四个角各自的半径~~（已做，见 D 节第一条）。
- 渐变的角度与多于两个的色标：背景渐变（`background` 的 `linear-gradient`）已有；光学属性 `gradAngle` 仍只有两个方向（见 D 节）。
- ~~放大中的文字发软~~（已做）：字形按画出来的大小栅格化，放大每 1.25 倍换一档，动画途中图集里最多多出几档；缩小不到一半不换。
- 图片缩略图没有 mip（见 D 节）。

**第三组：没有的内容类型**

- ~~运行时 SVG~~（已有）：`src/svg_rasterizer.cpp` 解析并光栅化，边长以 2048 为限；`EngineSession` 按固有尺寸的 1–3 倍取一张位图，所以显示得比这更大时会发软。
- Lottie 与动图：`AnimatedImage_glass.cpp` 直接返回错误。动图（GIF、动态 WebP）可由平台解码成帧；Lottie 需要第一组的裁剪、渐变和离屏合成先齐。
- 广色域：画布与图集都是 sRGB。

**第四组：需要时再说**

- 透视变换（卡片翻转）：`LayerSpace` 只有平移、缩放、旋转。
- 对任意内容加滤镜（模糊、颜色矩阵），应用自写的着色器，路径布尔运算。

建议顺序：混合模式 → 动图。离屏合成（整组透明度）已有，混合模式、Lottie、滤镜都建在它上面。

# F. 输入法：Web 之外还没接的

输入框的特征（内容类型、回车键标签）只有一份：`snap::drawing::TextInputTraits`，由 `IHostPlatform::beginTextInput` 和 `setTextInputField` 交给平台。Web 都用上了。Android 与 iOS 目前只读 `TextInputField::kind`：键盘不随内容类型变，编辑中切换密文时系统键盘不跟着换。两处各是一张映射表加一次重设。

Web 上还剩两件：候选词窗口跟着浏览器控件自己的光标，控件与引擎的字体不同，长文本里两者会有几个点的偏差；iOS Safari 为露出控件可能自己平移可视区域，需要在真机上看。

抓住还在弹簧途中的元素不再跳：弹簧途中不带动画地写入同一个值，只改弹簧的终点，剩下的差距由原来的弹簧继续消掉（`SpringAnimation::carry`），所以元素从画着的位置起一比一跟手。组件不用改。定时曲线不这样做，写入即结束。
