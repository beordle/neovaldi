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

# 3. 渲染并与记录比较（旧路径；约 3 分钟，41 组场景、113 帧）
mkdir -p /tmp/ng && build/native_golden/native_golden --spv build/spv --out /tmp/ng \
    --check tools/native_golden/golden_desktop.txt
mkdir -p /tmp/ngm && build/native_golden_mobile/native_golden --spv build/spv --out /tmp/ngm \
    --check tools/native_golden/golden_mobile.txt

# 改动确属预期时重写记录：把 --check 换成 --write-golden
# 两次输出逐像素比较（改动前后各跑一次）：
python3 tools/native_golden/compare.py /tmp/ng-before /tmp/ng
```

这个工具的三种模式都**显式**设置渲染器的两个开关（`set_use_frame_plan`、`set_frame_plan_retained`），不依赖默认值：不带参数是旧路径 `encode_scene`（渲染器的默认值现在是计划路径加保留层，见下），`--planned` 是计划路径不带保留层，`--retained` 是计划路径带保留层。记录文件名没有变。

其他参数：`--only <子串>` 只跑名字匹配的场景；`--no-fresh-png` 不保留对照帧；`--retained`、`--work <文件>` 见下。

## 计划路径（`--planned`）

渲染器有两条路径：执行 `FramePlanner` 步骤的 `execute_plan`（**现在是默认**，带保留层），和旧的 `encode_scene`（自己做决定，带自己的保留层和脏区；`IGlassRenderer::set_use_frame_plan(false)`，或创建渲染器前设环境变量 `VALDI_GLASS_FRAME_PLAN=0`）。`VALDI_GLASS_FRAME_PLAN_RETAIN=0` 让计划路径每帧整帧重画；`VALDI_GLASS_FRAME_PLAN_DAMAGE_TILE=<像素>` 让计划的脏区向外取整到整块（真机实验用，默认不取整）。下文的「默认路径」都指旧路径 `encode_scene`（写这些小节时它是默认）。`--planned` 让每个场景和序列都走计划路径、不带保留层：

```bash
build/native_golden/native_golden --spv build/spv --out /tmp/ngp --planned \
    --check tools/native_golden/golden_desktop_planned.txt \
    --versus-old /tmp/ngp/old_vs_planned.txt        # 可选：同时用默认路径逐帧渲染并写出两者的差
build/native_golden_mobile/native_golden --spv build/spv --out /tmp/ngpm --planned \
    --check tools/native_golden/golden_mobile_planned.txt
```

- 记录文件是 `golden_desktop_planned.txt` / `golden_mobile_planned.txt`。每帧多一行 `executed`：渲染器实际执行的计划的步骤数、绘制数、截取数、模糊通道数、新建的距离场数、在场景目标上开的渲染通道数、背景是重画还是沿用。
- 计划路径上六条 `finding` 全部是 `not-observed`，68 条 `retained-vs-fresh` 全部是 `identical`（`--planned` 不带保留层，每帧整帧重画；背景沿用和距离场槽位是仅有的跨帧状态）。
- Android 档的计划带 `FramePlanInputs::down_only_pyramid` 和 `pyramid_levels_are_targets`：一次截取是 1 次拷贝加 3 个降采样通道（留边 22/9/2），通道的目标就是金字塔的第 1–3 级（`PyramidLevel1..3`），计划里不再有逐级拷贝；桌面档是 5 个通道加 4 次拷贝。
- 执行端声明能力、计划决定用不用：`simple_quad_pipeline`（Quad 步骤带 `QuadVariant`）、`quarter_res_wallpaper`（`DrawBatchQuarterRes` 步骤取代 `ClearScene` 加一次绘制，所以桌面档每个有壁纸的帧少一步）。屏外的批次不在计划里（`y_*` 场景）。

### 默认路径与计划路径逐帧的差（`old_vs_planned_*.txt`）

两个文件由 `--versus-old` 写出，入库。下表是其中不为 `identical` 的行，以及是 PLAN.md A2 的哪一条造成的；其余 102 帧（桌面）/ 105 帧（Android 档）逐位相同。表里没有列的还有 `z_seq_first_colour_glyph.f2–f4`（见「后加的场景」：旧路径在第一个彩色字形出现后沿用旧画面），和桌面档的 `t_seq_atlas_repacked.f4`（一个像素差 1：字形换了条目时旧路径现在也只重画脏框，不再整帧重画），以及 `ac_seq_atlas_evicts.f2–f4`（见「后加的场景」）。数字是桌面档，Android 档的框和计数略有出入，条目相同。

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

| `p_seq_lens_moves_dock_stays.f5_y500_on_dock` | max=244，透镜范围内 | A2 #5，同 `d2` |
| `q_seq_content_near_overlay.f3`–`f5`、`x_seq_overlay_comes_and_goes.f5`/`f6` | max 3–27 / 6 / 86 | 默认路径的脏区残影（见「带保留层」一节）；`x…f6` 另有 A2 #3 |

`g_alpha_gradient` 在两条路径上相同：QuadSimple 的判定在两条路径共用的绘制函数里，已补上透明度（默认路径的这一帧因此变了，`golden_*.txt` 里对应两行已更新）。A2 #3 的 36→40 点和 #4 的留边在其余场景里没有造成像素差。

计划路径没有的：屏外剔除（A2 #2，待搬进规划器）。四分之一分辨率壁纸和 QuadSimple 两条路径都有，仍由执行端判定（A3）。

## 计划路径带保留层（`--retained`）

PLAN.md A4 阶段 4。渲染器向规划器声明它保留 `Content`、`Composite` 两个目标（`IGlassRenderer::set_frame_plan_retained(true)`，计划路径上默认如此；环境变量 `VALDI_GLASS_FRAME_PLAN_RETAIN=0` 关掉），规划器决定哪些重画、哪些沿用，执行端只执行。`--planned` 明确把它关掉，所以上一节的记录不受影响。

```bash
build/native_golden/native_golden --spv build/spv --out /tmp/ngr --retained \
    --check tools/native_golden/golden_desktop_retained.txt \
    --work /tmp/ngr/work.txt                         # 可选：三条路径每帧的工作量
build/native_golden_mobile/native_golden --spv build/spv --out /tmp/ngrm --retained \
    --check tools/native_golden/golden_mobile_retained.txt
```

- 记录文件是 `golden_desktop_retained.txt` / `golden_mobile_retained.txt`。`executed` 行多四项：`target_copies`（`CopyTarget` 步骤数）、`damage_rects` / `damage_px`（计划给出的呈现脏区）、`shown`（呈现的是 `content` 还是 `composite`）。
- `retained-vs-fresh` 在这里比的是：同一个渲染器带保留层连续渲染的第 N 帧，对一个全新的、**不带保留层**的计划渲染器画的同一场景。两个档各 68 条，全部 `identical`；107 帧的像素哈希与 `golden_*_planned.txt` 全部相同（`u_seq_path_switched` 中由默认路径画的两帧也是：那两个场景默认路径没有画错）。
- 场景没变的帧（`*_same`、`f4_unchanged`）：计划只有一步 `Present`，`damage_rects=0`。执行端仍然呈现；宿主若自己知道场景没变，可以不要这一帧。
- `m`–`x` 十二组序列是为保留层加的：什么都不变；只有内容层；透镜在屏幕上走七帧；一块浮层玻璃动、另一块不动；内容在浮层玻璃远处 / 正上方（模糊够得着）/ 正下方 / 下方改变；换壁纸；改尺寸再改回；图集里的字形全部换过一遍（位置相同、序号不同）；序列中途切到默认路径再切回（`set_use_frame_plan`）；指针移动；内容玻璃压内容玻璃；浮层出现、消失、只剩活力文字。
- 默认路径在这些序列上的残影（`golden_*.txt` 里不为 `identical` 的 `retained-vs-fresh`）：除了上表已有的三处，还有 `q_seq_content_near_overlay.f3–f5`（内容在浮层玻璃附近改变，桌面档 max 3/27/6，Android 档 1/1/5）和 `x_seq_overlay_comes_and_goes.f5/f6`（浮层换成活力文字，max 13–20 / 86，后者是 A2 #3）。带保留层的计划路径上都没有。

### 工作量（`work_desktop.txt` / `work_mobile.txt`）

`--work` 让每个序列在三条路径上各用一个渲染器连续渲染（默认路径、计划整帧、计划带保留层），每帧各一行，入库：`steps` 计划步骤数；`batch_draws` 画了多少个批次（含四分之一壁纸）；`captures` / `blur_passes` 截取与模糊通道；`passes` / `pass_px` 渲染通道数与它们的渲染区域像素之和；`draw_calls`；`copies` / `copy_px` 纹理拷贝。第四行是带保留层与整帧两者的像素差，应为 `identical`。离屏的最后一次全屏输出通道三条路径都算在内；真机上那一步是呈现。

多帧序列全部 87 帧合计（桌面档；Android 档的模糊通道是 234 / 294 / 225，其余列相同或同比例）：

| | 默认路径 | 计划整帧 | 计划带保留层 |
|---|---|---|---|
| 批次绘制 | 419 | 554 | 414 |
| 截取 | 78 | 98 | 75 |
| 模糊通道 | 390 | 490 | 375 |
| 渲染通道 | 663 | 839 | 678 |
| 通道像素（百万） | 171.0 | 281.6 | 173.7 |
| 拷贝像素（百万） | 134.7 | 133.3 | 112.5 |

带保留层比默认路径做得多的帧，都是默认路径画错的帧：

| 帧 | 多出来的 | 原因 |
|---|---|---|
| `h_seq_background_clip_moves.f2` | 整帧（4 批对 2 批，多一次截取） | A2 #7：默认路径沿用了旧壁纸 |
| `k_seq_jfa_glyph_changes.f2`、`t_seq_atlas_repacked.f2/f4` | 9 个距离场通道 | A2 #8：默认路径不重建距离场（图集重排后也不重建） |
| `j_seq_content_changes.f3`、`q_seq_content_near_overlay.f3–f6` | 0–1 个批次，通道像素多 2%–9% | 浮层玻璃整个重画、截取按模糊能带到的距离刷新；默认路径只画脏框，留下残影 |
| `t_seq_atlas_repacked.f3` | 多 1 个批次，像素反而少 | 批次按是否碰到脏框取舍，口径不同 |

其余帧带保留层都不多于默认路径；一块浮层玻璃移到另一块上面时（`p_seq…f5`）默认路径重新截取，计划沿用已有的截取（3.9 对 1.1 百万像素）。

## 后加的场景（规划器接管执行端的决定之后）

| 场景 | 看什么 | 结果 |
|---|---|---|
| `y_offscreen_list`、`y_seq_list_scrolls`（7 帧） | 40 行的长列表滚动（每行阴影、卡片、缩略图、文字），屏外还有一块磨砂卡片、一个 JFA 字形玻璃和停在屏幕下方的浮层面板。屏外批次不进计划 | 三条路径逐位相同。7 帧合计的批次绘制：不剔除的规划器 909（整帧）/ 637（保留层），现在 188 / 134；旧路径自己剔除后是 147（它给每个阴影固定留 64 点，多画了屏外的阴影） |
| `z_seq_first_colour_glyph` | 壁纸和页面里各有一个没有外部纹理的彩色精灵；第 2 帧图集里出现第一个彩色字形，渲染器从占位图改用彩色图集，场景本身没变 | 计划路径（两种）第 2–4 帧与从零画相同（`kFrameLostSpriteTexture`）；旧路径三帧都沿用旧画面（`retained-vs-fresh` max=208），没有这个丢失位的规划器同样如此 |
| `aa_seq_dock_over_wallpaper` | 底栏直接压在壁纸上，中间没有内容；页面出现又消失 | 浮层读背景金字塔，不再另做局部截取：5 帧的截取从 6 次降到 2 次（`--planned`），像素与改之前的规划器逐位相同 |
| `ab_overlapping_2/3/6`、`ab_overlapping_star_5` | 内容层的磨砂玻璃一块压一块（链），以及四块压在同一块大玻璃上（星） | 每块压着更早玻璃的玻璃各一次截取：2 / 3 / 6 / 5 次（含背景那次）。没有设上限，共用截取何时逐位相同见 PLAN.md A4 |
| `f_jfa_clipped` | 两块距离场玻璃：一块被裁剪从中间切断，一块整个在圆角裁剪之内 | 三条路径都只画裁剪之内的部分，玻璃、边缘和软阴影一起断在裁剪边上 |
| `ac_seq_atlas_evicts`（5 帧） | 图集真的满了：四张图片占满彩色纹理（其中一张 2000 像素宽，被缩小），十六个掩码占满单色纹理；换掉一张图片、一个掩码，再换回来。新的占了旧的位置，画在同一处，实例只差 `atlas_serial`。场景由 `Frame::build` 在每个渲染器自己的图集里建 | 计划路径（两种）各帧与从零画相同，只重画 18–36 万像素，没变的一帧什么都不画；旧路径 f3、f4 的距离场玻璃仍是旧掩码的形状（A2 #8） |
| `ad_transformed_cards`、`ad_seq_clip_turns`（4 帧） | 同一张卡片经 `LayerSpace` 画六次：原样、缩小、旋转、镜像加旋转、两个方向不同的放大、转 90°；每张有阴影、边框、「文字」和一个圆角裁剪。另一组是磨砂玻璃在一个转动的裁剪里 | 裁剪与内容一起转，玻璃保持正的、角被裁掉；各帧与从零画相同 |
| `ae_seq_large_picture`（5 帧） | 1200 像素的图片（中间 8 像素的棋盘格，外面是细环）从 250 点长到 300 点再缩回，上面压一块玻璃，旁边有同一张的缩略图。最后一帧之前渲染器的纹理全部作废 | 250 点（500 像素）是图集里的精灵，300 点（600 像素）换成自己的 600² 纹理，棋盘格逐像素清楚；没变的一帧保留；各帧与从零画相同 |
| `ae_seq_large_pictures_bounded`（3 帧） | 上限设为 8 MB，两张图片都要 1200² 的纹理，只够一张；然后第一张换成另一张 | 第二张用剩下的地方画成 600²；换掉的让位，留着的不动；各帧与从零画相同 |
| `ag_gradients_and_corners` | 三个色标的线性渐变（一个转了角度）、径向渐变，四角半径各不相同的矩形、描边、阴影、裁剪和玻璃 | 半径不同的两个角在边中点对得上，没有台阶 |
| `ah_seq_group_fades`（4 帧） | 两张一样的卡片变淡：左边是一组（`begin_group`），右边把透明度分给每个图元；换透明度、不变、回到不透明 | 左边的深色块不透出下面的白底，右边透出。带保留层时只重画卡片所在的框，与从零画相同。默认路径没有离屏目标，两张都像右边 |

`t_seq_atlas_repacked` 之外没有单独加「背景里有字形、它的位置换了主人」的序列：规则由 `frame_plan_test` 的 `FramePlanAtlas.*` 覆盖。

## 输出怎么读

- 每帧一行：`名字 宽x高 mean=平均色 hash=像素哈希`。PNG 不入库（每张 2.7 MB），入库的是这些行。
- 每帧下面的 `plan:` 是 `FramePlanner` 对同一场景给出的步骤数、截取数（桌面链），默认路径不执行它；加 `--planned` 时换成渲染器实际执行的计划（见下）。
- 多帧场景（`*_seq_*`）由**同一个渲染器**连续渲染，保留层、脏区、背景缓存、距离场缓存因此生效。第 2 帧起每帧再用一个全新的渲染器画一遍，`retained-vs-fresh` 是两者的差：应当是 `identical`（默认路径上有不是的，见上）。
- `finding` 行逐条对应 PLAN.md A2 的差异：`OBSERVED` 表示这组图里能看到，后面是判断用的数字。默认路径上 A2 的五条仍是 `OBSERVED`（QuadSimple 那条已修）；计划路径上全部是 `not-observed`。
- 两个档：桌面档是非 Android 分支（RGBA16F、先降后升的金字塔，同 macOS）；Android 档用 `VALDI_GLASS_MOBILE_PROFILE` 打开 Android 分支（RGBA8 sRGB、只降采样、直接写进 mip 视图）。交换链、增量呈现、时间戳、硬件缓冲区导入这些 `__ANDROID__` 代码不在其中。

## 限制

- 哈希只对同一个 SwiftShader 和同一版 naga 有效。换机器后先 `--write-golden` 到别处，再比 `finding` 和 `retained-vs-fresh` 行；这两类行不该随机器变。同一台机器上重复运行逐位相同。
- 没有文字光栅化。「字形」是程序里画的掩码（横条、几道竖线、圆环、十字），经 `TextAtlas::insert_r8_glyph` 放进图集，和 Android、Wasm 宿主走的是同一个入口。
- `rhi_vulkan.cpp` 在非 Apple 平台写出的其实是 `<路径>.ppm`（没有 PNG 编码器）；本工具读回它，自己写 PNG 并删掉 `.ppm`。
- 场景是手写的合成场景，不是展馆页面。要展馆的十个状态，需要把图层树场景构建器接进来。
- 只走离屏路径，不经过交换链，所以增量呈现（`present_final_texture` 的直接呈现分支）没有覆盖：计划的 `Damage` 矩形在这里只进了统计行，离屏的最后一步总是整屏。
