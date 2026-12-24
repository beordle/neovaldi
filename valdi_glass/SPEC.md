# Valdi-Glass 架构规格说明书（SPEC）

> **定位**：基于 `Snapchat/Valdi`（TSX + C++ Yoga 布局 + 增量 Diff），打造一套**去 Skia 化**、融合 **Zed GPUI 极简实例化合批架构** 与 **Apple QuartzCore/RenderBox 物理级 Liquid Glass 管线** 的跨平台纯 GPU 自绘引擎。  
> **目标平台**：macOS（Metal）、Android 10+（Vulkan 1.1）、浏览器（WebGPU，没有时用 WebGL 2）。
>
> 第 2 节描述当前实现；第 3 节起是最初的设计意图，其中的 `<glass-view>`、`ValdiGlassTree`、GLES / WebGL2 回退和包体目标与现状不符，以代码为准。

---

## 1. 设计目标与核心原则

1. **零 Skia、零运行时 Shader 掉帧（Zero Jank）**：
   - 彻底脱离 Skia 百万行重型依赖，核心渲染器控制在数千行 C++（或 Rust）以内，单架构增量包体目标 `< 1 MB`。
   - 全引擎采用极少量固定 AOT 预编译 Shader（≤ 10 个管线），启动即就绪，彻底消除首帧/滑动时的 Shader 编译卡顿。
2. **Clean-room 复刻 Apple 26 级视觉质感**：
   - **100% 洁净室重写**，不依赖任何苹果私有 API 或二进制资源，仅采用公开图形学算法实现同等物理质感。
   - **全链路 `RGBA16F` 线性空间合成**：所有离屏模糊、高光叠加与半透明混合均在半精度浮点线性空间完成，最后一步统一 Tone-map / 输出到 Display P3 / sRGB `BGRA8`，杜绝 8-bit 混合发灰与暗部糊化。
3. **跨平台像素级一致（Android 10 同样满帧）**：
   - 摆脱操作系统 UI 版本碎片化（Android 10 无 `RenderEffect`/AGSL），整棵 UI 树在单一全屏 GPU 画布内自绘，**Android 10 也能满帧 60fps 跑出 macOS 26 同款实时折射 Liquid Glass**。
4. **宿主协作最小化**：
   - 仅向宿主 OS 借用 4 项最薄能力：GPU Surface、触摸/键鼠事件、系统文本光栅化（CoreText / Android StaticLayout）、原生输入法（IME）与无障碍桥接。

---

## 2. 总体架构

```mermaid
flowchart TD
    TSX["TSX 层<br/>展馆应用 valdi_tsx_app + 组件库 glass_kit"] --> Core["Valdi C++ Runtime<br/>(QuickJS + Yoga 布局 + 增量 Diff)"]
    Core --> Layers["snap_drawing 图层树，glass 绘图后端<br/>(上游源码编译在 Skia 垫片上：布局结果、手势、动画)"]
    Layers --> Builder["SkipGlassSceneBuilder<br/>(每帧把图层树拍扁)"]
    Builder --> Scene["GlassScene<br/>(实例数组 + 按绘制顺序的批次 + 三个合成层)"]
    Scene --> Native["glass_renderer.cpp + RHI<br/>Metal / Vulkan"]
    Scene --> Web["Wasm 宿主导出共享头<br/>web/scene_compositor.mjs 合成 (WebGPU / WebGL 2)"]
```

各层的归属：

| 层 | 位置 | 依赖 |
|---|---|---|
| 场景（实例、批次、内容哈希）与帧规划 | `include/valdi_glass/scene.hpp`、`src/scene.cpp`、`include/valdi_glass/frame_plan.hpp`、`src/frame_plan.cpp`，目标 `:valdi_glass_scene` | 无；有单元测试 `:scene_test`、`:frame_plan_test` |
| 渲染器与 RHI | `src/glass_renderer.cpp`、`src/rhi_*.{cpp,mm}` | 场景 |
| 图层树与场景构建 | 上游 `/snap_drawing`、`/valdi/src/valdi/snap_drawing`，以 `--valdi_drawing_backend=glass` 构建；`skip_drawing/` 只剩 Skia 垫片、玻璃专属文件和尚未并回的覆盖文件 | 场景、文字图集 |
| 宿主核心 | `host/`（`EngineSession`、`IHostPlatform`），目标 `//valdi_glass/host:host_core`；目前 Web 宿主建在它上面 | 图层树、场景 |
| 宿主 | `valdi_backend/wasm`、`valdi_backend/android`、`ios` | 图层树、渲染器 |
| 组件库 / 展馆 | `glass_kit/`、`valdi_tsx_app/` | Valdi TSX |
| 着色器（唯一来源） | `shaders/valdi_glass.wgsl` | — |

### 与 Valdi 的接缝
- 保留 Valdi 的 TSX 编译器、JS 运行时与 Yoga 布局；玻璃组件是 `<custom-view>`，属性名定义在 `glass_kit/src/GlassAttributes.ts`，由 `skip_drawing/.../Glass/SkipGlassLayers.cpp` 绑定。
- 不创建平台原生 View：整棵图层树每帧拍扁为一份 `GlassScene`，提交到单一全屏 GPU Surface。
- Web 端优先用 WebGPU；浏览器或显卡没有它时用 WebGL 2。两者执行同一份帧计划（`web/scene_compositor.mjs`），着色器同出 `shaders/valdi_glass.wgsl`：WebGPU 直接编译，WebGL 2 用 `tools/gen_webgl_shaders.mjs` 译出的 `web/shaders_webgl2.mjs`。各自的设备文件（`rhi_webgpu.mjs`、`rhi_webgl2.mjs`）只管建资源、上传、画和拷贝。`?gpu=webgl2` 可强制使用后者。
- macOS 目前没有宿主。较早的那个走自己的 `IViewManager` 桥，已删除；新的要走与其他平台相同的图层树路径。
- 绘图后端由构建配置选择：`--valdi_drawing_backend=glass`（`//bzl/valdi:drawing_backend`，默认 `skia`）让 `//snap_drawing:snap_drawing_cc` 与 `//valdi:valdi_snap_drawing` 把上游源码编译在 Skia 垫片上，并按 `skip_drawing/glass_backend.bzl` 的清单换入 `skip_drawing/src/` 下的文件。构建工具链的二进制始终用 Skia。
- Wasm 构建的完整参数是 `.bazelrc` 里的 `glass_wasm` 配置：`bazel build --config=glass_wasm //valdi_glass/valdi_backend:neovaldi_wasm`（`tools/build_wasm_webgpu.sh` 即此命令加拷贝产物）。Android 的 `.so` 在原有参数上加 `--valdi_drawing_backend=glass`。
- 上游的图层树测试可以对 glass 后端运行：`bazel test --valdi_drawing_backend=glass //snap_drawing:test_glass`。
- `skip_drawing/src/` 里剩下的覆盖文件计划继续并回上游（`PLAN.md` B5 的 S1b、S3）。

---

## 3. 核心 UI 渲染原语（借鉴 GPUI 实例化合批）

引擎不实现通用复杂矢量路径光栅化，全 UI 抽象为 **6 种紧凑 POD 原语**，按 `Z-order + 裁剪框` 自动合批，单次 `drawInstanced` 提交：

| 原语 | 用途 | 关键实例字段（GPU Storage Buffer） |
|---|---|---|
| `Quad` | 纯色/渐变容器、连续曲率圆角、描边 | `bounds`, `corner_radii` (Squircle 指数 `n`), `fill_color`/`grad`, `border_width`, `border_color`, `clip_id` |
| `Shadow` | 苹果风双层软阴影（Ambient + Key） | `bounds`, `corner_radii`, `blur_radius`, `offset`, `color`（解析 SDF 盒阴影或 9-Slice 预滤波） |
| `MonoSprite` | 单色文字字形、SF Symbols 风格矢量图标 | `bounds`, `atlas_uv`, `tint_color` (线性 RGBA16F), `clip_id` |
| `PolySprite` | 彩色位图、头像、彩色 Emoji | `bounds`, `atlas_uv`, `opacity`, `corner_radii`, `clip_id` |
| `GlassRegion` | **Liquid Glass 折射材质容器** | `bounds`, `corner_radii`, `refract_strength`, `blur_lod`, `tint`, `rim_intensity`, `merge_group_id` |
| `CustomQuad` | 业务自定义 WGSL/MSL/SPIR-V 材质扩展 | `bounds`, `pipeline_id`, `uniform_offset` |

---

## 4. Apple 26 级核心图形学管线规范

### 4.1 连续曲率圆角（Squircle）与 SDF 场
- 所有圆角统一采用连续曲率超椭圆 SDF（而非普通圆弧），天然支持抗锯齿（`fwidth` 亚像素平滑）和圆角内描边。
- 同一 `merge_group_id` 内的多个 `<glass-view>` 在离屏 **`RGBA16F` SDF + 法线场**（`R = signed_distance`, `G = nx`, `B = ny`, `A = coverage`）中通过 Smooth-Min (`smin`) 融合，实现两个玻璃按钮/弹窗靠近时的液态粘连效果。

### 4.2 Liquid Glass 双层夹心流水线（Clean-room，M3 认知升级版）
经过对 Apple 26 合成管线的深度剖析，单 Pass 玻璃无法让外表面镜面高光自然扫过玻璃内部图标/文字边缘，也无法解耦折射宽度与高光锐度。因此引擎升级为 **「背景折射 + 内部内容 + 前景高光」双层夹心架构**：

1. **Pass 1 — 背景捕获与 Dual Kawase 模糊金字塔**：
   - 整屏主场景渲染到 `RGBA16F` 离屏主画布 `rt_scene`；
   - 遇到 `<glass-view>` 或 `<variable-blur-view>` 时，快照 `rt_scene` 并生成 **Dual Kawase 降采样/升采样多级模糊链**（`sharp` / `blur1` / `blur2`）。
2. **Pass 2 — `GlassBg`（底层折射 + 线性色彩矩阵 + 焦散，绘于子元素之下）**：
   - 生成 `RGBA16F` SDF + 单位法线场（同 `merge_group` 自动 `smin_cubic` 液态融合）；
   - **第一曲线（外折射倒角）**：宽曲率圆弧 $h(t) = d \cdot (1 - \sqrt{t(2 - t)})$ 驱动光学折射偏移与微弱色散；
   - **3×4 线性 Vibrancy 色彩矩阵**：在 `RGBA16F` 线性空间内按亮度锚点做保色相饱和度拉升 + 柔和提亮偏置（`vibrancy_lift`），杜绝普通半透明叠加的发灰感；
   - **厚玻璃内边缘焦散**：沿内倒角反向采样内折射光晕。
3. **Pass 3 — 玻璃内部子元素（夹心层）**：
   - 正常绘制玻璃卡片内的文字、图标、按钮、滑块或嵌套子 `<glass-view>`。
4. **Pass 4 — `GlassFg`（顶层镜面高光 + EDR 余量 + 内阴影，绘于子元素之上）**：
   - **第二曲线（内高光倒角）**：独立窄宽度圆弧曲线（`inner_bevel_width`），与外折射彻底解耦；
   - **双光源高光（Key + Fill Highlight）**：主光（左上）+ 补光（右下）驱动 1px 外轮廓抓光与窄倒角釉面反光，允许输出 **`> 1.0` 的线性 EDR 高光余量**（真机 XDR 屏幕直接发光，SDR 导出时经 `edr_soft_shoulder` 平滑卷落不硬裁切）；
   - **内边缘微阴影（`sdf_shadow`）**：在右下内壁叠加极轻的厚度遮蔽阴影，让高光与实体感真正“罩”在内部文字之上。
5. **抗色带蓝噪点**：
   - 玻璃合成与最终 `RGBA16F → sRGB` 输出均叠加 `32×32` 蓝噪点抖动（幅度 `±0.5 / 255`），彻底消除 8-bit 屏幕渐变断层。

### 4.2.1 渐进可变模糊（Progressive Variable Blur，M3 新增）
- 新增 `<variable-blur-view>` 原语，按归一化渐变向量 `(grad_start → grad_end)` 生成平滑遮罩，逐像素连续混合 `sharp / blur1 / blur2` 金字塔与渐进色调，原生复刻 macOS / iOS 顶部工具栏下方的 **Scroll-Edge Progressive Blur**。

### 4.2.2 任意不规则形状 SDF（Jump Flooding Algorithm，M4 已落地）
- 除解析 `sd_squircle_grad` 外，针对任意 Alpha 遮罩（异形图标、非凸星形、SVG 路径、大号文字），已落地 `RGBA32Float` 双种子（内+外）`jfa_init` + 7 轮 `jfa_jump` Ping-Pong Pass + 双线性亚像素插值，实时输出精确欧氏距离场与法线供液态玻璃折射与解析投影复用。

### 4.2.3 极致性能与色彩科学规范（M4.5 / M4.6 已落地）
- **FP32 / FP16（`half`）严格分层**：几何坐标、SDF 距离与法线保持 FP32；折射曲线、3×4 色彩矩阵、高光、阴影、抖动全部降为 FP16（`half`），Apple Silicon 与移动端 GPU 直接获得 2× ALU 吞吐与减半寄存器占用。
- **零 `pow()` 解析 Squircle + 链式法则融合梯度**：用两次硬件 `sqrt()` 计算 $L_4 = \sqrt{\sqrt{x^4 + y^4}}$ 并直接输出解析法线 $(x^3, y^3)$，多玻璃 `smin_cubic_grad` 同步解析混合法线——**每像素 SDF 计算从 5 次中心差分降至 1 次**，直接砍掉离屏 `rt_sdf_` Pass 并升级为全 Retina 原生法线精度。
- **4 级硬件 Mipmap 金字塔 + 单次三线性采样**：将 Dual Kawase 各级结果打包进单一 `RGBA16F` 4 级 Mipmap 纹理 `rt_backdrop_mip_`，片元内通过 `sample(s, uv, level(lod))` 一次硬件三线性完成任意连续模糊半径采样。
- **双层内外折射 + Holding Tone + 保色相 HDR 限幅 + 广色域负通道**：
  - 内透镜（宽平缓折射）+ 外透镜（陡峭边缘折射 + 微色散）按距离平滑融合，消除生硬折痕；
  - 浅色模式启用 Holding Tone + 冷灰 1px 描边，防止白底白玻璃融化；
  - `preserve_hue_clamp_h` 按 `limit / max(R, G, B)` 等比例限幅防偏色，并保留 Extended Display P3 下限 `-0.75h` 合法负通道，直通 `CAMetalLayer` 真 XDR EDR（`MTLPixelFormatRGBA16Float` + `wantsExtendedDynamicRangeContent = YES`）。
- **多项式高斯软阴影 + 紧包围盒 / 9-Slice 快路径 + 显式 NaN 清洗**：
  - `shadow_fs` 采用 4 条 FP16 Horner `fma` 逼近 $\frac{1}{2}\text{erfc}(x)$（零 `exp`/`tanh`）；
  - `glass_vs` 自动计算紧致联合 AABB 消灭全屏 Overdraw，平坦中心区跳过色散/焦散/高光分支；所有输出过 `isfinite` 显式清洗护栏。
- **水滴穹顶法线 + 胶囊退化 + GPU 流体 `MeshGradient`（M4.7 / M4.8 已落地）**：
  - 球面径向穹顶法线混入 $\hat{n}_{\text{final}} = \text{normalize}(\text{mix}(\hat{n}_{\text{sdf}}, \vec{r}, \beta))$ 赋予直边连续三维凸透镜水滴曲率；半径逼近半边长时自动从 $L_4$ 超圆角平滑退化为 $L_2$ 圆弧胶囊；
  - 新增 3×3 FP16 GPU 流体 `MeshGradientView` 与 `quad_fs` 三次样条平滑渐变，彻底消除马赫带。

### 4.2.4 量产防坑与跨平台护栏（M4.9 已落地 / M5 契约）
- **多层玻璃嵌套熔断（Nested Glass Circuit Breaker）**：`ValdiGlassTree` 追踪 `glass_depth`，嵌套在玻璃或可变模糊内的子 `<glass-view>` 置位 `is_nested = 1`，渲染器跳过重复的全屏模糊金字塔捕获并直接复用父级 `rt_backdrop_mip_`，同时降低折射位移防双层发糊。
- **顶层 Mip 局部背景亮度自适应**：`glass_bg_fs` 顺手采样最粗 Mip（Level 3）获取局部背景亮度 `bg_luma`，移动玻璃经过纯白/高光区域时自动增强 Holding Tone 保持可读性。
- **解析 `1.0 / scale_factor` 抗锯齿**：全面用解析 1 物理像素宽度替代粗糙 2×2 `fwidth()`，保证老旧 Android 10 Adreno/Mali GPU 上 1px 细边同样锐利。
- **滚动防闪烁（Texel Snapping）与 RHI 能力抽象（M5 强制契约）**：局部 ROI 模糊起点按降采样倍数（`8px`）对齐取整、亚像素偏移补回最终 UV；RHI 显式暴露 `supports_subpass_fetch` 开关（Apple Silicon / Android Vulkan TBDR 走片上 `SubpassInput`，桌面独显 / WebGPU 自动回退 Ping-Pong）。

### 4.3 文本排版与 Glyph Atlas
- **macOS**：`CoreText` (`CTLine` / `CTRun`) 做排版与亚像素/灰度光栅化，直接打入 `R8Unorm`（文字）与 `RGBA8`（彩色 Emoji）Atlas；
- **Android 10+**：`StaticLayout` + 离屏 `Canvas`（或轻量 `HarfBuzz + FreeType`）光栅化入同一套 Atlas 协议；
- **Web**：Canvas 2D / OffscreenCanvas 光栅化入 WebGPU Texture Atlas。
- **统一缓存**：采用 Skyline 矩形装箱 + LRU 淘汰，单页 `2048×2048`，支持高分屏 DPI 感知。

### 4.4 帧同步物理弹簧动画
- 在 C++ `Scene` 层内置 **半隐式欧拉 / 解析阻尼弹簧（`stiffness`, `damping`, `mass`）**，直接驱动 `bounds`、`corner_radii`、`refract_strength`、`opacity`；
- 布局变化、手势拖拽与 Liquid Glass 折射高光在同一条 60/120Hz RenderLoop 上同步插值，避免 JS 线程往返掉帧。

---

## 5. 跨平台 GPU 抽象与 Android 10 专项适配

统一极简 RHI（约 15 个接口：Device / Buffer / Texture / Pipeline / RenderPass / DrawInstanced / BlitMipmap），Shader 编写一份规范（**WGSL 作为单一事实源，构建期通过 `naga` / `tint` 编译为 MSL / SPIR-V / GLSL ES 3.00**）：

| 平台 | 图形后端 | 关键细节 |
|---|---|---|
| **macOS（首发）** | Metal (`CAMetalLayer`) | 原生 120Hz ProMotion (`CVDisplayLink` / `CADisplayLink`)、`RGBA16F` EDR 广色域、CoreText Atlas |
| **Android 10+ (API 29)** | Vulkan 1.1（主）/ GLES 3.2（兜底） | 充分利用移动端 Adreno/Mali TBDR 原生 **`SubpassInput`** 零拷贝混合；全部 AOT 预编译 SPIR-V，规避老驱动编译器 Bug |
| **Web（后续）** | WebGPU / WebGL2 | 直接消费 WGSL；无 `SubpassInput` 时自动回退为双缓冲 Ping-Pong 纹理 |

---

## 6. 里程碑规划（Mac 首发 → Android 10 验证）

### M0：单独立项与 Valdi macOS 基线跑通（1~2 天）
- 将 `Snapchat/Valdi` clone 至独立仓库目录，建立 `valdi_glass/` 子模块；
- 跑通 Valdi 现有 macOS 工程编译与 TSX 热重载；
- 搭建最小空白 `CAMetalLayer` 全屏窗口 + 宿主骨架（基于 `host/` 核心）。

### M1：GPUI 风格 2D 自绘核心（3~4 天）
- 落地 `Quad`（Squircle 连续曲率圆角 + 边框 + 渐变）、`Shadow`（双层软阴影）、`MonoSprite` / `PolySprite` 实例化合批管线；
- 接通 `RGBA16F` 离屏线性主画布 + Display P3/sRGB 输出；
- 接通 macOS `CoreText` + `Skyline Glyph Atlas`，实现 Valdi `<view>` / `<label>` / `<image>` / `<scroll>` 在全自绘 Metal 窗口内 120fps 渲染。

### M2：Apple 26 Liquid Glass 物理材质与 Showcase Demo（3~5 天）
- 落地 `<glass-view>` TSX 组件与三段式 Liquid Glass 管线（`RGBA16F` SDF 法线场 + 1/4 降采样 Mipmap 模糊 + 曲面折射 + 菲涅尔高光 + `32×32` 蓝噪点）；
- 接入 C++ 物理弹簧动画与触摸/鼠标交互；
- **Mac 终验 Demo**：用 Valdi TSX 写出 **macOS 26 / iOS 26 风格计算器 + Liquid Glass 悬浮弹窗 + 侧边栏/控制中心卡片**，在 Mac 上实测 120fps、视觉对标原生。

### M3：Android 10 平移与像素级一致性验收（4~5 天）
- 实现 Android `SurfaceView` + **Vulkan 1.1**（带 `SubpassInput`）与 **GLES 3.2** 后端；
- 接入 Android 文本光栅化 Atlas 与触摸手势分发；
- **Android 10 终验**：同一份 M2 的 TSX Demo 代码零修改跑在 Android 10 上，达成 60fps、像素级一致的 Liquid Glass 效果。

### M4（远期扩展）：WebGPU 浏览器后端与原生文本输入框（IME）完善
- 接入 WebGPU RHI，实现“一份 Valdi TSX + 自绘引擎，Mac / Android 10 / 浏览器三端同质”。

---

## 7. 验收指标（Definition of Done）

- **画质**：无 8-bit 色带、无圆角锯齿、无噪点伪影、Liquid Glass 边缘折射与高光在亮/暗双模式下均自然通透；
- **性能**：Mac 120fps 稳定（单帧 GPU < 3ms），Android 10 实机/模拟器 60fps 稳定，**零运行时 Shader 编译掉帧**；
- **体量**：自绘渲染器增量包体 `< 1 MB`（不含 Valdi Core）；
- **开发体验**：TSX 写法与标准 Valdi 一致，新增 `<glass-view>` 即可享受跨端 Liquid Glass。
