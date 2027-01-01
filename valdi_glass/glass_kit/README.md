# glass_kit：液态玻璃组件库

`glass_kit` 是一个 Valdi 模块（`//valdi_glass/glass_kit`），提供液态玻璃表面和建在它们之上的控件、主题、尺寸、状态仓库和手势。展馆应用 `valdi_tsx_app` 是它的第一个使用者。

**规则：应用是使用者。** 应用只从 `glass_kit/src/...` 导入，不改库里的行为来迁就某个页面；库不导入任何应用代码。库里没有的东西先在应用里写，证明通用后再搬进库（`GlassDeferred`、`GlassPager` 都是这样来的）。

所有公开符号都从 `glass_kit/src/index.ts` 再导出，也可以直接从各自的文件导入：

```tsx
import { GlassButton } from 'glass_kit/src/GlassButton';
```

## 目录

1. [写法约定](#1-写法约定)
2. [分层](#2-分层)
3. [属性与材质](#3-属性与材质)
4. [表面原语](#4-表面原语)
5. [按压](#5-按压)
6. [控件](#6-控件)
7. [容器与浮层](#7-容器与浮层)
8. [主题](#8-主题)
9. [尺寸（metrics）](#9-尺寸metrics)
10. [动效与几何](#10-动效与几何)
11. [状态仓库（stores）](#11-状态仓库stores)
12. [手势](#12-手势)
13. [分页、在场与延迟构建](#13-分页在场与延迟构建)
14. [展馆是怎么用它的](#14-展馆是怎么用它的)
15. [检查](#15-检查)
16. [指针、键盘焦点与无障碍](#16-指针键盘焦点与无障碍)

## 1. 写法约定

Valdi 不是 React：组件是类，`onRender()` 返回 `void`，JSX 是语句而不是返回值，属性从 `this.viewModel` 读，状态用 `StatefulComponent` 的 `setState`。下面每个条目的片段都是某个组件 `onRender()` 里的语句，完整形态是：

```tsx
import { Component } from 'valdi_core/src/Component';
import { GlassButton } from 'glass_kit/src/GlassButton';

interface SaveBarViewModel {
  onSave: () => void;
}

export class SaveBar extends Component<SaveBarViewModel> {
  onRender(): void {
    <view padding={12}>
      <GlassButton label="保存" role="accent" onTap={this.viewModel.onSave} />
    </view>;
  }
}
```

对整个库都成立的几条：

- **组件会保留不再给它的属性。** 一个元素上一次渲染带了某个属性、这一次不带，它仍是旧值。会来回切换的属性两头都要写明。`GlassMaterials.selection` 和 `thumb` 因此显式写了 `glassMode: 'frosted'`：选中胶囊按住时变成 `lens`，松开要变回去。
- **`glassMode` 要说出来。** 不写 `glassMode` 的表面在模糊低于 0.45 时是透镜（这是该属性出现之前的行为）。模糊小或会变化的表面必须写 `'frosted'` 或 `'lens'`。
- **玻璃不采样玻璃。** 玻璃里再放一块磨砂玻璃，它显示的是壁纸而不是父玻璃，看上去像补丁；场景构建器把它降为只有色调的平台（platter）。玻璃里的凹陷区域用 `GlassPlatter`，不要嵌套 `LiquidGlass`。透镜（`glassMode="lens"`）是例外，它在另一块玻璃里仍然显示背景。
- **同一父元素下，两个不同的组件类不能用同一个 key。** Valdi 渲染时抛出 `Duplicate Component ... for resolved key`（`valdi_core/src/Renderer.ts`）。同一位置条件渲染两种组件时，给它们不同的 key。
- **触摸目标不小于 44 点。** 画得更小的控件用 `touchExtension` / `touchArea` 把触摸区域补到 `GLASS_METRICS.height.touch`。
- **跟手的改动不放进动画，其余放进动画。** 在 `this.animate(GlassMotion.xxx, () => { ... })` 里做的改动走弹簧；在外面做的立即生效，跟手指时正是要这样。
- **状态与等待只有一套做法。** 状态归谁、怎么观察、定时器和订阅怎么随组件结束，见第 11 节开头的规则；不要在 `onDestroy` 里手工清理，也不要到处写 `isDestroyed()`。
- **主题从周围取。** 每个控件的主题是：自己的 `theme` 属性，否则最近的 `GlassThemeProvider`，否则 `darkGlassTheme()`。

## 2. 分层

从下到上，上层只依赖下层：

| 层 | 文件 | 内容 |
|---|---|---|
| 属性 | `GlassAttributes.ts`、`GlassAbi.generated.ts` | 引擎光学图层接受的属性名与取值，是 TypeScript 一侧唯一写出这些名字的地方 |
| 材质 | `GlassMaterials.ts` | 按角色命名的光学预设 |
| 表面原语 | `GlassSurface.tsx` | 五个 `<custom-view>` 包装 |
| 按压 | `GlassPress.ts`、`GlassPressable.tsx`、`GlassHoverScope.ts` | 按下态的基类与可点的 `<view>`；把指针在哪个控件上告诉外层 |
| 控件 | `GlassButton`、`GlassIconButton`、`GlassPillButton`、`GlassToggle`、`GlassSlider`、`GlassRangeSlider`、`GlassLoupeSlider`、`GlassCapsuleSlider`、`GlassSegmentedControl`、`GlassStepper`、`GlassWheelPicker`、`GlassChip`、`GlassSelect`、`GlassSearchField`、`GlassColorPicker`、`GlassColorWell`、`GlassTimePicker`、`GlassDateField`、`GlassCalendar`、`GlassTabBar`、`GlassCoverFlow`、`GlassFluidShellWall`、`GlassTextField`、`GlassTextArea`、`GlassMenuRow`、`GlassListRow`、`GlassListSection`、`GlassSwipeRow`、`GlassTable`、`GlassLineChart`、`GlassBarChart`、`GlassDonutChart`、`GlassSparkline`（共用的底座 `GlassPlot`、`GlassChartLine`，计算在 `GlassChart.ts`、`GlassChartLegend.ts`）、`GlassSidebar`（位置在 `GlassSidebarLayout.ts`）、`GlassGauge`、`GlassSpinner`、`GlassIcon`、`GlassPlatter` | 建在表面上的控件 |
| 容器与浮层 | `GlassOverlay.tsx`、`GlassAlert.tsx`、`GlassActionSheet.tsx`、`GlassSheet.tsx`、`GlassBanner.tsx`、`GlassToast.tsx`、`GlassAction.ts`、`GlassAnchor.ts`、`GlassSelectHost.tsx`、`GlassSelectStore.ts`、`GlassPanelHost.tsx`、`GlassPanelStore.ts`、`GlassPanelOpener.ts`、`GlassTooltip.tsx`、`GlassTooltipTrigger.ts`、`GlassTooltipStore.ts`、`GlassTooltipHost.tsx`、`GlassRefreshScroll.tsx`、`GlassMenuHost.tsx`、`GlassMenuStore.ts`、`GlassMenuMorph.ts`、`GlassPopover.tsx`、`GlassMatchedPortal.tsx`、`GlassMatchedGeometry.ts`、`GlassCommandPalette.tsx`、`GlassCommands.ts`、`GlassDisclosure.tsx`、`GlassDisclosurePhase.ts`、`GlassPager.tsx`、`GlassDeferred.tsx`、`GlassPages.ts` | 浮层、挂在元素上的表面的位置、常驻分页、延迟构建 |
| 主题 | `GlassColor.ts`、`GlassTheme.ts`、`GlassSeriesColors.ts`、`GlassThemeGenerator.ts`、`GlassThemeAudit.ts`、`GlassThemeProvider.ts` | 颜色运算、主题求解、生成、审计、提供 |
| 尺寸 | `GlassMetrics.ts` | 间距、圆角、高度、字号 |
| 动效与几何 | `GlassMotion.ts`、`GlassGeometry.ts` | 弹簧、橡皮筋、轨道 |
| 状态与生命周期 | `GlassStore.ts`、`GlassKeyboard.ts`、`GlassLifetime.ts` | 控件之外的值与它的读者；随组件结束的定时器、排队与 Promise |
| 日期 | `GlassDate.ts` | 没有时间和时区的日期与它的运算 |
| 手势 | `GlassDrag.ts` | 一根手指拖一个元素 |
| 交互与构建 | `GlassInteraction.ts` | 人是否正在触摸或滚动，以及等他停下才做的构建 |

## 3. 属性与材质

### 属性类型（`GlassAttributes.ts`）

`<custom-view>` 接受任意属性，拼错的名字在运行时无声失效；这些类型是防线，`tools/check_glass_attributes.mjs` 再核对它们与 C++ 绑定（`SkipGlassLayers.cpp`）一致。

| 类型 | 含义 |
|---|---|
| `SurfaceViewAttributes` | 表面转发给底层图层的普通视图属性：`View` 去掉 `ref` 与 `key` |
| `OpticalAttributes` | 每个光学图层都接受的：`squircleN`（超椭圆指数）、`backgroundColorEnd` 与 `gradAngle`（两色渐变）、`hasShadow` / `shadowBlur` / `shadowOffsetY` / `shadowColor`、`compositorLayer`、`clipToBounds`、`hoverMoves`（指针在元素上每动一下也调 `onHoverChange`，`hovered` 为真；给那些各部分不是单独元素的东西用，如环形图的环）、`tiltX` / `tiltY`（带透视的倾斜，里面的内容一起转）、`contentBlur`（元素连同内容一起失焦，单位点；里面的玻璃不受影响，可动画） |
| `CompositorLayer` | `'background' \| 'content' \| 'overlay'`：元素进合成器三层中的哪一层 |
| `LiquidGlassOptics` | 玻璃的光学参数：`glassBlurRadius`（共享模糊金字塔的级别，0 为清晰）、`glassMode`、`glassTint`、`glassRoughness`（表面粗糙度，0 光滑，1 为颗粒磨砂：背后只剩颜色，适合垫在要读的字下面）、`glassBodyInset`（染色、模糊和磨砂从边缘起经过多少点才到齐，边上留一圈清玻璃）、`bevelWidth`、`innerBevelWidth`、`refractStrength`、`rimIntensity`、`edrSpecularGain`（高光高出 SDR 白的增益）、`saturation`、`vibrancyLift`、`innerShadowStrength`、`outerStrokeAlpha`、`mergeGroup`（同一非零组号的表面靠近时融成一滴）、`glassMaterial`、`materialFlags`（原始位域，只在 `glassMaterial` 叫不出名字时用）、`velX` / `velY`（速度，点每秒，用来沿运动方向拉伸）、`glassRigid`（移动时不拉伸；玻璃盖着或框着图片这类硬东西时要设，否则拉伸时底下的东西会露出来） |
| `GlassMode` | `'frosted' \| 'lens'`：磨砂，或把背景清晰放大的透镜 |
| `GlassMaterial` | `'liquid' \| 'crystal' \| 'opal' \| 'acrylic' \| 'vinyl' \| 'ice'`：引擎的材质档，由场景 ABI 生成。冰用 `IceSheet`，它把 `glassRoughness` 当作冻了多少 |
| `OpticalViewModel` | `SurfaceViewAttributes` + `OpticalAttributes` |
| `LiquidGlassViewModel` | `OpticalViewModel` + `LiquidGlassOptics` |
| `JfaGlassViewModel` | `LiquidGlassViewModel` + `jfaShapeKind`（内置轮廓，取值 `GlassJfaShapeKind`） |
| `GLASS_JFA_SHAPES`、`GlassJfaShapeKind` | 引擎自己画的轮廓和它们在场景 ABI 里的序号：`GLASS_JFA_SHAPES.star`（1，四角星）、`GLASS_JFA_SHAPES.heart`（2，心）。ABI 的 0 是字形图集里的遮罩，由引擎给自己的文字用，属性给不了它，所以这里没有名字。规格 `GlassVocabulary.spec.ts` 对着 `abi/scene_abi.json` 核对这两个数 |
| `VariableBlurViewModel` | `OpticalViewModel` + `varBlurMaxLod`（渐变远端达到的模糊级别） |
| `MeshGradientViewModel` | `OpticalViewModel` + `meshColors`（九个 `0xRRGGBB` 数，自左上逐行）、`meshTime`（动画相位，秒） |
| `IceViewModel` | `OpticalViewModel` + `frozen`（冻了多少，0 看不见，1 全冻，默认 1） |
| `FoilViewModel` | `SurfaceViewAttributes` + `foilPattern`、`foilStrength`（0 到 1）、`foilGrain`（云、碎片、亮片、棱锥、发丝的大小，屏幕上的点，不随 `scaleX` 放大）、`foilSeed`（同一种箔要长得不一样时给不同的数）、`foilTint`（光乘上的颜色） |
| `FoilPattern` | `'rainbow' \| 'cloud' \| 'shatter' \| 'glitter' \| 'rings' \| 'prism' \| 'film' \| 'brushed'`：箔上压了什么纹，名字见 `GlassFoilPattern.ts` |
| `OpticalImageViewModel` | `<image>` 的属性 + `OpticalAttributes`（`imageFilter` 等滤镜） |
| `AuroraViewModel` | `OpticalViewModel` + `auroraTime`（秒，不变就静止）、`auroraEnergy`（0 到 1，越强光越低，底边泛紫）、`auroraTouchX` / `auroraTouchY` / `auroraPull`（把光幕牵向一点） |
| `GlassEffectViewModel`、`GlassAnimatedEffectViewModel` | 每个特效都收的：`SurfaceViewAttributes`；会自己动的另有 `speed`（默认 1，0 为静止）和 `time`（从第几秒开始） |
| `FluidGradientViewModel`、`FluidGradientParams` | `GlassAnimatedEffectViewModel` + 特效自己的参数：`color1` 到 `color5`、`distortion`、`swirl`（0 到 1） |
| `PuffyStickerViewModel`、`PuffyStickerParams` | `GlassEffectViewModel` + `image`（剪好的图，四周留空）、`image2`（浮雕：红绿是朝向，蓝是高度）和 `gloss`、`lift`、`fold`、`foldAngle`（弧度）、`hollow`、`gleam`，除角度外都是 0 到 1 |
| `PouchViewModel`、`PouchParams` | `GlassEffectViewModel` + `image`（任意一张图，铺满整个包）、`puff`（0 是平面原图，1 是卡包，可放进动画）、`foil`（烫印，0 到 1）、`crimp`（封口宽度）、`torn`（0 到 1）、`seed`（褶皱）、`color`（图片透明处的颜色） |
| `MaterialViewModel`、`MaterialParams` | `GlassEffectViewModel` + `kind`（`cotton`、`ceramic`、`metal`、`rubber`、`leather`、`velvet`、`foil`）、`color`、`image`（印在上面的字或图案，按透明度）、`marked`（印多深，负的是压进去）、`radius`、`edge`（边有多圆）、`lift`（高出多少，负的是凹槽）、`room`（四周留给影子的地方）、`lightX` / `lightY`（灯在哪，-1 到 1）、`pressed`、`toX` / `toY`、`fromX` / `fromY`（手指按在哪、从哪划来，从中心算）、`stitched`（缝线） |
| `InkViewModel`、`InkParams` | `GlassEffectViewModel` + `stroke`（`tick`、`line`、`ring`）、`written`（写到哪，0 到 1）、`wet`（多湿，0 到 1）、`nib`（笔尖宽度）、`color`、`lightX` / `lightY` |
| `MintedViewModel`、`MintedParams` | `GlassAnimatedEffectViewModel` + `image`（嵌进正面的釉，透明处露出金属）、`image2`（浮雕：红是正面的高度，绿是背面的）、`shape`（`round`、`petal`、`shield`、`hexagon`、`card`）、`thickness`、`gloss`（釉面光泽）、`brushed`（拉丝）和下面三个共有的 |
| `CrystalViewModel`、`CrystalParams` | `GlassAnimatedEffectViewModel` + `image`（封在里面的图）、`image2`（内雕在同一层的字，按透明度）、`thickness`、`bevel`（倒角）和三个共有的 |
| `GemViewModel`、`GemParams` | `GlassAnimatedEffectViewModel` + `fire`（火彩，0 到 1）和三个共有的。共有的是：`turnX`、`turnY`（转多少度，可以一直转下去）、`rank`（0 到 3 四种材质，可放进动画，新材质会扫过去）、`sway`（自己晃多少度） |
| `DissolveViewModel`、`DissolveParams` | `GlassEffectViewModel` + `image`、`image2`（`GlassEffectImage`）和特效自己的参数：`progress`（0 到 1，可放进动画）、`patches`（碎块多少）、`softness`、`glow`、`glowColor` |
| `HoloCardViewModel`、`HoloCardParams` | `GlassEffectViewModel` + `image`、`finish`（`aurora`、`shatter`、`galaxy`、`gold`、`prism`）、`shine`（反光强弱）、`sweep`（0 到 1，一道扫光走过） |
| `CardPackViewModel`、`CardPackParams` | `GlassEffectViewModel` + `image`、`opening`（`tear`、`slash`、`burst`、`burn`、`peel`）、`progress`（0 到 1，可放进动画）、`color`、`color2`、`room`（框是卡包的几倍大，多出的给飞散的碎片）、`originX`、`originY`、`angle` |
| `LightBurstViewModel`、`LightBurstParams` | `GlassAnimatedEffectViewModel` + `color`、`color2`、`rays`、`sparks`、`burst`（0 到 1，一圈光爆开的进度） |
| `GlassEffectImage` | 特效读的图片，`<image>` 能显示的都行：URL 或资源 |
| `LightBeamViewModel` | `OpticalViewModel` + 光的参数：`lightAngle`（度，0 向右、90 向下）、`lightPower`、`lightColor`、`lightRays`、`lightAperture`、`lightSpread`、`lightWaist`、`lightBands`（几种波长，1 是激光）、`lightIndex`、`lightDispersion`、`lightAbsorption`、`lightReach` / `lightLength`（光程和脉冲长度）、`lightRayleigh`、`lightCover`（浅色背景上要遮住多少才看得见）、`lightTemperature` / `lightAge`（发热体的色温和已冷却秒数）、`lightThroughGlass` |

### `GlassMaterials`、`GlassMaterialName`

按角色命名的光学预设，展开到表面上；写在展开之后的属性覆盖预设：

```tsx
<LiquidGlass {...GlassMaterials.card} glassTint={theme.surfaceTint} borderRadius={GLASS_METRICS.radius.card} />;
```

| 名字 | 角色 |
|---|---|
| `card` | 内容卡片，色调用 `theme.surfaceTint` |
| `panel` | 放多个控件的卡片：浅倒角，边缘附近不变形 |
| `stage` | 只展示一个控件或读数的卡片：深倒角、柔边 |
| `pane` | 桌面尺寸布局里的大卡片 |
| `row` | 列表行，或在列表里充当一行的卡片 |
| `tile` | 一排里可点的磁贴 |
| `chip` | 壁纸上的小胶囊：筛选项、行操作、状态条 |
| `droplet` | 通过共同的 `mergeGroup` 与邻居融合的胶囊 |
| `sheet` | 内容之上的面板、菜单、提示框：更磨砂，文字可读 |
| `modal` | 占据屏幕的对话框、选择器、推入页 |
| `menu` | 菜单，或贴在面板上的按钮 |
| `chrome` | 浮动的界面框架：标签栏、工具栏按钮，色调用 `theme.chromeTint` |
| `control` | 表面上的按钮或其他控件，色调用 `theme.controlFill` 或某个角色色 |
| `selection` | 标签栏或分段控件里标出选中项的胶囊，色调用 `theme.selectionTint` |
| `thumb` | 静止的滑块拇指，色调用 `theme.thumbFill`，阴影用 `theme.knobShadow` |
| `lens` | 清澈的放大水滴，被按住的拇指变成它；色调用 `theme.lensTint` |

要点：预设不带色调，色调都取自主题（库里没有写死的颜色）；预设没写的光学量保持引擎默认值；玻璃里的凹陷是 `GlassPlatter`，不是材质。

## 4. 表面原语

五个组件都是 `<custom-view>` 的薄包装，把 viewModel 里除 `children` 外的属性原样传下去，子元素画在槽里。图层类名在所有平台相同，因为引擎自己绘制每个平台。

### `OpticalView`

普通容器，可带渐变、阴影和合成层路由。viewModel：`OpticalViewModel`。

```tsx
<OpticalView width={120} height={32} borderRadius={16} backgroundColor={theme.accent} boxShadow="0 1 4 rgba(0,0,0,0.24)" />;
```

### `LiquidGlass`

折射的液态玻璃表面，子元素画在它的背景与高光之间。viewModel：`LiquidGlassViewModel`。给了 `onTap` 就显示按压反馈：折射加 9，高光增益抬到不低于 2.4。

```tsx
<LiquidGlass
  {...GlassMaterials.card}
  glassTint={theme.surfaceTint}
  borderRadius={GLASS_METRICS.radius.card}
  padding={GLASS_METRICS.spacing.cardPadding}
>
  <label {...GLASS_METRICS.type.title} value="标题" color={theme.primaryText} />
</LiquidGlass>;
```

要点：模糊小或会变的表面写明 `glassMode`；不要在玻璃里嵌套磨砂玻璃（见第 1 节）；没有 `onTap` 时不挂任何触摸处理。

可点的玻璃另收两个不属于图层的字段（`JfaGlass` 相同）：

- `hoveredGlassTint`（`GlassHoverLook`）：鼠标在上面时换成的色调，取主题的悬停色调（`controlTintHover`、`accentTintHover` 等各角色的，或 `glassRoleColors(...).tintHover`）。不给，玻璃只用光学量回应指针，那在壁纸上看得见，压在另一块玻璃上看不见（那里它被画成色调）；所以可能放进卡片的着色控件都该给。
- `elementRef`（`GlassElementRef`）：跟住它背后的那个元素，等于直接写在元素上的 `ref`（组件自己的 `ref` 得到的是组件）。`GlassFocusKeys` 就是这样交给它的，见第 16 节。

### `JfaGlass`

内置轮廓形状的液态玻璃，而不是圆角矩形。viewModel：`JfaGlassViewModel`（多一个 `jfaShapeKind`，取 `GLASS_JFA_SHAPES` 里的值）。给了 `onTap`，它和 `LiquidGlass` 一样显示按压反馈（折射加强、高光提亮）。

```tsx
<JfaGlass width={56} height={56} jfaShapeKind={GLASS_JFA_SHAPES.star} bevelWidth={14} refractStrength={14} />;
```

### `VariableBlur`

背景模糊沿渐变逐渐加深的带子，如滚动工具栏下方。viewModel：`VariableBlurViewModel`。

```tsx
<VariableBlur width="100%" height={46} varBlurMaxLod={2.2} />;
```

### `GlassEdgeFadeScrim`、`GlassEdgeFadeScrimViewModel`、`GlassEdgeFadeEdge`、`GLASS_EDGE_BLUR`、`GlassScrolledEdges`

滚到栏后面的内容被模糊掉的那条带子，在视口上缘或下缘，放在滚动视图之后、栏之前，和滚动视图在同一个父元素里；它不接触摸，画在合成器的浮层上（在内容层上的模糊只看得到背景层，会把页面的字盖掉而不是模糊；页面里自己也在浮层上的东西，如 `GlassCoverFlow` 和 `GlassFluidShellWall` 的玻璃片，同样不在这份模糊里，滚到栏后面时是被它盖住）。必填 `edge`（`'top'` 或 `'bottom'`）和 `height`（带子多高，点：到栏的末端为止）。可选：`offset`（离那条边多远，如键盘的高度，默认 0）、`outset`（页面比父元素宽时，带子向两侧各多出多少，默认 0）、`tintColor`（页面的底色，`"245, 247, 253"` 这样的 RGB，按规律的不透明度盖上去；或完整的颜色，原样使用；默认是 `wallpaperVeil` 按主题的壁纸算出的）、`dark`（没给 `tintColor` 时用单纯的深色或浅色底，不取壁纸）、`maxLod`（最深处的模糊级别，默认 3）。

页眉后面都是同一条规律，`GLASS_EDGE_BLUR`，在真的系统上、导航栏后面量得：模糊级别 `maxLod` 3，页面自己的底色以 `veil` 0.6 盖在上面，从边缘到高度的 `full` 0.7 都一样深，到末端完全消失。底部的标签栏、工具栏和搜索框后面，系统什么都没有，这也是量过的：滚过去的内容在栏的玻璃周围一直清楚到窗口末尾。所以组件库和展馆在底部的栏后面都不放它；应用自己要用，`edge="bottom"` 就是上缘的镜像。只有内容滚到栏后面至少 `start` 0.5 点时才有，停在开头（下缘是停在末尾）时什么都不画。`valdi_swiftui` 的 `EdgeBlur`（`Sources/SwiftUI/API/ScrollView.swift` 末尾）是同一条规律，Swift 和 TSX 没法共用常量，要改就两边一起改，规格 `GlassEdgeFade.spec.ts` 核对两边的数。

`GlassScrolledEdges` 告诉你有没有内容在栏后面：把 `<scroll>` 说的转给它（`moved(offset)`、`sized({ content, viewport })`），读 `top`、`bottom`；只有它们变了才调用 `onChange`，不是滚动的每一帧。

```tsx
// 类型要写出来：回调里用到它自己，运行时的编译器推不出。
private readonly edges: GlassScrolledEdges = new GlassScrolledEdges(() => this.setState({ underBar: this.edges.top }));

// onRender 里：
<scroll onScroll={event => this.edges.moved(event.y)} onScrollEnd={event => this.edges.moved(event.y)}>…</scroll>;
{this.state.underBar ? <GlassEdgeFadeScrim key="edge" edge="top" height={barEnd} /> : undefined}
```

`resolveEdgeFadeScrim(viewModel)`（→ `ResolvedEdgeFadeScrim`）给出它交给 `VariableBlur` 的渐变方向、模糊级别与罩色；`wallpaperVeil(wallpaper, edge)` 给出壁纸上的罩色：那条边上三个颜色模糊成的一个颜色，三个颜色一样时不透明度就是 0.6，相差越大越淡，淡到壁纸的每个颜色只变到眼睛刚能分辨的程度（OKLab 里 0.02），因为罩色代表页面自己的底，后面没有内容时不该看得出来。它们都在不含 JSX 的 `GlassEdgeFade.ts` 里，可单独测试。

### `OpticalImage`

带 GPU 滤镜的图片。viewModel：`OpticalImageViewModel`，即 `<image>` 的属性加上滤镜：`imageFilter` 选一种主滤镜，`imageVignette`、`imageGrain`、`imageHalation`、`imageBloom`、`imageSharpen`、`imageChroma`、`imageGlitch` 可以叠加。

```tsx
<OpticalImage width="100%" height={170} src={picture} objectFit="cover" imageFilter="duotone" imageGrain={true} />;
```

### `MeshGradient`

动画网格渐变，通常作玻璃后面的壁纸。viewModel：`MeshGradientViewModel`。`GlassTheme.wallpaper` 就是它要的九个数。

```tsx
<MeshGradient compositorLayer="background" position="absolute" left={0} top={0} width="100%" height="100%" meshColors={theme.wallpaper} />;
```

### `IceSheet`

盖在背景上的一层冰。viewModel：`IceViewModel`。放在要冻的背景后面渲染，默认就在 `background` 层：冰和背景一起画一次、留存，之后不再重画，上面的玻璃折射的就是冰面。给 `frozen` 做动画，冰会从薄变厚：先清透，再起雾。

光按实测数据走，不是整体模糊：没碰到气泡的光笔直穿过，图仍然锐利；碰到的转一个小角度，在旁边散成光晕；少数折返，成为雾白。折射率和吸收取自 [Warren & Brandt 2008](https://atmos.uw.edu/ice_optical_constants/)，气泡的散射取自 [The Cryosphere Discussions, tc-2018-79](https://doi.org/10.5194/tc-2018-79)，先清后浊取自 [Madrazo 等 2009](https://art-science.org/journal/v8n1/v8n1pp35/artsci-v8n1pp35.pdf)。这么薄的冰几乎无色，冷意来自它映出的天光。

```tsx
<IceSheet position="absolute" left={0} top={0} width="100%" height="100%" />;
```

### `Foil`

特效包 `effects/foil`：炫光箔，盖在它之前渲染的内容上。viewModel：`FoilViewModel`。不收触摸。

颜色不是画上去的：屏幕上方有一盏灯，箔上的细槽按光栅方程 `d (sin i + sin o) = m λ` 把不同波长送到眼睛里，`film` 则按薄膜干涉算。所以它跟着自己或外层元素的 `tiltX` / `tiltY` 变色，不倾斜就静止，也不画新帧。

```tsx
<OpticalView width={240} height={336} borderRadius={18} tiltY={tilt}>
  <image src={picture} width="100%" height="100%" borderRadius={18} />
  <Foil position="absolute" left={0} top={0} width="100%" height="100%" borderRadius={18} foilPattern="cloud" foilGrain={120} foilStrength={0.7} />
</OpticalView>;
```

### `PuffySticker`

特效包 `effects/puffy_sticker`：鼓起来的软胶贴纸。viewModel：`PuffyStickerViewModel`。不收触摸。

高光按 `image2` 里的浮雕算，所以贴纸在屏幕上移动、倾斜时，光会在鼓起的地方滑动。`fold` 从 `foldAngle` 那一边揭起来，露出背面；`gleam` 从 0 动到 1，光扫过一次；`hollow` 为 1 时只剩压出来的凹槽。图和浮雕由 `tools/stickers` 画。

```tsx
<PuffySticker width={120} height={120} image={art} image2={relief} fold={0.3} foldAngle={-0.8} />;
```

### `Material`

特效包 `effects/material`：一块真实的材质，可以是卡片、按钮，`lift` 为负时是凹槽，`edge` 等于半径时是圆钮。viewModel：`MaterialViewModel`。

同一页的材质要给同一个 `lightX`、`lightY`，它们才像在同一盏灯下；影子也朝同一个方向落。影子画在自己的框里，所以框要比看到的东西每边大 `room`。它不自己动，静止时不要新帧。不收触摸：按下时把 `pressed` 和手指的位置给它，软胶会陷，丝绒会留下一道痕迹，金属和陶瓷不变形。

```tsx
<Material kind="leather" color="#7A4526" width={330} height={214} stitched={1} image={word} marked={-1.4} />;
```

### `Ink`

特效包 `effects/ink`：一笔墨。viewModel：`InkViewModel`。`written` 从 0 动到 1 是写出来，`wet` 从 1 动到 0 是干掉。

### `Minted`

特效包 `effects/minted`：把一张图铸成金属，有厚度、有背面。徽章和会员卡是同一个。viewModel：`MintedViewModel`。`rank` 从 0 到 3 是铜、银、金、虹彩。图和浮雕由 `tools/treasures` 画，东西占画面的五分之四，外圈的边由特效自己做。

```tsx
<Minted width={300} height={300} image={art} image2={relief} shape="hexagon" rank={2} turnY={-20} />;
```

### `Crystal`

特效包 `effects/crystal`：把任意一张图封进一块切了边的厚玻璃。viewModel：`CrystalViewModel`。光线逐面折射，所以侧面会看到图的重影。`rank` 是清透、烟晶、琥珀、虹彩。没有图时只有玻璃。

### `Gem`

特效包 `effects/gem`：明亮式切割的宝石。viewModel：`GemViewModel`。`rank` 是白钻、蓝宝、黄钻、彩钻。

这三个是真的立体物件，用自己的 `turnX`、`turnY` 转，不要放进倾斜的 `OpticalView`。它们逐像素追踪光线，比平面特效贵：同一屏让一件动，别的用 `speed={0}` 静止。不收触摸，会跟着手机倾斜。

### `Pouch`

特效包 `effects/pouch`：把任意一张平面图片变成充气卡包。viewModel：`PouchViewModel`。只要给一张图：图片从封口铺到封口，鼓包、褶皱和封口的浅压纹是算出来的，印的东西跟着褶皱走；图里亮的地方像烫了箔，边缘略微凸起。`puff` 从 0 到 1，是平面图充气成卡包；`torn` 从左往右撕掉顶上。换 `seed` 就换一种皱法。不收触摸，要对着光转，就放进带 `tiltX`、`tiltY` 的 `OpticalView`。

```tsx
<Pouch width={200} height={300} image={picture} puff={1} foil={0.6} />;
```

### `Aurora`

极光，画在暗的背景上。viewModel：`AuroraViewModel`。`auroraTime` 不变时不画新帧；要它飘动，就用线性动画推进这个数。

### `FluidGradient`

特效包 `effects/fluid_gradient`：五种颜色互相流动，填满自己的圆角矩形，子元素画在它上面，玻璃会折射它。viewModel：`FluidGradientViewModel`。它自己动，不经过 TSX；看不见时停下，`speed={0}` 时静止、不要新帧；用户要求减弱动态效果时也静止。不收触摸，子元素照常。

```tsx
<FluidGradient width="100%" height={200} borderRadius={24} color1="#6B8CFF" distortion={0.6}>
  <label value="会员中心" />
</FluidGradient>;
```

这个组件由 `tools/gen_effects.mjs` 从特效包生成；怎么加一个新的见 `docs/effects.md`。

### `Dissolve`

特效包 `effects/dissolve`：`image` 随 `progress` 从 0 到 1 烧成碎块散去，露出 `image2`；不给 `image2` 就露出背后的界面。viewModel：`DissolveViewModel`。图片铺满自己的框，多出的裁掉；没加载完时是透明的。它自己不动，把 `progress` 的改动放进 `animate` 就是转场。

```tsx
<Dissolve width="100%" height={200} borderRadius={24} image={before} image2={after} progress={this.state.done ? 1 : 0} />;
```

### `HoloCard`

特效包 `effects/holo_card`：一张印在闪膜上的卡，五种工艺（`finish`）。手指按着或鼠标移到它上面时，反光跟着走；倾斜手机时也会变色，两者都不经过 TSX，停下就不要新帧。viewModel：`HoloCardViewModel`。它只管反光：要让卡片本身跟着倾，放进带 `tiltX`、`tiltY` 的 `OpticalView`。用户要求减弱动态效果时不随手机倾斜。

```tsx
<HoloCard width={200} height={280} borderRadius={10} image={card} finish="galaxy" shine={1} />;
```

### `CardPack`

特效包 `effects/card_pack`：把一张图做成锡箔卡包，`progress` 从 0 到 1 把它打开，`opening` 选打开方式：沿封口撕开、一刀斩开、蓄力爆开、烧开、从右上角剥开。viewModel：`CardPackViewModel`。框要和卡包同样的长宽比，卡包占框的 `1 / room`；`originX`、`originY` 是从框里哪一点打开，`angle` 是斩开的方向（弧度）。它自己不动，由手势或 `animate` 推动 `progress`。

```tsx
<CardPack width={360} height={540} image={wrapper} opening="tear" progress={this.state.progress} />;
```

### `LightBurst`

特效包 `effects/light_burst`：背后的光芒和火花，自己会动；`burst` 从 0 走到 1 时爆开一圈光。viewModel：`LightBurstViewModel`。

```tsx
<LightBurst width={360} height={360} color="#FFD84A" burst={this.state.burst} />;
```

### `LightBeam`

从元素中心发出的一束光，会被在它之前渲染的玻璃折弯、反射、分色。viewModel：`LightBeamViewModel`。不收触摸。

## 5. 按压

### `PressableComponent`、`TappableViewModel`、`PressState`、`PRESSED_DIM`

`PressableComponent<ViewModel extends TappableViewModel>` 是显示按下态的元素的基类。`TappableViewModel` 是拥有者给的四个处理器：`onTap`、`onTouchStart`、`onTouchEnd`、`onHoverChange`。`PressState` 是 `{ pressed: boolean; hovered?: boolean }`。`PRESSED_DIM`（0.58）是自带填充色的元素按下时的不透明度倍数。

子类在拥有者给了 `onTap`（`this.tappable`）时，用 `this.onPressStart`、`this.onPressEnd`、`this.onPressTap` 渲染元素，并按 `this.state.pressed` 着色：

```tsx
class Key extends PressableComponent<TappableViewModel> {
  onRender(): void {
    <view
      opacity={this.state.pressed ? PRESSED_DIM : 1}
      onTouchStart={this.onPressStart}
      onTouchEnd={this.onPressEnd}
      onTap={this.onPressTap}
    />;
  }
}
```

要点：没有 `onTap` 的元素、以及子类说自己停用（覆盖 `pressEnabled`）的元素不理会手指；嵌套的可按元素里只有手指下最里面的那个显示按下；拥有者的 `onTap` 在 `GlassMotion.select` 的动画事务里运行，它改动的东西随松手一起动画。

悬停：子类再给元素 `onHoverChange={this.onPressHover}`，就能按 `this.hovered` 着色（鼠标或笔在元素上、并且按它会起作用时为真）。只有带这种指针的宿主才报告悬停，手指从不报告，所以点过的地方不会留下悬停态。见第 16 节。

### `GlassHoverScopeProvider`、`GlassHoverScope`、`GlassPointerPlace`

引擎只把悬停报给指针下最里面那个在听的元素，所以包着按钮的东西永远听不到。库里每个可按的元素因此再把它转告给外面最近的 `GlassHoverScope`：`pointerCame(element, place, size)`（`place` 是指针在元素内和根内的位置，和 `size` 一起就能用 `anchorOfTap` 算出元素在哪）、`pointerLeft(element)`、`pressed()`。组件用 `<GlassHoverScopeProvider value={scope}>` 把它放在自己的内容外面；`value` 在组件的一生里是同一个对象。外面没有作用域的控件只多一次查找，不多元素。`GlassTooltipTrigger` 就是一个。

### `GlassPressable`、`GlassPressableViewModel`

可点的 `<view>`，手指在上面时变暗；鼠标在上面时，内容下面垫一层主题的 `hoverWash`（只在悬停时才有这个元素，静止时画面不变）。接受视图的全部属性（`SurfaceViewAttributes`），所以可以原地替换一个 `<view>`；另有 `enabled`（见第 6 节「一套词汇与停用」）、`hoverFill`（悬停时的 `backgroundColor`：填充是主题里求解过悬停色的那几种时给它，如 `accentHover`，给了就换填充而不垫蒙层）、`elementRef`（跟住它的那个 `<view>`，见 `LiquidGlass`）。

```tsx
<GlassPressable height={44} justifyContent="center" onTap={this.onOpen}>
  <label {...GLASS_METRICS.type.body} value="打开" color={theme.primaryText} />
</GlassPressable>;
```

## 6. 控件

除另有说明外，控件都有可选的 `theme?: GlassTheme`（替换周围 `GlassThemeProvider` 的主题）。

### 一套词汇与停用

控件之间同一件事只有一个名字：

| 名字 | 含义 | 谁有 |
|---|---|---|
| `role`（`GlassRole`） | 控件是干什么的，决定它的颜色 | 按钮、图标按钮、小胶囊、菜单行、动作 |
| `glassMaterial`（`GlassMaterial`） | 引擎的材质档；与表面属性同名 | 自己是玻璃的控件 |
| `accessibilityLabel` | 读屏说的话 | 每个可交互的控件。有文字的控件默认读它的文字（可替换）；**没有文字的控件必填**：图标按钮、开关、三个滑块 |
| `theme` | 替换周围的主题 | 每个控件 |
| `enabled` | `false` 把控件留在原处、停止使用；默认 `true` | 每个可交互的控件：`GlassPressable`、按钮、图标按钮、小胶囊、开关、三个滑块、分段控件、文本框、菜单行，以及标签栏的单个标签（`GlassTabBarItem.enabled`） |

**停用只有一种样子。** 控件的内容画成主题的 `disabledOpacity`：扁平控件（小胶囊、开关、滑块、分段、菜单行）整个退到这个不透明度，填充的颜色还在；自己是玻璃的控件（`GlassButton`、`GlassIconButton`）玻璃照旧通透，只是失去角色的色调、变回中性，内容退到这个不透明度。停用的控件不显示按压、不接手势、不报告点击，并带 `accessibilityStateDisabled`。`enabled` 不给或为真时，控件输出的元素与属性和没有这个属性时一样。

### `GlassRole`、`glassRoleColors`、`GlassRoleColors`

`GlassRole` 是 `'normal' | 'accent' | 'destructive' | 'positive' | 'warning'`，名字就是主题里那一族令牌的名字：`accent` 是主动作、开着的、选中的；`destructive` 是删除或不可撤销的；`positive` 是顺利、就绪；`warning` 是需要注意；`normal` 是其余的。

`glassRoleColors(theme, role)` 给出这个角色在该主题里的 `GlassRoleColors`，按控件的表面分三种形态，不能混用（见第 8 节的口诀）：

| 字段 | 用在 | `accent` 时 | `normal` 时 |
|---|---|---|---|
| `tint` / `onTint` | 自己是玻璃的控件（`GlassButton`、`GlassIconButton`） | `accentTint` / `onAccentTint` | `controlTint` / `primaryText` |
| `tintHover` | 同上，鼠标悬停时的色调（给 `hoveredGlassTint`） | `accentTintHover` | `controlTintHover` |
| `fill` / `onFill` | 画在玻璃表面上的扁平控件（`GlassPillButton`） | `accent` / `onAccent` | `controlFill` / `primaryText` |
| `fillHover` | 同上，鼠标悬停时的填充（给 `GlassPressable` 的 `hoverFill`） | `accentHover` | 没有：中性填充垫 `hoverWash` |
| `text` | 直接写在玻璃表面上的文字与图标（`GlassMenuRow`） | `accentText` | `primaryText` |

```tsx
const colors = glassRoleColors(theme, 'destructive');
<label {...GLASS_METRICS.type.body} value="删除" color={colors.text} />;
```

### `GlassButton`、`GlassButtonViewModel`、`GlassButtonOptics`

胶囊玻璃按钮，在列里占满父元素的宽度。字段：`label`、`onTap`、`role`（`GlassRole`，默认 `normal`；玻璃取该角色的色调）、`height`（默认 44）、`accessibilityLabel`（默认读 `label`）、`enabled`、`glassMaterial`、`optics`、`pressedOptics`，以及视图的全部属性（在行里用 `flexGrow` 等分宽度时用）。

- `optics`（`GlassButtonOptics`：`LiquidGlassOptics` 去掉色调与材质档）：替换按钮玻璃的光学量，默认是 `GlassMaterials.control`。
- 悬停：鼠标在上面时玻璃换成该角色的悬停色调（`tintHover`），所以放在卡片里、被画成色调的按钮也看得出指针到了。
- `pressedOptics`：手指在按钮上时玻璃先换成这组量，再加上每块被按的玻璃都有的弯曲与提亮（见 `LiquidGlass`）。给了它，按钮在手指下还会矮一个单位，松手弹回；因为它会变矮，父元素要有自己的高度并把它居中。不给，按钮大小不变，只有玻璃自己的按压反馈（默认，也是原来的样子）。

```tsx
<GlassButton label="删除" role="destructive" onTap={this.onDelete} />;
```

```tsx
// 展馆的 .glass 样式：更浅的斜面，按下更亮、折射更强。
<GlassButton
  label=".glass 按钮"
  height={GLASS_METRICS.height.bar}
  optics={{ glassBlurRadius: 1.1, bevelWidth: 8, refractStrength: 8, rimIntensity: 0.82, edrSpecularGain: 1.35 }}
  pressedOptics={{ refractStrength: 18, edrSpecularGain: 2.6 }}
  onTap={this.onTap}
/>;
```

要点：它自己是玻璃（`GlassMaterials.control`），放在玻璃卡片里会被场景构建器降为只有色调；卡片里的次要动作用 `GlassPillButton`。

### `GlassIconButton`、`GlassIconButtonViewModel`

装一个图标的圆形浮动玻璃按钮。字段：`icon`（`GlassIconName`）、`onTap`、`accessibilityLabel`（必填）、`role`（`GlassRole`；默认 `normal`，界面框架的色调）、`size`（直径，默认 44）、`mergeGroup`、`glassMaterial`（`GlassMaterial`，默认 `liquid`）、`enabled`。

```tsx
<GlassIconButton icon="search" accessibilityLabel="搜索" onTap={this.onSearch} />;
```

### `GlassPillButton`、`GlassPillButtonViewModel`

玻璃表面上次要动作用的扁平小胶囊（“完成”“撤销”“重置”），按下变暗。字段：`label`、`onTap`、`icon`（标签前）、`trailingIcon`（标签后）、`role`（`GlassRole`；`accent` 是表面的主动作，或处于开的开关；默认 `normal`，中性填充）、`fillColor` / `contentColor`（彩色表面上替换填充与文字色）、`enabled`，以及视图的全部属性。

```tsx
<GlassPillButton label="完成" role="accent" onTap={this.onDone} />;
```

要点：宽度随标签，除非给了宽度或让它伸展；高 28 点（`height.pill`），触摸区域上下各补到 44 点。鼠标悬停时，带角色的胶囊换成该角色的悬停填充（`fillHover`）；中性的和自己给了 `fillColor` 的垫 `hoverWash`。

### `GlassToggle`、`GlassToggleViewModel`

胶囊开关，旋钮在手指下拉长，在两个位置间走弹簧；也可以按住横着拖，过了中点轨道变色，松手停在近的一边。字段：`value`、`onChange(value)`、`accessibilityLabel`（必填）、`enabled`。

```tsx
<GlassToggle value={this.state.wifi} onChange={this.onWifiChange} accessibilityLabel="无线局域网" />;
```

要点：受控组件，拥有者必须在 `onChange` 里更新 `value`；`onChange` 在点击动画里运行，所以旋钮会弹过去。尺寸固定 52×30（`GLASS_CONTROL_SIZES.toggle`）。停用的开关仍显示它的值。

键盘与读屏：角色是 `checkbox`，选中与否就是开关。有键盘焦点时，Enter 和空格翻转它；方向键直接设定它：朝布局方向的那个（从左到右的布局里是右）和上是开，另两个是关，Home 关、End 开。

### `GlassSlider`、`GlassSliderViewModel`

胶囊滑块：手指落下时填充到手指处，一比一跟随，拖过远端时橡皮筋。占满父宽。字段：`value`（0 到 1）、`onChange(value)`（变化时连续调用）、`onCommit(value)`（手指抬起时一次）、`step`（把取值限制为该分数的倍数；默认连续）、`accessibilityLabel`（必填）、`enabled`。

```tsx
<GlassSlider value={this.state.volume} onChange={this.onVolume} onCommit={this.onVolumeCommit} />;
```

要点：拥有者不必每次都把值喂回来，滑块在拥有者跟不上时自己保持手指下的值；触摸被周围的滚动拿走时，值回到手指落下时的值，不调用 `onCommit`，改调 `onCancel`：自己另存着手指下那个值的拥有者在这里放掉它（见第 12 节）。

键盘与读屏（四种滑块相同）：角色是 `input`，值是 `accessibilityValue`（百分数）；宿主把不编辑文字的 `input` 当作滑块（见第 16 节）。有键盘焦点时，上和朝布局方向的方向键加一步，另两个减一步，Home 到 0、End 到 1；一步是滑块自己的 `step`，没有就是轨道的二十分之一（`SLIDER_KEY_STEP`）。每次按键像一次抬手：先 `onChange` 再 `onCommit`。Enter 和空格对滑块不起作用。

### `GlassRangeSlider`、`GlassRangeSliderViewModel`

两个玻璃拇指选一段范围。触摸抓住较近的拇指，它到手指处并在按住时变成清澈水滴。占满父宽。字段：`lower`、`upper`（0 到 1）、`onChange(lower, upper)`、`onCommit(lower, upper)`、`minimumSpan`（两端最小间距，默认 0.12）、`accessibilityLabel`（必填）、`lowerAccessibilityLabel` / `upperAccessibilityLabel`（两个拇指各自读什么，默认都读 `accessibilityLabel`，只靠各自的值区分）、`enabled`。

```tsx
<GlassRangeSlider lower={this.state.from} upper={this.state.to} onChange={this.onRange} />;
```

要点：两个拇指各是一个键盘焦点的停靠点和一个读屏元素（各有各的值），方向键只动有焦点的那个，Home 和 End 把它送到它能到的尽头：离另一个拇指 `minimumSpan` 处，或轨道的一端。

### `GlassLoupeSlider`、`GlassLoupeSliderViewModel`

细轨滑块，拇指到手指处并在按住时变成放大水滴。占满父宽。字段：`value`、`onChange`、`onCommit`、`tickCount`（均匀刻度数，含两端；默认无）、`accessibilityLabel`（必填）、`enabled`。

```tsx
<GlassLoupeSlider value={this.state.zoom} tickCount={5} onChange={this.onZoom} />;
```

要点：有刻度时，松手处离某个刻度不到轨道的 4.5% 就吸附上去，吸附后的值经 `onChange` 和 `onCommit` 报出；方向键则从一个刻度走到下一个。

### `GlassCapsuleSlider`、`GlassCapsuleSliderViewModel`

竖立的玻璃胶囊，填充跟着手指，像控制中心的亮度、音量胶囊。立在壁纸上。拖过任一端时胶囊略微拉长变窄，松手弹回。字段：`value`（0 在底，1 在顶）、`onChange`、`onCommit`、`icon`（画在底部；填充升到它后面时换成填充上的前景色）、`width` / `height`（默认 64×160）、`accessibilityLabel`（必填）、`enabled`、`glassMaterial`、`glassMode`、`glassBlurRadius`。

```tsx
<GlassCapsuleSlider value={this.state.brightness} onChange={this.onBrightness} icon="sun" accessibilityLabel="亮度" />;
```

要点：受控。它不是横过来的 `GlassSlider`，所以是单独的组件而不是一个 `orientation`：`GlassSlider` 是卡片里的扁平条，填充会过冲；这个是自己的一块玻璃，会变形、带图标，而且几何是竖的（`Track` 只管横向）。它顺着页面滚动的方向，所以它的拖动让页面不动（`claimsScroll`）。

### `GlassStepper`、`GlassStepperViewModel`

两半的扁平胶囊，一步步减或加一个值，用在玻璃表面里。字段：`value`、`onChange(value)`（只在值真的变了时调用）、`min` / `max`（默认 0 / 100）、`step`（默认 1）、`decrementLabel` / `incrementLabel`（必填，屏幕阅读器读两半用）、`enabled`。

```tsx
<GlassStepper value={this.state.level} onChange={this.onLevel} max={10} decrementLabel="降低等级" incrementLabel="提高等级" />;
```

要点：受控；值到了一端，会越界的那一半自己停用（变淡、不接点击）。键盘焦点在任一半上时，方向键两个方向都能走（上和朝布局方向的加，另两个减），Home 到 `min`、End 到 `max`，所以焦点所在的那一半因为到头而停用之后，还能用方向键走回来；两半都把当前值报给读屏（`accessibilityValue`）。下一个值由 `steppedValue` 算，落在从 `min` 数起的步格上，所以 0.1 加十次正好是 1。尺寸 89×36（两个 `height.control` 宽的半边加一条线，高 `height.compact`），触摸区域补到 44。

### `GlassWheelPicker`、`GlassWheelPickerViewModel`

几行选项的滚轮，选中的一行停在中间的带子里。字段：`options`（文字）、`selectedIndex`、`onChange(index)`、`accessibilityLabel`（必填）、`enabled`。宽随父元素，高三行（96）。

```tsx
<GlassWheelPicker options={MODES} selectedIndex={this.state.mode} onChange={this.onMode} accessibilityLabel="刷新模式" />;
```

要点：受控。拖动时滚轮跟着手指，松手后（带一点甩动）弹到最近的一行，这时才调用 `onChange`；点上下两行、方向键、Home、End 也能换。它顺着页面滚动的方向：在第一行时向下的拖动、在最后一行时向上的拖动都留给页面。每个选项都是真的元素，适合几十项以内（一小时的六十分钟可以）；再多用 `GlassSelect`。

### `GlassChip`、`GlassChipViewModel`

选中或不选中的玻璃小胶囊：筛选、标签、互不排斥的选项。立在壁纸上。字段：`label`、`selected`、`onChange(selected)`（点击时以相反的状态调用）、`enabled`、`height`（默认 40）、`glassMaterial`、`accessibilityLabel`（默认读 `label`），以及视图的全部属性。

```tsx
<GlassChip label="HDR" selected={this.state.hdr} onChange={this.onHdr} />;
```

要点：受控。选中的那个像玻璃那样带强调色（`accentTint` 上放 `onAccentTint`，加粗并带一个勾），不是扁平填充。宽度是标签加两侧各 12 的内边距；要几个平分一行，给 `flexGrow={1} flexShrink={1} flexBasis={0}`，窄屏上再把 `paddingLeft` / `paddingRight` 设为 0。停用时保留勾、失去强调色。

### `GlassSegmentedControl`、`GlassSegmentedControlViewModel`

一排互斥的分段，带玻璃选中胶囊。按住胶囊把它提成水滴跟着手指，松开弹到最近的分段；点别的分段选中它。占满父宽。字段：`labels`、`selectedIndex`、`onChange(index)`、`height`（轨道高，默认 40）、`accessibilityLabel`（整个控件的；每个分段读自己的标签）、`enabled`。

```tsx
<GlassSegmentedControl labels={['日', '周', '月']} selectedIndex={this.state.range} onChange={this.onRangeChange} />;
```

要点：受控；拖动期间不报选择，松手时才调用 `onChange`；轨道低于 40 时标签小一号；触摸区域上下补到 44 点。每个分段的角色是 `radio`：键盘焦点在某个分段上时，左右方向键把焦点移到屏幕上相邻的分段并选中它（上下是前一个、后一个），Home 和 End 到两端，到头不绕回。这是宿主对同一个父元素下的 `radio` 做的，控件不用写（见第 16 节）。

### `GlassTabBar`、`GlassTabBarViewModel`、`GlassTabBarItem`

浮动玻璃标签栏，玻璃透镜滑到选中的标签。占满父宽，各标签平分宽度。字段：`onReselect(index)`（再点一次选中的标签，用来回到那一页的根）、`items`（`GlassTabBarItem`：`label`、`icon`（收起时显示在标签前；栏 `showsIcons` 时展开也显示）、`badged`（未选中时显示未读点）、`enabled`（`false` 时这一项变淡、不接点击））、`selectedIndex`、`onChange(index)`、`showsIcons`（展开的栏也在每个标签前画它的图标，与收起的胶囊同样的排法；默认 `false`，展开时只有文字）、`minimized`（收成只显示选中项的一个胶囊）、`onExpand`（点收起的胶囊）、`mergeGroup`、`glassMaterial`、`accessibilityLabel`（整个栏的；每个标签读自己的）。

```tsx
<GlassTabBar items={TABS} selectedIndex={this.state.tab} onChange={this.onTabChange} />;
```

要点：栏高 48（`GLASS_CONTROL_SIZES.tabBar.height`）。标签的触摸区域上下补到 44 点，两端的标签向外伸到栏的边缘（栏的内边距里点不空）。只有栏自己的透镜走弹簧；拥有者在 `onChange` 里做的事（比如换页）不在那段动画里，换页是立即的。`items` 为空或 `selectedIndex` 越界时什么都不画。展开时每个标签的角色是 `radio`（Valdi 没有「标签页」这个类别，几个里选一个的就是它），所以方向键、Home、End 在标签之间移动并选中，和分段控件一样。

### `GlassSidebar`、`GlassSidebarViewModel`、`GlassSidebarSection`、`GlassSidebarItem`、`SIDEBAR_WIDTH`

宽窗口一侧的导航栏：分组的若干项，选中的那一项在一块会滑动的玻璃胶囊下。和父元素一样高，内容更高时列表滚动。字段：

- `sections`（`GlassSidebarSection`：`id`、`title`、`foldable`（点标题收起、展开这一组，栏自己记着）、`items`）。没有标题的组只用间距隔开。
- `GlassSidebarItem`：`id`、`label`、`icon`、`badge`（行尾的数目，文字）、`enabled`。
- `selectedId`、`onSelect(id)`：胶囊自己滑过去，拥有者只管换页。
- `collapsed`：收成一条图标栏，标签变成悬停提示（要挂 `GlassTooltipHost`），徽标变成一个点，没有图标的项显示标签的第一个字。在 `animate` 里改它就有动画。收起时没有标题，所以折叠的组也都露出来。
- `flat`：自己不画玻璃、不加内边距、占满父宽，给已经在一块玻璃里的栏用。
- `width`（默认 `SIDEBAR_WIDTH.open`，收起时是 `SIDEBAR_WIDTH.collapsed`）、`glassMaterial`、`accessibilityLabel`、`theme`；`header` 与 `footer` 两个插槽，列表滚动时它们不动。

```tsx
<GlassSidebar sections={SECTIONS} selectedId={this.state.page} onSelect={this.onPage} collapsed={this.state.narrow}>
  <slotted slot="header">
    <label {...GLASS_METRICS.type.headline} value="邮件" color={theme.primaryText} />
  </slotted>
</GlassSidebar>;
```

要点：窄屏上把同一个栏放进 `<GlassOverlay placement="left" transition="slide" scrimColor={theme.sheetScrim}>`，要用时才出来。各项是同一个父元素下的 `radio`，方向键在它们之间走，跨组也走。

### `GlassTextField`、`GlassTextFieldViewModel`

玻璃胶囊里的单行文本框，用平台的键盘和输入法：点哪里光标到哪里，组合中的文字带下划线显示。文字比框宽时横向滚动，光标总在视野里；编辑结束后回到开头。字段：`value`、`onChange(text)`、`onReturn(text)`（回车，之后停止编辑）、`onFocusChange(focused)`、`placeholder`、`secure`（每个字符显示圆点）、`contentType`（内容是什么，决定弹出哪种屏幕键盘：数字、邮箱、网址……）、`returnKeyText`（屏幕键盘回车键上写什么，如 `'search'`）、`avoidsKeyboard`（编辑时若键盘会盖住它，胶囊离位浮到键盘上方；默认开）、`enabled`、`glassMaterial`、`width`（默认 `'100%'`）、`marginTop`、`accessibilityLabel`（默认读 `placeholder`）；子元素是文字后的附件，如清除按钮。

```tsx
<GlassTextField value={this.state.query} placeholder="搜索" onChange={this.onQueryChange} />;
```

要点：胶囊高 50（`GLASS_CONTROL_SIZES.textField.height`）。避让键盘需要应用外层有 `GlassKeyboardProvider`，并由宿主上报键盘位置（见第 11 节）；没有它，`avoidsKeyboard` 不起作用。受控：`onChange` 里要更新 `value`。文本框所在的那部分离开屏幕时（`GlassPager` 换到别的页，或应用自己把外面的 `GlassPresenceStore` 设为假），编辑自动结束、键盘收起，`onFocusChange(false)` 照常报出；应用不用自己去结束它。

点框里的附属按钮（清空、显示密文）不会结束编辑，键盘留着；点框外才结束。

另有两个字段：`icon` 在文字前画一个图标；`flat` 把它画成高 44 的凹陷，放在另一块玻璃里用（玻璃不采样玻璃）。凹陷不会自己浮到键盘上方，因为它嵌着的那块表面不会跟着走。`flat` 不要在字段还在时改。

### `GlassSearchField`、`GlassSearchFieldViewModel`

搜索框：`GlassTextField` 加上放大镜，有文字时在末尾出现清空按钮。字段：`value`、`onChange(text)`（清空时给空串，键盘不收）、`onSubmit(text)`（键盘的搜索键）、`onFocusChange`、`placeholder`、`clearLabel`（必填，读屏怎么叫清空按钮）、`busy`（结果还在路上，显示 `GlassSpinner`）、`flat`、`avoidsKeyboard`、`enabled`、`glassMaterial`、`theme`、`width`、`marginTop`、`accessibilityLabel`。

```tsx
<GlassSearchField value={this.state.query} onChange={this.onQuery} placeholder="搜索" clearLabel="清空" />;
```

它不管结果；要「搜索加结果」的整块面板用 `GlassCommandPalette`。

### `GlassTextArea`、`GlassTextAreaViewModel`

玻璃里的多行文本框，和 `GlassTextField` 共用一套编辑逻辑（焦点、避让键盘、所在部分离开时结束编辑、主题、禁用，都在 `GlassTextEditing.ts` 的基类里）。它随文字长高：至少 `minLines` 行（默认 3），至多 `maxLines` 行（默认 8），再多就滚动到光标处；编辑结束后回到开头。光标、选区（每行一条）和组合中的下划线都落在换行后的位置上。字段：`value`、`onChange(text)`、`minLines`、`maxLines`、`closesOnReturn`（回车结束编辑而不是换行，用于「回车发送」；默认否）、`onReturn(text)`（按下回车，`text` 里还没有这次的换行），其余（`onFocusChange`、`placeholder`、`avoidsKeyboard`、`enabled`、`glassMaterial`、`theme`、`width`、`marginTop`、`accessibilityLabel`、子元素）与 `GlassTextField` 相同。

```tsx
<GlassTextArea value={this.state.note} minLines={1} maxLines={5} placeholder="备注" onChange={this.onNoteChange} />;
```

要点：一行时高 50，与 `GlassTextField` 一样，之后每行加 `GLASS_METRICS.type.input.height`；圆角不变。高度由文字决定，不要给它定高，给外面留出 `maxLines` 行的位置。子元素贴着最后一行。框太高、放不进键盘上方时，避让的是光标所在的那一行。中文在字与字之间换行，标点不落在行首；比一行还长的词会被断开。

### `GlassSelect`、`GlassSelectViewModel`、`GlassSelectOption`

显示当前选择的字段，点开一列选项另选一个。字段本身是扁平的（高 44，`controlFill` 填充），用在玻璃表面里；列表是另一块玻璃，挂在字段下面、浮在整个屏幕之上。字段：`options`（`GlassSelectOption[]`：`{ id, title, icon?, enabled? }`）、`value`（选中项的 `id`，没选时不给）、`onChange(id)`（只在选了另一项时调用）、`placeholder`、`accessibilityLabel`（必填：字段上只有选中的值，没有它是什么）、`enabled`、`width`（默认 `'100%'`）、`theme`。

```tsx
<GlassSelect options={RATES} value={this.state.rate} onChange={this.onRate} accessibilityLabel="刷新率" />;
```

列表盖住整个屏幕，而字段在页面深处，所以列表由根上的一个宿主显示。应用要做三件事，各一次：

```tsx
private readonly selectStore = new GlassSelectStore();
...
<GlassSelectProvider value={this.selectStore}>
  <view width="100%" height="100%">
    ...应用与它的浮层...
    <GlassSelectHost top={insets.top} bottom={insets.bottom} />
    <GlassFocusRing />
  </view>
</GlassSelectProvider>;
```

按键：焦点在字段上时上、下方向键打开列表，Enter 和空格也打开。列表里上、下方向键移动高亮（跳过停用的项，到头停住），Home / End 到两端，Enter 或空格选中，Escape 关闭，打字找到以它开头的项（见下）。列表打开时停在选中的那一项，并把它滚进可见范围。

要点：
- 外面没有 `GlassSelectProvider` 时照样显示选择，但打不开。
- 列表和字段一样宽，不窄于 160；最多露出七行半，再多就滚动；下面放不下就挂到上面。窗口尺寸一变就关闭。所有行在打开时一次建好，所以它适合几十项以内；上百项用可搜索的 `GlassCommandPalette`。
- 字段所在的页离开屏幕、字段停用或被销毁时，列表自己关闭。打开期间 `options` 变了，高亮留在原来那一项上。
- 打开期间字段的角色从 `button` 变成 `input`、值读作高亮的那一项。宿主会自己处理有焦点的 `button` 上的 Enter，而被列表盖住的按钮按不动，按键就丢了；`input` 的按键才会交给库。
- 用 Tab 走进列表后焦点环在某一行上，Enter 按的是那一行；库移不动键盘焦点，所以这时方向键不动高亮，免得两处不一致。

### `GlassCalendar`、`GlassCalendarViewModel`、`calendarHeight`

一个月的日期，选中的一天填强调色。扁平，用在玻璃表面里；占满父宽，最窄 266 点。日期是 `GlassDate`（`{ year, month, day }`，月从 1 数起），不是 `Date`，见第 11 节末尾。字段：

- `value`、`onChange(date)`（只在选了另一天时调用，受控）。
- `min` / `max`（两端都可选）、`isDisabled(date)`（两端之间单独停用的天）。
- `weekdayLabels`（七个，总是从星期日给起）、`weekStart`（一周从哪天开始：0 星期日，默认；1 星期一……）。
- `monthTitle(month)`：给了它，顶上有月份名和前后翻月的两个按钮（读屏用 `previousMonthLabel` / `nextMonthLabel`），并且总留六周的高度，翻月时大小不变。不给就没有这一行，显示 `value` 所在的月，有几周就多高。
- `today`：标成强调色文字的那一天。库不自己去问今天是几号：`localDate(new Date())`。
- `accessibilityLabel`（必填）、`describeDate(date)`（必填，读屏怎么念一天）、`enabled`、`theme`。

翻月时新的一月从翻去的方向滑入。

```tsx
<GlassCalendar
  value={this.state.date}
  onChange={this.onDate}
  weekStart={1}
  weekdayLabels={['日', '一', '二', '三', '四', '五', '六']}
  monthTitle={({ year, month }) => `${year} 年 ${month} 月`}
  previousMonthLabel="上个月"
  nextMonthLabel="下个月"
  accessibilityLabel="出发日期"
  describeDate={({ year, month, day }) => `${year} 年 ${month} 月 ${day} 日`}
/>;
```

按键（`dateAfterKey`）：左右一天（从右到左的布局里对调），上下一周，Shift 加上下一个月（宿主不报告 Page Up / Page Down），Home / End 到这一周的两端。停用的天跳过去，往同一个方向接着找；再往前没有能选的就不动。走出这个月就换到那个月。

要点：
- 整个月是一个带值的控件，和滑块一样：Tab 只停一次，焦点环围着整片日期，按键直接移动选中的那一天，读屏听到的值是 `describeDate` 的话。库移不动键盘焦点，所以不能让焦点一天一天地走；三十个 Tab 站也没人想要。
- 翻月只是看，不改 `value`；下一次选中（或 `value` 从外面变了）之后又显示选中那天的月份。整个月都在两端之外时，朝那边翻的按钮停用。
- `calendarHeight(weeks, header?)` 是显示 `weeks` 周的日历的高度，给要先知道高度的面板用。

### `GlassColorPicker`、`GlassColorPickerViewModel`、`GlassColorPickerLabels`、`colorPickerHeight`

选颜色，扁平，占满父宽，放在玻璃表面里。上面的分段切换三种选法：色板网格、光谱（饱和度与明度的方块加一条色相）、红绿蓝三条滑杆；下面是可以直接输入的色值，再下面是应用自己的色样，七个一行。字段：`value`（`#RRGGBB`）、`opacity`（0 到 1，给了才有不透明度滑杆）、`onChange(value, opacity)`（连续调用）、`onCommit(value, opacity)`（手指离开、按键、点选或输入完成时一次）、`swatches`、`labels`（`GlassColorPickerLabels`，各部分的叫法，库里没有内置文案）、`enabled`、`theme`。高度由 `colorPickerHeight(色样个数, 有没有不透明度)` 算出，三种选法一样高。

```tsx
<GlassColorPicker value={this.state.color} onChange={this.onColor} labels={LABELS} />;
```

- 颜色由应用持有。灰和黑没有色相，选择器自己记着刚才的色相，拖过黑色再拖回来不会跳回红色；从外面改了 `value` 就以外面的为准。
- 换一种颜色代价很大的应用（比如重算整套主题）在 `onCommit` 里做，`onChange` 只更新自己的草稿，展馆的 `ColorPickerExhibit` 就是这样。
- 没有屏幕取色（吸管）：它要宿主读屏幕上的像素。

### `GlassColorWell`、`GlassColorWellViewModel`

显示一个颜色的圆钮（直径 28，触摸区 44），点开挂在它下面的 `GlassColorPicker`。字段与选择器相同，另有必填的 `accessibilityLabel`。面板由根上的 `GlassPanelHost` 画，见第 7 节。

### `GlassTimePicker`、`GlassTimePickerViewModel`、`TIME_PICKER_HEIGHT`

时和分两个 `GlassWheelPicker` 并排，选一个时刻。字段：`value`（`GlassTime`：`{ hour, minute }`，小时总是 0 到 23）、`onChange(value)`（滚轮停在另一行时）、`hourCycle`（24 默认，或 12，这时多一个上下午的滚轮，要给 `periodLabels`）、`periodFirst`（上下午排在前面，中文的写法）、`minuteStep`（60 的约数，默认 1）、`hourLabel` / `minuteLabel` / `periodLabel`、`enabled`、`theme`。高 `TIME_PICKER_HEIGHT`。

```tsx
<GlassTimePicker value={this.state.time} onChange={this.onTime} hourLabel="时" minuteLabel="分" />;
```

落在两行之间的分钟（步长 15 时的 41 分）显示在近的一行上，不去转分钟就保持原值。

### `GlassDateField`、`GlassDateFieldViewModel`

显示日期、时间或两者的字段，点开日历、时钟或上下两样。字段：`text`（应用写好的文字，没选时不给）、`placeholder`、`calendar`（`GlassCalendar` 的属性）、`clock`（`GlassTimePicker` 的属性）、`accessibilityLabel`（必填）、`enabled`、`width`、`theme`。只有日历时选中一天就关上；带时钟时一直开着，点外面或按 Escape 关。面板同样由 `GlassPanelHost` 画。

```tsx
<GlassDateField text={clockText(time)} clock={{ value: time, onChange: this.onTime, hourLabel: '时', minuteLabel: '分' }} accessibilityLabel="提醒时间" />;
```

### `GlassMenuRow`、`GlassMenuRowViewModel`

菜单、气泡或操作列表里的一行，可带图标。自己没有填充：菜单的玻璃透出来，细线把它与下一行分开，手指下才出现填充。占满父宽。字段：`title`、`onTap`、`icon`、`role`（`GlassRole`，给标题和图标着该角色的文字色）、`accessibilityLabel`（默认读 `title`）、`enabled`、`selected`（单选菜单的行：是否被选中，选中的行带强调色薄层和对勾；动作行不要给）、`highlighted`（方向键停在这一行：显出凹陷，已选中的行在自己的填充上加一层 `hoverWash`）、`elementRef`（可聚焦的那个元素的持有者，见 `GlassFocusKeys`）、`divided`（行下画细线，除最后一行外都给）、`centered`（标题居中，如操作列表）、`marginBottom`（除最后一行外给 `GLASS_METRICS.spacing.rowGap`）、`detail`（行尾的次要文字：快捷键、当前值）。

```tsx
<GlassMenuRow title="复制" icon="layers" divided marginBottom={GLASS_METRICS.spacing.rowGap} onTap={this.onCopy} />;
```

### `GlassListRow`、`GlassListRowViewModel`、`LIST_ROW_HEIGHT`

列表的一行，扁平，占满父宽。字段：`title`、`subtitle`、`icon`（画在圆角方块里，`iconRole` 定颜色，默认 `accent`）、`value`（行尾的次要文字）、`leads`（行尾的箭头，表示通向另一页）、`selected`（单选行的对勾）、`role`（标题的颜色）、`onTap`（给了整行就是按钮）、`divided`（下面的细线，除最后一行外都要）、`enabled`、`accessibilityLabel`、`theme`，子元素是行尾的控件（`GlassToggle`、`GlassStepper`、`GlassColorWell`）。高度是 `LIST_ROW_HEIGHT.single` 或有 `subtitle` 时的 `LIST_ROW_HEIGHT.double`。

### `GlassListSection`、`GlassListSectionViewModel`

装这些行的玻璃卡片，行贴着卡片边、按圆角裁切。字段：`header`、`footer`（可以多行）、`glassMaterial`、`width`、`marginTop`、`marginBottom`、`theme`。

```tsx
<GlassListSection header="通知">
  <GlassListRow title="声音" icon="music" divided={true}>
    <GlassToggle value={this.state.sounds} onChange={this.onSounds} accessibilityLabel="声音" />
  </GlassListRow>
  <GlassListRow title="预览" value="始终" leads={true} onTap={this.onPreview} />
</GlassListSection>;
```

每一行都会构建；几百行用 `GlassTable`。

### `GlassSwipeRow`、`GlassSwipeRowViewModel`、`GlassSwipeSide`

包着一行内容，横向滑开，露出旁边的操作。操作是圆角按钮，随内容让出的位置从边上长出来；行太矮时只显示图标。字段：`leading` / `trailing`（`GlassAction[]`，靠边的在前）、`fullSwipe`（滑过大半行直接执行靠边的那个；不能撤销的操作不要开）、`revealed`（哪一侧开着，`GlassSwipeSide`：`leading` 或 `trailing`）、`onReveal(side)`、`closeLabel`（必填：开着时内容整个是一颗关上它的按钮，读屏这样叫它）、`enabled`、`theme`。

```tsx
<GlassSwipeRow trailing={[{ title: '归档', icon: 'archive', role: 'destructive', onTap: this.onArchive }]} fullSwipe={true} closeLabel="关闭操作">
  <GlassListRow title="周报" icon="mail" />
</GlassSwipeRow>;
```

- 操作正好占内容让出的宽度，不压在内容下面，所以没有底色的行也能用。
- 同时只有一行开着；点内容、选了操作或别的行打开都会关上。竖向的拖动留给页面。
- 滑动不能是唯一的办法：关着时键盘和读屏都到不了那些操作。用 `revealed` 配一个按钮，或另给一个菜单。`revealed` 变化时行跟着开合，人的动作由 `onReveal` 告诉应用。

### `GlassTable`、`GlassTableViewModel`、`GlassTableColumn`

一行行文字排成几列，列头固定、行在下面滚动。扁平，用在玻璃表面里，占满父宽。只构建露出来的行和两边各一半的余量，所以十万行和二十行打开一样快；滚远了的行会被放掉。字段：

- `columns`（`GlassTableColumn<Row>[]`）：`{ id, title, text(row), width?, flex?, align?, secondary?, compare? }`。给了 `width` 就是固定宽，没给的按 `flex`（默认 1）平分剩下的；`align: 'end'` 用于数字；`secondary` 用次要文字色；给了 `compare` 这一列才能点列头排序。
- `rows`、`rowId(row)`：按要显示的顺序给。换成另一个数组才表示行变了，就地改同一个数组不会重画。
- `height`（整个表格的高度，连列头）、`rowHeight`（默认 36）。
- `sort`（`{ column, descending }`，列头画箭头）、`onSort(sort)`、`ascendingLabel` / `descendingLabel`（读屏怎么念排序的方向）。
- `selectedId`、`onSelect(id, row)`（只在选了另一行时调用；不给就不能选行）。
- `accessibilityLabel`（必填）、`emptyMessage`、`theme`。

```tsx
<GlassTable
  columns={COLUMNS}
  rows={this.state.rows}
  rowId={this.rowId}
  height={320}
  sort={this.state.sort}
  onSort={this.onSort}
  selectedId={this.state.selectedId}
  onSelect={this.onSelect}
  accessibilityLabel="进程"
/>;

private onSort = (sort: GlassTableSort): void => {
  this.setState({ sort, rows: sortedRows(this.processes, COLUMNS, sort) });
};
```

按键：能选行的表格里，所有行是一个带值的控件，Tab 停一次；上、下方向键把选中的行移一行，按着 Shift 移一屏，Home / End 到两端，选中的行滚进可见范围；读屏听到的值是「列名 内容」逐列连起来。能排序的列头各是一个按钮。

要点：
- 排序和选择都受控：表格只报告，不自己改行的顺序。`columns` 存成常量或字段，另一个数组会让每一行重画。
- 每行一样高，单元格只有一行文字，放不下就截断。各固定列加起来不要超过表格的宽度。
- 它自己是一个竖向滚动，放在滚动的页面里时要给它比页面矮的 `height`。

### `sortedRows`、`nextSort`、`GlassTableSort`、`rowWindow`、`GlassRowWindow`

表格用的纯函数。`sortedRows(rows, columns, sort)`：按那一列的 `compare` 排好的新数组，相等的行两个方向都保持原来的先后；没有 `sort` 或那一列没有 `compare` 时就是 `rows` 自己。`nextSort(current, column)`：点一下列头之后的排序，新的一列从小到大，已经是这一列就反过来。`rowWindow(offset, viewport, rowHeight, count)`：滚到 `offset` 时该建的行 `{ first, end }`（不含 `end`），大小只取决于露出多高、与 `count` 无关，每滚四行才变一次；自己写的等高长列表也能用。

### 图表：共同的规矩

库里有四种：`GlassLineChart`（随时间变化）、`GlassBarChart`（几样东西比大小）、`GlassDonutChart`（各占多少）、`GlassSparkline`（数字旁边的一条走势）。

- **颜色来自主题的 `series`**，第几组就是第几个颜色，换主题、切深浅时一起换。最多六组有自己的颜色，再多的画成次要文字的颜色，不从头重用。`color` 只用来表达固定的含义（`theme.destructive`）。只按颜色分不清的人也分得开它们（见第 8 节），名字和数值始终用文字色写出来。
- **读数在图例里。** 指针移到哪、手指拖到哪、方向键走到哪，图例就写哪里的值；没有在读的时候写最后一处。这样手指不会盖住数字，也不需要浮动的气泡。手指抬起后读数留着；被外面的滚动拿走的触摸不改变它。
- **数据变了就给一个新数组。** 图表按引用判断要不要重新算路径。
- 一张图只有一根数值轴。单位不同的两个量画成两张图。

### `GlassLineChart`、`GlassLineChartViewModel`、`GlassPlotViewModel`、`GlassChartSeries`

一两个量沿着连续的东西（日期、距离）怎么变。占满父宽。字段（`GlassPlotViewModel` 是它和柱状图共有的）：`labels`（每个位置是什么）、`series`（`GlassChartSeries`：`name`、`values`、`color`；值为 `undefined` 是缺口，不是零）、`accessibilityLabel`（必填）、`height`（默认 200，含图例和标签）、`formatValue`（默认 `chartNumber`）、`theme`；自己的有 `smooth`（默认 `true`，曲线不会越过两个点之间的值，所以不会画出数据里没有的峰）、`area`（填充线下的面积，轴随之从零开始）、`fromZero`。

```tsx
<GlassLineChart labels={DAYS} series={[{ name: '访问', values: visits }]} area={true} accessibilityLabel="本周每天的访问" />;
```

要点：横轴的标签放不下时隔几个写一个，最后一个总在。图始终从左到右画，界面是从右到左时也一样。

### `GlassBarChart`、`GlassBarChartViewModel`

几样分开的东西（月份、城市）比大小。字段同上，另有 `stacked`（各组叠成一根，表示一个总和的各部分；默认并排）。轴总是包含零，负值挂在零线下。

```tsx
<GlassBarChart labels={MONTHS} series={[{ name: '订阅', values: a }, { name: '单买', values: b }]} stacked={true} accessibilityLabel="每月收入" />;
```

### `GlassDonutChart`、`GlassDonutChartViewModel`、`GlassChartSlice`、`donutChartHeight`

整体由哪几部分组成：一个环，中间是总数，旁边的图例写每部分的值和百分比。字段：`slices`（`GlassChartSlice`：`name`、`value`、`color`，按要显示的顺序给）、`totalLabel`（总数下面的字）、`restLabel`（超过六项时把第六项起合并到这个名字下）、`size`（环的直径，默认 140）、`formatValue`、`accessibilityLabel`、`theme`。`donutChartHeight(sliceCount, size)` 是它有多高。

```tsx
<GlassDonutChart slices={sources} totalLabel="访问" restLabel="其他" accessibilityLabel="访问来自哪里" />;
```

要点：旁边窄得放不下时，图例先省百分比，再省数值，名字总在；正在读的那一部分，中间写着它的数值和百分比。鼠标指环上的一块或图例里的行、手指点环或在环上滑、方向键，都读出一部分。几部分很接近、要比出谁大时，用柱状图。

### `GlassSparkline`、`GlassSparklineViewModel`

一行文字高的走势线，放在数字旁边：没有轴，不接触摸，最后一个值有一个点。占满父宽，从最小值到最大值撑满高度，所以只说形状，不说大小。字段：`values`（`undefined` 是缺口）、`color`（默认强调色）、`height`（默认 28）、`area`、`accessibilityLabel`（旁边的文字已经说清时不给）、`theme`。

### `chartColor`、`chartNumber`

自己画图例或图形时用：`chartColor(theme, index, own?)` 是第 `index` 组的颜色；`chartNumber(value)` 是默认的写法，9,999 以内写全，再往上写成 `12.9K`、`4.2M`。

### `GlassSpinner`、`GlassSpinnerViewModel`

一直在转的开口圆环：有事正在进行，但不知道要多久。知道进度的用 `GlassGauge`。字段：`size`（默认 20）、`color`、`theme`、`marginLeft` / `marginRight`。

```tsx
{this.state.loading ? <GlassSpinner size={14} marginRight={4} /> : undefined};
```

要点：它一出现，屏幕就每帧都在画，所以只在真的在等的时候渲染它。读屏读不到它，旁边要有文字说明在等什么。

### `GlassGauge`、`GlassGaugeViewModel`

只显示一个值、不接触摸的量条：进度、刻度。占满父宽。字段：`value`（0 到 1）、`role`（`GlassRole`，默认 `accent`；完成时用 `positive`）、`accessibilityLabel`（给了它，量条还会读出百分比）。

```tsx
<GlassGauge value={this.state.progress} role={this.state.progress >= 1 ? 'positive' : 'accent'} />;
```

要点：填充的宽度由 `gaugeFill` 算，是整数百分比且不小于 4%，所以空的量条仍看得出起点。它跟随 `value`；要它走弹簧，在 `animate` 里改 `value`。

### `GlassIcon`、`GlassIconViewModel`、`GlassIconName`

库内图标集里的线条图标，画成矢量，任何尺寸都清晰。字段：`name`、`size`（所在正方形的边长，默认 20）、`color`（默认主题的 `primaryText`）、`fillColor`（把轮廓里面也填上，如选中标签的实心图标；默认不填）、`opacity`、四个 `margin*`。

```tsx
<GlassIcon name="check" size={18} color={theme.accentText} />;
```

`rotation`（弧度）让图标转过去，在 `animate` 里改就有动画：展开的箭头、加号变叉都用它，不要换一个图标名。

`GlassIconName` 的全部取值：`plus` `minus` `close` `check` `chevronDown` `chevronUp` `chevronLeft` `chevronRight` `arrowDown` `arrowUp` `arrowLeft` `swap` `search` `star` `heart` `bolt` `sparkle` `sun` `moon` `music` `play` `pause` `wifi` `target` `layers` `spinner` `refresh` `mail` `shield` `contrast` `smile` `thumbsUp` `flame` `record` `grid` `chat` `checklist` `cards` `mic` `waveform` `list`。加图标是在 `GlassIconOutlines.ts` 的 `ICON_OUTLINES` 里加一条 24×24 网格上的路径（命令 `M L Q C Z`，另有 `O cx cy r` 圆和 `R x y w h r` 圆角矩形）。

### `GlassCoverFlow`、`GlassCoverFlowViewModel`、`GlassCoverFlowItem`、`GlassCoverFlowPalette`

一排封面左右翻，中间那张最大、最正、最亮，松手停在一张上。必填 `items`（`GlassCoverFlowItem[]`：`id`、`title`，可选 `subtitle`、`badge`、`badgeColor`、`imageSrc`、`monogram`、`palette`）和 `viewportWidth`（它所在的宽度，点）。常用字段：`cardWidth`、`cardAspectRatio`（高比宽，默认 1.12）、`gap`、`cardRadius`、`activeIndex`、`onActiveIndexChange`（中间换了一张）、`onSelectItem`（点了中间那张；点旁边的只是翻过去）、`showAmbientMesh`、`showCaptionScrim`、`showPageDots`、`showShelfGrid`、`renderCenterEmblem`、`renderFooter`。

```tsx
<GlassCoverFlow items={ALBUMS} viewportWidth={this.state.width} onSelectItem={this.onOpen} />;
```

要点：`items` 存成常量，不要每次渲染都新建。不给 `imageSrc` 时画一张唱片，中央的字由 `coverFlowMonogram(title, monogram?)` 给出。`palette`（`GlassCoverFlowPalette`）决定唱片、投影和背后光晕的颜色；不给就用 `coverFlowPaletteFor(id)`，同一个 `id` 总是 `GLASS_COVER_FLOW_PALETTES` 里的同一套。

排法是纯函数，自己做样子不同的封面流时也能用：`computeCoverFlowLayout(viewportWidth, options?)`（`GlassCoverFlowLayoutOptions` → `GlassCoverFlowLayout`：每张的宽高、间距、步距、两边留空）、`coverFlowCardPose(index, scrollX, stride, pressed, options?)`（`GlassCoverFlowPoseOptions` → `GlassCoverFlowPose`：大小、斜度、下沉、不透明度、边缘亮度）、`coverFlowNearestIndex(scrollX, stride, count)`、`coverFlowProjectedIndex(scrollX, velocityX, stride, count)`（带速度松手后停在哪张）。

### `GlassFluidShellWall`、`GlassFluidShellWallViewModel`、`GlassFluidShellItemContext`

一墙卡片共用一块玻璃：焦点到哪张，玻璃就流到哪张，后面拖着的一块稍后跟上，两块在途中融成一体。必填 `count` 和 `renderItem(ctx)`（画第几张的内容；`ctx` 是 `GlassFluidShellItemContext`：`index`、`focused`、`width`、`height`、`radius`、`palette`）。

- 墙自己决定高度：宽度取 `width`，不给就量出来；`columns` 不给时窄处 3 列、宽处 4 列。
- `focusedIndex`（受控）或 `initialFocusedIndex`；`onFocusChange`。`activateMode` 默认 `'second-tap'`：第一下让玻璃过来，再点一下才 `onActivateItem(index, rect)`；`'immediate'` 一下就打开。`onLongPressItem`。
- `scrubEnabled`：手指划过墙面时玻璃一路跟着。墙放在竖向滚动视图里时不要开，否则抢走滚动。
- `itemKeys`：稳定的键，也决定每张分到的配色。`dark`、`tokens`（盖过默认令牌的一部分）、`mergeGroup`（同屏有别的融合玻璃时换一个号）、`reduceMotion`。

```tsx
<GlassFluidShellWall count={SITES.length} itemKeys={SITE_IDS} dark={!theme.isLight} onActivateItem={this.onOpen} renderItem={this.renderSite} />;
```

令牌（`GlassFluidShellTokens`，其中玻璃的光学是 `GlassFluidShellOptics`）由 `fluidShellTokens(dark?, overrides?)` 给出，两套默认是 `GLASS_FLUID_SHELL_TOKENS_DARK` 和 `GLASS_FLUID_SHELL_TOKENS_LIGHT`。配色 `GlassFluidShellPalette` 由 `fluidShellPaletteFor(key)` 从 `GLASS_FLUID_SHELL_PALETTES` 里取，同一个键总是同一套。

排法是纯函数：`computeFluidShellGridLayout(width, count, tokens, overrides?)`（→ `GlassFluidShellGridLayout`，含总高 `totalHeight`）、`fluidShellCellRect(layout, index)`（→ `GlassFluidShellRect`）、`fluidShellIndexAt(layout, count, x, y)`（手指下面是第几张）、`fluidShellRectAround(cell, tokens)` 与 `fluidShellTailRect(shell, tokens)`（壳与跟在后面那块的位置）。

### `GlassPickUp`、`GlassPickUpViewModel`、`GlassHeld`、`GlassPickUpId`、`GlassTurn`、`GLASS_PICK_UP_VEIL`

一堆东西里拿起一件细看，再放回原处：作品、商品、模板的列表进大图。铺满所在元素；拿起的那件浮到一层纱上面，其余变暗变虚，手指能转动它，点一下任意处或按 Escape 就放回去。摆成什么样、画什么，都由你定。

- 必填 `picked`（拿起的是哪一件，`undefined` 是都在原处）、`onPutBack`（在这里清掉 `picked`）、`render(held)`（画出每一件）。受控：`picked` 一变，进出的动画由它自己做，不用包在 `animate` 里。
- `held(id)`（`GlassHeld`）说这一件现在该怎么画：`up` 为真画在近处，否则画在原处；`zIndex` 原样交给它，`undefined` 时用你自己的（必须小于 `GLASS_PICK_UP_VEIL`）；`turn`（`GlassTurn`）是手指转出的角度，没有手指时是 `undefined`，它原来怎么动就怎么动；`raised` 为真说明它还在纱上面，包括放回去的路上。
- `handlers`：手指在这堆东西上拖动时用的（`DragGesture.handlers`），拿起一件时不生效。
- `veilColor`、`veilBlur`：纱多暗、多虚。`mostTurn`：最多转多少度，默认 34，`0` 不让转。`opens`、`closes`：进出的弹簧。`accessibilityLabel`、`putBackLabel`：这堆东西、放回去的地方读什么。

```tsx
<GlassPickUp
  picked={this.state.picked}
  onPutBack={this.onPutBack}
  render={held =>
    WORKS.forEach((work, i) => {
      const { up, zIndex, turn } = held(i);
      <WorkCard key={work.id} rect={up ? NEAR : placeOf(i)} zIndex={zIndex} pose={turn} work={work} onTap={this.pick[i]} />;
    })
  }
/>;
```

要点：每件只写一次，用同一个 `key`，不要为拿起的那件另写一个元素。这样它从头到尾是同一个，里面正在播的动画、反光和视频不会重来。离不开原处的（在倾斜或裁剪的墙里面）才在 `held(id).raised` 时另画一份，从原处飞出来，并把原来那份藏起来。

### `GlassPlatter`、`GlassPlatterViewModel`

玻璃表面里的凹陷区域：磁贴、按键、行。它是画在父玻璃上的一层淡填充，没有自己的背景、折射和边。字段：视图的全部属性，加 `light`（所在玻璃是否为浅色，决定用哪种填充；默认取周围主题）、`fillColor`（替换中性填充，用于带颜色的选中或着色状态）、`flat`（手指落上之前不填充，用于已有细线分隔的行；默认否）、`elementRef`（跟住它的那个 `<view>`，见 `LiquidGlass`）。给了 `onTap` 就显示按压反馈：中性填充加深，自带的填充变暗。鼠标悬停时：中性填充加深一步（`platterHoverFill`），扁平的显出 `platterFill`，自带填充的在内容下面垫一层 `hoverWash`。

```tsx
<GlassPlatter height={44} borderRadius={GLASS_METRICS.radius.inset} justifyContent="center" onTap={this.onPick}>
  <label {...GLASS_METRICS.type.body} value="选项" color={theme.primaryText} />
</GlassPlatter>;
```

## 7. 容器与浮层

### `GlassOverlay`、`GlassOverlayViewModel`、`GlassOverlayPlacement`、`GlassOverlayTransition`

铺满所在元素的一层，把子元素呈现在其余内容之上。关闭时不接触摸，内容要么透明（渲染器整个跳过），要么在滑动过渡下停在屏幕外。

字段：

- `open`：是否显示。
- `onDismiss`：点内容之外，或把内容拖走时调用；模态浮层在最上面时按 Escape 也调用（见第 16 节）。
- `placement`（`GlassOverlayPlacement`）：`center`（默认）居中；`bottom` / `top` / `left` / `right` 贴那条边，沿边居中，除非内容自己的 `alignSelf` 另说；`free` 把定位交给内容自己，用于挂在别的元素上的表面。
- `modal`：是否占据屏幕（外面的触摸到不了下面，点外面关闭）。横幅和提示条设为 `false`，浮在仍可用的屏幕上。默认 `true`。
- `anchored`：内容是否挂在某个元素上（位置由呈现时那个元素的位置算出，见下面的 `hangFrom`）。为真时，浮层打开期间自己的尺寸一变（窗口缩放、转屏），那个元素已经不在原处，浮层就以 `GlassMotion.dismiss` 调 `onDismiss`，和平台菜单在窗口变化时收起一样。默认 `false`。
- `scrimColor`：模态浮层后面压暗用的颜色；不给就不压暗。用主题的 `modalScrim`（提示框、菜单、选择器）或 `sheetScrim`（面板、侧栏），不要自己写一个 `rgba`：引擎在线性光里混合，凭 sRGB 感觉调的 alpha 只有预想的一半效果。
- `edgeInset`：内容与所贴边之间留的空。
- `transition`（`GlassOverlayTransition`）：`fade`（默认）在一小段位移上淡入淡出；`slide` 从所贴边之外整个移入；`none` 不动内容，进出场由内容自己演（`GlassMenuHost` 就是）。
- `travel`：内容移动的距离。滑动的表面给自己的尺寸加边距，正好移出屏幕；不给时滑动走过整个浮层。
- `dragToDismiss`：朝来的那条边拖，内容跟手，放得够远（75 点）或朝那边甩就关闭；反方向拖只拉伸一点再弹回。模态浮层在任何位置都接拖动；非模态的只在内容上接，扫 24 点就关闭。
- `onDragOffsetChange(offset)`：内容朝它的边被拖了多远，反向拉伸时为负。

```tsx
<GlassOverlay open={this.viewModel.open} onDismiss={this.viewModel.onDismiss} placement="bottom" transition="slide" dragToDismiss>
  <LiquidGlass {...GlassMaterials.sheet} glassTint={theme.panelTint} width="100%" height={320} />
</GlassOverlay>;
```

要点：浮层跟随 `open`，要它有进出动画，就在 `animate(GlassMotion.open | GlassMotion.dismiss, ...)` 里改 `open`；把它放在要盖住的元素的最后一个子元素；它一直挂着（关闭时也在树里），这样才能做退出动画。

### 建在 `GlassOverlay` 上的表面，与 `GlassAction`

下面五个是 `GlassOverlay` 加上各自的玻璃：库管样子，应用只给内容和接线。它们都跟随 `open`（在 `animate` 里改它才有进出动画），都像 `GlassOverlay` 那样放在要盖住的元素的最后，都接受 `glassMaterial` 与 `theme`。库里没有任何文字：标题、按钮上的字都由应用给。

`GlassAction` 是其中三个共用的“一个可选的动作”：`{ title, role?, icon?, enabled?, onTap }`。表面决定怎么画它：对话框画成按钮，操作列表画成行，提示条画成小胶囊。动作自己不关闭表面：要关，在 `onTap` 里关。

### `GlassAlert`、`GlassAlertViewModel`、`GlassAction`

屏幕中央问一件事的对话框，屏幕压暗。字段：`open`、`onDismiss`（点对话框以外）、`title`、`message`（若干行，每行居中）、`actions`（`GlassAction[]`，并排平分；取消的放第一个）、`width`（默认 300，不超过屏幕）、`height`（默认随内容）。

```tsx
<GlassAlert
  open={this.state.asking}
  onDismiss={this.onCancel}
  title="删除这张照片？"
  message={['删除后无法恢复']}
  actions={[
    { title: '取消', onTap: this.onCancel },
    { title: '删除', role: 'destructive', onTap: this.onDelete },
  ]}
/>;
```

### `GlassActionSheet`、`GlassActionSheetViewModel`

从底边升起的操作列表，下面一个取消胶囊，屏幕压暗。字段：`open`、`onDismiss`（取消胶囊与点外面）、`title`（列表上方的一行，可不给）、`actions`（`GlassAction[]`，一行一个，居中；`icon` 也会画）、`cancelLabel`（必填）、`bottomInset`（系统盖住的底部条的高度）。

### `GlassSheet`、`GlassSheetViewModel`

从底边升起、装给它的内容的面板，顶上一个抓手。向下拖一比一跟手，拖得够远或甩下去就关闭；向上拉有阻尼；它的模糊与折射随拖走而淡出。字段：`open`、`onDismiss`、`height`（系统条以上的高度，含内边距与抓手）、`bottomInset`（面板穿过它）、子元素（在抓手下排成一列）。

```tsx
<GlassSheet open={this.state.open} onDismiss={this.onClose} height={236} bottomInset={insets.bottom}>
  <label {...GLASS_METRICS.type.headline} value="材质" color={theme.primaryText} />
  …
</GlassSheet>;
```

### `GlassBanner`、`GlassBannerViewModel`

从屏幕上方落下的一条消息，不占屏幕：下面的界面照常使用，点一下它就回去。字段：`open`、`onDismiss`（被点时，或被向上扫走时）、`title`、`message`（标题下的一行）、`icon`（画在一个圆形凹陷里，凹陷取 `role` 的颜色；不给就没有凹陷）、`role`（默认 `accent`；事情办成了用 `positive`）、`top`（显示时的上边距，让开系统界面）。

### `GlassToast`、`GlassToastViewModel`

从底边升起、报告一件事的胶囊，不占屏幕。字段：`open`、`onDismiss`（被向下扫走时；不给就不接拖动）、`message`、`action`（`GlassAction`，消息后面的小胶囊，如“撤销”；角色默认 `accent`）、`bottom`（离屏幕底边多远，放在停靠栏或标签栏上方）。

要点：它不会自己离开，由拥有者在一段时间后或动作被选后关掉。消息区宽 180，提示条只说一件短事。外面有 `GlassKeyboardProvider` 时，屏幕键盘弹起，提示条改停在键盘和正在编辑的文本框之上。

### `GlassAnchor`、`GlassAnchorBounds`、`GlassAnchorSide`、`anchorOfTap`、`hangFrom`、`placeBeside`、`GlassAnchors`、`anchorsPresenting`、`resizeDismisses`

挂在别的元素上的表面（菜单、气泡）放在哪里。

- `GlassAnchor`：被挂元素的位置（`x`、`y`、`width`、`height`），用布局自己的坐标：自根的顶边和**起始边**量，从左到右的布局里是左边，从右到左的布局里是右边。元素被告知的位置（触摸的 `x`、`absoluteX`，`onLayout` 的帧）和它设置的位置（`left`）全都这样量，所以锚点从前者到后者不用换算（各个坐标空间见 [`docs/coordinates.md`](../docs/coordinates.md)）。`anchorOfTap(tap, size)` 由一次点击算出它：触摸在元素内和在根内的坐标之差是元素的原点，`size` 是元素 `onLayout` 报的尺寸。
- `hangFrom(anchor, width, height, bounds, gap)`：`width`×`height` 的表面挂在锚点下方、尾边对齐（从左到右的布局里是右边，从右到左的布局里是左边），只挪动到留在 `bounds`（`GlassAnchorBounds`：`width`、`height` 和要留的 `top`、`bottom`、`side` 边距）之内为止；下方放不下就挂到上方。返回 `{ left, top }`，给 `placement="free"` 的浮层里绝对定位的内容用。`left` 和锚点一样自起始边量，两种布局方向用同一套算术，不需要告诉它方向。浮层要盖满根，`bounds.width` 必须是浮层自己的宽度。
- `placeBeside(anchor, width, height, bounds, gap, side)`：表面立在锚点的一侧（`GlassAnchorSide`：`top`、`bottom`、`leading`、`trailing`）并与它居中对齐；那一侧放不下而对侧放得下时换到对侧。返回 `{ left, top, side }`。悬停提示用它。
- `GlassAnchors<Id>`、`anchorsPresenting(anchors, id, anchor)`：一组呈现各自上次呈现时的锚点。锚点从呈现起属于那次呈现，直到它再次被呈现：离场途中位置不变（不管后面又呈现了什么），不带锚点再呈现时不会沿用旧位置。应用把这张表放在状态里，呈现前用 `anchorsPresenting` 更新它。
- `resizeDismisses(open, anchored, previous, next)`：`GlassOverlay` 的 `anchored` 用的判断，第一次量到尺寸不算变化。

```tsx
const place = anchor === undefined ? undefined : hangFrom(anchor, MENU_WIDTH, MENU_HEIGHT, bounds, 8);
<GlassOverlay open={open} onDismiss={onDismiss} placement={place === undefined ? 'center' : 'free'} anchored={place !== undefined}>
  <LiquidGlass {...GlassMaterials.menu} position={place === undefined ? undefined : 'absolute'} left={place?.left} top={place?.top} width={MENU_WIDTH} />
</GlassOverlay>;
```

要点：锚点是点击那一刻量的，之后不会跟着元素走；所以挂着的浮层要给 `anchored`，尺寸一变就收起，而不是留在旧位置。不要把算出的位置存在组件字段里：它由锚点表和当前边界每次算出。

`GlassPager` 与 `GlassDeferred` 见第 13 节。

### `GlassCommandPalette`、`GlassCommandPaletteViewModel`、`GlassCommand`

应用能做的一切，一个搜索框就能找到：占据屏幕，一打开光标就在框里，下面按组列出符合的命令，最好的在前，回车执行高亮的那一条。字段：`open`、`onDismiss`（点外面、Escape、以及执行命令之前）、`commands`、`placeholder`（必填，也是读屏念的名字）、`emptyMessage`（必填，没有符合的命令时说的话）、`maxResults`（一次最多列几条，默认 50；其余的靠继续打字找到）、`top` / `bottom`（离屏幕上下边，默认 80 / 16）、`width` / `height`（默认 560×420，屏幕放不下就缩小）、`glassMaterial`、`theme`。

`GlassCommand` 是 `{ id, title, group?, icon?, detail?, keywords?, enabled?, onRun }`：`detail` 是行尾的次要文字（快捷键、当前值），`keywords` 是另外能找到它的词（同义词、别的语言的名字）。

```tsx
<GlassCommandPalette
  open={this.state.paletteOpen}
  onDismiss={this.onDismissPalette}
  commands={this.commands}
  placeholder="搜索命令"
  emptyMessage="没有这样的命令"
/>;
```

按键：打字筛选；上、下方向键移动高亮（光标在框里时也行），跳过停用的命令；结束编辑后 Home / End 到两端；回车执行；Escape 先结束编辑，再按一次关闭；Tab 走进列表，Enter 执行焦点环所在的那一行。

要点：
- 像别的浮层那样在 `animate` 里改 `open`，放在要盖住的元素的最后。每次打开都从空白开始。
- 先关闭再执行，所以命令里可以接着打开别的浮层。
- `commands` 换成另一个数组就重新排序，所以把它存成字段，不要每次渲染都新建。
- 文本框是面板玻璃上的凹陷，不是 `GlassTextField`（那个自己是玻璃）。外面有 `GlassKeyboardProvider` 时，面板收矮到屏幕键盘之上。

### `rankCommands`、`commandScore`、`GlassCommandGroup`、`placeCommands`、`GlassCommandPlace`

命令面板的查找，纯函数，别的可搜索的列表也能用：

- `rankCommands(commands, query, limit = 50)`：符合的命令里最好的 `limit` 条，分成 `GlassCommandGroup[]`（`{ title?, commands }`）。最好的命令所在的组排在最前，组内也是好的在前，一样好的保持给的顺序。查询为空时就是给的顺序。
- `commandScore(command, query)`：有多符合，越大越好；不符合是 `undefined`。查询按空格拆成词，每个词都要找到，顺序和大小写不论，在标题、关键词（计七成）或组名（计四成）里。一个词的好坏依次是：等于整个标题、是标题的开头、是某个词的开头、在词的中间、各字母依次散在标题里（要从一个词的开头起，如 `gb` 找到 Go Back）；中文每个字都算一个词的开头。
- `placeCommands(groups, headingHeight, rowStep)`：把各组排成一列之后每条命令的行顶在哪（`GlassCommandPlace`，`{ command, top }`）。

### `GlassMenuButton`、`GlassMenuButtonViewModel`、`GlassMenuItem`、`GlassMenuHost`、`GlassMenuHostViewModel`、`GlassMenuStore`、`GlassMenuProvider`、`GlassMenuPresentation`、`GlassMenuFace`

圆玻璃按钮，点开时**按钮自己的那块玻璃长成菜单**，关闭时原路收回成按钮。`GlassMenuButton` 的字段：`icon`、`accessibilityLabel`（必填）、`items`（`GlassMenuItem[]`：`{ title, icon?, detail?, role?, selected?, enabled?, onTap }`）、`size`（默认 44）、`enabled`、`glassMaterial`、`theme`。选了一项就先关菜单再调它的 `onTap`；没有项时点了不打开。

```tsx
<GlassMenuButton icon="plus" accessibilityLabel="添加" items={this.items} />;
```

和 `GlassSelect` 一样，菜单由根上的宿主画，各一次：`GlassMenuStore`（一个应用一个）、`GlassMenuProvider`、根的最后放一个 `GlassMenuHost`（`top` / `bottom` / `side` 同 `GlassSelectHost`）。

要点：

- 玻璃只有一块。菜单在外面时按钮不画自己；它回到按钮的样子后（动画走完）仓库的值才变回 `undefined`，按钮再出现。
- 菜单盖住按钮的位置，一个角与按钮的同一个角重合，向有空间的一侧长（`growFrom`）；放不下全部项时菜单里滚动。
- 尺寸、圆角、内容缩放、清晰度走同一根弹簧（`GlassMotion.grow` / `shrink`），所以任何时刻内容都与玻璃同宽。圆角从远大于按钮半径的值出发，中途玻璃比两头都圆，先鼓起来再成为卡片。
- 图标随玻璃放大并失焦淡出，各行从失焦到清晰，用的是元素的 `contentBlur`。

### `GlassPopover`、`GlassPopoverViewModel`、`GlassPopoverAnchorOrigin`

从按钮一角长出来的玻璃气泡，装给它的内容，关闭时缩回那个角。必填 `open` 和 `width`。其余字段：`anchorOrigin`（从哪个角长，`GlassPopoverAnchorOrigin`，默认 `bottom-left`）、`borderRadius`、`pageKey` / `pageDirection`（打开时换了 `pageKey`，里面的内容朝这个方向滑动着换掉，外壳不动）、`onClosed`（缩回去之后）、`glassMaterial`、`dark`、`theme`。

```tsx
<GlassPopover open={this.state.open} width={220} anchorOrigin="bottom-left" onClosed={this.onClosed}>
  <GlassMenuRow title="复制" icon="layers" onTap={this.onCopy} />
</GlassPopover>;
```

要点：它画在写它的地方，位置由外面的元素定，也不管点外面关闭；一列命令用 `GlassMenuButton`。它自己带动画，所以改 `open` 用普通的 `setState`，不要再包 `animate`。

### `GlassMatchedPortal`、`GlassMatchedPortalViewModel`、`MatchedPortalFrame`、`GlassGeometryNamespace`

同一个元素从一处飞到另一处，如消息从输入框飞进对话、缩略图飞成大图。目的地就算还在滚动，也会落准。

- `GlassGeometryNamespace`（一个 `GlassStore<GeometryNamespaceSnapshot>`）：目的地用 `reportAnchor(id, anchor)` 说自己此刻在哪（`MatchedAnchor`：`GlassAnchor` 加 `radius`），销毁时 `clearAnchor(id)`；`launch(request)` 起飞（`MatchedFlightRequest`：`id`、`from`、`payload`，可选 `fallbackTarget`、`initialVelocity`、`waypoints`（`MatchedWaypoint[]`，先经过的几处）、`spring`、`mergeGroup`、`maxDurationMs`）；`isInFlight(id)` 为真时目的地占着位置而不显示；还有 `activeFlights()`（`ActiveMatchedFlight[]`）、`complete`、`clearAllFlights`。
- `GlassMatchedPortal`：画正在飞的元素的那一层。字段：`namespace`、`renderFlight(frame)`（`MatchedPortalFrame`：`flight`、此刻的 `rect`、`inWaypoints`、`progress`）、`reducedMotion`。

```tsx
this.places.launch({ id: message.id, from: composerRect, payload: message });
// onRender 里，放在两处之上：
<GlassMatchedPortal namespace={this.places} renderFlight={this.renderFlight} />;
```

要点：所有位置都用传送层所在元素的坐标。起飞和落地时命名空间会通知，目的地要订阅它才知道何时再显示。系统设了减弱动态效果时不飞，直接到位。

弹簧也能单独用：`createRectSpring(anchor, velocity?)` 得到 `RectSpringState`，每帧 `stepRectSpring(state, target, dt, config?)`，到 `rectSpringSettled(state, target, config?)` 为止。`config` 是 `MatchedSpringConfig`：默认 `MATCHED_SPRING_LIQUID`，要更利落用 `MATCHED_SPRING_SNAPPY`。

### `GlassSelectHost`、`GlassSelectHostViewModel`、`GlassSelectStore`、`GlassSelectProvider`、`GlassSelectPresentation`、`GlassSelectSource`、`selectListHeight`

`GlassSelect` 的列表显示在哪。整个应用一个 `GlassSelectHost`，在 `GlassSelectProvider` 里面，作为铺满根的那个元素的（除焦点环外）最后一个子元素。字段：`top` / `bottom` / `side`（列表离屏幕各边至少多远，默认 0 / 0 / 16；有停靠栏就把它算进 `bottom`）、`glassMaterial`、`theme`。没有列表打开时不接触摸。

`GlassSelectStore` 是一个 `GlassStore<GlassSelectPresentation | undefined>`，装着打开着的（或正在离场的）那一列：属于哪个选择框（`source`，一个 `GlassSelectSource`）、`anchor`、`options`、`value`、`highlighted`、`open`，以及每次打开都不同的 `serial`。同一时刻只有一列开着，所以一个应用一个。它打开时把自己放上 `glassKeys` 的栈顶，关闭时取下。`present(source, anchor, options, value)` 打开，`update` 跟上选项的变化，`choose(index)` 选中并关闭，`highlight(index)`、`dismiss(source?)`、`isOpenFor(source)`。`GlassSelect` 已经用好了它；自己写一个样子不同的字段（比如工具栏里的图标）时，实现 `GlassSelectSource` 并调 `present` 就能用同一个列表。

`selectListHeight(content, anchor, bounds, gap)`：内容高 `content` 的列表挂在 `anchor` 旁边时的高度，两边都放不下时是较宽裕那边的空间。

### `GlassPanelHost`、`GlassPanelHostViewModel`、`GlassPanelStore`、`GlassPanelProvider`、`GlassPanelPresentation`、`GlassPanelSource`、`GlassPanelOpener`

`GlassColorWell` 和 `GlassDateField` 的面板显示在哪。和 `GlassSelect` 的列表一样各一个：应用创建一个 `GlassPanelStore`，用 `GlassPanelProvider` 提供，在根的最后放一个 `GlassPanelHost`（`top` / `bottom` / `side`，默认 0 / 0 / 12，另有 `glassMaterial`、`theme`）。没有提供时字段照样显示，但打不开。

```tsx
<GlassPanelProvider value={this.panelStore}>
  <view width="100%" height="100%">
    <Page />
    <GlassPanelHost top={insets.top} bottom={insets.bottom} />
  </view>
</GlassPanelProvider>;
```

面板挂在控件下面，下面放不下就在上面；屏幕太矮时里面滚动；键盘上来时整块让开；屏幕改变大小时关上。

自己写的控件也能用它：实现 `GlassPanelSource`（`panelSize()` 说内容多大，`renderPanel(theme)` 画内容），交给一个 `GlassPanelOpener` 字段，把它的 `onLayout`、`onTap` 给按钮，在 `onViewModelUpdate` 里调 `changed(enabled)`。控件销毁或所在的部分离开时面板自己关上。`GlassPanelPresentation` 是仓库里的值：哪个控件、挂在哪、开没开。

### `GlassTooltip`、`GlassTooltipViewModel`

给里面的控件一句话，说它做什么：鼠标或笔在上面停半秒就出来，接着移到旁边的控件上立刻换成那一句；手指长按也出来，松手后留一会儿，那次松手不算点击。按下控件、离开、所在的页走了，它就收起。字段：`text`（空字符串不显示）、`shortcut`（后面用次要文字写的快捷键）、`side`（默认 `top`，放不下换对侧），以及视图的全部属性——它是一个和控件一样大的 `<view>`，外边距写在它上面。

```tsx
<GlassTooltip text="搜索" shortcut="⌘K">
  <GlassIconButton icon="search" onTap={this.onSearch} accessibilityLabel="搜索" />
</GlassTooltip>;
```

要点：它只给眼睛看，读屏听不到；没有文字的控件照样要给 `accessibilityLabel`。停用的控件也有提示，正好用来说为什么不能用。别把必须知道的事只写在提示里。

### `GlassTooltipHost`、`GlassTooltipHostViewModel`、`GlassTooltipStore`、`GlassTooltipProvider`、`GlassTooltipPresentation`、`GlassTooltipContent`、`GlassTooltipTrigger`

提示显示在哪。应用创建一个 `GlassTooltipStore`，用 `GlassTooltipProvider` 提供，在根的最后放一个 `GlassTooltipHost`（`top` / `bottom` / `side`，默认 0 / 0 / 12，另有 `glassMaterial`、`theme`）。它不接触摸。没有提供时控件照常工作，只是没有提示。

自己的控件要带提示、又不能多包一层元素时（如侧边栏的项，它们必须是同一个父元素的子元素），存一个 `GlassTooltipTrigger` 字段：用 `GlassHoverScopeProvider` 把它放在可按的元素外面，把 `touch` 展开到那个元素上，在 `onViewModelUpdate` 里调 `changed()`。`GlassTooltipContent` 是一句提示的内容，`GlassTooltipPresentation` 是仓库里的值。

### `GlassRefreshScroll`、`GlassRefreshScrollViewModel`

纵向滚动，在顶上继续往下拉就刷新。字段：`refreshing`（应用持有）、`onRefresh()`（拉够了松手）、`refreshingLabel`（读屏说正在做什么）、`enabled`（否则就是普通滚动）、`onScroll(offset)`、`width`、`height`（不给就占满父元素剩下的高度）、`paddingTop`、`paddingBottom`、`theme`。

```tsx
<GlassRefreshScroll refreshing={this.state.loading} onRefresh={this.onLoad} refreshingLabel="正在刷新">
  {rows}
</GlassRefreshScroll>;
```

拉动时只有箭头重新渲染，内容不动。放在另一个会滚动的页面里时，页面自己到顶之后拖动才轮到它，所以它适合做页面本身的滚动，不适合做页面里的一小块。鼠标滚轮和键盘到顶就停，桌面上要另给一个刷新按钮。

### `GlassDisclosure`、`GlassDisclosureViewModel`

展开与收起的一段内容：展开时先量出内容的自然高度，再用弹簧把高度走过去；停住后高度放开，里面还能再展开别的。必填 `open`，内容写成子元素；收起后内容不在树里。可选：`spring`（默认 `DEFAULT_DISCLOSURE_SPRING`）、`slideOffset`（收起时内容上移多少，默认 -6）、`resetKey`（变了就直接到位、不走动画，用于被复用的列表行）、`onPhaseChange(phase)`。

```tsx
<GlassDisclosure open={this.state.open}>
  <label {...GLASS_METRICS.type.body} value="细节" color={theme.primaryText} />
</GlassDisclosure>;
```

它处在 `GlassDisclosurePhase` 的五个阶段之一：`closed`、`measuring`、`anchoring`、`animating`、`open`。途中又改了主意时下一步怎么走，由纯函数 `transitionDisclosureOnToggle(phase, open, lastHeight)`（→ `GlassDisclosureTransition`）决定，在不含 JSX 的 `GlassDisclosurePhase.ts` 里。

## 8. 主题

### 模型

主题分两步：**种子（seed）→ 求解出的令牌（tokens）**。

- `GlassThemeSeed` 是一个主题与另一个的全部区别：`isLight`、`wallpaper`（九个 `#RRGGBB`，自左上逐行）、`accent`、可选的 `surface`（深色主题玻璃的色调色；不给时取壁纸模糊后的颜色、压到卡片的深度。浅色主题的玻璃总是中性的奶白，不看这个值）。
- `makeGlassTheme(seed)` 由种子求出 `GlassTheme` 的每个令牌。每个令牌从“好看”的起点出发（例如卡片色调的不透明度 0.44），只在对比度不够时才往更深、更实的方向移动，移到刚好达标为止。

**渲染模型。** 对比度不是在令牌之间量，而是在渲染器真正显示的颜色之间量（`GlassColor.ts`）：

- `renderedOver(前景, 背景)`：半透明色在不透明背景上显示成什么，按前景的 alpha 在**线性光**里混合（不是 sRGB 数值的混合）。
- `glassOver(tint, backdrop)`：带色调的玻璃在它模糊的背景上显示成什么：背景与色调在显示值里按色调的透明度混合，渲染器无论场景怎么混合都这样画液态玻璃。边、倒角和顶部光泽不算在内，它们提亮的是边缘，不是文字所在的面。
- `contrast(a, b)`：两个不透明色**呈现后**的 WCAG 对比度。以标准范围呈现一帧时，线性 0.88 以上会被压缩，白色标签显示为约 `#F4F4F4`；对比度在那之后量。

壁纸有两个背景：`middle` 是它整体模糊成的颜色，边界类的对比度对它求解；`hardest` 是它与文字作对的一端（深色壁纸最亮的三个点、浅色壁纸最暗的三个点，模糊后），文字对它求解，所以在任何卡片大小的区域上都成立。`glassBackdrops(seed)` 返回这两个颜色。

### `GLASS_CONTRAST`：对比度下限

| 键 | 值 | 管什么 |
|---|---|---|
| `text` | 4.5 | 正文及更小的文字，不论角色 |
| `label` | 3 | 自身颜色填充上的粗体标签或图标 |
| `boundary` | 3 | 显示控件在哪里、处于什么状态的边：轨、填充、旋钮 |
| `step` | 1.12 | 凹陷相对所在表面：看得见，仅此而已 |
| `raised` | 1.45 | 控件填充相对它所立的表面 |
| `hover` | 1.1 | 控件在鼠标下变了多少：蒙层相对卡片，凹陷、色调、填充相对它自己静止时。指针一到就看得出（明度 L* 上约三级；1.06 时不到两级，实测看不出来），又不到 `step`，不会被当成一块凹陷 |
| `tinted` | 1.8 | 浅色底上的选中胶囊（亮底上的着色玻璃达不到 `boundary` 还保持通透；色相也在区分它） |
| `ghost` | 1.5 | 页面上的大形状透过带文字的面板最多能显出多少（上限，不是下限） |
| `disabled` | 2 | 停用控件的内容相对它所在的表面：认得出，并且看得出是停用的。低于 `label`，因为不要求一眼读出 |
| `dimmed` | 1.25 | 停用内容比次要文字低多少：同一表面上两者对比度之比不小于它，免得被当成次要文字 |

求解时每个令牌比下限多留 0.06，舍入 alpha 或通道值不会把它拉回线下。

### `GLASS_DIMMING`：压暗的目标

压暗不是对比度，是页面在遮罩后面保留多少**明度**（`lightness(hex)`：呈现后的 CIE L*，0 到 100，等步长看起来等距）：

| 键 | 值 | 管什么 |
|---|---|---|
| `modal` | 0.68 | 提示框、菜单、选择器后面：页面退后，但还是那一页 |
| `sheet` | 0.76 | 面板、侧栏后面：页面仍然在读 |

遮罩的 alpha 不等于这个数：引擎在线性光里混合，黑 0.32 只让卡片保留约 0.82 的明度，而不是按 sRGB 数值混合时的 0.68。所以每个主题的 `modalScrim` / `sheetScrim` 都对着它自己的卡片求解（深色主题约 0.45 到 0.54 / 0.36 到 0.42，浅色约 0.62 / 0.50）。审计还检查面板后的页面文字仍达到 `text`，以及面板在压暗后的页面上显示的最亮、最暗两端。

### `GlassTheme`：全部令牌

| 令牌 | 含义 |
|---|---|
| `isLight` | 控件后面的壁纸是否为浅色 |
| `wallpaper` | 壁纸网格渐变的九个控制色，`MeshGradient.meshColors` 要的形式 |
| `primaryText` | 主文字 |
| `secondaryText` | 次要文字：主文字色加 alpha，在每个放文字的表面上都达到 `text` |
| `disabledOpacity` | 停用控件的内容（标签、图标、填充、旋钮）画成多不透明，一个数。起点 0.38；主文字在这个不透明度下，在每个放控件的表面上达到 `disabled`，并比次要文字低 `dimmed`。深色主题就是 0.38；浅色主题要更高（库的浅色主题 0.588），因为引擎在线性光里混合，亮底上半透明的深色远比 alpha 说的弱 |
| `surfaceTint` | 大块玻璃表面（卡片）的色调 |
| `trackFill` | 凹陷轨道的填充：分段控件、数值条的空白部分 |
| `railFill` | 旋钮骑着的细轨的填充，也是关着的开关的填充；它显示这种控件在哪里 |
| `controlFill` | 扁平次要控件（如步进按钮）的填充 |
| `controlTint` | 自己就是玻璃的次要控件的色调：玻璃按钮、壁纸上的胶囊 |
| `surfaceTintHover` / `chromeTintHover` | `surfaceTint`、`chromeTint` 做成的控件（未选中的 `GlassChip`、中性的 `GlassIconButton`）在鼠标悬停时的色调，解法同 `controlTintHover` |
| `controlTintHover` | 同上，鼠标悬停时：颜色从卡片再抬起一步（深色玻璃上更亮，浅色玻璃上更暗），相对静止时在壁纸上、卡片上都达到 `hover`，主文字仍达到 `text` |
| `trackTint` | 自己就是玻璃的凹陷轨道的色调，在壁纸上而不在卡片上 |
| `platterFill` | 画在玻璃表面上的凹陷（磁贴、按键）的填充 |
| `platterPressedFill` | 同上，按着时（手指或鼠标同一个值）：静止加 0.14，浅色加 0.08，相对静止不低于 `press` |
| `platterHoverFill` | 同上，鼠标悬停时：静止与按着的正中间；悬停后再按下，其余由按压缩放表达 |
| `hoverWash` | 自己没有填充、或填充是主题没有求解过的颜色的可点元素（`GlassPressable`、带 `fillColor` 的 `GlassPlatter`）悬停时垫的一层黑：alpha 按主题求解，相对卡片在壁纸两端都达到 `hover` |
| `focusRing` | 键盘焦点环的颜色：强调色，往文字色移到在卡片、界面框架和玻璃所见的壁纸上都达到 `boundary` 为止；对壁纸最难的一端保 `tinted` |
| `selectionTint` | 凸起的玻璃选中胶囊的色调 |
| `selectionText` | 选中胶囊上的文字与图标 |
| `chromeTint` | 浮动界面框架（标签栏）的色调 |
| `panelTint` | 浮在页面上并带文字的面板的色调：面板、提示框、菜单、提示条 |
| `separator` | 同一表面上两样东西之间的细线 |
| `thumbFill` | 骑在轨道上的旋钮的填充（白色；它带 `knobShadow`，浅色表面上靠阴影显出来） |
| `knobShadow` | 旋钮（滑块拇指、开关旋钮）下的阴影，`boxShadow` 要的形式。起点是黑 0.24；浅色卡片上旋钮与卡片同色，阴影最浓处相对卡片要达到 `step`，不够才加深 |
| `lensTint` | 清澈放大水滴（`GlassMaterials.lens`）的色调：一层白，起点 0.12。深色卡片上它相对卡片达到 `step`（水滴靠它显出来），最多 0.3 以保持清澈；浅色卡片上任何提亮都显不出来，水滴靠边缘高光和折射 |
| `modalScrim` | 占据屏幕的浮层（提示框、菜单、选择器）后面的压暗。黑色，alpha 按主题求解：页面上的卡片在它后面保留 `GLASS_DIMMING.modal` 的明度 |
| `sheetScrim` | 面板、侧栏后面较轻的压暗，页面仍然可读：保留 `GLASS_DIMMING.sheet` 的明度 |
| `accent` | 开着的、选中的、主动作的颜色，作不透明填充。是种子的强调色，只移动到能从卡片上显出来为止 |
| `onAccent` | `accent` 填充上的文字与图标 |
| `accentHover` | `accent` 填充在鼠标悬停时：同一个颜色移开一步（相对静止时达到 `hover`），`onAccent` 在它上面仍达到 `label` |
| `accentText` | 强调色作为玻璃表面上的文字或图标色：数值、链接、选中行的标记。深色玻璃上比 `accent` 亮 |
| `accentTint` | 承载主动作或选中状态的玻璃的色调：突出按钮、选中的筛选项 |
| `onAccentTint` | `accentTint` 玻璃上的文字与图标。不总是 `onAccent`：浅色壁纸上半透明的强调色是粉彩，要配深色字 |
| `accentTintHover` | `accentTint` 玻璃在鼠标悬停时的色调：相对静止时在壁纸上、卡片上都达到 `hover`，`onAccentTint` 仍达到 `text`。方向见下面「悬停色怎么解」 |
| `accentTintRecess` | `accentTint` 玻璃上的凹陷的填充，如强调色卡片上的胶囊 |
| `accentWash` | 标出选中行的淡淡一层强调色；其上的文字仍是 `primaryText` 与 `secondaryText` |
| `focusTint` | 有焦点的、或几个里被选中的玻璃表面的色调：`surfaceTint` 上洗一层强调色 |
| `series` | 图表各组数据的颜色，六个不透明填充：强调色，然后是从卡片上显得出来、彼此分得开的几个色相。相邻的颜色相差更多（它们会挨着画），红绿色盲的人看到的也分得开；审计检查这三条。一组数据的颜色由它的位置定，和一共显示几组无关 |
| `destructive` / `onDestructive` | 删除或不可撤销的动作的颜色（不透明填充）及其上的文字。每个主题相同 |
| `destructiveText` | `destructive` 作为玻璃表面上的文字或图标色 |
| `destructiveTint` / `onDestructiveTint` | 承载破坏性动作的玻璃的色调，及其上的文字 |
| `destructiveHover` / `destructiveTintHover` | 破坏性的填充、色调在鼠标悬停时，解法同 `accentHover` / `accentTintHover` |
| `positive` / `onPositive` / `positiveText` / `positiveTint` / `onPositiveTint` | 顺利、就绪的颜色，同样五种形态。每个主题相同 |
| `positiveHover` / `positiveTintHover` | 同上两种悬停形态 |
| `warning` / `onWarning` / `warningText` / `warningTint` / `onWarningTint` | 需要注意的颜色，同样五种形态。每个主题相同 |
| `warningHover` / `warningTintHover` | 同上两种悬停形态 |

选色的口诀：**不透明填充**用 `accent` + `onAccent`；**玻璃**用 `accentTint` + `onAccentTint`；**玻璃表面上的彩色文字**用 `accentText`。三者不能混用，混用正是审计会抓到的错误。悬停时各换各的：填充换 `accentHover`，玻璃换 `accentTintHover`。

悬停色怎么解：压在另一块玻璃上的玻璃被引擎画成它的色调，光学上的变化在那里看不出来，能回应指针的只有色调本身；往上垫一层黑又会把深色字压到 `text` 以下。所以每个角色（连同中性的 `controlTint`、`surfaceTint`、`chromeTint`）各解一个悬停色调，每个不透明填充各解一个悬停填充：

1. 颜色往「从卡片抬起」的方向移（深色玻璃上变亮，浅色玻璃上向黑，和控件静止时从卡片抬起是同一个方向）。变亮先是保持色相与饱和度地加光，最强的通道已满、加不动了才掺白，因为掺白会把颜色洗淡。取刚好让它在每个画它的地方（壁纸中段与最难一端上的玻璃、卡片上）相对静止时达到 `hover` 的最小移动量；alpha 不动，玻璃一样通透。浅色玻璃上的彩色色调是粉彩，掺黑会发灰，所以那里先试「多一点它自己」：alpha 最多加 0.12 就够的（蓝、红这类深一些的颜色）用这个，颜色不变、只是更实；不够的（绿、橙这类亮色，和没有颜色可加的白）仍旧向黑移。
2. 这样移之后它上面的字达不到下限（色调是 `text`，填充是 `label`），就改往反方向移同样的一步：深色主题里配白字的红色、蓝色色调就是变暗的那一类。
3. 两个方向都不行的（白字下的纯黑色调），在仍算玻璃的范围内加大 alpha。

悬停只改色调（颜色，或上面说的那一点 alpha），不改任何别的光学量；静止时的令牌一个都没有因为它而变。

### `glassThemeOf(seed)`、`darkGlassTheme()`、`lightGlassTheme()`、`DARK_GLASS_SEED`、`LIGHT_GLASS_SEED`

`glassThemeOf(seed)`：该种子的主题，第一次问时才求解，之后每次都是同一个对象（按种子对象记）。给应用一直留着的种子用，比如一张主题目录：没显示过的主题不求解，两个条目用同一个种子对象就共用一个主题。种子之后不能再改；临时拼出来的种子（比如换了强调色的）交给 `makeGlassTheme`。

`darkGlassTheme()`、`lightGlassTheme()`：库自带的两个主题（系统蓝强调色），就是 `glassThemeOf(DARK_GLASS_SEED)` 和 `glassThemeOf(LIGHT_GLASS_SEED)`，同样到第一次用时才求解。`darkGlassTheme()` 是没有任何 `GlassThemeProvider` 时控件的兜底。目录里想要这两个主题，条目的种子直接用 `DARK_GLASS_SEED` / `LIGHT_GLASS_SEED`，不要抄一份值。

要点：求解一个主题在冷启动时要十几毫秒，所以不要在模块顶层调 `makeGlassTheme` 或 `glassThemeOf`；顶层只放种子。

### 深浅与跟随系统：`GlassThemePair`、`GLASS_THEME_PAIR`、`GlassThemeController`、`GlassAppearance`、`glassSystemDark`、`followSystemDark`

- `GlassThemePair`：一个主题的浅色与深色两个种子（`light`、`dark`）。应用提供的主题是一对，所以系统要哪一面都有。`GLASS_THEME_PAIR` 是库自带的那一对。
- `GlassAppearance`：`'system' | 'light' | 'dark'`，显示哪一面。
- `GlassThemeController(pair, appearance = 'system')`：决定显示哪个主题、哪一面。`store` 交给 `GlassThemeProvider`，只由它来设；`setPair(pair, animation?)` 换主题，`setAppearance(appearance, animation?)` 换面，`seed` 是正在显示的种子。`follow()` 开始跟随系统并返回停止它的函数，根组件在 `onCreate` 里登记；构造组件时还不能登记。
- `followSystemDark()` 让宿主把系统的深浅报告给 `glassSystemDark`（经 Valdi 的 `Device.observeDarkMode`）并返回它。宿主没有报告时是浅色。

```tsx
private readonly themes = new GlassThemeController(GLASS_THEME_PAIR);
// onCreate() { this.registerDisposable(this.themes.follow()); }
// <GlassThemeProvider value={this.themes.store}>
```

### `glassColor(tint, seed)`

某个 `GlassTheme` 玻璃色调在该种子的壁纸模糊色上显示成的不透明颜色：做不了玻璃的色样或预览用它。

### 提供主题：`GlassThemeStore`、`GlassThemeProvider`、`GlassThemeSource`

- `GlassThemeStore`：装着控件所用主题的仓库（默认 `darkGlassTheme()`）。应用创建一个、提供一次，主题变了就调 `set`。
- `GlassThemeProvider`：`<GlassThemeProvider value={store}>...</GlassThemeProvider>`，里面的每个玻璃控件都拿到主题。
- `GlassThemeSource`：控件一侧的读取器。控件把它存成字段，在 `onRender` 里调 `resolve(override?)`，得到「自己的 `theme` 属性 ?? 最近的 Provider ?? 深色主题」。

```tsx
class Badge extends Component<{ text: string; theme?: GlassTheme }> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const theme = this.themeSource.resolve(this.viewModel.theme);
    <label {...GLASS_METRICS.type.caption} value={this.viewModel.text} color={theme.secondaryText} />;
  }
}
```

要点：Provider 的 `value` 是仓库本身，应用存活期间必须是同一个对象，因为 Provider 的值一变，它里面的一切都会重建。换主题是 `store.set(theme)`，不是换一个仓库。要带动画，把动画交给 `set`（`store.set(theme, animation)`，见第 11 节）。

### 怎么加一个主题

1. 写一个 `GlassThemeSeed`（九个壁纸色、强调色、深浅），或用生成器从配方得到一个。
2. `makeGlassTheme(seed)` 得到主题；`store.set(theme)` 换上。
3. 在展馆里加一个常驻主题：往 `valdi_tsx_app/src/theme/themes.ts` 的 `GALLERY_THEMES` 加一条 `{ label, shortLabel, pair }` 或 `generated(名字, 两字短名, recipe)`。`valdi_tsx_app/test/GalleryThemes.spec.ts` 会自动审计它。
4. 手写 `GlassTheme`（不经 `makeGlassTheme`）也可以，但要自己用 `auditGlassTheme` 过一遍。

### 自动取色：`pickPicture`、`canPickPicture`、`findSourceColors`、`sourceColorsOf`、`themeRecipeOf`

- `pickPicture(onPicked)`：让人选一张自己的图片，给出 `<image>` 能显示的 URL，没选则为 `undefined`。选图界面由平台提供（宿主实现 `IHostPlatform::pickImage`）；`canPickPicture()` 为假的平台没有实现，不要显示入口。目前只有 Web 实现。
- `findSourceColors(picture, onColors)`：取出一张图片的主色（最多三个，最强的在前，色相各不相同）。`picture` 是 `<image>` 能显示的任何来源。加载与缩小都不在应用线程上做；返回取消函数，配合 `GlassTask.wait` 使用。加载失败时给出空数组。没有颜色的图片给出一个灰色。
- `sourceColorsOf(rgba, most = 3)`：同一算法的纯计算部分，输入是每像素四字节的像素。
- `themeRecipeOf(color, accent = color)`：由一个颜色得到主题配方，交给 `generateGlassThemePair` 就是深浅一对。灰色得到灰色主题。

```ts
this.reading.wait(done => findSourceColors(url, found => { colors = found; done(); }), () => {
  if (colors.length > 0) this.themes.setPair(generateGlassThemePair(themeRecipeOf(colors[0], colors[1])));
});
```

### 随机配方生成器：`generateGlassThemePair`、`generateGlassThemeSeed`、`GlassThemeRecipe`、`DEFAULT_THEME_RECIPE`

`generateGlassThemePair(recipe)` 由配方生成深浅一对种子，两面色相与布局相同；`generateGlassThemeSeed(recipe, isLight)` 只生成其中一面。`GlassThemeRecipe` 的字段：`seed`（整数；同一个数给出同一个主题）、`hueSpread`（0 到 1：色相可以散多开，0 是单色相，1 是色轮任意处）、`vividness`（0 柔和到 1 饱和）、`depth`（0 到 1：壁纸离本模式的极端多远、多靠近中间调）、可选的 `hue`（主色相，OKLCH 度数：30 红、70 橙、145 绿、200 青、265 蓝、330 品红）和 `accentHue`。`DEFAULT_THEME_RECIPE` 是邻近色相的配方（`hueSpread` 0.25、`vividness` 0.65、`depth` 0.4），不含 `seed`。

它固定了让主题好看的那部分，只把色相夹角留给随机：

- 颜色在 OKLCH 里选，色相、明度、彩度的等步长看起来相等。`oklchToHex(lightness, chroma, hue)` 转成 `#RRGGBB`；屏幕显示不了的颜色保持色相和明度，让出彩度。
- 三个色相：主色相、落在散度内某处的第二色相、靠近散度远端的“火花”，后两者在主色相的同一侧（哪一侧随机）。
- 面积很不均等：九个壁纸点里主色相占 5 个、第二色相 3 个、火花 1 个。壁纸从一个角流向对角，各色相按沿对角线的次序各占一片。
- 明度有结构：光聚在火花所在处并向外衰减，所以深色壁纸有近黑的角落和一片亮区。
- 彩度克制：面积最大的主色相最平静（0.85 倍），火花最饱和（1.25 倍）。
- 强调色默认取火花的色相，明度和彩度固定（深色主题 0.85 / 0.15，浅色 0.56 / 0.19）；卡片色调取主色相、OKLCH 明度 0.3。
- 即使配方指定了 `hue`，随机数仍照常抽取，所以种子的其余选择不变。

```tsx
const pair = generateGlassThemePair({ ...DEFAULT_THEME_RECIPE, seed: 42 });
this.themes.setPair(pair);
```

### 审计：`auditGlassTheme`、`GlassThemeCheck`

`auditGlassTheme(theme, seed)` 只凭令牌把主题放在一起的每一对颜色重新量一遍，返回 `GlassThemeCheck[]`：`pair`（什么画在什么上）、`backdrop`（`'middle' | 'hardest'`）、`foreground`、`ground`（两个渲染后的颜色）、`contrast`、`floor`、`passes`。因为它不用求解过程里的中间量，手写的主题也能判。

它量的是：停用内容在每个放控件的表面上（下限 `disabled`）以及相对次要文字（上限）；各种文字在卡片、平台、轨道、界面框架、面板（最亮与最暗两种）、控件、强调色薄层、聚焦的文本框上；四种彩色文字在各表面上；`on*Tint` 在各自色调上（壁纸上与卡片上各一次）；`on*` 在各自不透明填充上；悬停的蒙层相对卡片、悬停的凹陷相对静止的凹陷、按下的凹陷相对悬停的凹陷（都是 `hover`）；七个悬停色调各自相对静止的色调（壁纸上与卡片上各一次，`hover`）及其上的文字（`text`）；四个悬停填充相对静止的填充（`hover`）及其上的 `on*`（`label`）；选中胶囊的文字与胶囊相对轨道、界面框架的边界；关着的开关、拇指对轨、轨对卡片、强调色填充对卡片与轨道、平台 / 轨道 / 控件 / 细线对卡片；以及页面大形状透过面板的鬼影不超过 `ghost`。

规格保证的（`glass_kit/test/GlassTheme.spec.ts`、`valdi_tsx_app/test/GalleryThemes.spec.ts`）：

- 库的深色、浅色主题每一对都通过；
- 200 个生成的主题每一对都通过；
- 库的深浅两个种子换成八种强调色（展馆的六个色样，加纯白和纯黑）后每一对仍通过；
- 玻璃保持通透：库的两个主题的卡片色调 alpha 是 0.44，200 个生成主题里卡片色调不超过 0.8、强调色调不超过 0.86；
- 粉彩色调配深色字、深色调配白字；
- 渲染模型的预测与渲染器一致，且不是 sRGB 数值的混合；
- 展馆目录里的六个主题，深浅两面每一对都通过。

### 颜色运算（`GlassColor.ts`）

颜色是 `#RRGGBB` 字符串，半透明色是 `rgba(r,g,b,a)` 字符串。

| 符号 | 作用 |
|---|---|
| `renderedOver(foreground, background)` | 前景画在不透明背景上显示成的颜色（线性光混合） |
| `glassOver(tint, backdrop)` | 带色调的玻璃在它模糊的背景上显示成的颜色 |
| `contrast(a, b)` | 两个不透明色呈现后的 WCAG 对比度，1 到 21 |
| `luminance(hex)` | WCAG 相对亮度，0 到 1 |
| `lightness(hex)` | 呈现后的明度（CIE L*），0 到 100；压暗用它量 |
| `readableOn(hex, floor = 3)` | 该填充上的文字色：白色达到 `floor` 就用白，否则用 `INK`。`hex` 是渲染后的填充；半透明玻璃要先传它的 `renderedOver` 合成色，而不是色调 |
| `INK` | 白字读不出时用的深色墨（`#10131A`，近黑而非纯黑） |
| `mixColors(from, to, amount)` | 在线性光里从 `from` 向 `to` 混合 `amount`（0 到 1） |
| `blurredColor(colors)` | 这些颜色模糊成的颜色：线性光里的均值，即玻璃的模糊取到的 |
| `averageColor(colors)` | 这些颜色的平均（sRGB 数值上的） |
| `shade(hex, factor)` | 亮度乘以 `factor`，小于 1 变暗，色相不变 |
| `withAlpha(hex, alpha)` | 该颜色在给定 alpha 下的 `rgba()` 字符串 |
| `opaque(color)` | 颜色的不透明部分，`#RRGGBB` |
| `rgbNumber(hex)` | 网格渐变要的 `0xRRGGBB` 数 |
| `oklchOf(color)`、`oklchToHex(lightness, chroma, hue)` | 颜色与 OKLCH（`Oklch`：明度 0 到 1、彩度、色相度数）互转。要让一个颜色变亮或变暗又还是它自己，移动它的 `lightness`，不要掺白。屏幕显示不了的颜色保持色相和明度，让出彩度 |

## 9. 尺寸（metrics）

所有尺寸由四个基数推出，不写散落的数字。

### `GlassMetricsBase`、`DEFAULT_METRICS_BASE`、`makeGlassMetrics`、`GLASS_METRICS`、`GlassMetrics`

`GlassMetricsBase`：`unit`（间距单位，每个内边距、间隙、控件高度都是它的整数倍）、`cardRadius`（内容卡片的圆角，其余圆角由它推出）、`typeSize`（正文字号，其余字号是它的固定级差）、`minRadius`（嵌套表面的最小圆角）。`DEFAULT_METRICS_BASE` 是 `{ unit: 4, cardRadius: 24, typeSize: 13, minRadius: 6 }`。

`makeGlassMetrics(base)` 推出整套 `GlassMetrics`；`GLASS_METRICS` 是用默认基数推出的那一套，库的控件用它绘制，应用用它布局。换一种密度就是换一组基数：`makeGlassMetrics({ ...DEFAULT_METRICS_BASE, unit: 5 })`（库的控件仍用 `GLASS_METRICS`）。

默认基数下的取值：

| 组 | 角色 | 值（点） | 用在 |
|---|---|---|---|
| `space(n)` | | `n × 4` | 表里没有的间距 |
| `spacing` | `cardPadding` | 12 | 内容卡片的内边距 |
| | `tilePadding` | 12 | 磁贴的内边距；胶囊或行两端的内边距 |
| | `menuPadding` | 12 | 菜单的内边距 |
| | `panelPadding` | 20 | 对话框、面板、推入页的内边距 |
| | `cardGap` | 12 | 页面上叠放的卡片之间 |
| | `gap` | 8 | 同组邻居之间：磁贴、筛选项、按键、列表的行 |
| | `rowGap` | 4 | 菜单的行之间；图标与它的标签之间 |
| `radius` | `card` | 24 | 内容卡片 |
| | `panel` | 28 | 浮在页面上的面板（提示框、面板、菜单、气泡） |
| | `tile` | 20 | 立在壁纸上的一排玻璃磁贴 |
| | `row` | 16 | 面板里的行或选项：与面板在菜单内边距处同心 |
| | `inset` | 12 | 卡片里的磁贴或行：与卡片在卡片内边距处同心 |
| | `well` | 8 | 图标井 |
| `height` | `control` | 44 | 控件，或装一个控件的行：按钮、滑块、选项 |
| | `bar` | 48 | 浮动的栏或装一行字的胶囊：标签栏、提示条 |
| | `menuRow` | 40 | 菜单行 |
| | `compact` | 36 | 紧凑控件，如步进按钮 |
| | `pill` | 28 | 小胶囊按钮 |
| | `tile` | 68 | 带标题和副标题的触发磁贴 |
| | `well` | 28 | 图标井（正方形） |
| | `touch` | 44 | 触摸目标在任一方向上的最小尺寸 |
| `bar` | `slider` | 28 | 手指拖的条：整个厚度都是把手 |
| | `gauge` | 12 | 只显示数值的条：仪表、进度条 |
| | `rail` | 8 | 旋钮骑着的轨 |
| `type` | `headline` | 17 粗 / 行高 24 | 面板、对话框的标题 |
| | `input` | 15 / 22 | 文本框里输入的文字 |
| | `title` | 14 粗 / 20 | 卡片或磁贴的标题；按钮的标签 |
| | `item` | 14 / 20 | 菜单或侧栏里未选中的项 |
| | `body`、`bodyStrong` | 13 / 18 | 正文与数值 |
| | `label`、`labelStrong` | 12 / 16 | 行或面板的次要文字；粗体是小胶囊按钮的标签 |
| | `caption`、`captionStrong` | 11 / 16 | 标题下的副标题；粗体是分节标题 |

怎么选：先按**角色**找（“这是卡片里的磁贴” → `radius.inset`、`spacing.tilePadding`），表里没有的间距用 `space(n)`，不要写裸数字。

### `GLASS_CONTROL_SIZES`：只有一种尺寸的控件

只画一种尺寸的控件把自己的尺寸放在这里，应用给它留位置或与它对齐时用它，不要抄数字：`GLASS_CONTROL_SIZES.textField.height`、`.tabBar.height`、`.toggle.width` / `.height`、`.segmentedControl.height`。

| 控件 | 字段 | 值 | 在刻度上吗 |
|---|---|---|---|
| `toggle` | `width` | 52 | 是，13 个单位 |
| | `pressedKnobWidth` | 32 | 是，8 个单位 |
| | `height` | 30 | **否**（7.5 个单位） |
| | `knobInset` | 2 | **否**（半个单位）；旋钮因此是 26 |
| `tabBar` | `height` | 48 | 是，`height.bar` |
| | `padding` | 4 | 是，1 个单位 |
| | `lens` | 38 | **否**（9.5 个单位） |
| `textField` | `height` | 50 | **否**（12.5 个单位） |
| | `paddingLeading` / `paddingTrailing` | 18 / 10 | **否**（4.5 / 2.5 个单位） |
| `segmentedControl` | `height` | 40 | 是，`height.menuRow` |
| | `inset` | 3 | **否**（四分之三个单位） |
| `actionSheet` | `cancelHeight` | 54 | **否**（13.5 个单位） |
| `sheet` | `margin` / `grabberWidth` | 12 / 44 | 是，3 / 11 个单位 |
| | `grabberHeight` / `grabberGap` | 5 / 14 | **否**（1.25 / 3.5 个单位） |

**不在刻度上的值是待定的，不是新的规则。** 它们是这些控件在有刻度之前的尺寸，为了不改动任何像素原样留着，集中写在这一个地方；往哪边靠由设计决定：

| 值 | 现在 | 刻度上的邻居（差） | 靠过去会怎样 |
|---|---|---|---|
| 开关高 | 30 | 28（−2）、32（+2） | 28 就是 `height.pill`，旋钮 24 |
| 开关旋钮内缩 | 2 | 4（+2） | 旋钮再小 4 点；或把“半个单位”定为描边类的合法尺寸 |
| 标签栏透镜高 | 38 | 40（+2）、36（−2） | 40 正好填满去掉内边距的栏，与栏同心 |
| 文本框高 | 50 | 48（−2）、52（+2） | 48 就是 `height.bar` |
| 文本框前 / 后内边距 | 18 / 10 | 16 或 20 / 8 或 12（各 ±2） | 后内边距 10 若改成 (高 − `height.pill`) / 2，附件与胶囊同心 |
| 分段控件内缩 | 3 | 4（+1） | 选中胶囊每边小 1 点 |
| 操作列表的取消胶囊高 | 54 | 52（−2）、56（+2） | 52 是 13 个单位 |
| 面板抓手高 / 下方间距 | 5 / 14 | 4（−1）/ 12 或 16（∓2） | 4 与 12 都在刻度上 |

`glass_kit/test/GlassMetrics.spec.ts` 钉住这张表：新出现一个不在刻度上的尺寸，或者表里的某个值变了，规格就失败。

### `GlassTextStyle`、`textStyle`、`lineHeight`

`GlassTextStyle` 是 `{ font, height }`，展开到标签上：`<label {...GLASS_METRICS.type.title} value="..." />`。`textStyle(fontSize, bold?)` 给出系统字体在该字号下的字体与行框；`lineHeight(fontSize)` 是行框高度：字号的 1.4 倍，取偶数点。

### `concentricRadius`、`pillRadius`

`concentricRadius(outerRadius, padding, minRadius?)`：在半径为 `outerRadius` 的表面里内缩 `padding` 的表面的圆角，使两条边绕过拐角时保持平行（`max(outer - padding, minRadius)`）。`pillRadius(height)`：把高为 `height` 的表面变成胶囊的圆角（`height / 2`）。

```tsx
<LiquidGlass {...GlassMaterials.card} borderRadius={outer} padding={pad}>
  <GlassPlatter borderRadius={concentricRadius(outer, pad)} height={44} />
</LiquidGlass>;
```

### `touchExtension`、`touchArea`

`touchExtension(size)`：`size` 点宽的控件，触摸区域要向它的两条边各伸出多少，才达到 `GLASS_METRICS.height.touch`；已经够大的返回 0。`touchArea(width, height)`：直接返回四个 `touchAreaExtension*` 属性。

```tsx
<GlassPressable width={28} height={28} {...touchArea(28, 28)} onTap={this.onClose}>
  <GlassIcon name="close" size={14} />
</GlassPressable>;
```

## 10. 动效与几何

### `GlassMotion`

每个玻璃控件用的弹簧，都带 `beginFromCurrentState`：

| 令牌 | 用在 |
|---|---|
| `press` | 表面对落下的手指作出反应 |
| `release` | 按下的表面在手指抬起后松弛 |
| `select` | 选中指示器移到另一项，或开关翻转 |
| `open` | 面板、菜单、横幅到来 |
| `dismiss` | 面板、菜单、横幅离开；更硬，出去时不回弹 |
| `settle` | 被拖的元素松手后停稳 |
| `bouncy` | 看得见过冲的俏皮弹跳，用于液态融合与脉动 |

```tsx
this.animate(GlassMotion.open, () => {
  this.setState({ sheetOpen: true });
});
```

### `glassReducedMotion`、`followHostReducedMotion`、`GlassReducedMotionStore`

系统设了「减弱动态效果」时 `glassReducedMotion.current` 为真，由宿主报告（网页 `prefers-reduced-motion`、iOS「减弱动态效果」、Android「动画时长缩放」为关闭）。这时 `GlassMotion` 的弹簧不再过冲，浮层原地淡入淡出，日历翻月不滑动；跟手的移动不变。用令牌和 `GlassOverlay` 就自动遵守，应用自己写的位移要读它：先调一次 `followHostReducedMotion()`，它返回 `glassReducedMotion`。

### `clamp`、`steppedValue`、`gaugeFill`、`rubberBand`、`rubberBandClamp`、`RUBBER_BAND_LIMIT`

- `clamp(value, min, max)`。
- `steppedValue(value, steps, min, max, step = 1)`：把 `value` 移动 `steps` 步（可为负），夹在两端之间，结果落在从 `min` 数起的步格上。`GlassStepper` 用它。
- `gaugeFill(value, least = 4)`：显示 `value`（0 到 1）的量条填充了多少，整数百分比，不小于 `least`。`GlassGauge` 用它。
- `rubberBand(distance, limit)`：拉过行程尽头 `distance` 点时元素伸出多远。开始时紧跟手指（0.55 倍），向 `limit` 变平而永不到达；保留 `distance` 的符号。
- `rubberBandClamp(position, min, max, limit = RUBBER_BAND_LIMIT)`：被拖元素显示的位置，在 `min` 与 `max` 之间精确跟随，过了任一端最多橡皮筋伸出 `limit`。
- `RUBBER_BAND_LIMIT`：默认伸出上限，10 个单位（40 点）。

### `Track`

拇指、填充或胶囊走的水平行程，由 `onLayout` 量出。`new Track(length = 0, inset = 0)`；`span`（去掉两端内缩的行程长度）、`measured`（是否已量过）、`valueAt(position, step?)`（位置对应的 0 到 1 的值，夹在轨道内，可取整到 `step` 的倍数）、`positionOf(value)`（值对应的位置，点）。

要点：第一次布局之前 `length` 是 0，`measured` 为假；依赖位置的元素要等 `track.measured` 再画（库里的滑块都这样做）。

## 11. 状态仓库（stores）

### 规则：状态归谁、怎么观察、怎么等

整个库和展馆只用下面这一套；它每一块都建在 Valdi 自己的机制上（组件状态、Provider、`registerDisposable`、`CancelablePromise`），库只补上游没有的那一小块。

**一、状态归谁。** 按「谁要读它」选，从上往下第一个符合的就是：

| 状态 | 归谁 | 怎么改 |
|---|---|---|
| 只有一个组件读 | 那个组件的 `state`（`StatefulComponent`） | `setState`；要动画就放进 `this.animate(...)` |
| 父给子的 | 子的 `viewModel` | 父重新渲染 |
| 树里隔着层的多个组件读，或者要在读它的组件不在时也能改 | 一个 `GlassStore`，由拥有它的组件（通常是应用的根）创建一次，用 Valdi 的 Provider 提供一次 | 仓库的方法或 `set(value, animation?)` |

Provider 和仓库不是两套状态，是一件事的两半：**Provider 管「谁够得着」，仓库管「什么时候变了」。** Provider 的值永远是仓库对象本身，应用存活期间不换（Provider 的值一变，它里面的一切都会重建）；会变的值放在仓库里面。所以不要把会变的值直接当 Provider 的值，也不要把仓库做成模块级的全局变量绕过 Provider。唯一的模块级状态是 `glassInteraction`：它记的是「人此刻有没有在碰屏幕」，属于整个进程而不属于哪棵树，也不驱动任何渲染。

**二、怎么观察。** 两种，没有第三种：

- 要**跟着值重新渲染**：组件存一个 `GlassStoreReader`（或建在它上面的 `GlassThemeSource`、展馆的 `StoreSource`），渲染时 `read()`。订阅、所在页不在场时的暂缓、随动画一起变，都在读取器里。
- 要在值变时**做一件事**而不是渲染：`this.registerDisposable(store.subscribe(this.onChanged))`，在 `onCreate` 里。`subscribe` 返回的结束函数当场交给组件，不存成字段。

订阅一结束监听器就不再被调用，哪怕是在同一次 `set` 的通知中途结束的（前一个读者的渲染把后一个读者销毁了）。所以监听器里不需要查 `isDestroyed()`。

**三、怎么等。** 一次调用返回之后还要继续的事（定时器、排队等人停手、Promise）都交给一个 `GlassTask`，它在组件销毁时自己取消，之后绝不再运行；「手指按着」交给 `GlassHold`。两者都只向组件 `registerDisposable` 一次。于是：

- 不写裸的 `setTimeout` / `clearTimeout`，不把 `whenIdle` 返回的取消函数存成字段，不直接调 `glassInteraction.hold` / `release`。
- `onDestroy` 只用来**交出**东西（展品把状态交给 `ExhibitMemory`），不用来**撤销**开始过的事：撤销在开始的地方就登记好了。子类因此不会因为忘了调 `super.onDestroy()` 而漏掉清理。
- `isDestroyed()` 只剩一种正当用法：**调了外面给的回调之后**（`viewModel.onDismiss?.()`、`DragGesture` 的 `onEnd`），回调可能已经把自己这个组件移除，再碰自己的状态之前查一次。定时器、订阅、排队的回调里不需要它。
- 上游的 `setTimeoutDisposable` 只适合「创建时定一次、永不重来」的定时器：它每调一次就在组件上多登记一项，直到组件销毁才清，也不能重新开始或提前取消。会重来的定时器（提示条每次出现重新计时）用 `GlassTask`。

### `GlassTask`、`GlassOwner`、`GlassTimers`、`GlassWait`

组件在等的**一件**事（`GlassLifetime.ts`）。组件为每件要等的事存一个，作为字段：

```tsx
class Toast extends StatefulComponent<ToastViewModel, ToastState> {
  state: ToastState = { open: false };
  private readonly hiding = new GlassTask(this);

  private show = (): void => {
    this.setState({ open: true });
    // 再调一次就重新计时；组件销毁时自己取消。
    this.hiding.after(2600, () => this.setState({ open: false }));
  };
}
```

- `after(delayMs, work)`：`delayMs` 毫秒后运行 `work`。
- `wait(wait, work)`：`wait` 发生时运行 `work`。`wait` 是一个 `GlassWait`：`(done) => 取消函数`，凡是「发生一次、可以撤回」的东西都能写成它；`glassInteraction.whenIdle` 就是一个：`task.wait(glassInteraction.whenIdle, this.build)`。
- `settle(promise, onValue, onError)`：等一个 Promise（Valdi 的 `CancelablePromise`，普通 Promise 也是）。任务被取消时调它的 `cancel()`（如果有），两个回调都不再被调用。`onError` 必须给：失败不许悄悄吞掉。
- `cancel()`：取消在等的那件事；没有在等的也无妨。`pending`：是否有事在等。

要点：一个任务同时只等一件事，再开始一件就取消前一件，这正是「重新计时」和「先等时间、再等人停手」（`GlassDeferred`、`GlassPagePrebuild` 都是在同一个任务里从 `after` 接到 `wait`）要的。在 `onCreate` 或之后开始（组件进了树才有地方登记）；对已销毁的组件开始任务什么都不做。`GlassOwner` 是任务对所属组件的全部要求（`registerDisposable`、`isDestroyed`），每个 Valdi `Component` 都满足。`GlassTimers`（`set` / `clear`）默认是运行时给界面用的定时器（上游的 `setTimeoutInterruptible`，树的上下文没了就不再触发），测试里换成假的：`new GlassTask(owner, timers)`。

### `GlassStore<T>`

活在任何一个控件之外、变了会告诉读者的值。`current` 读值；`set(value, animation?)` 写值（与当前值 `===` 时什么都不做），给了 `animation` 读者就随那段动画一起变；`subscribe(listener)` 返回结束订阅的函数，结束之后监听器不再被调用；组件订阅时把它交给自己：`this.registerDisposable(store.subscribe(listener))`。

要点：应用创建仓库一次、提供一次；Provider 的值就是仓库，应用存活期间是同一个对象（Provider 的值变了，它里面的一切都会重建）。要让读者带动画地变，把动画交给 `set`：`store.set(value, GlassMotion.settle)`，在哪里调都成立（处理器、定时器、`onViewModelUpdate`、`onRender`）：仓库等渲染器空下来，在同一个 `animate` 里把读者一起渲染。只在外面包一层 `animate` 不行：在渲染过程中（`onViewModelUpdate`、`onRender`）调 `set` 时，读者的渲染要排到这一轮之后，那时外面的 `animate` 已经结束，读者会不带动画地跳变。

### `animateChange`、`GlassAnimatedOwner`

`animateChange(owner, animation, change)` 带动画地执行 `change`（`owner` 的一次 `setState`），在哪里调都有效。组件自己的 `animate` 只在事件处理和定时器里有效：在 `onViewModelUpdate` 里调它时，正在进行的那次重画会把新位置直接写死，元素就瞬移过去了。跟着属性变（滚动位置、键盘高度）而动的组件用这个函数。`owner` 只要有 `renderer` 和 `isDestroyed()`（`GlassAnimatedOwner`），每个组件都满足。

### `GlassStoreListener`、`GlassAnimatedRenders`

`subscribe` 的监听器是 `GlassStoreListener`：`(animated?: GlassAnimatedRenders) => void`。仓库不带动画地变时它不带参数被调用；带动画地变（`set(value, animation)`）时带着一个 `GlassAnimatedRenders`，要重新渲染某个控件的监听器调 `animated.add(owner)` 把控件交给它，而不是自己去要渲染；所有监听器都被告知之后，仓库调一次 `flush()`，这批控件在渲染器空下来时在同一个 `animate` 里渲染。`GlassStoreReader` 就是这样做的，所以控件一侧通常用读取器；只有自己写监听器、又要跟着仓库的动画变的代码才直接碰这两个。

### `GlassStoreReader<T, Store>`

控件对最近的被提供仓库的视图。控件存一个读取器，进了树之后（渲染时或处理器里）问它：`read()` 返回仓库的值，周围没有 Provider 时为 `undefined`；`store` 是仓库本身，给既显示又修改值的控件。仓库变了，读取器让控件重新渲染，直到控件销毁。

```tsx
export const CounterProvider = createProviderComponentWithKeyName<GlassStore<number>>('Counter');

class CounterLabel extends Component {
  private readonly counter = new GlassStoreReader<number>(this, CounterProvider);

  onRender(): void {
    <label {...GLASS_METRICS.type.body} value={`${this.counter.read() ?? 0}`} />;
  }
}
```

要点：读取器只在第一次被问时查找一次 Provider，所以第一次调用必须在控件已经在树里之后；它按控件自己在树里的位置找，而不是按当前正在渲染的东西找，所以在处理器里也能用。控件销毁之后才第一次被问的读取器什么都不订阅，`read()` 和 `store` 都是 `undefined`。

为什么不用上游的 `withProviders`：它把 Provider 的值作为属性交给一个包在外面的组件，适合「创建时取一次服务」；这里要的是控件**不被包一层**也能取到（库里每个控件都读主题，而且没有 Provider 时要能退回默认主题），并且在值变化时只重新渲染读它的那个控件。读取器走的仍是上游 Provider 自己的查找（`$getProviderSource`），没有另造一套提供机制。

### `GlassPresenceStore`、`GlassPresenceProvider`

树的某一部分是否在屏幕上（一个 `GlassStore<boolean>`，默认 `true`）。把某部分留着不销毁的应用（别的标签显示时的标签页）为它建一个，在那部分外面提供它，并在它离开和回来时设置。为假期间，里面的仓库读取器在仓库变化时**不**重新渲染各自的控件；变回真时才渲染一次（仓库没变过就不渲染）。外面没有在场仓库的部分视为在屏幕上。`GlassPager` 替你做了这些。

`watchPartAway(component, onAway)`：组件所在的那部分每次离开时调 `onAway`，直到组件销毁；给不该在没人看见的地方继续的事用（`GlassTextField` 与 `GlassTextArea` 用它结束编辑）。组件进了树之后调一次；外面没有在场仓库时什么都不做。

### `GlassKeyboard`、`GlassKeyboardStore`、`GlassKeyboardProvider`

`GlassKeyboard`：屏幕键盘和它正在输入的文本框，按宿主报告的：`top`（键盘上沿，自应用根的顶部向下量）、`fieldBottom`（被编辑文本框布局位置的下沿，同一坐标；按当前滚动算，但不含文本框自己的避让位移；文本框高到放不进键盘上方时，是光标那一行的下沿）、`cover`（键盘自根的底边向上盖住多高）。`GlassKeyboardStore` 在键盘弹起时装着它，收起时是 `undefined`；`report(keyboard)` 设置它，内容没变时保持原值；被编辑的文本框以 `GlassMotion.settle` 让开键盘和回位，在哪里调 `report` 都一样（包括 `onViewModelUpdate`）。`GlassKeyboardProvider` 在应用外层提供一次。

```tsx
<GlassKeyboardProvider value={this.keyboardStore}>
  <GlassTextField value={this.state.text} onChange={this.onText} />
</GlassKeyboardProvider>;
```

要点：仓库的值由应用根据宿主上报的键盘高度和文本框位置来维持（展馆在 `TahoeGlassApp` 里做）；库不自己探测键盘。

### 时刻：`GlassTime`、`GlassHourCycle`、`sameTime`、`compareTimes`、`localTime`、`clockText`

`GlassTime` 是一天里的一个时刻 `{ hour, minute }`，没有日期也没有时区，小时从 0 到 23；`GlassHourCycle` 是 12 或 24，只管怎么显示。`localTime(new Date())` 取设备所在地的时分，`clockText` 写成 `09:05`。

### 日期：`GlassDate`、`GlassMonth`、`GlassWeekday`、`GlassDateLimits` 与它们的运算

`GlassDate` 是 `{ year, month, day }`（月 1 到 12），没有时间也没有时区：人选的一天在哪里看都是同一天，而一个时刻（`Date`）不是——一个时区的零点在另一个时区是前一天，有夏令时的地方一天也不总是 24 小时。运算都在公历上做，不经过 `Date`，所以与时区和夏令时无关；只有下面头两个函数认识时刻。

- `localDate(instant)`：一个 `Date` 在本机所在的时区是哪一天；`localDate(new Date())` 就是今天。`dateAt(ms, offsetMinutes)`：同一件事，时区由调用者给（东八区是 480）。
- `addDays(date, days)`、`addMonths(date, months)`（那个月没有这一天就取月末：1 月 31 日加一个月是 2 月 28 或 29 日）、`addToMonth(month, months)`（`GlassMonth`，`{ year, month }`）。
- `dayNumberOf(date)`、`dateOfDayNumber(n)`：日期与“1970 年 1 月 1 日起第几天”互换；两个日期相差几天就是两数之差，存盘也可以存它。
- `compareDates(a, b)`（可直接给 `sort`）、`sameDate(a, b)`（都是 `undefined` 也算同）、`weekdayOf(date)`（`GlassWeekday`，0 是星期日）、`isLeapYear(year)`、`daysInMonth(year, month)`。
- `weeksOfMonth(month, weekStart?)`：一个月排成的四到六周，每周七格，月外的格子是 `undefined`。
- `GlassDateLimits`（`{ min?, max?, isDisabled? }`）：哪些天能选；`isDateUsable(date, limits)`、`isMonthInLimits(month, limits)`（只看两端）。
- `dateAfterKey(press, date, limits?, weekStart?)`：日历的一次按键之后是哪一天；不是日历的键返回 `undefined`。

## 12. 手势

### `DragGesture`

一根手指拖一个元素：拖动何时开始、手指走了多远、松手时多快，以及元素作出反应和停稳用的弹簧。库里和建在库上的应用里每个被拖的元素都走它，所以它们开始、跟随、松手的方式一致。

组件把它存成字段，把 `handlers` 展开到元素上：

```tsx
class Drawer extends StatefulComponent<{}, { offset: number }> {
  state = { offset: 0 };
  private base = 0;

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    onBegin: () => {
      this.base = this.state.offset;
    },
    onMove: sample => this.setState({ offset: rubberBandClamp(this.base + sample.deltaX, 0, 200) }),
    onEnd: release => this.setState({ offset: this.base + release.deltaX + release.flickX > 100 ? 200 : 0 }),
  });

  onRender(): void {
    <view translationX={this.state.offset} {...this.drag.handlers} />;
  }
}
```

`dragging` 属性说明此刻是否有手指在拖。

### `DragGestureConfig`

| 选项 | 含义 |
|---|---|
| `begins` | `'touch'`（默认）：手指落下的瞬间开始，给跑到手指处的拇指或填充用。`'move'`：手指走过系统的拖动距离后才开始；不动的触摸留给同一元素或其内部元素的 `onTap`，并从周围的滚动手里拿走这次触摸 |
| `axis` | 元素行进的轴（`DragAxis`：`'horizontal' \| 'vertical'`），可以是值或函数。不给则两个方向都拖 |
| `direction` | 只对 `begins: 'move'`：手指必须朝这个方向出发才开始拖（`DragDirection`：`'up' \| 'down' \| 'left' \| 'right'`），给反方向拖没有用处的元素。`'left'`、`'right'` 是布局的左右，和 `left` 属性、`deltaX` 一样：从右到左的布局里 `'left'` 朝屏幕右边。隐含了轴。给函数时每次要开始拖之前问一次，返回 `undefined` 表示哪边都行 |
| `enabled` | 只对 `begins: 'move'`：此刻能否开始拖，每次要开始时问。返回 `false` 把触摸留给周围的滚动。默认总是可以 |
| `claimsScroll` | 只对 `begins: 'touch'`：手指一走，是否同时不让周围的滚动动。沿页面滚动方向拖的元素需要它 |
| `settle` | `onEnd` 所在的弹簧，默认 `GlassMotion.settle` |
| `onPress(pressed)` | 手指落到元素上或离开，不论后来有没有拖。给按压反馈用（点击也会显示）。不带动画 |
| `onBegin(start)` | 拖动开始。`start` 是 `DragStart`：`DragSample` 再加 `downX`、`downY`，手指落下的位置。在按压动画里运行，它改的东西弹到位 |
| `onMove(sample)` | 手指移动（必填）。不带动画：这里改的状态精确跟手 |
| `onEnd(release)` | 手指抬起或触摸被拿走（必填）。在停稳动画里运行，这里设的状态就是元素弹去停下的地方 |
| `onCancel(release)` | 只对 `begins: 'touch'`：触摸被周围的滚动拿走。在停稳动画里代替 `onEnd` 运行：元素回到手指落下之前的样子，不报告任何选择。不给则运行 `onEnd` |

`begins: 'move'` 的拖动要等手指走出一段才开始，找它按住了什么，要用 `downX`、`downY`，不能用 `x`、`y`。

`DragSample`：`x`、`y`（在带着处理器的元素内的位置）、`deltaX`、`deltaY`（拖动开始以来的位移）。`DragRelease` 在其上加 `velocityX`、`velocityY`（点每秒）和 `flickX`、`flickY`（松手速度还会把元素带出多远，点；加到松手位置上就是这一甩瞄准的地方，在几个停靠位置间选择的松手按它决定）。`DragHandlers` 是展开到元素上的那组处理器。

### 与滚动的相互关系

- **`begins: 'move'` + `axis`**：手指主要沿轴的垂直方向出发时不开始拖，周围的滚动拿到这次触摸。例：竖向滚动的页面里横向滑动的行。
- **`begins: 'move'` + `direction`**：只有朝该方向出发才拖，其余的触摸都留给滚动。例：只能向下拖走的面板。
- **`begins: 'move'`，手指落下时处理器还没挂上**（处理器在手指已经按着的时候才挂）：这次触摸留给滚动，不开始拖，因为不知道手指从哪里出发、往哪边走。
- **`begins: 'touch'` + `axis`，不 `claimsScroll`**：拖动立即开始；如果随后周围的滚动朝另一个方向拿走了触摸（手指离落点至少约 9.5 点，且垂直于轴的位移大于沿轴的），这次结束进 `onCancel` 而不是 `onEnd`。引擎报告“被拿走”和“手指抬起”是一样的，所以靠触摸结束的位置来分辨。例：竖向页面里的横向滑块，上下划页面时滑块的值恢复原状。
- **`begins: 'touch'` + `claimsScroll`**：手指一走滚动就不动，触摸永远不会被拿走，也就没有取消。例：沿页面滚动方向拖的元素。
- **不声明 `axis` 的 `begins: 'touch'`**：每次触摸结束都是 `onEnd`。

其他语义：

- 拖动恰好结束一次，不论手指抬起还是触摸被别的手势拿走。
- `begins: 'touch'` 时，位置和位移相对带着处理器的元素，所以**那个元素必须保持不动**（移动里面的东西）；`begins: 'move'` 时位移在屏幕上量，元素自己可以就是被移动的东西。
- 松手速度在最后 0.08 到 0.16 秒的移动上量；抬起前停了 0.12 秒以上的手指，松手速度为 0；速度上限 8000 点每秒；被取消的拖动速度为 0。
- 拖动拿位移做什么由组件决定：行程有尽头的元素把它过一遍 `rubberBandClamp`；有几个停靠位置的按 `flickX` / `flickY` 选。

### `DraggableComponent`、`DragState`

沿轨道被一根手指拖的元素的基类（库里的三个滑块和分段控件都继承它）。`DragState` 是 `{ dragging: boolean; track: Track }`，子类的状态扩展它，初始为 `dragging: false` 和未量过的 `Track`。

子类用 `onTouch={this.onDragTouch}` 和 `onLayout={this.onTrackLayout}` 渲染元素，按 `state.dragging` 着色，并实现：

- `onDragBegin(sample)`：手指落下。在按压动画里运行。返回拖动开始时的状态。
- `onDragMove(sample)`：手指移动。不带动画，自己调 `setState`。
- `onDragEnd(release)`：手指抬起或触摸被取消。在停稳动画里运行。返回停下时的状态。
- `dragEnabled()`（可选覆盖）：此刻手指能否开始拖；能停用的元素覆盖它。已经开始的拖动不受影响，照常结束。
- `dragAxis()`（可选覆盖）：元素被拖的轴。声明了轴的元素，被反方向滚动拿走的触摸会进 `onDragCancel`；默认不声明，每次结束都是 `onDragEnd`。
- `onDragCancel(release)`（可选覆盖）：周围的滚动拿走了触摸。有值的元素把手指落下时的值放回去（在 `onDragBegin` 里记下），不报告选择。默认转给 `onDragEnd`。

要点：拖动在手指落下的瞬间开始，没有移动阈值；处理器要放在拖动期间不动的元素上；不能继承它、或拖动要等手指移动才开始的组件，自己存一个 `DragGesture`。

## 13. 分页、在场与延迟构建

### `GlassPager`、`GlassPagerViewModel`

并排常驻的若干页，显示其中一页：标签栏的各页。

模型：每一页是一个竖向 `<scroll>`，大小等于分页器所在的元素，那个元素就是视口。当前页铺满它，其他页排在它旁边、视口之外，在那里它们没有视图、什么都不画。所以改 `activePage` 不构建也不销毁任何东西。

字段：`pages`（各页的名字，按并排的次序；每个名字也是该页内容所在的具名槽）、`activePage`、`prebuild`（没人去过的页是否提前构建；默认 `true`）、`prebuildIntervalMs`（提前构建每页之前等多久，默认 400）、`prebuildOrder`（要提前构建的页及次序；漏掉的页在第一次显示时才构建；默认 `pages`）、`paddingTop` / `paddingRight` / `paddingBottom` / `paddingLeft`（每页滚动区内、内容周围留的空）、`onScroll(page, y)`。

```tsx
const PAGES: readonly string[] = ['inbox', 'settings'];

// onRender 里：
<GlassPager pages={PAGES} activePage={PAGES[this.state.tab]}>
  <slotted slot="inbox">
    <Inbox />
  </slotted>
  <slotted slot="settings">
    <Settings />
  </slotted>
</GlassPager>;
```

行为与代价：

- 一页只构建一次：第一次显示时，或轮到它提前构建时；之后一直留到分页器销毁，内容的状态都在。**代价是内存和首次构建的时间**：所有去过或预建过的页的组件树一直活着。
- 提前构建一次一页，每页之间隔 `prebuildIntervalMs`，从分页器创建起算；最多只有一个等待，最后一页建完后没有任何东西在跑。轮到某页时如果有手指按着或有滚动在动，这一页等到人停下才建（见下面的 `GlassInteraction`）。
- 每页的滚动视图向 `GlassInteraction` 报告自己被拖、在动和停稳（`onDragStart`、`onScrollEnd`，以及应用给了 `onScroll` 时的 `onScroll`）。
- 不在的页保留滚动位置，因为它的滚动视图从未销毁。
- 不在的页在仓库变化时不重新渲染：分页器在每页外面提供一个 `GlassPresenceStore`，里面的仓库读取器在页回来时渲染一次。应用直接传给页内容的属性仍然立即到达，那部分渲染的代价照付；想让不在的页省掉它，就让那个值走仓库。
- 页的内容是具名槽，所以应用重新渲染某页内容时不经过分页器。

要点：`pages` 和 `prebuildOrder` 每次都要给同一个数组（定义成模块级常量），不要在 `onRender` 里新建；分页器只输出各页，所以它外面的元素必须自己有尺寸；换页是立即的，想要的过渡由应用在周围自己做。

### `GlassPagePresence`、`GlassPagePrebuild`、`GlassPagePrebuildConfig`、`nextPageToBuild`、`pagesBuiltWith`、`PAGE_PREBUILD_INTERVAL_MS`

分页器的记账逻辑，放在不含 JSX 的 `GlassPages.ts` 里，可单独测试；不用 `GlassPager` 而自己保活几页的应用也可以直接用。

- `GlassPagePresence`：一组一起保活的页里哪一页在显示。`new GlassPagePresence(active)`；`current`；`of(page)` 给出该页的在场仓库（页存活期间是同一个）；`show(page)` 换页：先让离开的页不在场，再让新页在场。
- `GlassPagePrebuild`：一次等待建一页。`new GlassPagePrebuild(config)`；`schedule()` 在没有等待、还有页没建、且允许预建时开始等下一页（不允许预建时丢掉在等的那次），这三样里任何一样可能变了就再调一次；`stop()` 丢掉在等的那次；`waiting`（在等某页的轮次，或轮次到了在等人停下）。它的等待是一个 `GlassTask`，`owner` 销毁时自己停，保活这些页的组件不需要在 `onDestroy` 里调 `stop()`。
- `GlassPagePrebuildConfig`：`owner`（保活这些页的组件，预建随它结束）、`next()`（下一个要建的页，没有则 `undefined`）、`build(page)`、`intervalMs()`（每页之前等多久；不预建时返回 `undefined`）、可选的 `timers`（`GlassTimers`，测试里换成假的）、可选的 `whenIdle`（一个 `GlassWait`：等人停下再做一件构建；默认 `glassInteraction.whenIdle`）。
- `nextPageToBuild(pages, built, order = pages)`：`order` 里第一个属于 `pages` 且还没建的页。
- `pagesBuiltWith(built, page)`：加上 `page` 之后的已建列表；已经建了就返回同一个数组（所以不触发渲染）。
- `PAGE_PREBUILD_INTERVAL_MS`：400。

### `GlassDeferred`、`GlassDeferredViewModel`

高度已知、内容稍后才构建的位置：位置第一次可见时，或 `buildAfterMs` 过去时，哪个先到算哪个。内容构建一次后保留。

字段：`height`（构建前后位置都是这个高度：内容加上它后面的间隙）、`buildAfterMs`（位置创建后多久，即使没人看到也构建；那时人正在触摸或滚动就再晚一点；不给则只在第一次可见时构建）。

到了 `buildAfterMs` 但不可见的内容交给 `glassInteraction.whenIdle`（两段等待是同一个 `GlassTask`，位置销毁时自己撤回）：人停下时才建，一帧一个，所以不会落在手指下或滚动中，一次长按之后也不会在同一帧里补建一批。滚进视野的内容不管这些，立刻建。所在的页不在场时照样这样建：这些活总要做，放在没人用的空当里做，访客到那页时行已经建好，而不是在他第一次滚动时才建。

给长列表用：随列表一起建每一行会让列表出来得晚，行滚进来时才建又让滚动付这个代价。每行放进一个 `GlassDeferred`，`buildAfterMs` 比前一行稍晚一点，于是列表立刻带着看得见的行出现，其余的每帧最多建一行，滚到时已经建好。

```tsx
{rows.forEach((row, index) => {
  <GlassDeferred key={`row${index}`} height={ROW_HEIGHT} buildAfterMs={500 + index * 20}>
    <Row item={row} />
  </GlassDeferred>;
})}
```

要点与代价：位置与所在元素同宽；它的尺寸不依赖内容，内容与周围分开布局（`lazyLayout`）。只有还在等内容的位置要求得知自己是否可见：要求的元素在存活期间一直被监视，每次滚动把它带过列表边缘都要调进应用一次，所以内容建好后换成另一个不再要求的元素。

### `GlassInteraction`、`glassInteraction`、`GlassHold`、`GlassScrollActivity`、`GlassInteractionClock`

人是否正在做什么，以及等他停下才做的构建。提前建一页、建列表里还没滚到的行，都要占一下线程；落在手指按着或滚动进行的时候，手指的回应就晚一帧。所以接触摸的东西在手指落下和抬起时告诉它，滚动在动的时候告诉它，构建交给 `whenIdle`。

- `glassInteraction`：应用里唯一的一个（人只有一个）。库自己的控件都会报告：所有可按的（`PressableComponent`）、所有 `DragGesture`、`GlassPager` 的滚动视图。`GlassPager` 的预建和 `GlassDeferred` 都通过它排队。
- `hold(source)` / `release(source)`：手指落在 `source` 上 / 抬起（或 `source` 停稳）。`moved()`：有东西在人手下动了（滚动）。`busy`：有手指按着、滚动在动，或刚刚如此（最后一次动作后 `INTERACTION_QUIET_MS` = 200 毫秒内，留给回应先画出来）。
- `whenIdle(work)`：人没在做什么时运行 `work`：现在就空闲且没有别的在等就立刻运行，否则排队，每 `BUILD_STEP_MS`（16 毫秒）一件。返回把它撤回的函数。`waiting` 是在等的件数。它是一个 `GlassWait`，组件不自己存那个撤回函数，而是交给任务：`task.wait(glassInteraction.whenIdle, work)`。
- `GlassHold`：组件说「有手指按着我」的方式，组件不直接调 `hold` / `release`。存一个（`new GlassHold(this)`），手指落下调 `begin()`，抬起调 `end()`；组件在手指下被销毁时它自己松开（那时收不到抬起）。构造的第二个参数 `onLost` 在组件销毁时被调用，给随按住一起占着的别的东西用（`PressableComponent` 用它交出「谁在显示按下」）。`PressableComponent` 和 `DragGesture` 各有一个。
- 一次 `hold` 最长算 `INTERACTION_HOLD_LIMIT_MS`（10 秒）：不经过 `GlassHold` 的来源收不到抬起时，不能因此永远不构建。
- `GlassScrollActivity`：应用自己的 `<scroll>` 用它报告。存一个（`new GlassScrollActivity(this)`），`onDragStart` 直接给滚动视图，在自己的 `onScroll` / `onScrollEnd` 里分别调它的 `onScroll()` / `onScrollEnd()`。一次拖动把构建一直挡到滚动停稳（包括惯性）；`onScroll` 管没有拖动的滚动（滚轮、应用设置的偏移）。拖到一半所在组件被销毁时它自己松开，不需要在 `onDestroy` 里做什么。
- `GlassInteractionClock`：`now()` / `set` / `clear`，默认是运行时的时钟和定时器；测试里换成假的（`new GlassInteraction(clock)`）。

```tsx
private readonly scrollActivity = new GlassScrollActivity(this);

private onScroll = (event: ScrollEvent): void => {
  this.scrollActivity.onScroll();
  this.scrollY = event.y;
};

// onRender 里：
<scroll onDragStart={this.scrollActivity.onDragStart} onScroll={this.onScroll} onScrollEnd={this.scrollActivity.onScrollEnd} />;
```

要点：库看不到不经过它的触摸（应用自己写的、不用 `GlassPressable` / `DragGesture` 的 `<view onTap>`）和应用自己的滚动视图，后者用 `GlassScrollActivity` 报告。没给 `onScroll` 的 `GlassPager`，滚轮滚动只在停稳时被看到（`onScrollEnd`），因为库不为此给每一帧加一次回调。

## 14. 展馆是怎么用它的

`valdi_tsx_app/src` 的结构：

| 位置 | 内容 |
|---|---|
| `TahoeGlassApp.tsx` | 展馆的根。拥有主题选择、当前标签、哪个浮层在呈现、横幅和撤销提示；创建并提供所有仓库（主题、键盘、光学设置、色样、日期、面板、下拉菜单、显示设置、放大镜、主题选择）；宿主给的 `compact` 为真时用 `GlassPager` 渲染六页（五个标签的页和组件目录），否则渲染宽屏布局 `DesktopGallery`；两种布局最后都挂同一个浮层宿主 `GalleryOverlays`，再上面是颜色按钮与日期字段的 `GlassPanelHost`、选择框的 `GlassSelectHost` |
| `catalogue/` | 组件目录页：登记表、样品和页面，见下面「组件目录页」 |
| `pages/` | 每个标签一页（`ControlCenterTab`、`ControlsTab`、`ModalsTab`、`ListTab`、`InteractiveTab`），以及宽屏布局 `DesktopGallery`。页只是把展品排起来，把根给的回调分下去 |
| `exhibits/` | 展品，一种材质或一种控件一个。`Exhibit.ts` 是拥有自己状态的展品的基类和 `ExhibitMemory`；`ExhibitCard.tsx` 是展品所在的玻璃卡片 |
| `overlays/` | 浮在页面之上的表面（提示框、操作列表、面板、日期选择器、菜单、横幅、撤销提示……），都建在 `GlassOverlay` 上。`OverlayId.ts` 列出一次只呈现一个的浮层（锚点计算在库的 `GlassAnchor.ts`）；`PresentedOverlay.ts` 是它们的基类 |
| `gallery/` | 展馆自己的界面框架：`Chrome.tsx`（壁纸与页头）、`Dock.tsx`（底栏：标签栏加搜索与面板按钮）、`Overlays.tsx`（所有浮层挂载的地方，在合成器的浮层上）、`LayoutInsets.ts`（避开系统界面的边距） |
| `stores/` | 展馆的仓库，每个是一个 `GlassStore` 子类加它的 Provider 和 `StoreSource` 子类。`StoreSource.ts` 在 `GlassStoreReader` 上加了一个兜底值 |
| `theme/` | `themes.ts`（主题目录 `GALLERY_THEMES` 与自定义主题的槽）、`GalleryThemeResolver.ts`（一个选择对应哪个主题，带缓存：选择、配方、强调色不变就返回同一对种子）、`GalleryOptics.ts`（访客选的材质、模糊、折射，以及卡片从中取什么） |

合成器的三层在展馆里的用法：壁纸在 `background`，页面在 `content`，底栏和浮层在 `overlay`，所以浮层动画不触动页面和壁纸。

### 加一个展品

1. 在 `exhibits/` 里新建 `XxxExhibit.tsx`。有自己状态的继承 `Exhibit<ViewModel, State>`（viewModel 扩展 `ExhibitViewModel`，它带着 `memory`），实现 `memoryKey()`（在同时在屏幕上的展品里唯一）；`restingState()` 可覆盖，丢掉只在手指按着或定时器运行时才有意义的状态。没有状态的直接继承 `Component`。
2. 在 `onRender()` 里用 `this.themeSource.resolve()` 取颜色、`this.opticsSource.resolve()` 取页面的光学设置；卡片用 `<ExhibitCard material="...">`，它按访客选的材质、模糊和折射绘制。
3. 点击引起的状态变化走 `this.animateSpring(partial)`；拖动走 `DragGesture`（手指移动时普通 `setState`，只重新渲染这个展品）。过一会儿才发生的事（脉冲熄灭、刷新结束）用一个 `GlassTask` 字段，不写 `setTimeout`，也不用为它覆盖 `onDestroy`（第 11 节的规则）。
4. 在对应的 `pages/XxxTab.tsx` 里渲染它并传 `memory`；宽屏布局要它的话，也加进 `DesktopGallery`。
5. 需要和某个浮层共享值时，加一个仓库（`stores/`），在 `TahoeGlassApp` 里创建一次并提供；需要新浮层时，在 `OverlayId` 里加名字，在 `overlays/` 里写组件，在 `gallery/Overlays.tsx` 里挂上。
6. 跑第 15 节的两个检查。

`ExhibitMemory` 的作用：标签页是常驻的，但页面换展品或布局在手机与桌面间切换时，展品会被卸载；它在离开时把状态交给 `memory`，回来时取回。它还知道哪些展品活着，所以按名字发给某个展品的改动（如撤销）能到达此刻在屏幕上的那个实例。

### 组件目录页

展馆里有一页不是演示而是清单：库导出的每个组件一格活的样品，其余导出（仓库、颜色运算、尺寸、手势基类……）一份索引。手机布局里它是「控件」标签的第二页，用页头下的「控件演示 / 组件目录」切换（底栏不加第六个标签：320 点宽时每个标签只剩 30 点）；宽屏布局里是侧栏顶上的「展馆 / 组件目录」。页内顶上固定着按名字筛选的文本框和分类索引，点分类跳到那一类，滚动时索引跟着走。

| 位置（`valdi_tsx_app/src/catalogue/`） | 内容 |
|---|---|
| `CatalogueEntries.ts` | 登记表，唯一的事实来源。`COMPONENT_ENTRIES`（组件）与 `INDEX_ENTRIES`（其余的值）：每项有 `name`（导出的标识符）、`kind`、`layer`（分类）、`summary`（一行中文）、`types`（随它导出的类型） |
| `CatalogueSpecimens.tsx` | `SPECIMENS: Record<ComponentName, Specimen>`：每个组件的样品，带它的高度和它是立在壁纸上还是放在卡片里 |
| `specimens/` | 样品组件，按分类一个文件；`Specimen.tsx` 是排样品用的 `SpecimenRow`、`SpecimenCase`、`SpecimenNote` 和高度的算法 |
| `CataloguePage.tsx`、`CatalogueLayout.ts` | 页面本身，以及「每一类从哪里开始」的纯计算 |
| `CatalogueActions.ts` | 样品向展馆要的东西：呈现展馆已有的浮层。目录自己不挂浮层 |

库里加了导出之后：

1. 在 `CatalogueEntries.ts` 里加一项。是组件（能写成 JSX 标签的具体类）就进 `COMPONENT_ENTRIES`，否则进 `INDEX_ENTRIES`；随它导出的类型写进某一项的 `types`。
2. 组件还要在 `specimens/` 里写样品，登记进 `SPECIMENS`：把它有意义的变体和状态并排放在 `SpecimenCase` 里，每格一个说明；只用组件真有的属性。高度用 `rowsHeight(...)` 事先算出，因为每一项都放在 `GlassDeferred` 里，看到时或轮到时才构建。组件自己是玻璃的，`onWallpaper` 为真（玻璃不采样玻璃，放进卡片里看不出它本来的样子）；否则样品放在这一项的卡片里，用凹陷而不是再套一层玻璃。
3. 在本文档里写它（第 15 节的规格也查这一条）。

完整性由规格 `valdi_tsx_app/test/Catalogue.spec.ts` 保证，它在 node 里读 `glass_kit/src/index.ts` 和它指向的源文件：导出的每个组件类（继承链到 `Component` / `StatefulComponent` 的非抽象类）必须有且只有一项组件登记，登记的组件必须真被导出；每个导出，值或类型，必须恰好被登记一次；每个导出的名字必须出现在本文档里。少登记一项，`run_kit_specs.sh` 就失败并说出名字；少一个样品，`check_kit_types.sh` 失败。

`node valdi_glass/tools/catalogue_shots.mjs <baseUrl> <outDir>` 在三个视口、默认主题与浅色主题下把目录逐类截图，页面控制台有任何错误就以 1 退出。

## 15. 检查

在仓库根目录：

```bash
(cd valdi_glass && npm ci)                # 一次：装 package-lock.json 钉住的 TypeScript
valdi_glass/tools/check_kit_types.sh      # 类型检查 glass_kit 与 valdi_tsx_app（源码与规格，含 noUnusedLocals）
valdi_glass/tools/run_kit_specs.sh        # 在 node 里跑 glass_kit/test 与 valdi_tsx_app/test 的规格
node valdi_glass/tools/check_glass_attributes.mjs   # GlassAttributes.ts 的属性名与 C++ 绑定一致
node valdi_glass/tools/gen_scene_abi.mjs --check    # GlassAbi.generated.ts 与 abi/scene_abi.json 一致
```

`run_kit_specs.sh --verbose` 列出每条规格，后面跟一个子串只跑文件名匹配的规格文件。

规格只测不渲染的逻辑（仓库、任务与按住的生命周期、作为状态机的手势、分页记账、主题运算）。第 11 节规则的三条保证各有规格：销毁即撤销与销毁后不再回调（`GlassLifetime.spec.ts`、`GlassInteraction.spec.ts` 的 `GlassHold`）、订阅结束后不再通知（`GlassStore.spec.ts`）。node 里没有渲染器，规格不能导入 `.tsx`；规格依赖的 Valdi 模块，能独立运行的用它自己的源码，不能的在 `tools/kit_specs/valdi_stubs.cjs` 里按名字加替身。`glass_kit/test` 里的规格同时属于 Bazel 目标 `//valdi_glass/glass_kit:test`，`valdi_tsx_app/test` 里的属于 `//valdi_glass/valdi_tsx_app:test`，都在 Valdi 运行时里跑。规格（仓库与动画那一份）用 Valdi 自己的 `Renderer` 加一个记录用的委托，node 里的运行时替身是一个不记录 trace 的运行时。

`GlassAbi.generated.ts` 是生成的，不要手改：改 `abi/scene_abi.json` 后运行 `node valdi_glass/tools/gen_scene_abi.mjs`。

## 16. 指针、键盘焦点与无障碍

一个输入模型，归宿主核心（`valdi_glass/host` 的 `EngineSession`）所有，各平台的宿主只把自己的事件翻译给它。库这一侧要做的很少：控件照常声明 `accessibilityCategory`、`accessibilityLabel`、`accessibilityStateDisabled`，其余都从这棵无障碍树得来。

| 能力 | 谁做 | 控件要写什么 |
|---|---|---|
| 悬停 | 宿主把不按键的指针移动交给引擎，Valdi 自己的 `onHoverChange` 送到元素 | `PressableComponent` 的子类给元素 `onHoverChange={this.onPressHover}`；`GlassPressable`、`GlassPlatter`、可点的 `LiquidGlass` 与 `JfaGlass` 已经给了 |
| 指针形状 | 宿主核心看指针下面是什么：可按的是手形，文本框是 I 形 | 不用写 |
| 焦点顺序 | 无障碍树的顺序。只算此刻点得到的控件：被模态浮层盖住的、关着的浮层里的、分页器里不在场的页上的都不算 | 声明角色与标签；停用的控件自动跳过；焦点所在的控件变成停用时焦点留在它上面（和浏览器里的按钮一样：不能按它，但它的控件的方向键照常收到，Tab 从它那里接着走） |
| Tab / Shift+Tab | 宿主核心移动焦点，把控件滚进可见范围 | 不用写 |
| Enter / 空格 | 宿主核心在有焦点的控件正中合成一次点击，走的就是手指走的那条路 | 不用写：`onTap` 照常被调用 |
| 方向键、Home、End：几个里选一个 | 宿主核心：焦点在一个 `radio` 上时，把焦点移到同一个父元素下相邻的 `radio` 并点它。左右按它们在屏幕上的位置（所以从右到左的布局里不用另作处理），上下是前一个、后一个，Home / End 是两端，到头不绕回 | 每个选项声明 `accessibilityCategory="radio"`，并且是同一个父元素的子元素；`GlassSegmentedControl`、`GlassTabBar` 已经是 |
| 方向键、Home、End：调一个值 | 宿主核心把按键连同有焦点的元素、它的布局方向交给库，库先问那个元素的控件 | 控件存一个 `GlassFocusKeys`，交给它那个可聚焦的元素；库的滑块、开关、步进器已经做了 |
| Escape | 交给 `glassKeys`；最上面的模态 `GlassOverlay` 调它的 `onDismiss` | 用库的浮层就不用写 |
| 读屏 | 宿主把无障碍树交给平台（Web 上是画布上方一棵看不见的真实 DOM 元素树），平台的聚焦与激活回到同一条路 | 声明角色与标签 |

文本框属于同一个模型：点进文本框，焦点就在它上面；Tab 走到文本框就开始编辑，再按 Tab 结束编辑并走到下一个控件；编辑时 Escape 只结束编辑。

悬停时各自怎么变：`GlassPressable` 在内容下面垫一层 `hoverWash`，填充有悬停色的（带角色的 `GlassPillButton`）换成那个填充；`GlassPlatter` 的凹陷加深到 `platterHoverFill`（扁平的显出 `platterFill`，自带填充的垫 `hoverWash`）；可点的玻璃表面先是光——折射略增、高光略抬——给了 `hoveredGlassTint` 的再换成悬停色调（`GlassButton`、`GlassIconButton`、`GlassChip` 都给了），所以压在卡片上、被画成色调的那些也有回应。每一种变化相对静止时都达到 `GLASS_CONTRAST.hover`，其上的字仍达到各自的下限，都在审计里（见第 8 节）。

角色怎么选（Valdi 的 `accessibilityCategory` 就这些，没有的不另造）：

| 控件 | 类别 | 读屏得到什么 |
|---|---|---|
| 滑块（四种） | `input`，带 `accessibilityValue` | Valdi 没有「可调的值」这个类别，带值的只有 `input`。宿主核心把不是文本框的 `input` 认作滑块：能聚焦，Enter、空格和读屏的「激活」都不去点它（在它正中点一下会把值设到一半）。Web 上是 `role="slider"`，值是 `aria-valuetext`，是百分数时另有 `aria-valuenow` |
| `GlassToggle` | `checkbox` | 选中与否就是开关 |
| 分段、标签页 | `radio` | 几个里选中的那一个；方向键在它们之间移动 |
| `GlassCalendar` 的整片日期 | `input`，带 `accessibilityValue` | 标签与选中的那一天；各天不单独出现 |
| `GlassWheelPicker` | `input`，带 `accessibilityValue` | 标签与停在的那一项；上下两行不单独出现 |
| `GlassTable` 能选的行 | 整体一个 `input`，带 `accessibilityValue` | 标签与选中的那一行；各行不单独出现。列头是 `button` |
| `GlassColorWell`、`GlassDateField` | `button`，带 `accessibilityValue` | 标签与当前的颜色、日期或时间 |
| `GlassSelect` | `button`，带 `accessibilityValue`；列表打开时是 `input` | 标签与当前选择；打开时是高亮的那一项 |
| `GlassSidebar` 的各项 | `radio` | 标签与徽标；折叠着的不在。能折叠的组标题是 `button`，不能的是 `header` |
| `GlassLineChart`、`GlassBarChart`、`GlassDonutChart` | 整体一个 `input`，带 `accessibilityValue` | 标签与正在读的那一处的全部数值；方向键换一处，Home / End 到两端 |
| `GlassStepper` 的两半 | `button`，带 `accessibilityValue` | 各读各的标签和当前值 |

### `GlassFocusRing`、`GlassFocusRingViewModel`

键盘焦点环：围着有键盘焦点的那个控件画一圈主题的 `focusRing` 色，随控件自己的形状（胶囊得胶囊，圆角矩形得同心的圆角矩形）。应用挂一个，作为铺满根的那个元素的最后一个子元素（环的位置是自根左上角量的），别的什么都不用做；控件自己不画焦点。

```tsx
<view width="100%" height="100%">
  ...应用...
  <GlassFocusRing />
</view>;
```

字段：`theme`（替换外层主题）、`store`（要画的焦点，默认 `glassFocus`）、`compositorLayer`（画在哪一层，默认 `overlay`，所以面板和提示框里的控件周围也看得见）。

要点：只在焦点是按键（Tab、Shift+Tab）或读屏移过去的时候显示，用指针按一下就收起，和浏览器的 `:focus-visible` 一样；不接触摸；没有控件显示焦点时什么都不画；正在编辑的文本框自己显示焦点，不再套环。

### `glassFocus`、`followHostFocus`、`GlassFocusStore`、`GlassFocusFrame`、`focusRingGeometry`、`GlassFocusRingGeometry`、`FOCUS_RING_GAP`、`FOCUS_RING_WIDTH`

`GlassFocusStore` 是一个 `GlassStore<GlassFocusFrame | undefined>`：显示键盘焦点的控件在哪（`x`、`y`、`width`、`height`，自应用根左上角量的点）、多圆（`cornerRadius`），没有时是 `undefined`。`report(frame)` 设置它，内容没变就不通知读者。`glassFocus` 是本应用的那一个；`followHostFocus()` 让宿主把焦点报告给它并返回它（没有给 `store` 的 `GlassFocusRing` 会调，重复调无害）。宿主只有一个观察者，所以只有 `glassFocus` 跟着宿主：页面滚动、重新布局时它跟着控件走；自己建的 `GlassFocusStore` 只装你 `report` 给它的值（目录页的样品就是这样画出不动的环）。

`focusRingGeometry(frame, gap?, width?)` 返回环外沿的 `left`、`top`、`width`、`height`、`borderRadius`：四周离控件 `gap`（`FOCUS_RING_GAP`，2 点），粗 `width`（`FOCUS_RING_WIDTH`，2 点），圆角与控件同心，不超过胶囊；方角控件也给一点最小的圆角。

### `glassKeys`、`GlassKeys`、`GlassKey`、`GlassKeyPress`、`GlassKeyHandler`

宿主没有自己处理掉的按键。`GlassKey` 是 `'Tab' | 'Enter' | 'Space' | 'Escape' | 'ArrowLeft' | 'ArrowRight' | 'ArrowUp' | 'ArrowDown' | 'Home' | 'End' | 'Text'`（`Text` 是没有在编辑文本框时打出字来的键，打的字在 `text` 里；文本框里的文字不在其中，它走平台的输入法）；`GlassKeyPress` 是 `{ key, shift, modified, focus?, rightToLeft?, text? }`，`modified` 表示按着 Control、Alt 或平台的命令键，`focus` 是此刻有键盘焦点的元素的 id（没有焦点时没有），`rightToLeft` 是那个元素是否按从右到左排。`GlassKeyHandler` 收到一次按键，返回自己是否处理了。

`GlassKeys` 是处理器的栈：`handle(handler)` 把处理器加到栈顶，返回把它取出来的函数；`dispatch(press)` 从栈顶往下问，问到有人处理为止，返回是否有人处理；`depth` 是处理器的个数。后加的先问，所以最后打开的浮层先收到 Escape，它下面的页面的快捷键不会穿过它被触发。`glassKeys` 是本应用的那一个，也是唯一连到宿主的（第一次 `handle` 时才连）；自己 `new GlassKeys()` 得到的只收到交给它 `dispatch` 的按键。正在编辑的文本框的键归文本框；`handle(handler, { whileEditing: true })` 是例外：这样的处理器在栈里时，上、下方向键改交给它，文本框不再处理，命令面板就是这样在打字时移动高亮的。

栈之外还有一类处理器：`handleFocused(owns, handler)` 登记「焦点在我的元素上时」的处理器，`owns(id)` 说某个元素是不是它的。按键带着 `focus` 来时先问它们，没人处理再问栈；它们不算进 `depth`。所以有焦点的滑块先拿到方向键，页面在栈里登记的方向键快捷键拿不走；滑块不管的键（如 Escape）照旧往下走。一般不直接用它，用下面的 `GlassFocusKeys`。

```ts
onCreate(): void {
  this.registerDisposable(
    glassKeys.handle(press => {
      if (press.key !== 'ArrowRight' || !press.modified) {
        return false;
      }
      this.showNextPage();
      return true;
    }),
  );
}
```

要点：Tab、有焦点时的 Enter 与空格（滑块除外）、`radio` 上的方向键由宿主处理，到不了这里；处理器里改组件状态前照常检查 `isDestroyed()`。

### `GlassFocusKeys`、`GlassElementRef`

一个控件在有键盘焦点时自己的按键。它是一个元素持有者（`IRenderedElementHolder`）：存成组件的字段，当作 `ref` 交给那个声明了角色、能得到焦点的元素；元素在，它就登记在 `glassKeys` 里，元素没了就退出，不用自己注册和注销。几个元素可以共用一个（步进器的两半）。构造：`new GlassFocusKeys(handler, keys = glassKeys)`。

```tsx
class Dial extends Component<DialViewModel> {
  private keys = new GlassFocusKeys(press => this.onKey(press));

  onRender(): void {
    <view ref={this.keys} accessibilityCategory="input" accessibilityLabel="音量" accessibilityValue={percent(this.viewModel.value)} />;
  }

  private onKey(press: GlassKeyPress): boolean {
    const next = sliderValueAfter(press, this.viewModel.value);
    if (next === undefined) {
      return false;
    }
    this.viewModel.onChange(next);
    return true;
  }
}
```

那个元素在库的组件里面时（`LiquidGlass`、`JfaGlass`、`GlassPressable`），交给它的 `elementRef`（`GlassElementRef` 就是这一个字段）：组件自己的 `ref` 得到的是组件，不是元素。

要点：处理器只在焦点在它的元素上时被问到，所以不用自己判断焦点；不是自己的键返回 `false`，让它继续往下走。

### 值的按键：`valueMoveOf`、`movedValue`、`sliderValueAfter`、`rangeAfter`、`toggleAfter`、`GlassValueMove`、`SLIDER_KEY_STEP`

「一次按键要一个值怎么动」的纯函数，库的控件都用它们，自己写的带值控件也该用，这样所有控件的方向一致：

- `valueMoveOf(press)` 返回 `GlassValueMove`：`1` 或 `-1`（几步），`'least'` / `'most'`（Home / End），或 `undefined`（不是调值的键，或带着修饰键：那是快捷键）。上和朝布局方向的方向键是加，下和反方向的是减；`press.rightToLeft` 为真时左右对调，上下不变。
- `movedValue(value, move, min, max, step)`：值这样动之后是多少，落在从 `min` 数起的步格上并夹在两端之间（走的是 `steppedValue`）。
- `sliderValueAfter(press, value, step = SLIDER_KEY_STEP)`：0 到 1 的滑块之后的值；不是它的键返回 `undefined`。`SLIDER_KEY_STEP` 是 0.05。
- `rangeAfter(press, thumb, lower, upper, gap, step?)`：双滑块里 `thumb`（`'lower'` 或 `'upper'`）动了之后的 `{ lower, upper }`，它停在离另一个拇指 `gap` 处。
- `toggleAfter(press)`：开关之后是开（`true`）是关（`false`），不是它的键返回 `undefined`。

### 列表的按键：`listMoveOf`、`GlassListMove`、`movedHighlight`、`scrollShowing`、`GlassListScroll`、`GlassTypeAhead`、`TYPE_AHEAD_PAUSE_MS`

在一列东西上用键盘移动高亮，`GlassSelect` 和 `GlassCommandPalette` 用它们，自己写的列表也该用：

- `listMoveOf(press)` 返回 `GlassListMove`：几项（下是 1，上是 -1）、`'first'` / `'last'`（Home / End），不是这些键或带着修饰键时是 `undefined`。
- `movedHighlight(current, move, count, usable)`：高亮之后在第几项。跳过 `usable` 说不行的项，到头停住不绕回；没有高亮（-1）时朝下从头、朝上从尾开始；一项都不能用时返回 -1。
- `scrollShowing(offset, viewport, top, height)`：让从 `top` 起高 `height` 的一项完整露出来，最少要滚到哪；已经露着就不动。
- `new GlassListScroll(owner, onMoved?)`：这样一个列表的滚动，组件存成字段，把它的 `ref` 和 `{...handlers}` 交给 `<scroll>`。`show(top, height)` 把一项滚进可见范围（列表还没布局就等布局完），`scrollTo(offset)` 立刻滚到某处，`offset` 与 `viewport` 是滚到哪、露出多高，`onMoved` 在人滚动它或它的高度变了时调用；`reset()` 说 `<scroll>` 就要换成另一个元素了。它也向 `glassInteraction` 报告滚动。
- `new GlassTypeAhead(now?)` 的 `find(text, titles, current, usable)`：把 `text` 接到正在打的词上，返回以这个词开头的项（不分大小写），没有就是 `undefined`；反复打同一个字母依次走过以它开头的各项；停 `TYPE_AHEAD_PAUSE_MS`（1000 毫秒）之后算新词。

### `GlassFocusGroup`

一组逐项得到键盘焦点、并在彼此之间传递它的元素：列表的各行。`new GlassFocusGroup((index, press) => boolean, keys = glassKeys)`，存成组件的字段，把 `item(index)` 当作第 `index` 项的 `ref` 或 `elementRef`（每次是同一个，不会因此重新渲染）；某一项有焦点时的按键先给处理器，`focus(index)` 把焦点移到另一项并滚进可见范围，`indexOf(element)` 说一个元素是第几项。下拉列表与命令面板用它：Tab 进到某一行之后，方向键带着焦点和高亮一起走，回车按的就是高亮的那一行。整组只该停一次 Tab 的（日历、表格），用 `GlassFocusKeys`。

### 宿主一侧的约定（`GlassHostBridge.d.ts`）

`glass_kit/src/GlassHostBridge` 是一个原生模块，和 Valdi 自己的 `valdi_core/src/DeviceBridge` 同一种做法，由宿主核心在它运行的每个平台上提供，库之外不直接用它。四个函数都可以没有：`observeKeys(observer)` 设置按键的唯一观察者（观察者得到 `key`、`shift`、`modified`，有键盘焦点时另有那个元素的 id 和它是否从右到左排），`observeFocusIndicator(observer)` 设置焦点环位置的唯一观察者（设置时如果已有焦点，立刻告知一次），`claimKeysWhileEditing(claimed)` 说有没有谁要编辑文字时的上下方向键，`moveFocus(element)` 把键盘焦点移到一个元素上并滚进可见范围。没有它们的宿主上，库照常运行，只是没有按键可听、没有焦点环可画。

### 还没有的

日历与能选行的表格是一个焦点加高亮和值，不是逐格移动焦点：格子多，而且表格只渲染看得见的行。Valdi 也没有表格、网格、列表框这些类别，读屏在日历与能选行的表格里听到的是选中的那一项，不能逐格浏览。焦点在被模态浮层盖住的按钮上时按 Enter 或空格，宿主把它吞掉，也不交给库。读屏对滑块的「增」「减」动作：Web 的镜像把滑块标成 `role="slider"` 并给出值，方向键也到得了控件，但读屏自己的调值手势（平台各有一套）还没有接到控件上。指针点到双滑块的拇指上并不把键盘焦点给那个拇指（单值的滑块会得到焦点），要用 Tab 走过去。`glassKeys` 之外的快捷键登记表。颜色选择器没有屏幕取色。悬停提示不随键盘焦点出现。Android 与 iOS 宿主的接入（宿主核心的能力已经在 `IHostPlatform` 上，默认什么都不做，两个宿主尚未实现）。
