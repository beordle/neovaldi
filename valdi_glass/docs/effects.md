# 特效包

> 状态：阶段 1、2 已实现（Web 两个后端；特效「流体渐变」「溶解转场」；图片输入；调试页）。标着「阶段 3 / 4」的还没有；原生渲染器遇到特效会跳过不画。

让业务方把一个着色器文件放进自己的模块，就能像内置控件一样使用；内置特效走的是同一条路。

## 1. 决定

| 决定 | 理由 |
|---|---|
| 内置特效与业务特效用同一种**特效包**，只是作者不同 | 引擎自己天天用这套机制，它就不会变成二等功能 |
| 特效只写「这个像素是什么颜色」，其余都归引擎 | 裁剪、圆角、透明度、旋转、坐标由引擎保证；引擎升级不弄坏特效 |
| 构建时编译，随 App 打包 | 延续 `SPEC.md` 的原则：没有运行时编译造成的卡顿，错误在构建时就暴露 |
| 不做积木式编辑器 | AI 可以直接写着色器 |
| 不开放底层渲染接口（RHI） | 一旦开放就很难再改 |
| 暂不做线上下发 | 包是自足的文件，以后可以加，格式不用变 |

## 2. 业务方看到的

一个特效是一个目录：

```
effects/holo_card/
  effect.wgsl     着色器
  effect.json     参数、输入与降级方式
  preview.png     预览图（可选，构建不读它）
  LICENSE NOTICE  移植来的才有
```

加一个特效：放好这个目录，跑 `node valdi_glass/tools/gen_effects.mjs` 和 `node valdi_glass/tools/gen_webgl_shaders.mjs`（都需要 `naga`），再从 `glass_kit/src/index.ts` 导出生成的组件。目前包放在 `valdi_glass/effects/`；放在业务模块里是阶段 4。

`effect.json`（`inputs` 目前是 `[]`、`["image"]` 或 `["image", "image2"]`，触摸与倾斜是阶段 3）：

```json
{
  "name": "holo_card",
  "summary": "A foil that shines as it is tilted",
  "inputs": ["image", "touch", "tilt"],
  "params": {
    "intensity": { "type": "float", "default": 0.6, "min": 0, "max": 1, "label": "强度" },
    "tint":      { "type": "color", "default": "#7C5CFF", "label": "主色" }
  },
  "animated": false,
  "reducedMotion": { "time": 0 }
}
```

`effect.wgsl` 只有一个入口，`Params` 由 `effect.json` 生成，不手写：

```wgsl
fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let base = image(in.uv);
    let band = 0.5 + 0.5 * sin((in.uv.x + in.tilt.x) * 12.0);
    return vec4<f32>(mix(base.rgb, p.tint.rgb, band * p.intensity), base.a);
}
```

`EffectInput` 是对外的契约，只增不改：

| 字段 | 含义 |
|---|---|
| `uv` | 0 到 1，左上角为原点 |
| `size` | 特效的大小，单位是点 |
| `time` | 秒；不播放时不动 |
| `pixel` | 一个设备像素有多大（以 `uv` 计），用于抗锯齿 |
| `way` | 光怎么经过这一点进到眼睛：屏幕上方那盏灯的方向加上眼睛的方向，按特效自己的坐标算，所以随 `tiltX` / `tiltY` 改变。`xy` 沿着特效的面，`z` 垂直于它；`xy` 为 0 的地方，镜子会反光 |
| `touch`（阶段 3） | `xy` 是图层内的 0 到 1，`z` 是按下的程度 |
| `tilt`（阶段 3） | 设备倾斜，-1 到 1；没有传感器时为 0 |

另有 `image(uv)`、`image2(uv)` 两个采样函数，只有在 `inputs` 里声明了才存在。图片铺满特效的框、多出的裁掉，所以 `uv` 与 `in.uv` 同一个坐标；超出 0 到 1 取边上的颜色；没给图片或还没加载完时是全透明。

颜色进出都是**线性、未预乘**，引擎负责预乘（`STYLE_CONSTITUTION.md` 第 2 条）。移植来的着色器大多按 sRGB 混色，用提供的 `to_srgb` / `to_linear` 换算。

TSX 里使用的是生成出来的、带类型的组件，参数名写错会编译失败：

```tsx
<HoloCard width={320} height={200} image={res.member_card} intensity={0.8} />
```

不提供按字符串名字查找的 `<GlassEffect name="...">`：`<custom-view>` 对写错的属性名是静默失败的，生成组件正好避开它。

## 3. 引擎里怎么走

```mermaid
flowchart LR
    Pkg["特效包<br/>effect.wgsl + effect.json"] --> Gen["gen_effects.mjs（构建时）"]
    Gen --> TSX["带类型的 TSX 组件"]
    Gen --> Bin["着色器产物<br/>WGSL / GLSL / SPIR-V / MSL"]
    TSX --> Layer["EffectLayer"] --> Scene["GlassScene::effects"] --> Plan["FramePlanner"] --> Draw["RHI / Web 合成器"]
    Bin --> Draw
```

| 环节 | 改动 |
|---|---|
| 场景 | `BatchKind::Effect` 和 `EffectInstance`（写进 `abi/scene_abi.json`）：位置、圆角、旋转、透明度、`clip_id`、时间、特效编号，以及 8 个 `vec4` 的参数。编号不同的不合批 |
| 图层 | `EffectLayer`，注册为 `ValdiEffectView`。参数绑定到固定的 32 个浮点槽位（`effectParam0…31`，颜色是四个一组的 `effectColor0…7`），由生成的组件把名字对应到槽位；每个槽位可动画，所以 `GlassMotion` 的弹簧直接可用 |
| 帧规划 | `Effect` 批次是普通的绘制，不读背景。它的绘制范围就是它的矩形，局部重绘照旧生效 |
| 图片 | 最多两张。每张是 `EffectLayer` 的一个子图层 `EffectImageLayer`，它像普通 `<image>` 那样加载，自己不画：运行时的一个元素只能带一个资源，这样不必另写一套加载。场景构建时向图集要它的位置（`TextAtlas::place_image`，与普通图片共用图集和独立纹理），位置写进实例，纹理编号写进批次；纹理不同的不合批。对应现有的 `Texture0`、`Texture1` 绑定 |
| RHI（阶段 3） | 固定的 `RhiShaderId` 留给引擎自己；另加 `create_effect_pipeline(...)`，返回现有的 `RhiPipelineHandle`。所有特效共用同一套绑定，不需要新的管线布局 |
| Web | `web/effects.generated.mjs` 是特效表；`shader_stages.mjs` 把每个特效放进 `PROGRAMS`，两个设备文件不用为它改 |

**编号是名字的哈希**（32 位 FNV-1a，由生成器算出并检查冲突）。组件直接写编号，渲染器在自己的表里查，所以引擎不需要登记处，业务模块也不用领号。表里没有的编号不画，并报告一次。

**和玻璃的关系。** 压在特效上的玻璃会折射它，不论玻璃是特效的子元素还是盖在它上面的兄弟，也不论特效自己是否在一张玻璃卡片里。规划器为此在画那块玻璃之前截取一次已画好的内容（和玻璃压玻璃同一条规则），所以这样的画面有代价：每块这样的玻璃多一次截取和模糊，内容层也不能只重画变化的部分。例外是 `overlay` 层：那里的玻璃共用一次对下层的截取，看不见同在 `overlay` 层的特效。

**时间和耗电。** 时间由 `LayerRoot` 的运动遍历推进，和液态玻璃的形变速度是同一趟，不经过 TSX。`animated: false`、`speed` 为 0、移出屏幕或被父级裁掉时不推进，也不要新帧；隔了一阵才有下一帧（例如 App 从后台回来），最多只前进 0.1 秒，画面接着原来的地方走。被别的不透明图层盖住时仍会推进。

**减弱动态效果。** 时间停在 `reducedMotion.time`。

**管线创建。** 与引擎自己的管线一起在启动时建好。特效多起来以后要改成按需创建，否则会拖慢启动。

**页面边缘的颜色。** `GlassScene::edge_colors` 不会运行着色器，所以全屏特效当背景时，浏览器地址栏旁边的颜色取自它下面的图层；给它垫一个相近的底色。

## 4. 构建与检查

`tools/gen_effects.mjs` 把 `effect.wgsl` 套进引擎的外壳，再交给现有的翻译步骤，不另写一份：

- WebGPU 用 WGSL 原文；WebGL 2 的 GLSL 由 `gen_webgl_shaders.mjs` 译出。
- 生成时已经用 `naga` 试译 SPIR-V 和 MSL，但不留下产物；产物归阶段 3 的 `compile_shaders.mjs`。
- iOS 从 MSL 再编成 `.metallib`，这一步需要 macOS。

构建失败的条件：

1. 任何一个平台翻译不过。
2. 使用了没有声明的输入，或自己声明了 `@group` 绑定。
3. 参数超过 32 个浮点（颜色占 4 个）。
4. 循环次数不是常数，或超过 256。写错的循环会让 GPU 失去响应，连累整个界面。
5. 参数与每个特效都有的属性重名（类型检查报错），或与输入重名。

`gen_effects.mjs --check` 不需要 `naga`，只核对生成的文件是不是由现在的特效包生成的，CI 和发布脚本都会查。

性能不能靠静态检查保证，只能在真机上量。调试页显示的是打开它的那台电脑画一次的耗时，用来比较改动前后，不代表手机。

### 调试页

```bash
node valdi_glass/tools/effect_lab.mjs     # 然后用新版 Chrome 或 Edge 打开 http://localhost:8790
```

选一个特效包，页面按 `effect.json` 列出滑杆和取色器，图片可以换成本地的；下面给出带着当前参数的 TSX，可以直接复制。它读的是特效包本身，不是生成出来的文件：保存 `effect.wgsl` 或 `effect.json` 后画面自动刷新，参数留在原处，写错了显示 `effect.wgsl` 里的行号。不需要 `naga`，也不需要编译引擎；但交付前仍要跑上面的生成器，它才会检查其余平台。

画它的是引擎自己的 WebGPU 设备和着色器外壳，所以画面与 App 里一致。包的读取和检查在 `tools/effect_packages.mjs`，与生成器是同一份。

## 5. 分阶段

| 阶段 | 内容 | 做完的标志 |
|---|---|---|
| **1**（已完成） | 特效包格式、生成器、场景、规划器、`EffectLayer`，Web 两个后端；特效「流体渐变」 | 展馆里能看到，WebGPU 与 WebGL 2 画面一致，静止时不出帧 |
| **2**（已完成） | 图片输入；特效「溶解转场」；带滑杆的调试页，滑杆由 `effect.json` 生成 | 改着色器后刷新即可看到 |
| **3** | 触摸与倾斜；特效「全息卡片」；Vulkan、Metal | 三个特效在真机上可用，有实测耗时 |
| **4** | `glass_effect()` Bazel 规则，业务模块可以带自己的特效包 | 引擎目录之外的一个模块用上自己的特效 |

倾斜要单独接：现在 iOS 把陀螺仪换算成指针位置来移动高光（`NeoValdiMetalView.mm`），没有独立的倾斜数据；Android 与 Web 还没有接入。

## 6. 这一版不做

- **对任意界面内容做特效**，例如把一整张卡片溶解掉。输入只能是图片。渲染器已经能把一组图层画成一张图（`GlassScene::begin_group`），以后可以从那里接。
- 读取背后的画面、多步骤特效、粒子、3D 模型。

## 7. 内置特效的来源

| 特效 | 来源 | 许可证 |
|---|---|---|
| 流体渐变 | 移植 Paper Shaders | Apache 2.0，保留 LICENSE 与 NOTICE |
| 炫光箔 | 自己写：光栅方程和薄膜干涉 | |
| 泡泡贴纸、充气卡包 | 自己写：按浮雕和薄膜的朝向打光；图也是自己画的 | |
| 溶解转场 | 移植 GL Transitions | `PerlinDissolve`，作者 Rich Harris，MIT；噪声函数是自己写的，没有用原文件里的那份 |
| 全息卡片 | 自己写 | pokemon-cards-css 是 GPL-3.0，不看、不抄它的代码 |

移植的文件在开头写明出处，并记入仓库根目录的 `THIRD_PARTY_NOTICES.md`。

## 8. 已确认

1. 第一版的输入只支持图片，不支持任意界面内容。
2. 先 Web、后真机。真机性能到阶段 3 才知道。
