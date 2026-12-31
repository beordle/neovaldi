# NeoValdi

**Based on Valdi, Beyond Valdi — 基于 Valdi，高于 Valdi。**

NeoValdi 是建立在 [Valdi](./README_VALDI_UPSTREAM.md) 声明式 TypeScript/TSX 跨平台运行时与 C++ Yoga 布局内核之上、**彻底脱离平台原生控件树与庞大 Skia 位图后端**的新一代自绘物理光学 UI 引擎与完整组件体系。

同一套声明式 TSX 组件代码，直接编译为 GPU 原生几何与光学图元，在 **Android (Vulkan 1.0/1.1)**、**macOS / iOS (Apple Metal)** 与 **Web (WebGPU)** 上以像素级一致的物理液态玻璃（Liquid Glass）质感满帧运行。

---

## 核心架构：为什么高于 Valdi？

```
┌───────────────────────────────────────────────────────────────────────────┐
│  Declarative TSX Application & NeoValdi Component Suite                   │
│  valdi_glass/valdi_tsx_app/ (28+ 交互组件)                                 │
├───────────────────────────────────────────────────────────────────────────┤
│  Valdi Core Runtime (Full Self-Contained Tree)                            │
│  TSX Compiler · QuickJS / Hermes VM · C++ Yoga Flexbox · ViewNodeTree     │
├───────────────────────────────────────────────────────────────────────────┤
│  skip_drawing — Zero-Skia 自研生产级 UI 骨架                               │
│  • 10 类手势竞技场 (Touches/*) + 临界阻尼 (ζ=1.0) iOS 弹簧滚动物理         │
│  • 万级虚拟列表 ScrollLayer + FreeType 2 / HarfBuzz 12.2 / ICU 自动测量    │
│  • onDraw(GlassBg) → Children → onDrawForeground(GlassFg) 光学三明治钩子   │
│  • 0 字节 Skia 依赖，严禁 8-bit 离屏位图降级，100% 图元直通 GPU            │
├───────────────────────────────────────────────────────────────────────────┤
│  Compositor3L + Unified SSOT Optical Engine (valdi_glass.wgsl)            │
│  • 三层物理光学隔离 (Background / Content / Overlay) + TBDR 16px 脏区瓦片  │
│  • 零拷贝直写单级 Mip Kawase 模糊金字塔 + 不相交玻璃三明治硬件实例化       │
│  • 单一真源 WGSL 自动编译 → 31 个 Vulkan SPIR-V + Apple Metal MSL + WebGPU │
└───────────────────────────────────────────────────────────────────────────┘
```

### 1. 七大物理光学原语（单一真源 `valdi_glass/shaders/valdi_glass.wgsl`）
- **`LiquidGlass`（超椭圆折射玻璃 + 5 档物理材质基因）**：连续 $L^n$ 超椭圆解析梯度 SDF、双斜面 7-tap 光谱色散、透射着色阴影、环境色染边高光，内置 `liquid`（水滴弧面）、`crystal`（折面水晶）、`opal`（磨砂蛋白石）、`acrylic`（精密亚克力）、`vinyl`（哑光 PBT 键帽）。
- **`LiquidGlassGroup`（`merge_group` 水滴平滑融合）**：基于紧支集 `smin_cubic_grad` 的多胶囊液态粘连与拉断动效（灵动横幅、浮动底栏）。
- **`VariableBlur`（渐进式边缘模糊）**：沿任意渐变轴连续采样 4 级 Kawase 模糊金字塔，柔化滚到顶栏后面的内容。
- **`JfaGlass`（Jump Flooding Algorithm 任意轮廓玻璃）**：7 步 GPU JFA 生成任意非矩形符号/图标距离场并驱动实时折射与高光。
- **`MeshGradient`（3×3 双三次流体网格壁纸）**：1/4 分辨率快速求值 + 硬件线性上采样，主题切换后永久驻留 `rt_bg_mip_`。
- **`ExternalTexture`（原生纹理零拷贝夹心）**：支持 Android `AHardwareBuffer` / Apple `IOSurface` 视频、相机、地图图层直接垫入液态玻璃下方参与实时折射。
- **自适应光学属性**：字形与图标实时采样背景 Mip 的 **Apple Vibrancy 自适应对比度**、**AI Aura 焦点流光外发光**、以及随触控拖拽/物理陀螺仪实时响应的镜面扫光与速度拉伸形变。

### 2. Zero-Skia 图层树（上游 `snap_drawing/` 的 glass 绘图后端）
- 图层树就是上游的 `snap_drawing/`：以 `--valdi_drawing_backend=glass` 构建时，同一份源码编译在 `valdi_glass/skip_drawing/skia_shim/` 上；`valdi_glass/skip_drawing/src/` 只放玻璃专属文件和尚未并回上游的覆盖文件。
- 完整保留生产级 `LayerRoot`、10 种手势识别器（Tap / DoubleTap / LongPress / Pan / Scroll / Pinch / Rotate 等）、虚拟化 `ScrollLayer`、`EditableTextLayer` 软键盘输入法与属性弹簧动画。
- 基于仓库内置 `@freetype`、`@harfbuzz`、`@icu` 直接驱动文本分词排版、Yoga 宽高自动测量与 `R8 / RGBA8` 动态脏行字形图集（`SkTextBlob::Run` 世代槽位 O(1) 缓存）。
- 在 `SkipGlassSceneBuilder` 咽喉处将整棵图层树无损凝聚为空间不相交硬件实例化批次。

### 3. 全硬件兼容无损性能优化（骁龙 636 / Adreno 5xx 实机满帧）
- **零拷贝直写单级 Mip 金字塔**：基于 Vulkan 1.0 核心单级 Mip `VkImageView`（`create_mip_view`）直接渲染 `mip 1..3`，消除全部模糊中转纹理拷贝与冗余屏障。
- **不相交三明治硬件实例化**：单块玻璃拆分为 24 顶点中空折射外框 + 6 顶点极简内芯（`GlassInterior`），空间不相交卡片自动合批单次 `vkCmdDraw` 实例化提交。
- **逐图元 `ClipRect` 脏区差分**：列表滚动进出裁剪视口时精确锁定 16px 对齐的 TBDR 脏瓦片（`rp_dirty`），顶栏与底栏零重绘、零重复模糊。
- **动态 UBO 环形缓冲 + 双缓冲快照零分配**：`VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC` 消除每帧描述符写更新与堆内存抖动。

---

## 仓库目录结构

本仓库为**全包含独立工程**（已完整内置 Valdi 编译器、运行时、Bzlmod 构建系统及第三方依赖配置）：

| 目录 | 说明 |
| --- | --- |
| [`valdi_glass/shaders/`](./valdi_glass/shaders) | **单一真源 WGSL 光学着色器** (`valdi_glass.wgsl`) |
| [`valdi_glass/include/`](./valdi_glass/include) · [`valdi_glass/src/`](./valdi_glass/src) | **底层跨平台光学渲染内核**：`Compositor3L` (`glass_renderer.cpp`)、Vulkan 1.1 RHI (`rhi_vulkan.cpp`)、Apple Metal RHI (`rhi_metal.mm`)、全局空间合批 (`scene.cpp`)、帧规划 (`frame_plan.cpp`)、字形图集 (`text_atlas_macos.mm` / `text_atlas_wasm.cpp`，Android 的在 `valdi_glass/android/jni/`) |
| [`valdi_glass/skip_drawing/`](./valdi_glass/skip_drawing) | **glass 绘图后端**（`--valdi_drawing_backend=glass`）：Skia 垫片，以及上游 `snap_drawing/` 之外的玻璃文件与覆盖文件；上游源码提供手势竞技场、临界阻尼弹簧 `ScrollLayer`、FreeType+HarfBuzz 文本排版、`SkipGlassSceneBuilder` |
| [`valdi_glass/valdi_backend/`](./valdi_glass/valdi_backend) | **各平台宿主**：Web（Wasm）宿主、Android Vulkan JNI 宿主、macOS Metal 宿主（仍走旧的 `IViewManager` 桥）。与平台无关的宿主核心在 [`valdi_glass/host/`](./valdi_glass/host) |
| [`valdi_glass/valdi_tsx_app/`](./valdi_glass/valdi_tsx_app) | **Apple Tahoe / iOS 26 全套 TSX 组件与画廊应用**：5 大分页、28+ 实证交互组件、访达大纲、活动监视器表格与 108 行长列表压测 (`exhibits/MacListBenchExhibit.tsx`)。组件库在 [`valdi_glass/glass_kit/`](./valdi_glass/glass_kit)，使用指南见其 [`README.md`](./valdi_glass/glass_kit/README.md) |
| [`valdi_glass/web/`](./valdi_glass/web) | **WebGPU 浏览器运行端（可安装 PWA）**：`index.html` 以 1 点 = 1 CSS 像素铺满视口并禁止页面缩放，加载同构 `wasm/neovaldi_wasm_bin.wasm`；`rhi_webgpu.mjs` 负责合成，`sw.js` 提供离线启动 |
| [`valdi_glass/android/`](./valdi_glass/android) | **Android Vulkan 1.1 打包与真机部署流水线** (`build_official_valdi_apk.sh`) |
| [`valdi_glass/tools/`](./valdi_glass/tools) | **WGSL 跨平台着色器编译管线** (`compile_shaders.mjs`：WGSL → SPIR-V + Metal MSL)，以及构建、生成与检查脚本，见 [`valdi_glass/README.md`](./valdi_glass/README.md) |
| [`valdi/`](./valdi) · [`valdi_core/`](./valdi_core) · [`compiler/`](./compiler) · [`bzl/`](./bzl) | **内置完整 Valdi 核心底座**（上游原始说明见 [`README_VALDI_UPSTREAM.md`](./README_VALDI_UPSTREAM.md)） |

---

## 快速构建与运行

### 1. 编译单一真源着色器（WGSL → Vulkan SPIR-V & Apple Metal）
```bash
cd valdi_glass && npm install
node tools/compile_shaders.mjs
```

### 2. Android（构建官方 Valdi + `skip_drawing` + Vulkan 1.1 签名 APK 并推送设备）
```bash
# 自动交叉编译 arm64-v8a 原生库、编译 WGSL->SPIR-V、打包签名 APK，并安装到 ANDROID_SERIAL 指定真机或模拟器
ANDROID_SERIAL=<device_serial> bash valdi_glass/android/build_official_valdi_apk.sh
```
生成安装包路径：`valdi_glass/build/android_official/valdi-glass-official-android.apk`

### 3. macOS 原生桌面端（Apple Metal）
```bash
node valdi_glass/tools/compile_shaders.mjs
bazel run //valdi_glass/valdi_backend:valdi_glass_official_host
```

### 4. Web 端（WebGPU）
```bash
bash valdi_glass/tools/build_wasm_webgpu.sh   # 构建 neovaldi_wasm_bin.{js,wasm} 并放入 valdi_glass/web/wasm/
# 等价于：bazel build --config=glass_wasm //valdi_glass/valdi_backend:neovaldi_wasm，再拷贝产物
```
然后在 `valdi_glass/web/` 下启动本地静态 HTTP 服务（`python3 valdi_glass/tools/serve_webgpu.py`，端口 8765，不缓存；或任意静态服务），使用支持 WebGPU 的浏览器打开 `index.html`。加上 `?debug` 可显示帧统计。

---

## 视觉与架构规范

- [`valdi_glass/STYLE_CONSTITUTION.md`](./valdi_glass/STYLE_CONSTITUTION.md)：液态玻璃光学不变量与 6 条渲染红线规范
- [`valdi_glass/README.md`](./valdi_glass/README.md)：`valdi_glass/` 的目录地图、构建与部署方法、全部检查
- [`valdi_glass/glass_kit/README.md`](./valdi_glass/glass_kit/README.md)：组件库使用指南
- [`valdi_glass/SPEC.md`](./valdi_glass/SPEC.md)：渲染管线、RHI 抽象与跨平台材质规格说明
- [`LICENSE`](./LICENSE) & [`THIRD_PARTY_NOTICES.md`](./THIRD_PARTY_NOTICES.md)：开源许可声明
