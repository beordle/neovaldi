# OpenCraft Style Lab

在「控件」中试用分组列表、分段选择、输入框和确认框。在「示例页面」中用这些控件配置一个工作区。两页共享当前示例状态，刷新可重置数据。

## 结构

- `src/tokens.ts` 定义 OpenCraft 的颜色、字阶和圆角。布局以 iOS UI Kit 的分组、分段状态与确认交互为参考。
- `src/` 中的控件依赖 Valdi API 和回调。Gallery 持有示例状态，负责输入校验和确认结果。
- `web/` 为 Valdi 浏览器输出补充键盘激活、焦点管理和 ARIA 语义。
- Web 目标调用 Valdi 的 `valdi_web_application`，由官方 Web Renderer 渲染 TSX。这是独立于 RN 的演示入口。

## iOS UI Kit 参照

| UI Kit 样例 | Style Lab 的取法 |
| --- | --- |
| `Examples/Lists/Light/Grouped` | 16pt 页面内边距、52pt 设置行、白色分组、内缩细分隔线。标题在左，值和选择标记在右。 |
| `Segmented Controls/Light/Large/1 - Enabled` | 48pt 轨道，2pt 内边距，44pt 选中胶囊。Web 中的滑移动效尊重系统减少动态效果设置。 |
| `Text Fields/Light/Typing` | 52pt 字段、17pt 正文、末尾清除键，以及字段外的错误和提示。 |
| `Alerts/Light/Default` | 最宽 300pt、14pt 内边距、居中文案和并排等宽操作。Web 用半透底色与背景模糊呈现材质。 |

## 本地预览

在已配好 Valdi 工具链的 checkout 中构建。当前验证基线为 Valdi `bc20bfc0da56d89278516ca67a4a670bd8e6b5a8`、Bazel 8.2.1。脚本把源同步到该 checkout 的专用 package `apps/opencraft_design_gallery`。

```sh
export VALDI_WORKSPACE=/absolute/path/to/valdi
export VALDI_BAZEL=/absolute/path/to/bazel # PATH 里的 bazel 版本匹配时可省略
node design/valdi/build-web.mjs /tmp/opencraft-style-lab
python3 -m http.server 4186 --bind 127.0.0.1 --directory /tmp/opencraft-style-lab
```

浏览器打开 [127.0.0.1:4186](http://127.0.0.1:4186/)。需要 Bazel 参数时，追加在输出目录之后。
