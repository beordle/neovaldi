# Valdi-Glass Style Constitution（物理与数学宪法）

本文档定义 `valdi-glass` 跨平台渲染引擎（WebGPU / Apple Metal / Android Vulkan 1.1）的视觉底层不变量与上层材质自由度。任何新增材质主题、控件样式或 Shader 迭代，**必须严格遵守第一层 6 条红线**。

---

## 第一层：底层不变量（物理与数学宪法，禁止妥协）

1. **微分几何 — $G^2$ 连续曲率距离场（$|\nabla d| \approx 1$）**
   - 所有圆角与融合轮廓必须走连续曲率 Supercircle SDF（`sd_squircle_grad`）与三次平滑极小值（`smin_cubic_grad`）。
   - 禁止在直线与圆弧切点处出现曲率跳变或法线断层，避免折射与高光产生“光学折痕”。
2. **色彩科学 — 全链路 Linear RGB + Premultiplied Alpha + 保色相限幅 + TPDF 抖动**
   - 模糊、折射、阴影、高光与焦散必须在 Linear RGB 空间计算；最终合成严格遵循 Premultiplied Alpha 代数。
   - 高光必须经过保色相限幅（`preserve_hue_clamp`），禁止饱和色爆白偏黄；输出端必须保留 TPDF 抖动以消除 8-bit 量化色带。
3. **信号处理 — 能量守恒、抗闪烁与严格单调 LOD**
   - 降采样金字塔（13-tap Jimenez/Karis）权重和严格守恒为 1，首级（Mip 0→1）开启 Karis 防高频闪烁。
   - `blur_lod = 0` 必须通过分段精确逆映射严格映射到 `lod = 0`，禁止低模糊度被抬糊。
4. **几何光学 — 中心零畸变与光程-模糊耦合**
   - 折射位移 $\Delta u \propto -h'(d)\nabla d$ 必须向控件中心平滑衰减，绝不能撕裂玻璃内部前景文字。
   - 模糊 LOD 必须与有效光程 $d_{\text{eff}} = d + \text{disp}$ 耦合（边缘光程短而清透、内部散射长而奶油化）。
5. **自适应极性 — 全背景可读性兜底**
   - 材质必须读取局部低频背景亮度，动态调整饱和度、边缘压暗、Holding Tone 与前景 Vibrancy，确保纯白底、纯黑底、高对比花底全部清晰可读。
6. **硬件一致性 — 严格 WGSL Uniform Control Flow**
   - `fwidth(dist)` 必须在所有非统一 `if` / `discard` 之前执行；分支内纹理采样一律使用显式 `textureSampleLevel(..., lod)`，确保单一源 `shaders/valdi_glass.wgsl` 在 Dawn/Tint、Metal、Vulkan 1.1 上零校验错误。

---

## 第二层：上层材质基因轴（物理介质隐喻）

在不违背上述 6 条不变量的前提下，所有品牌主题通过 **4 套自洽的物理介质基因**（当前预设见 `valdi_tsx_app/src/theme/tokens.ts` 的 `GLASS_MATERIALS`）驱动：

| 介质主题 (`material`) | 物理隐喻 | 高度剖面 $h(t)$ (`profileMode`) | 模糊与微质感 (`frostGrain`) | 色散 (`zeroDispersion`) | 动效与融合 (`allowMerge` / `allowSquish`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`liquid`** (Liquid Glass) | 表面张力水滴 | `0`: 圆弧凸面 `bevel_arc` | 高清边缘 + 奶油内部，零噪点 | 轻度棱镜色散 | 开启流体融合 + 速度拉伸 |
| **`crystal`** (切面晶体) | 切割宝石 / 光学棱镜 | `1`: 双段线性斜切折面 | 极低模糊，高通透晶体感 | 锐利微色散 + 冷白切面高光 | 刚体不形变，按压触发切面扫光 |
| **`opal`** (温润玉石) | 磨砂陶瓷 / 半透玉石 | `2`: 宽缓次表面坡面 | 强奶油模糊 + 细腻微磨砂噪点 | 零色散，温润次表面泛光 | 柔缓阻尼，柔和透光阴影 |
| **`acrylic`** (精密光学) | 相机镜头 / 工业亚克力 | `3`: 极窄精密切边（2–4pt） | 中等均匀低通，极低 Tint | 零色散，冷静精密 | 刚体无形变，1px 锋利金属切边 |

---

## 第三层：4 极端背景压力测试验收闭环

任何材质主题或 Shader 修改后，必须在 Gallery 内置的 **「4-Background Stress Test」** 页面同时验收：
1. **纯白背景（Pure White `#FFFFFF`）**：边界轮廓、Holding Tone、亮底极性不脏灰；
2. **纯黑背景（Pure Black `#000000`）**：1px 菲涅尔高光不丢失、轮廓不死黑；
3. **高对比密排小字 + 滚动（Dense Text）**：中心文字可读性、120Hz 滚动 Karis 抗闪烁；
4. **高饱和彩色渐变（Vivid Gradient）**：彩色透射阴影、Edge Bleed 与保色相限幅不偏色。
