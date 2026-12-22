# OpenCraft Style Lab 交接

2026-11-26。本轮交接范围是 `design/valdi/` 的独立 Web 预览。它使用 Valdi 官方 Web Renderer，保有「控件」和「示例页面」两个入口。工作区数据是页面内的样例状态，刷新可重置。接手时请随本文一起交付整个 `design/valdi/` 目录。当前 Git 状态中，该目录是未跟踪文件。

## 实现路径

| 路径 | 负责内容 |
| --- | --- |
| [src/Gallery.tsx](src/Gallery.tsx) | 根组件、实验室入口、工作区设置和通知子页。管理导航、名称校验与保存、移除和恢复样例。示例页的返回工具栏独立于内容滚动层。 |
| [src/SegmentedControl.tsx](src/SegmentedControl.tsx) | 可复用的 Valdi 分段控件。选中项由 `value` 驱动，点击与拖动后提交都走 `onChange`。 |
| [src/SettingsGroup.tsx](src/SettingsGroup.tsx)、[src/TextField.tsx](src/TextField.tsx)、[src/Button.tsx](src/Button.tsx)、[src/ConfirmDialog.tsx](src/ConfirmDialog.tsx) | 分组容器和设置行、输入与清除、按钮、确认弹层。 |
| [src/tokens.ts](src/tokens.ts) | OpenCraft 的颜色、字阶与圆角。 |
| [web/segmented-gesture.js](web/segmented-gesture.js) | 浏览器指针按压、横向拖动、捕获与释放。手势期间只移动胶囊，松手后触发选项。 |
| [web/focus.css](web/focus.css) | 滑块静止与按压材质、位移和缩放过渡、工具栏半透与键盘焦点样式。 |
| [web/accessibility.js](web/accessibility.js) | 在 Valdi Web 的 Shadow DOM 中补齐按钮和弹层语义、焦点恢复与锁定，以及输入法组合期间的回车处理。 |
| [BUILD.bazel](BUILD.bazel)、[build-web.mjs](build-web.mjs) | 编译 `//apps/opencraft_design_gallery:gallery_web`，解包静态站点，加入浏览器脚本和样式，以内容摘要作缓存版本。 |

## 运行预览

从仓库根目录运行。已验证基线为 Valdi `bc20bfc0da56d89278516ca67a4a670bd8e6b5a8`、Bazel 8.2.1、Node 24.3.0。准备好可构建官方 Web 示例的 [Valdi checkout](https://github.com/Snapchat/Valdi)。

```sh
export VALDI_WORKSPACE=/absolute/path/to/valdi
export VALDI_BAZEL=/absolute/path/to/bazel
node design/valdi/build-web.mjs /tmp/opencraft-style-lab
python3 -m http.server 4186 --bind 127.0.0.1 --directory /tmp/opencraft-style-lab
```

打开 [本地预览](http://127.0.0.1:4186/)。从「示例页面」进入「工作区设置」，点击「通知」试分段选择。返回按钮可逐级回到工作区和 Style Lab。修改后重新运行构建并刷新浏览器，构建会同步 `src/` 到 Valdi checkout 的 `apps/opencraft_design_gallery/`。

原验收机器的服务目录是 `/tmp/opencraft-valdi-gallery/site`，该服务在交接时返回了最新带版本号的页面。如果 4186 已被这个预览占用，可复用现有服务，或用另一个端口启动自己构建的站点。原机器的独立 Web checkout 还用到了以下本机参数，适用于它的 Web-only 工具链。该 checkout 的 `MODULE.bazel` 局部省略了 Android SDK/NDK 注册，并通过 `rules_android` 的空 SDK 模板解析剩余 Android 工具链引用。

```sh
export VALDI_WORKSPACE=/tmp/chatgpt-android-analysis.lTRJRW8P/valdi-upstream
export VALDI_BAZEL=/tmp/chatgpt-android-analysis.lTRJRW8P/valdi-toolchain/bin/bazel
node design/valdi/build-web.mjs /tmp/opencraft-valdi-gallery/site \
  --override_repository=rules_android++hermetic_android_sdk_extension+androidsdk=/tmp/opencraft-valdi-gallery/android-unused
```

## UI Kit 原图对照

原稿来自用户提供的 `Apple iOS 27 UI Kit.sketch`，用 Sketchtool 2026.4 导出。工作区改前和改后截图均使用 402×874 视口，与原稿同尺寸。下图从左到右是 UI Kit 原图、改前和改后。

![UI Kit 原稿与工作区示例改前改后并排图](/tmp/opencraft-valdi-gallery/ios-kit-comparison/workspace-comparison.png)

| 样例 | 从原图看到的差距和本轮调整 |
| --- | --- |
| `Examples/Lists/Light/Grouped` | 原稿将操作放在区块标题旁或独立分组中，行内值靠右。改前实验室标题、大分段导航和业务标题叠在同一个滚动层。改后示例使用独立返回栏和页面标题，保存移到名称标题右侧，移除动作改为整行。 |
| `Segmented Controls/Light/Large/1 - Enabled` | 原稿有 48pt 轨道、2pt 内边距和白色选中胶囊。改后静止状态保留浅灰轨道和白色胶囊。 |
| `Segmented Controls/Glass/Light` | 原稿单独给出玻璃滑块，包含高光边、内阴影和下方阴影。改后 Web 在按压时提高透明感、加边缘高光并稍微放大，拖动跟随指针，松手就近提交选项。静态 Sketch 稿提供材质与几何参考，Web 的过渡时间和曲线是本项目选择。 |

[静止原稿](/tmp/opencraft-valdi-gallery/ios-kit-comparison/kit-segment-enabled@2x.png) · [玻璃滑块原稿](/tmp/opencraft-valdi-gallery/ios-kit-comparison/kit-glass-light@2x.png) · [新版通知页](/tmp/opencraft-valdi-gallery/ios-kit-comparison/segment-after.png) · [新版按压](/tmp/opencraft-valdi-gallery/ios-kit-comparison/segment-press.png) · [新版拖动](/tmp/opencraft-valdi-gallery/ios-kit-comparison/segment-drag.png)

截图和验收脚本存在本机 `/tmp/opencraft-valdi-gallery/ios-kit-comparison/`，跨机器交接时请一起拷贝。持有原始 Sketch 文件时，可用以下图层 ID 重新导出，列表以 1× 导出，分段素材以 2× 导出。

```sh
export SKETCHTOOL=/absolute/path/to/Sketch.app/Contents/MacOS/sketchtool
export UI_KIT="/absolute/path/to/Apple iOS 27 UI Kit.sketch"
mkdir -p /tmp/opencraft-kit-exports
"$SKETCHTOOL" export artboards "$UI_KIT" \
  --items=085FCFF1-16ED-4956-8035-009960D451C1 \
  --scales=1 --formats=png --output=/tmp/opencraft-kit-exports
"$SKETCHTOOL" export artboards "$UI_KIT" \
  --items=9EF74A32-E9D6-47FE-B85E-CA1A8A30AA6F,5908CBA5-42DA-4DB0-8A13-EE26BB16746F \
  --scales=2 --formats=png --output=/tmp/opencraft-kit-exports
```

## 验证与接手优先级

| 状态 | 事项与证据 |
| --- | --- |
| 已验证 | 官方 Valdi Bazel 构建成功，预览的 HTML 加载带内容版本的 bundle、键盘适配脚本和手势脚本。[构建记录](/tmp/opencraft-valdi-gallery/ios-kit-comparison/build.log) |
| 已验证 | Chromium 回归覆盖控件、示例状态、输入清除与焦点恢复、窄屏布局及触控点击。[回归记录](/tmp/opencraft-valdi-gallery/ios-kit-comparison/regression.log) |
| 已验证 | 专项脚本已执行通过桌面部分，覆盖示例进出和逐级返回、确认框锁定导航栏、鼠标按压与拖动、松手提交、键盘选择、减少动态效果。按压和拖动截图来自这段执行。[专项脚本](/tmp/opencraft-valdi-gallery/ios-kit-comparison/motion-test.cjs) |
| **已复现失败** | Chromium 移动触控模拟可点击进入通知页，横向拖动并松手后，脚本等待「已归档」超时。优先复跑专项脚本第 69–85 行，在 `web/segmented-gesture.js` 区分隐式指针捕获、`pointercancel` 和松手提交路径。完成标准是触控拖动提交到目标分段、取消手势后恢复原分段、纵向滚动仍可用。[失败记录](/tmp/opencraft-valdi-gallery/ios-kit-comparison/motion-test.log) |
| 待验证 | iOS Safari 和 Android Chrome 真机拖动与取消、纵向滚动竞争、浏览器间的半透与减少透明度表现，以及 VoiceOver/TalkBack 实机操作。iOS 和 Android Valdi 宿主的渲染、手势与系统材质另需实机验收。 |

原机器可在预览服务启动后执行 `node /tmp/opencraft-valdi-gallery/ios-kit-comparison/motion-test.cjs`。脚本从本机 OpenCraft checkout 取 Playwright，并使用本机 Google Chrome，迁移时按接手机器路径调整。建议先解决上表触控拖动，再重新截取通知页的按压和松手两态。
