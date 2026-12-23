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

# 3. 渲染并与记录比较（默认路径；约 30 秒，19 组场景、27 帧）
mkdir -p /tmp/ng && build/native_golden/native_golden --spv build/spv --out /tmp/ng \
    --check tools/native_golden/golden_desktop.txt
mkdir -p /tmp/ngm && build/native_golden_mobile/native_golden --spv build/spv --out /tmp/ngm \
    --check tools/native_golden/golden_mobile.txt

# 改动确属预期时重写记录：把 --check 换成 --write-golden
# 两次输出逐像素比较（改动前后各跑一次）：
python3 tools/native_golden/compare.py /tmp/ng-before /tmp/ng
```

其他参数：`--only <子串>` 只跑名字匹配的场景；`--no-fresh-png` 不保留对照帧。

## 计划路径（`--planned`）

渲染器有两条路径：默认的 `encode_scene`（自己做决定，带保留层和脏区），和执行 `FramePlanner` 步骤的 `execute_plan`（`IGlassRenderer::set_use_frame_plan(true)`，或创建渲染器前设环境变量 `VALDI_GLASS_FRAME_PLAN=1`；默认关）。`--planned` 让每个场景和序列都走后者：

```bash
build/native_golden/native_golden --spv build/spv --out /tmp/ngp --planned \
    --check tools/native_golden/golden_desktop_planned.txt \
    --versus-old /tmp/ngp/old_vs_planned.txt        # 可选：同时用默认路径逐帧渲染并写出两者的差
build/native_golden_mobile/native_golden --spv build/spv --out /tmp/ngpm --planned \
    --check tools/native_golden/golden_mobile_planned.txt
```

- 记录文件是 `golden_desktop_planned.txt` / `golden_mobile_planned.txt`。每帧多一行 `executed`：渲染器实际执行的计划的步骤数、绘制数、截取数、模糊通道数、新建的距离场数、在场景目标上开的渲染通道数、背景是重画还是沿用。
- 计划路径上六条 `finding` 全部是 `not-observed`，八条 `retained-vs-fresh` 全部是 `identical`（它每帧整帧重画；背景沿用和距离场槽位是仅有的跨帧状态）。
- Android 档的计划带 `FramePlanInputs::down_only_pyramid`：一次截取是 3 个降采样通道（留边 22/9/2），直接画进金字塔的 mip 视图，计划里的三次拷贝在执行端是空操作；桌面档是 5 个通道加 3 次拷贝。

### 默认路径与计划路径逐帧的差（`old_vs_planned_*.txt`）

两个文件由 `--versus-old` 写出，入库。下表是其中不为 `identical` 的行，以及是 PLAN.md A2 的哪一条造成的；其余 16 帧（桌面）/ 18 帧（Android 档）逐位相同。数字是桌面档，Android 档的框和计数略有出入，条目相同。

| 帧 | 差 | 原因 |
|---|---|---|
| `d2_overlay_lens_on_dock` | max=245，透镜范围内 | A2 #5：计划里浮层玻璃看不到它下面的浮层玻璃 |
| `e_overlay_vibrant_only`、`e_overlay_vibrant_glass_far` | max=86/87，两个活力精灵内 | A2 #3：默认路径让浮层活力文字读壁纸（或没刷新的区域） |
| `e_overlay_vibrant_glass_near` | max=9，y≥1000 px 的文字内；桌面档另有 y 963–1000 一圈 max=1 | A2 #3（文字在玻璃 36 点范围之外）；那一圈是 A2 #4（默认路径的留边不够），Android 档没有 |
| `f_jfa_two_glyphs`、`k_seq_jfa_glyph_changes.f2_both` | max=157，第二个字形玻璃内 | A2 #8：默认路径两个同尺寸字形共用一个距离场 |
| `k_seq_jfa_glyph_changes.f3_cross` | max=157，同上 | A2 #8 的多帧形态：默认路径换字形后沿用旧距离场 |
| `l_interleaved_layers` | max=244，两个矩形的重叠处 | A2 #1：计划保持场景顺序 |
| `h_seq_background_clip_moves.f2_clip_right` | max=230，背景裁剪区 | A2 #7：默认路径的背景键不含裁剪矩形，沿用了旧壁纸 |
| `j_seq_content_changes.f3_bar_under_dock`、`.f4_unchanged`（仅桌面档） | max=18，底栏内 | 默认路径的脏区残影（只重画脏框，框外的浮层模糊是旧的）；计划路径整帧重画，与全新渲染器的结果相同。属于 A4 阶段 4 的范围 |

`g_alpha_gradient` 在两条路径上相同：QuadSimple 的判定在两条路径共用的绘制函数里，已补上透明度（默认路径的这一帧因此变了，`golden_*.txt` 里对应两行已更新）。A2 #3 的 36→40 点和 #4 的留边在其余场景里没有造成像素差。

计划路径没有的：屏外剔除（A2 #2，待搬进规划器）、保留层 / 脏区 / 增量呈现（阶段 4）。四分之一分辨率壁纸和 QuadSimple 两条路径都有，仍由执行端判定（A3）。

## 输出怎么读

- 每帧一行：`名字 宽x高 mean=平均色 hash=像素哈希`。PNG 不入库（每张 2.7 MB），入库的是这些行。
- 每帧下面的 `plan:` 是 `FramePlanner` 对同一场景给出的步骤数、截取数（桌面链），默认路径不执行它；加 `--planned` 时换成渲染器实际执行的计划（见下）。
- 多帧场景（`*_seq_*`）由**同一个渲染器**连续渲染，保留层、脏区、背景缓存、距离场缓存因此生效。第 2 帧起每帧再用一个全新的渲染器画一遍，`retained-vs-fresh` 是两者的差：应当是 `identical`。
- `finding` 行逐条对应 PLAN.md A2 的差异：`OBSERVED` 表示这组图里能看到，后面是判断用的数字。默认路径上 A2 的五条仍是 `OBSERVED`（QuadSimple 那条已修）；计划路径上全部是 `not-observed`。
- 两个档：桌面档是非 Android 分支（RGBA16F、先降后升的金字塔，同 macOS）；Android 档用 `VALDI_GLASS_MOBILE_PROFILE` 打开 Android 分支（RGBA8 sRGB、只降采样、直接写进 mip 视图）。交换链、增量呈现、时间戳、硬件缓冲区导入这些 `__ANDROID__` 代码不在其中。

## 限制

- 哈希只对同一个 SwiftShader 和同一版 naga 有效。换机器后先 `--write-golden` 到别处，再比 `finding` 和 `retained-vs-fresh` 行；这两类行不该随机器变。同一台机器上重复运行逐位相同。
- 没有文字光栅化。「字形」是程序里画的掩码（横条、几道竖线、圆环、十字），经 `TextAtlas::insert_r8_glyph` 放进图集，和 Android、Wasm 宿主走的是同一个入口。
- `rhi_vulkan.cpp` 在非 Apple 平台写出的其实是 `<路径>.ppm`（没有 PNG 编码器）；本工具读回它，自己写 PNG 并删掉 `.ppm`。
- 场景是手写的合成场景，不是展馆页面。要展馆的十个状态，需要把图层树场景构建器接进来。
- 只走离屏路径，不经过交换链，所以增量呈现（`present_final_texture` 的直接呈现分支）没有覆盖。
