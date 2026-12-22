# OpenCraft Valdi UI 组件库架构与设计沉淀

> 2026-11-26。记录 `design/valdi/` 的定位、跨端渲染与动画机制、宿主集成方式，以及当前发现的短板与后续演进项。

## 1. 核心定位：被集成，而非成为主体

Valdi 在本项目中的角色是**可被宿主集成的跨端 UI 引擎与组件层**，而不是替代 Expo / Next.js / 原生壳的 App 主体：

- **宿主负责底座**：路由导航、账号鉴权、网络请求、安全凭据存储（如 `sealNativeDiagnosticCredential`）、系统分享/外链、推送与原生权限。
- **Valdi 负责高保真跨端 UI 子域**：如 `design/valdi/` 组件库、[Gallery.tsx](src/Gallery.tsx)（Style Lab）与 [ModelPicker.tsx](../../app/native/valdi-model/ModelPicker.tsx)（Vela 模型配置页）。
- **通信契约极简**：宿主通过单向 JSON/Props（如 `modelJson`）注入状态，Valdi 通过序列化事件回调（如 `onApplyModel` / `onRetryModels`）回传意图。

## 2. 跨端分工与“自绘 vs 原生”边界

| 维度 | iOS (`UIKit` / `JSCore`) | Android | Web (`valdi/web_renderer`) |
| --- | --- | --- | --- |
| **基础能力** | `<scroll>` → `UIScrollView`、`<textfield>` → `UITextField`、`<label>` → `UILabel`、VoiceOver 原生映射 | 文本输入、IME、滚动与 TalkBack 辅助功能走系统能力 | 编译为 Shadow DOM（`#root.shadowRoot`）内原生 `div` + CSS Flexbox，隔离不污染宿主 |
| **系统材质** | `<glass>` → iOS 26+ 原生 `UIGlassEffect`（Liquid Glass），旧版降级 `UIBlurEffect` | 自动降级为普通容器，可通过 `backgroundColor` 兜底 | 映射为 `backdrop-filter: blur(18px) saturate(110%)` |
| **复合控件** | `Button`、`Toggle`、`SegmentedControl`、`Stepper`、`Slider`、`TabBar`、`SettingsGroup`、`ActionSheet`、`ConfirmDialog`、`Banner`、`PageControl`、`EmptyState`、`ProgressBar` 均以纯 Valdi TSX 组合，对齐 `Apple iOS 27 UI Kit` 尺寸与色板 | 同套 TSX 统一绘制，视觉与 iOS 保持一致 | 同套 TSX 编译为 Style Lab，辅以 `web/focus.css`、`web/accessibility.js`、`web/segmented-gesture.js` 补齐浏览器键盘焦点与指针拖动 |
| **矢量图标** | [Icon.tsx](src/Icon.tsx) 使用 24×24 SVG Data URI + `<image tint />`，对齐 SF Symbols 线宽比例 | 同套 SVG + `tint` 着色 | 同套 SVG + `tint` 着色 |

### 为什么 iOS 性能和手感接近原生？
- **非 WebView / 非整页 Canvas**：iOS 端无浏览器内核，布局由 C++ 引擎计算后通过 `SCValdiViewTransaction` 增量同步给真实 `UIView`。
- **动画走原生插值**：使用 `this.animate(...)` 包裹 `setState`，JS 只声明起点和终点，中间 60/120Hz 补间由 UIKit / CoreAnimation 执行，不使用 JS 定时器逐帧 `setState`。

### Web 端嵌入代价实测（Style Lab 全量 15 个模块）
- **`bundle.js` gzip 体积**：约 **209 KB**（214,360 bytes；未压缩 1.18 MiB）。
- **Chrome 冷加载（402×874）**：`DOMContentLoaded` 202 ms、`load` 204 ms、JS Heap 已用 **4.12 MB**、Shadow DOM 234 个节点。

## 3. 现阶段“找茬”与后续改进清单

1. **Web `web_renderer` 下 `this.animate` 对百分比 `left` 的差异**：`TabBar` 与 `SegmentedControl` 的 `left={`${index * width}%`}` 在 iOS/Android 上可由 `this.animate` 平滑插值，但在 Web 端需配合 `web/focus.css` 的 CSS `transition` 才能看到过渡。
2. **Dark Mode 尚未接入**：[tokens.ts](src/tokens.ts) 目前仅包含 Light 色板，宿主切换深色模式时组件不会自动跟随，后续需补充 Light/Dark 语义令牌并核对 `Apple iOS 27 UI Kit` 深色稿。
3. **`ActionSheet` 与 `ConfirmDialog` 缺少原生弹层动效与 `<glass>`**：目前弹层在原生端直接出现/消失，需补充淡入与缩放/上滑过渡，并为 `ActionSheet` 接入 `<glass>`。
4. **`Slider` 交互与视觉细节**：缺少按压态滑块放大（`Sliders/Knob/Light/3 - Pressed`）与可选左右端点图标槽位；在 `<scroll>` 内横向拖动时需进一步验证与纵向滚动的手势竞争。
5. **`TextField` 能力未完全收敛**：[ModelPicker.tsx](../../app/native/valdi-model/ModelPicker.tsx) 中的 `password` / `url` / 明文切换输入框仍使用原生 `<textfield>`，后续可扩展 [TextField.tsx](src/TextField.tsx) 统一复用。
6. **原生端触感反馈（Haptics）与悬浮 `TabBar` 安全区**：`Toggle`、`Stepper`、`SegmentedControl` 如需系统微震动反馈，需在宿主侧提供轻量桥接；`TabBar` 作为页面底部固定悬浮栏使用时，宿主 `<scroll>` 需预留底部内边距与安全区。
