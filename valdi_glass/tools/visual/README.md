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
- 截图前会等动画停稳：每 1.5 秒截一次，直到连续两张相同。
- 底栏选中项的透镜在两次运行之间有 1–2 像素的抖动，`compare.py` 另给出一列「底栏几行之外」的结果，以它为准。
- 先拿基准和自己再比一次，确认噪声为 0，再比新旧。
- 没覆盖的：动画过程、拖动、键盘与输入。这些需要另写步骤或上真机。

## 表情输入

`emoji_input.js` 在第五个页面的输入框里输入「哈哈😂👨‍👩‍👧‍👦🇨🇳ok」，截图，再逐个向左移动光标、从末尾逐个退格，检查光标与退格都不会落在一个表情中间，并检查引擎只向浏览器要了这三个表情的位图。表情画得对不对要看截图。

```bash
node tools/visual/emoji_input.js http://localhost:8792 /tmp/shots-emoji            # 自动找输入框
node tools/visual/emoji_input.js http://localhost:8792 /tmp/shots-emoji 196,300    # 指定输入框位置
```
