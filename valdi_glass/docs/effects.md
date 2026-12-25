# 特效包（设计方案，未实现）

> 状态：待确认。本文说的 `GlassEffect`、`effects/`、`gen_effects.mjs`、`EffectInstance` 都还不存在。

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
  preview.png     预览图
```

`effect.json`：

```json
{
  "name": "holo_card",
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
| `touch` | `xy` 是图层内的 0 到 1，`z` 是按下的程度 |
| `tilt` | 设备倾斜，-1 到 1；没有传感器时为 0 |
| `pixel` | 一个设备像素有多大（以 `uv` 计），用于抗锯齿 |

另有 `image(uv)`、`image2(uv)` 两个采样函数，只有在 `inputs` 里声明了才存在。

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
| 场景 | `BatchKind::Effect` 和 `EffectInstance`（写进 `abi/scene_abi.json`）：位置、圆角、旋转、透明度、`clip_id`、时间、触摸、倾斜，以及 8 个 `vec4` 的参数。`DrawBatch` 多一个特效编号，编号不同不合批 |
| 图层 | `EffectLayer`，注册为 `ValdiEffectView`。参数绑定到固定的 32 个浮点槽位，由生成的组件把名字对应到槽位；每个槽位可动画，所以 `GlassMotion` 的弹簧直接可用 |
| 帧规划 | `Effect` 批次是普通的绘制，不读背景。它的绘制范围就是它的矩形，局部重绘照旧生效 |
| 图片 | 用现有的 `ImageTextures`，最多两张，对应现有的 `Texture0`、`Texture1` 绑定 |
| RHI | 固定的 `RhiShaderId` 留给引擎自己；另加 `create_effect_pipeline(...)`，返回现有的 `RhiPipelineHandle`。所有特效共用同一套绑定，不需要新的管线布局 |
| Web | `PROGRAMS` 旁边加一张特效表，由 `rhi_webgpu.mjs`、`rhi_webgl2.mjs` 按编号取用 |

**特效表归 `EngineSession` 所有。** 宿主启动时交给它一次，之后不变；编号只在进程内有效，不落盘。

**和玻璃的关系。** 特效画在场景里，所以放在它上面的玻璃自然会折射它，不需要额外工作。

**时间和耗电。** 时间由图层自己推进，不经过 TSX。`animated: false`、暂停、移出屏幕、App 进入后台时停止推进；场景哈希不变，宿主就不再出帧。

**减弱动态效果。** 时间停在 `reducedMotion.time`，倾斜归零。

**管线创建。** 第一次使用前预热；没准备好的那几帧不画特效，也不阻塞界面。

## 4. 构建与检查

`tools/gen_effects.mjs` 把 `effect.wgsl` 套进引擎的外壳，再交给现有的翻译步骤，不另写一份：

- WebGPU 用 WGSL 原文；WebGL 2、SPIR-V、MSL 都经 `naga`，与 `gen_webgl_shaders.mjs`、`compile_shaders.mjs` 共用代码。
- iOS 从 MSL 再编成 `.metallib`，这一步需要 macOS。

构建失败的条件：

1. 任何一个平台翻译不过。
2. 使用了没有声明的输入，或自己声明了 `@group` 绑定。
3. 参数超过 32 个浮点（颜色占 4 个）。
4. 循环次数不是常数。写错的循环会让 GPU 失去响应，连累整个界面。

性能不能靠静态检查保证，只能在真机上量，所以由调试页显示 GPU 耗时。

## 5. 分阶段

| 阶段 | 内容 | 做完的标志 |
|---|---|---|
| **1** | 特效包格式、生成器、场景、规划器、`EffectLayer`，Web 两个后端；特效「流体渐变」 | 展馆里能看到，WebGPU 与 WebGL 2 画面一致，静止时不出帧 |
| **2** | 图片输入；特效「溶解转场」；带滑杆的调试页，滑杆由 `effect.json` 生成 | 改着色器后刷新即可看到 |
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
| 溶解转场 | 移植 GL Transitions | MIT（其中两个是 BSD），移植前核对该文件的声明 |
| 全息卡片 | 自己写 | pokemon-cards-css 是 GPL-3.0，不看、不抄它的代码 |

移植的文件在开头写明出处，并记入仓库根目录的 `THIRD_PARTY_NOTICES.md`。

## 8. 待确认

1. **第一版只支持图片作输入，是否够用？** 建议够用。若「整张卡片溶解」是首要场景，它要提前到阶段 2。
2. **先 Web、后真机，是否可以？** 建议可以：Web 改完刷新即见，适合调特效；代价是真机性能到阶段 3 才知道。
