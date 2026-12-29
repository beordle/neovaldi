# 坐标空间

引擎里每一处换算坐标、或把位置告诉 JS 与宿主的地方，都在这一份清单里。规则只有一条：

> **屏幕上在哪里，只问图层树。** 位置一律经真实的图层树逐层换算，不沿布局树把帧加起来。

布局帧不知道滚动、平移、缩放、旋转，也不知道正在进行的帧动画。把它们一路相加得到的是「内容里的位置」，不是「屏幕上的位置」；一旦路上有滚动或变换，两者就不同。触摸的 `absoluteX/Y`、悬停的绝对位置、`computeVisualFrameInRoot`、`Layer::hitTest` 都曾这样错过。

## 空间

| 名字 | 原点与方向 | 单位 | 谁用 |
|---|---|---|---|
| **表面**（surface，即触摸事件的 *window*） | 画布左上角，`x` 总是向右 | 点 | `EngineSession` 的全部出入口、`TouchEvent::getLocationInWindow`、`HoverEvent`、场景（`GlassScene`） |
| **图层**（layer） | 图层自己的左上角，`x` 总是向右，变换之前 | 点 | `Layer`、`GestureRecognizer::getLocation`、命中测试 |
| **布局**（layout） | 父元素的顶边与**起始边**：从左到右的布局里是左边，从右到左的布局里是右边 | 点 | TSX：`left`、`onLayout` 的帧、事件的 `x`、`absoluteX`、`deltaX` |
| **布局帧**（Yoga） | 父元素左上角，`x` 总是向右；不含滚动与变换 | 点 | `ViewNode::getCalculatedFrame`，只在布局内部使用 |
| **像素** | 画布左上角 | 设备像素 = 点 × 密度 | 文字排版（`TextLayout`）、字形图集、画布 |
| **CSS** | 浏览器视口左上角 | CSS 像素 = 1 点 | `web/page_*.mjs` |

根元素总以从左到右布局（`EngineSession::layoutTree`）；从右到左的布局来自某棵子树的 `direction` 属性。

## 两个空间之间唯一的换算

| 从 → 到 | 用 |
|---|---|
| 图层 ↔ 父图层 | `Layer::convertPointToParent` / `convertPointFromParent`；矩形用 `convertRectToParent`（转过的矩形得到包住四角的框） |
| 图层 ↔ 表面 | `Layer::convertPointToWindow` / `convertPointFromWindow`；整个图层的框用 `getAbsoluteVisualFrame` |
| 祖先图层 → 后代图层 | `Layer::convertPointToLayer`（后代不在其下时没有结果） |
| 图层 → 布局（元素之内） | `ViewNode::convertPointToRelativeDirectionAgnostic` |
| 表面 → 布局（根之内） | `ViewNode::convertRootVisualToDirectionAgnostic` |
| 节点 → 表面，此刻在哪里 | `EngineSession.cpp` 的 `visualFrameInRoot`：有视图的节点问图层，没有视图的才用布局 |
| 节点 → 表面，动画停下后在哪里 | `ViewNode::computeVisualFrameInRoot`：计入滚动、平移、缩放，不含旋转。只给无障碍树用 |
| 布局帧 → 图层的帧 | `SnapDrawingViewTransaction::setViewFrame`，按密度取整到像素 |
| 点 ↔ 像素 | 乘除 `Resources::getDisplayScale()`；场景与画布用 `SurfaceMetrics::density`，两者由 `EngineSession::apply` 一起更新 |
| CSS ↔ 表面 | 恒等：画布铺在视口左上角，页面不能缩放也不能滚动（`blockPageZoom`、`followViewport`） |

`ViewNode::convertPointToAbsoluteDirectionAgnostic` **不在此列**：它把布局帧相加。它是上游的公开接口，iOS 与 Android 原生绑定仍用它，这个引擎不用。见文末。

## `absoluteX` 从哪边量

从**起始边**量，和 `x`、`left`、`onLayout` 一样。依据是原生两端已经如此：iOS（`SCValdiTouches.mm`）与 Android（`GestureAttributesUtils.kt`）都报 `convertPointToAbsoluteDirectionAgnostic` 的结果，上游的 `ViewNode` 测试也钉住了它（宽 100 的从右到左的根里，左起 25 报为 75）。`GestureEvents.d.ts` 只说「在根元素之内」，没有说哪边。

方向取自**收到事件的元素**，不是根：`x` 与 `absoluteX` 因此总从同一边量，两者之差就是元素的原点，`anchorOfTap` 靠的是这一点。

## 清单

「滚」滚动偏移，「变」平移、缩放、旋转，「向」从右到左，「动」正在进行的帧动画，「密」密度。✓ 已计入；— 与它无关；✗ 没有计入，原因见说明。

### 引擎（`skip_drawing/` 与上游 `snap_drawing/`、`valdi/src/valdi/snap_drawing/`）

| 地方 | 进 → 出 | 滚 | 变 | 向 | 动 | 密 | 说明 |
|---|---|---|---|---|---|---|---|
| `Layer::hitTest`、`getLayerAtPoint`、`TouchDispatcher` 收集识别器 | 父图层 → 图层 | ✓ | ✓ | — | ✓ | — | `convertPointFromParent` |
| `TouchDispatcher::dispatchEvent`、`HoverDispatcher` | 表面 → 图层 | ✓ | ✓ | — | ✓ | — | `convertPointToLayer` |
| `GestureRecognizer::getLocation` | 图层 | ✓ | ✓ | — | ✓ | — | 识别器收到的事件已换算好 |
| `GestureRecognizer::getLocationInWindow` | 表面 | ✓ | ✓ | — | ✓ | — | 就是手指的位置，没有换算 |
| 拖动、滚动识别器的位移与速度 | 表面 | — | ✗ | ✓ | — | — | 手指在屏幕上走了多远。`LayerClass` 用 `resolveDeltaX` 定正负。缩放过的滚动视图里内容因此按缩放后的速度走 |
| `LayerClass`：触摸、点按、拖动、捏合、旋转、悬停事件的 `x/y` | 图层 → 布局 | ✓ | ✓ | ✓ | ✗ | — | 从右到左时用最终的布局宽度；宽度正在动画时 `x` 差那一段，静止后一致 |
| 同上，`absoluteX/Y` | 表面 → 布局 | ✓ | ✓ | ✓ | ✓ | — | 只经 `absolutePoint` 一个函数 |
| `LayerClass`：离开时元素已不在树上的悬停事件 | — | — | — | — | — | — | 报 `(0, 0)`：没有位置可报 |
| `ScrollLayerClass` 的滚动事件 | 图层 → 布局 | ✓ | — | ✓ | ✓ | — | 内容偏移，由 `ViewNodeScrollState` 换方向 |
| `EditableTextLayer::getFrameInRoot`（输入框的位置） | 图层 → 表面 | ✓ | ✓ | — | ✓ | — | 盖在上面的 `<input>` 或 `<textarea>` 与屏幕所见一样大 |
| `EditableTextLayer::getLayoutFrameInRoot`（避让键盘） | 图层 → 表面 | ✓ | ✗ | — | ✓ | — | 有意不计变换：避让本身是用变换做的，计入就会追着自己跑 |
| `EditableTextLayer::getCaretLayoutFrameInRoot`（避让键盘） | 图层 → 表面 | ✓ | ✗ | — | ✓ | — | 光标所在的那一行，截在输入框之内；输入框高过键盘上方的空间时用它代替整个框 |
| `TextInputSession::getOffsetAtPoint`（点到光标） | 表面 → 图层 | ✓ | ✓ | — | ✓ | ✓ | 与命中测试同一条路，`x`、`y` 都算；文字自己滚动的距离在 `EditableTextLayer` 里减去 |
| `TextCaretMap`（光标、选区、点到光标） | 像素 | — | — | — | — | — | 与 `TextLayout` 同一坐标；`TextLayer` 换成点，并加上竖直对齐的偏移 |
| `TextLayer`、`TextLayoutBuilder` | 点 → 像素 | — | — | ✓ | — | ✓ | 排版在像素里做，画时除回来 |
| `SkipGlassSceneBuilder`、`LayerRoot` 的玻璃速度 | 图层 → 表面 | ✓ | ✓ | — | ✓ | ✓ | 两者共用 `skipLayerSpace`，沿树往下传一个 `LayerSpace`。见「变换怎样画出来」 |

### 宿主（`host/`、`valdi_backend/`、`android/`）

| 地方 | 进 → 出 | 滚 | 变 | 向 | 动 | 密 | 说明 |
|---|---|---|---|---|---|---|---|
| 无障碍树的帧、能否触到 | 节点 → 表面 | ✓ | ✗ 旋转 | — | ✗ | — | `computeVisualFrameInRoot`。有意报动画停下后的位置：报途中的位置会让每个动画都不停地发出新的树 |
| 焦点环 | 节点 → 表面 | ✓ | ✓ | ✓ | ✓ | — | 宿主从左边报；`GlassFocusRing` 把自己放在 `direction="ltr"` 里读它 |
| 无障碍按下、键盘按下（合成的点按） | 节点 → 表面 | ✓ | ✓ | — | ✓ | — | 落在露出部分的中央，先验证触摸确实到得了 |
| 光标形状、按下时移动焦点 | 表面 → 图层 | ✓ | ✓ | — | ✓ | — | 命中测试 |
| `editingFieldBottom`（键盘避让） | 图层 → 表面 | ✓ | ✗ | — | ✓ | — | `getLayoutFrameInRoot`，理由同上；框太高、放不进键盘上方时改用光标那一行（`bottomToKeepClear`） |
| Android 的触摸、安全区 | 像素 → 表面 | — | — | — | — | ✓ | 除以密度。清单文件没有声明处理密度变化，变了 Activity 会重建 |

### 组件库与展馆

| 地方 | 用的坐标 | 说明 |
|---|---|---|
| `GlassAnchor.anchorOfTap`、`hangFrom` | 布局（根之内） | 触摸、`onLayout`、`left` 同一套坐标，不必告诉它方向。被挂的元素自己若缩放了，原点会差 (中心 − 触点) × (1 − 缩放)；组件库里没有这样的元素 |
| `GlassDrag` | 布局（根之内） | 位移用 `absoluteX/Y` 之差：元素按住时可能缩放。`left`、`right` 是布局的左右 |
| 滑块、分段控件、`GlassGeometry` | 布局（元素之内） | `x` 对 `onLayout` 的宽度 |
| `GlassOverlay`、展馆各处的 `onLayout` | 只用宽高 | 不用帧的位置 |

### 浏览器

| 地方 | 进 → 出 | 说明 |
|---|---|---|
| `page_input.mjs` | CSS → 表面 | `clientX/Y`。画布原点就是视口原点 |
| `page_tilt.mjs` | 设备 → 屏幕 | 重力的方向：x 向右、y 向下、z 向屏幕里，随屏幕旋转；iOS、Android 的宿主同此 |
| `page_accessibility.mjs`、`page_text_input.mjs` | 表面 → CSS | 元素以 `translate(x px, y px)` 摆放 |
| `page_text_input.mjs` 的键盘高度 | visual viewport → 表面 | 画布高 − `offsetTop` − `height` |
| `page_viewport.mjs` | 窗口 → 表面尺寸、密度、安全区 | 密度取 `devicePixelRatio`，最多 3；低于 2 的屏幕按两倍画。永远是屏幕像素的整数倍，否则浏览器会再缩放一次，字就糊了。密度单独变化时不一定有任何事件，所以帧循环每帧读一次（`followViewport().sync()`） |

## 变换怎样画出来

一条规则：**图层的缩放与旋转作用于它自己画的一切，和它的所有后代。** 与 `Layer::convertPointToWindow`、命中测试、上游的 Skia 后端是同一个意思；`//valdi_glass/skip_drawing:scene_builder_test` 在真实的图层树上拿两边对照。

场景的实例没有矩阵，只有一个框和（部分图元）一个绕中心的 `rotation`。`LayerSpace`（`include/valdi_glass/layer_space.hpp`）把沿途的变换合成为原点、两个方向的缩放、一个角度，每个图元按图层自己的坐标量好，再经它落到表面上。沿途没有变换时只是平移，结果与直接相加逐位相同。

| 量 | 在变换过的图层里 |
|---|---|
| 矩形、阴影、文字、图片、裁剪 | 框按两个方向缩放，绕图层中心旋转。裁剪的角度是 `ClipRect.rotation`，转过的裁剪不与外层的直裁剪合并 |
| 圆角 | 乘两个方向中较大的缩放，不超过短边的一半：胶囊仍是胶囊，圆仍是圆。四个角各有半径时，镜像和 90° 的旋转会把它们换到对应的角上（`LayerSpace::corners`） |
| 边框、模糊、斜面、折射的长度 | 乘两个方向缩放的几何平均 |
| 阴影的偏移 | 随图层一起缩放、旋转 |
| 文字、矢量图标 | 按未变换的尺寸排版，所以换行不变；字形按画出来的大小光栅化，每放大 1.25 倍换一档（`LayerSpace::raster_scale`），放大后仍清晰 |
| 图片 | 贴图的细节按变换之后占的像素取（`TextAtlas::place_image`），放大时换成更细的，以源图的像素为限 |
| 镜像（负的缩放） | 框不变，贴图的 UV 翻过来 |
| 玻璃的模糊级别、`Compact` 的判定 | 不变：那是材质，不是长度 |

有两种情形画不出来，各有一个固定的退路：

- **玻璃、网格渐变、渐变模糊的实例没有角度。** 转过的这一层放进一个转过同样角度的平面（`GlassScene::push_plane` 的 `turn`）：在平面里它和里面的一切都是正的，看上去整个转过去，背景仍按看到的位置取样。90° 的整数倍不需要平面，长宽对调就是准的。平面一次只有一个，所以已经在倾斜或转过的平面里的玻璃再转，仍画成正的；字形玻璃和融合组里的玻璃也是，它们的边框和阴影跟着正的框，里面的内容照常旋转。平面里的文字不从背景取色。
- **在两个方向缩放不同的图层里再旋转，会出现剪切。** 框加角度表达不了剪切，剪切被丢掉：保留中心、x 轴的方向和两条轴的长度。缩放均匀，或转角是 90° 的整数倍时没有剪切，是准的。

## 密度在运行中改变

窗口被拖到另一块屏幕，或浏览器缩放，密度会在会话中途改变。`EngineSession::apply` 收到新的密度时：

1. `Resources::setDisplayScale` 与 `LayerRoot::setSize`：之后的排版、取整、绘制都用新密度。
2. `relayoutForDensity`：有测量函数的节点重新测量（文字按整像素的字号量，密度不同宽度就不同），以像素保存的 `textShadow` 重新应用。用的是上游给 iOS 动态字号用的 `scheduleReapplyAttributesRecursive`。
3. `placeViewsOnPixelGrid`：每个视图重新取得自己的帧，按新的像素格取整。布局没有变时运行时不会重发，原来落在像素上的边就会停在两个像素之间。

不需要动的：字形与表情图以像素字号为键，新密度自然取新的，旧的留到图集整理时；画布与保留的层由页面按新尺寸重建。

一处不跟随：运行时创建时拿到的密度，只用来为每个模块的图片选一次密度变体，上游没有更改它的办法。

## 已知的限度

- **平面里再转的玻璃、字形玻璃和融合组画成正的，两个方向缩放不同的图层里再旋转会丢掉剪切**：见「变换怎样画出来」。命中测试按真实的形状算，这两种情形下看到的与点得到的因此略有出入。
- **旋转不计入无障碍帧**：`ViewNode` 不知道旋转。组件库里没有旋转的控件。
- **原生 iOS、Android 的 `absoluteX/Y`** 仍由 `convertPointToAbsoluteDirectionAgnostic` 把布局帧相加得出：滚动过的列表里报的是内容里的位置。要改须同时改两处：该函数改为 `convertRootVisualToDirectionAgnostic(convertSelfVisualToRootVisual(p))`，并让 `ValdiViewNode.kt` 以 `fromBoundsOrigin = true` 调用（Android 的触摸从视图的角量，iOS 的从 bounds 原点量）。只改其一会更错。这里没有原生平台可以验证，没有改。
- `ViewNode::canScroll` 与 `hitTestAccessibilityChildren` 先以未变换的布局帧判断点是否在内；只有原生绑定调用。
- `ensureFrameIsVisibleWithinParentScrolls` 不计祖先的缩放。
