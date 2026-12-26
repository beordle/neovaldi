# 展馆像素对比

用来证明一次重构没有改变画面：对两份 `web/` 目录各截十个状态，再逐像素比较。

```bash
# 1. 改动前，把 web/ 复制一份作为基准，两份各起一个静态服务
cp -r web /tmp/web-base
python3 tools/serve_webgpu.py /tmp/web-base 8791 &
python3 tools/serve_webgpu.py web 8792 &

# 2. 各截一组（五个页面、滚动后、材质面板、弹出菜单、提示框、桌面布局）
node tools/visual/shots.js http://localhost:8791 /tmp/shots-base
node tools/visual/shots.js http://localhost:8792 /tmp/shots-new

# 3. 比较
python3 tools/visual/compare.py /tmp/shots-base /tmp/shots-new
```

- 需要 Playwright 与 Chromium；没有 GPU 时用 SwiftShader 软件渲染（脚本已带参数），每个状态要等几秒。
- 控件按无障碍名字找（见下文「怎么找控件」），不写坐标；弹出菜单、提示框、材质面板要先确认真的打开了才截图。找不到控件、没打开、画面停不下来或页面报错，脚本以 1 退出。
- 手机尺寸用手指点，不用鼠标：鼠标点完停在原地会留下悬停高亮，并被截进图里。
- 截图前会等动画停稳：每 1.5 秒截一次，直到连续两张相同。
- 底栏选中项的透镜在两次运行之间有 1–2 像素的抖动，`compare.py` 另给出一列「底栏几行之外」的结果，以它为准。
- 先拿基准和自己再比一次，确认噪声为 0，再比新旧。
- 没覆盖的：动画过程、拖动、键盘与输入。浮层的开合与定时器见下面的交互冒烟。

## 交互冒烟

静止截图看不出「点了没反应」。`interaction_smoke.mjs` 在手机（393×852，触摸）和桌面（1100×720）两种视口下，把展馆的每个浮层打开再关掉，并走一遍靠定时器和生命周期的路径：

```bash
node tools/visual/interaction_smoke.mjs http://localhost:8792 --out /tmp/smoke
node tools/visual/interaction_smoke.mjs http://localhost:8792 --out /tmp/smoke --viewport phone --only modals   # 只跑一组
```

- 浮层：材质面板、搜索、液态菜单、Dock 收缩、提示框、横幅、操作表、聚焦菜单、导航推入、日期选择、下拉菜单、滑动行、提示条，以及组件目录「容器」一类里经 `CatalogueActions` 打开的同一批。
- 每一步都断言：浮层自己的元素出现在无障碍镜像里，它所在区域的像素相对点击前变了；关掉后元素消失、像素复原。**点了没变化就是失败。**
- 定时器与生命周期：撤销提示条（自动消失、再次触发重新计时、撤销后不会被旧定时器关掉）、下拉刷新（计数、切走页面、切换布局销毁展品）、星形脉冲（结束、连点重新计时）、`GlassDeferred`（空闲时自建、按住时不建、松手后继续、手指拖进视野的立刻建）、编辑中切换页面结束编辑。
- 文字编辑（桌面的 `text-editing` 组）：单行框里的长文字、回车换行、点第二行、跨换行的选区（中文）、多于可见行数的文字、回车发送。断言问的是引擎「这一点是第几个字」；**光标和选区画在哪里要看截图**（`text-editing-*-{1,2,3,4}-*.png`）。
- 密度：运行中把屏幕密度从 2 改到 3 再改回来，画布立刻跟上，最后的画面与最初相同（每通道容差 12）。
- 页面有任何 console error、page error，或日志里出现 `Failed to render`、`destroyed component`、`Uncaught JS error`，所在步骤失败。
- `--viewport` 与 `--only` 筛到一步都不剩时，脚本列出所有组和步骤的名字并以 2 退出：什么都没跑不算通过。
- 结尾打印逐步结果表，有失败则以 1 退出；每步的截图在 `<out>/<视口>/<组>-<步>-*.png`，失败的那一步另存 `*-FAILED.png`。**脚本说通过不等于画面对，改了浮层要自己看一眼截图。**
- 定时类步骤按墙上时钟量时间，不要同时跑两份。完整一遍约二十分钟。
- 没覆盖的：滑块与面板的拖动、键盘焦点顺序、输入法、真机上的手感。

### 怎么找控件

整页是一张画布，但页面在画布上盖了一棵隐藏的无障碍镜像（`web/page_accessibility.mjs`）：每个控件一个带角色、名字和位置的元素。`smoke_lib.mjs` 按名字在镜像里找到控件，再点画布上它中心的位置（镜像自己不接收指针事件）。布局变了，点击跟着变；名字没了，脚本当场报「找不到」，而不是点到别的东西上还报成功。

没有无障碍名字的控件只能按阅读顺序里的位置找（合并胶囊旁的星形）。脚本把一路上见到的无名控件都记下来，在结尾打印；每一条同时也是展馆无障碍上的一个缺口。

有一点要知道：屏幕外新建的内容要等下一次画面变化才进镜像，空闲的页面没有这样的帧。所以数 `GlassDeferred` 建了多少时，脚本先点一下主题让整页重画再数。

## 对话底栏

`liquid_smoke.mjs`（`?screen=liquid`，六种液态交互逐个试）和 `console_smoke.mjs`（`?screen=console`，把控制台的每个控件和一整轮任务走一遍）打开各自的独立屏幕，每一步留一张截图：

```bash
node tools/visual/console_smoke.mjs http://localhost:8792 /tmp/shots-console
```

`play_smoke.mjs`（`?screen=play`，六种离开输入框的手势逐个试）用法相同，后面可以跟玩法的名字只跑几种。

`workbench_smoke.mjs`（`?screen=workbench`，用示例数据显示的 `LightVelaGlassRoot`）走一遍四个标签和一轮对话，用法也相同。

`effect_smoke.mjs` 看特效包的展品：没播放、暂停后、滚出屏幕时都不出帧，播放时画面在动，读两张图的「溶解转场」在开头、中间、结尾各是各的画面且都能静止；WebGPU 与 WebGL 2 的画面一致。用法是 `node tools/visual/effect_smoke.mjs [baseUrl] [outDir]`。

`effect_lab_check.mjs` 看特效调试页（`tools/effect_lab.mjs`）：每个特效包都能画、滑杆有效、保存着色器后画面自动更新、写错时报出作者文件里的行号。它在一份拷贝上改文件，不需要引擎构建。用法是 `node tools/visual/effect_lab_check.mjs [outDir]`。

`passage_smoke.mjs` 看控制台一行和两行之间的切换是否平滑：手动拨页面的时钟，用手指滚动触发，从引擎的场景里逐帧读出输入框的位置，任何一帧走得太远就报错。它不画图，和机器快慢无关。

`work_smoke.mjs` 数每帧的工作量：静止时应当一帧不画，滚完应当停下来，滚动时每帧的通道、截取、模糊次数和上传的实例数据不超过预算。显卡换成只计数的假设备，时钟手动拨，所以结果和机器快慢无关；它不量毫秒，也不覆盖 TSX 重渲染的多少。

## 表情输入

`emoji_input.js` 在第五个页面的输入框里输入「哈哈😂👨‍👩‍👧‍👦🇨🇳ok」，截图，再逐个向左移动光标、从末尾逐个退格，检查光标与退格都不会落在一个表情中间，并检查引擎只向浏览器要了这三个表情的位图。表情画得对不对要看截图。

```bash
node tools/visual/emoji_input.js http://localhost:8792 /tmp/shots-emoji            # 自动找输入框
node tools/visual/emoji_input.js http://localhost:8792 /tmp/shots-emoji 196,300    # 指定输入框位置
```
