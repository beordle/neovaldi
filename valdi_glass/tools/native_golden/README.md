# 原生渲染器基准图（离屏、软件 Vulkan）

在没有 GPU 的 Linux 上把固定的 `GlassScene` 交给**原生渲染器**（`src/glass_renderer.cpp` + `src/rhi_vulkan.cpp`）离屏渲染，逐帧出 PNG 和一行统计。PLAN.md A4 阶段 0 的工具。

```bash
# 1. 准备（一次）。本机版本：naga-cli 31.0.1、Vulkan-Headers v1.3.275、clang 18、node 22、
#    系统自带的加载器 libvulkan.so.1（1.3.275）、Playwright Chromium 1243 自带的 SwiftShader。
cargo install naga-cli --version 31.0.1 --root /tmp/naga && export PATH=/tmp/naga/bin:$PATH
git clone --depth 1 --branch v1.3.275 https://github.com/KhronosGroup/Vulkan-Headers /tmp/Vulkan-Headers
export VULKAN_INCLUDE=/tmp/Vulkan-Headers/include      # 装了 libvulkan-dev 就不用设
export VK_ICD_FILENAMES=/opt/pw-browsers/chromium-1243/chrome-linux64/vk_swiftshader_icd.json

# 2. 构建（约 15 秒，不经过 Bazel），着色器编到 build/spv
tools/native_golden/build.sh                               # 桌面档 -> build/native_golden/
VALDI_GLASS_MOBILE_PROFILE=1 tools/native_golden/build.sh build/native_golden_mobile   # Android 档

# 3. 渲染并与记录比较（约 30 秒，19 组场景、27 帧）
mkdir -p /tmp/ng && build/native_golden/native_golden --spv build/spv --out /tmp/ng \
    --check tools/native_golden/golden_desktop.txt
mkdir -p /tmp/ngm && build/native_golden_mobile/native_golden --spv build/spv --out /tmp/ngm \
    --check tools/native_golden/golden_mobile.txt

# 改动确属预期时重写记录：把 --check 换成 --write-golden
# 两次输出逐像素比较（改动前后各跑一次）：
python3 tools/native_golden/compare.py /tmp/ng-before /tmp/ng
```

其他参数：`--only <子串>` 只跑名字匹配的场景；`--no-fresh-png` 不保留对照帧。

## 输出怎么读

- 每帧一行：`名字 宽x高 mean=平均色 hash=像素哈希`。PNG 不入库（每张 2.7 MB），入库的是这些行。
- 每帧下面的 `plan:` 是 `FramePlanner` 对同一场景给出的步骤数、截取数，供日后和原生执行端对照；现在原生不执行它。
- 多帧场景（`*_seq_*`）由**同一个渲染器**连续渲染，保留层、脏区、背景缓存、距离场缓存因此生效。第 2 帧起每帧再用一个全新的渲染器画一遍，`retained-vs-fresh` 是两者的差：应当是 `identical`。
- `finding` 行逐条对应 PLAN.md A2 的差异：`OBSERVED` 表示这组图里能看到，后面是判断用的数字。阶段 1–4 修掉一条，对应的行就该变成 `not-observed`。
- 两个档：桌面档是非 Android 分支（RGBA16F、先降后升的金字塔，同 macOS）；Android 档用 `VALDI_GLASS_MOBILE_PROFILE` 打开 Android 分支（RGBA8 sRGB、只降采样、直接写进 mip 视图）。交换链、增量呈现、时间戳、硬件缓冲区导入这些 `__ANDROID__` 代码不在其中。

## 限制

- 哈希只对同一个 SwiftShader 和同一版 naga 有效。换机器后先 `--write-golden` 到别处，再比 `finding` 和 `retained-vs-fresh` 行；这两类行不该随机器变。同一台机器上重复运行逐位相同。
- 没有文字光栅化。「字形」是程序里画的掩码（横条、几道竖线、圆环、十字），经 `TextAtlas::insert_r8_glyph` 放进图集，和 Android、Wasm 宿主走的是同一个入口。
- `rhi_vulkan.cpp` 在非 Apple 平台写出的其实是 `<路径>.ppm`（没有 PNG 编码器）；本工具读回它，自己写 PNG 并删掉 `.ppm`。
- 场景是手写的合成场景，不是展馆页面。要展馆的十个状态，需要把图层树场景构建器接进来。
- 只走离屏路径，不经过交换链，所以增量呈现（`present_final_texture` 的直接呈现分支）没有覆盖。
