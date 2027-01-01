# valdi_swiftui：在 NeoValdi 上跑 SwiftUI

一个自己实现的 `SwiftUI` 模块。App 照常 `import SwiftUI`，画面由 NeoValdi 的引擎画。

```
TSX 应用     JS 渲染器 + Yoga 布局  ─┐
                                    ├─ 同一个 Valdi 内核：元素树、手势、滚动、输入、无障碍 ─ 玻璃渲染
SwiftUI 应用  本模块（状态 + 布局）  ─┘
```

两边发给内核的是同一种渲染请求，内核不知道是谁发的，所以手势、输入法、无障碍这些只有一份。

## 分工

- **`Sources/SwiftUI`**：声明和运行时。只通过 `ElementBackend` 认识引擎，所以测试不需要引擎，在 Linux 上就能跑。
  - `Runtime/ViewNode.swift`：视图树上的位置。视图的值每次重算，位置上的状态、子节点、元素一直在。
  - `Runtime/PropertyStorage.swift`：把 `@State` 这类属性接到它所在位置的存储上。
  - `Runtime/LayoutItem.swift`、`API/Stacks.swift`、`API/LayoutModifiers.swift`：布局。父级给建议尺寸，子级回答实际尺寸，和 SwiftUI 的规则一样；不用 flexbox，引擎拿到的都是算好的绝对位置。
  - `Runtime/Pieces.swift`、`API/LazyContainers.swift`：一个位置交给容器的东西：一个布局项、一个分组，或「要用时再建」的一个视图。懒加载的容器只建看得见的和上下各半屏，其余的按同类的平均长度估；估得不准时在同一次更新里再排一遍，画面上看不到中间状态。
  - `API/Preferences.swift`、`API/GeometryReader.swift`：偏好值、锚点、坐标空间，各只有一套。横坐标从一行开始的那边算起，所以从右到左时所有数字不变，只由引擎的 `direction` 镜像；在窗口里的位置（`Runtime/LayoutItem.swift` 的 `Coordinates`）总从左边算起，换了方向的部分也对得上。
  - 建了但没显示的视图（滚出去的行、`ViewThatFits` 没选中的、容器没放出来的）由容器用 `note(_:shown:)` 标明：它们不算出现，不报偏好值，也不弹出东西。自己选择显示哪些子视图的新容器也要这样标。
  - `Runtime/Motion.swift`、`Runtime/ElementTree.swift`、`API/Motion`：动画。一次改动带着一个 `Transaction`，`Runtime/Scopes.swift` 让它对树的每个部分不同。引擎会的动画（一段曲线或弹簧，移动它认识的属性）交给引擎；延迟、重复、自定义曲线、路径和 `Animatable` 的视图在这里逐帧算。离开的视图由 `Runtime/Ghosts.swift` 留到转场结束；框架自己拿走的（页面、弹出的东西）不再有视图，只留下最后画出的元素，按 `Element.leaving` 退场。运行 App 代码的节点要用 `reading` 包住那段代码，否则它读的对象变了没人知道。
  - `API/Gestures`：手势。单个的手势由引擎识别，它也裁决滚动视图和手势谁得到手指；先后、同时的组合从手指的位置自己算。
  - `Runtime/Elements.swift`：和上一次的元素比较，只把变化编成 `valdi_glass_host/NativeTree.hpp` 定义的编辑指令。
  - `API/Path*.swift`、`API/ShapeDrawing.swift`、`API/Paint.swift`：形状和颜料。形状都化成 `Path`；系统样式、渐变、图片、内外阴影都化成 `Paint`，由同一处画到形状、文字、图标和画布上。
  - `API/Effects`：对一块内容整体做的事（模糊、调色、混合、遮罩、立体旋转、玻璃相融）。它们都是引擎里一个元素组的属性；引擎没有的写在声明旁边。
  - `Runtime/ResolvedText.swift`、`Typesetter.swift`、`TextNode.swift`：文字。`Text` 先变成一段段带样式的字，只有一种样式时交给引擎自己排，有几种样式、链接或图时再分段。会走的时间（计时、倒数）由 `API/Text/LiveText.swift` 说下一次什么时候变。
  - `Runtime/Drags.swift`：拖放。手指下的东西、能放的地方都在这里；放的地方在布局时登记，位置按滚动后的算，滚出去看不见的不算。只在 App 里面拖。
  - `HostPreferences`：系统里的「减弱动态效果」「降低透明度」「增强对比度」「反转颜色」、屏幕没有颜色、有没有读屏一类的工具在用，由宿主用 `swiftui_set_preferences` 告诉。网页问不出有没有读屏，要等镜像上来了一次不是指针也不是键盘的点击才知道。
  - `API/Accessibility/AccessibilityActions.swift`、`API/Data/Keyboard.swift`、`API/App/Commands.swift`：不用手指时能做的事。引擎的无障碍树说不了的（动作、标题级别、别的叫法、快捷键、谁听按键）放在元素的 `SpokenDetails` 里，由 `neovaldi_app_describe` 交给页面；页面按名字做事用 `swiftui_perform`，告诉焦点在哪用 `swiftui_focus`，每个按键先用 `swiftui_key` 问 App（浏览器的按键事件由 `valdi_glass/web/page_native_keys.mjs` 读）。没有 Command 键的键盘上，Control 既当 Command 也当 Control：`HostPreferences.lacksCommandKey`。App 把 `FocusState` 改掉就是把焦点拿走，运行时和页面各自放开。鼠标的位置用 `swiftui_hover` 告诉。
  - `API/Accessibility/SpokenDetails.swift`：上面这些话和它们的 JSON。`AccessibilityRotors.swift` 是转子、转子的去处、成对的标签和内容、相连的一组：转子在页面上是一个 `navigation`，里面每个去处一个按钮，按了先跑 `prepare`，再由 `SpokenGoal` 找到那个视图（没做出来的先让滚动视图滚过去），页面把焦点放过去、选中那几个字；标签用 `aria-labelledby`，相连的用 `aria-flowto` 和一个“前往”按钮。`AccessibilityGestures.swift` 是代替手势的动作：缩放（按钮，或 `+`、`-`）、滚动（按钮，或 Page Up、Page Down）、直接触摸（`application`）、按名字拖放（“拖动”之后，每个肯收的地方多出放下的动作，Escape 取消）。`LargeContentViewer.swift` 在长按时把小控件放大给人看。
  - `API/Text/Speech.swift`：怎么念：拼读、标点、音高写成 CSS 的 `speak-as` 和 `data-ssml`，读屏软件认不认由它自己决定；文字的种类（代码、文档）写成页面的角色。
  - `API/Gestures/Hold.swift`：长按之后手指去了哪。引擎只说长按开始了，后面的由 `onTouch` 说；拖放和放大都用它。
  - `API/TabCustomization.swift`、`Runtime/TabStack.swift`、`Runtime/MoreTabs.swift`、`Runtime/TabSidebar.swift`：标签页的边栏。宽窗口里 `.sidebarAdaptable` 的标签可以站在顶上的栏里，也可以站在左边的边栏里，用户自己换；窗口高过宽时边栏盖在页面上。叫出边栏的按钮只在宽窗口里有，站在栏那一行的开头，标签用剩下的地方：尽量居中，不够时靠着按钮排，不会被按钮或编辑时的边栏盖住；窄窗口只有底部的栏，没有这个按钮。标签多于地方时，按 Apple 文档说的做，规则都在 `TabRow`：顶上的栏里每个标签仍按自己的标题那么宽，整行左右滚动，选中的停在中间，两端淡出；底部的栏不滚动，地方先平分，标题长的从短的那里多拿一些，最多五个，超过或标题放不下时最后一个是「更多」，点开是其余标签的列表，再点进去是那一页，它的页面、导航位置和状态与在栏里时一样，离开「更多」再回来还在原处。列表里用户自己重排的「编辑」没有做。先后和藏没藏都由 `TabArrangement` 一处算出。App 给了 `tabViewCustomization` 时边栏有「编辑」：勾掉、排序、把段上下移、把标签钉到栏里（按图钉，或拖过去）；没有 `customizationID` 的不能改。藏起来的标签（`hidden`）页面还在，再出现时停在原处。手机上只有底部的栏，这些设置不起作用，和系统一样。
  - `API/ToolbarCustomization.swift`：用户自己排列的工具栏（`toolbar(id:)`）。角色是 `.editor` 或 `.browser` 的宽窗口里，`secondaryAction` 站在栏的中间，末尾的菜单里有「自定工具栏…」，改过的按工具栏的名字存在 `UserDefaults` 里；用户动不了的（`.disabled`）总站在能动的前面。别处它们都在末尾的同一个菜单里。站不下的按 `visibilityPriority` 从低到高收进这个菜单。菜单是导航栏的，里面的视图是页面的：`carried(from:since:)` 把页面那里的环境带过去。
  - `API/Motion/NavigationTransition.swift`、`Runtime/Zoom.swift`：页面、面板和全屏内容怎么来、怎么走（`navigationTransition`）。`.zoom` 从 `matchedTransitionSource` 的那个视图里长出来，再回到它里面：外形（位置、大小、圆角）和里面整页的缩放是两层元素，由引擎一起动画，半路上可以掉头。回去的地方到离开的时候才定（`Element.Leaving.late`），所以视图移动过也对；它不在了或看不见，就缩小淡出。源视图换了 `id`，旧的名字就没有了；标签页切走了的，也算看不见。打开以后源视图藏起来；手指向右或向下拖，页面跟着缩小，摸到的那一点始终在手指下面（所以从屏幕边上也能拖回去），放手时回去或弹回。`.crossFade` 只淡入淡出，要求减少动态效果的人看到的 `.zoom` 也是它。
- **`Sources/SwiftUIMacros`**：`@Entry`、`#Preview` 的编译器插件，自己说编译器的 JSON 协议，不依赖 swift-syntax。预览在 App 里不留下东西。
- **`Sources/Accessibility`**：App 自己画的图对看不见的人说什么（`AXChartDescriptor` 和它的轴、系列、数据点）。`accessibilityChartDescriptor(_:)` 把它变成一张表交给页面，页面放在镜像里那个视图的 `aria-details` 上。
- **`Sources/Symbols`**：符号能做的效果和它们的选项（`.bounce.byLayer`、`.variableColor.iterative`、`.replace.magic(fallback:)`），照苹果分成单独的模块，`SwiftUI` 带着它。这里只说效果要什么，怎么动由 `SwiftUI` 做。`.wiggle.left`、`.right` 和转动不随语言变，`.forward`、`.backward` 随语言变。逐层变化的颜色和 `variableValue` 用在哪些符号上，由名字和图形一起定（`SymbolSeries`）：名字里有波、格、点、光芒的符号，图形里做得一样的那几块就是它的层，填充的、放在圆里的也一样；别的符号没有这样的层，整个画出来。
- **`Sources/CoreTransferable`**：`Transferable`、各种表示和 `NSItemProvider`，分享和拖放共用。
- **`Sources/CoreGraphics`**、**`Sources/UIKit`**：SwiftUI 的 App 直接用到的那部分：颜色、画图（记成步骤，由页面画出来）、图片文件（PNG、JPEG、GIF 的第一帧、WebP、SVG；显示时由页面解码，按看到的大小（算上 `scaleEffect` 这类放大）缩小，不占原图那么多内存）、资源目录（`Assets.swift`）、`UIView`、屏幕和窗口、触感（`sensoryFeedback` 也走这里）、剪贴板、点按和拖动手势、图层（`layerClass`、子图层、内容图片）。`jpegData`、`pngData` 当场就要结果，浏览器给网页的解码却都是异步的，所以 JPEG、PNG、GIF 由 `Sources/CPictures` 在 App 里解码，再由页面当场编码；别的格式和图标得到 `nil`，日志里说明。`UIViewRepresentable` 把它们放进 SwiftUI。剪贴板（`UIPasteboard`）里是 App 自己放的和用户粘贴进来的东西；别的 App 复制的，网页只许在用户粘贴时看：`PasteButton` 按下时由浏览器问用户。用户离开过网页，App 自己放的就当作已经被换掉。`localOnly` 的东西只留在 App 里（网页没法叫系统别把它传给别的设备），到了 `expirationDate` 就收回，系统剪贴板里的只在用户没离开过网页时收得回。`UIImageWriteToSavedPhotosAlbum`、`UISaveVideoAtPathToSavedPhotosAlbum` 把照片、视频交给用户：手机上是系统的共享面板，里面可以存进相册，没有共享面板的浏览器就下载；用户没要时，完成的回调收到 `PHPhotosErrorDomain` 3072。这个回调的选择子写成 `Selector(类.方法)`，网页的 Swift 没有 Objective-C，`#selector` 编不过。`UIDevice` 的电量只有一部分浏览器肯说，不说时是 `unknown`；朝向是网页跟着转的朝向。`isIdleTimerDisabled` 用浏览器的屏幕常亮。
  - `UIKit/Views`：`UILabel`、`UIImageView`、`UIStackView`、`UIVisualEffectView`（`UIGlassEffect`、`UIGlassContainerEffect`、`UIBlurEffect`）。它们只说要什么，字、图和玻璃由 `SwiftUI/API/App/ViewContents.swift` 用 SwiftUI 那边同一套视图画，所以两边的字一样宽、玻璃是同一种。约束（`UIKit/AutoLayout` 里的求解器）按优先级解任意组合的等式和不等式，不只是贴边。`UIView.animate` 走 SwiftUI 的同一条动画，在 `updateUIView` 和 `layoutSubviews` 里说的也是。没有的：`UIVibrancyEffect`、键盘布局参考线、断字、制表位、文字阴影和描边、图层阴影、关键帧和转场、图标效果（`addSymbolEffect`）。
- **`Sources/CoreText`**：一行字的字形：哪几段、哪些字形、各在哪里、轮廓是什么。App 自己不带字体：第一次问时由页面的 `fonts` 服务（`page_fonts.mjs`）交来引擎写字用的那两个文件（英文和代码），`FontFile`、`FontOutlines`、`FontLayout` 从里面读出按粗细和大小变化的轮廓、连字和字距，和引擎排出来的一样（`Tests/CoreTextTests/reference.json` 是拿引擎用的排版库算的，字体换了用 `tools/font_reference.py` 重写）。这两个字体没有的字（中文、表情）由浏览器写，没有人知道它画成什么样：字形是 0，轮廓是 `nil`，宽度照浏览器量的留出来，绝不拿别的形状顶替。字体说自己的一切（上下伸、基线、字宽）都按它的矩阵算。没有画字的函数（`CTLineDraw` 等；`CGContext` 只记步骤，不填路径），也没有 `CTFramesetter`、`CTTypesetter`、字体描述、`CTFontCreateForString`（页面不知道浏览器拿哪个字体代替）和 `CTLineBoundsOptions.includeLanguageExtents`（要各种语言常见字形的高低，这两个字体里没有）。
- **`Sources/Spatial`**：双精度的角、点、向量、大小、转动，照 Apple 文档的声明，`SwiftUI` 带着它。没有 `simd` 的类型，所以和它们互相转换的初始化没有；`AffineTransform3D`、`Pose3D` 还没有。
- **`Sources/SceneKit`**：三维场景：节点、几何体、材质（含着色器片段）、灯、点选、动画、手指转动镜头，有透视和没有透视的镜头。它只算出「画哪些网格、用什么参数」，交给 `UIKit/MeshRenderer.swift` 的 `_MeshRenderer`；网页上由 `valdi_glass/web/page_mesh_renderer.mjs` 用 WebGPU 画成一张图，引擎把这张图放在视图的位置。浏览器没有 WebGPU 时三维部分和图片不画。`Image(decorative:scale:)` 走同一条路：换一张图只换纹理，不重新布局，所以可以放实时画面。
- **`Sources/Charts`**：图表，按 Apple 文档里 Swift Charts 的声明：各种标记、比例尺、坐标轴、图例、注释、选中、滚动，和一次给出整批数据的写法。只用 SwiftUI 的图形、文字和布局做成；外观相同的标记合成一条路径，成千上万个时画成一张图，所以上万个点也画得动。朗读和自动化测试能找到每个标记（「星期，周一」「销量，12」）。没说的样子都是照苹果的图量的：柱子占一格的 0.7（并排的再各占自己那份的 0.7），叠柱只有最外面的一头是 2 点的圆角；横轴的标签在自己的线右边 4 点，线一直画到标签底下；藏起来的轴不把刻度凑成整数，有负数时也一样；线不穿过空心的符号。刻度从哪到哪只看数据，和标记是哪种无关（苹果的文档这样说，图上也是），所以数字或没写单位的日期上，第一根和最后一根柱子会伸出图外半根，要留地方用 `chartXScale(range: .plotDimension(padding:))`。这几样没有图可量，是估计的：深色里网格线的颜色、第三个以后的符号的次序、线上符号的默认大小。
  - 空间里的图（`Chart3D`）和平面的用同一套标记、比例尺、坐标轴计划、图例和朗读（`ChartModel`、`AxisPlan`、`MarkElements`），多一个方向 `z`。`Solids.swift` 把标记和 `SurfacePlot` 变成网格，看上去一样的合成一个；`Chart3D.swift` 的 `Sight` 是唯一决定「空间里的一点在图上哪里」的地方：网格由 `SceneKit` 按它画，轴线、标签、朗读的位置也按它算。空间没有从右往左读这回事：语言从右往左时，图、标签、朗读的位置和手指的方向都不翻过来，只有标签里的字按语言排。整块空间每边长 1，`symbolSize` 和 `range:` 都用这个单位。手指拖动就转（左右是方位，上下是倾斜，不翻过顶），也能用键盘和读屏软件转「视角」；默认没有透视。函数算不出数的地方是洞，只差一个点的（`sin(h)/h` 在 0）用旁边的极限补上。`chart3DRenderingStyle` 只有 visionOS 有，`chartZSelection(range:)` 的文档没说手指怎样选，都没有声明。
- **`Sources/HostServices`**：系统模块通向页面的唯一一条路。页面有几项服务，每项有几个函数（`camera.open`）；`HostServices.call` 带上几个值和一段字节去调用，回答可以当场给（`now`）、以后给一次（`ask`）或给很多次，调用随 `HostCall` 一起结束，任务取消、视图离开都会让它停。照片、相机和视频的画面留在页面，回答里只有编号，没人用了用 `pictures.release` 还回去。职责分三层：声明苹果接口的模块决定每个回答是什么意思（没有权限、没有设备、被占用各是哪种状态）；`HostServices` 只管传，不认识任何一项服务；页面这边 `valdi_glass/web/page_services.mjs` 按名字分派，一项服务一个文件（`page_camera`、`page_photos`、`page_pictures`、`page_exchange`、`page_video`、`page_player`、`page_recorder`、`page_location`、`page_map`、`page_fonts`、`page_motion`、`page_notifications`、`page_clipboard`、`page_device`、`page_sound`、`page_speech`、`page_documents`、`page_edges`）。加一个系统模块就是加一个 Swift 目标和一个页面文件，C 接口不变。测试里由 `HostServiceProvider` 的替身扮演页面（`Tests/SystemModuleTests/FakePage.swift`）。震动、复制、打开链接、收键盘不要回答也没有状态，仍是各自的一个 C 函数。
- **`Sources/Photos`**、**`Sources/PhotosUI`**：用户的照片。网页看不到相册，用户一张张给：`PhotosPicker`、`PHPickerViewController` 打开浏览器的选择框；选择框说不出「最多几张」和先后，超过时、要按顺序时、浏览器要求再点一下时，由自己的一页接着选；`photosPickerStyle` 的 `.inline`、`.compact` 把这一页放在视图里。按截图、连拍等等筛选要相册才知道，所以没有声明。`PHPhotoLibrary` 的授权总是 `restricted`。内容在 `loadTransferable` 时才读进 App。
- **`Sources/AVFoundation`**：相机，照苹果的会话、输入、输出和预览层。授权状态就是浏览器的：问过没有、允许、拒绝，不安全的网页和没有相机接口的浏览器是 `restricted`。`startRunning()` 不等相机打开，照片会排队等它。没有人看网页时（切到别的标签页）相机就关上，和系统一样发 `wasInterruptedNotification`，原因是 `videoDeviceNotAvailableInBackground`，回来时重新打开。预览的每一帧从页面直接到引擎，不经过 App 的内存。闪光灯、变焦、对焦以浏览器对这台相机说的为准；二维码要浏览器有 `BarcodeDetector`，没有时 `availableMetadataObjectTypes` 是空的。逐帧的像素（`AVCaptureVideoDataOutput`）和录像没有声明。
  播放也在这里（`AVPlayer.swift`、`AVPlayerItem.swift`、`AVAsset.swift`）：一个 `AVPlayerItem` 有了播放器才在页面打开一个 `<video>`，画面和相机走同一条路到 `AVPlayerLayer`。浏览器不让没有碰过的页面出声：这时 `timeControlStatus` 停在 `waitingToPlayAtSpecifiedRate`，用户第一次碰页面就开始。页面看不见时，正在显示的视频会停，只有声音的继续（`audiovisualBackgroundPlaybackPolicy`）。能放哪些编码由浏览器决定；别的网站的视频要对方允许（`Access-Control-Allow-Origin`）才能显示。`AVAsset` 的轨道最多有一条画面、一条声音，有大小（浏览器已经转正，`preferredTransform` 是单位变换）和长度；有的浏览器不肯说视频有没有声音，这时问声音轨道会抛错。编码格式、帧率和语言浏览器不说，所以没有声明。倒放、逐帧、画中画没有声明。
- **`Sources/AVFAudio`**：声音。`AVAudioPlayer` 当场就知道文件有多长、几个声道，由 `page_sound_files.mjs` 读文件头；浏览器放不了的 CAF、AIFF、IMA4 和 Apple Lossless（`page_lossless_sound.mjs`）在页面里变成普通的波形文件。`AVAudioRecorder` 在录音开始时才由浏览器问用户；录下的东西只写进 App 的文件，边录边写。`setActive(false)` 会停下还在放、还在录、还在念的，并抛出 `isBusy`。浏览器不会编 AAC 时，要 AAC 的 `.m4a` 里放的是 Opus，`settings` 和 `format` 照实说，并打印一行。写到 `/dev/null` 就只量音量，什么也不留。`AVSpeechSynthesizer` 用浏览器的声音，没有声音时朗读以 `didCancel` 结束；浏览器一次只念一段，几个 `AVSpeechSynthesizer` 轮流念；**有些浏览器的声音在它们的服务器上，要念的文字会发过去**，这些声音的 `quality` 和本机的一样，苹果的接口没有地方说这件事。
  - 没有 `Speech`（听写）：浏览器的识别只听麦克风，不收 App 给的声音，有的还把声音发到服务器，而苹果的接口是 App 把录音交进去。也没有 `AVAudioEngine`。用到它们的 App 编不过，而不是装作听不见。
- **`Sources/AVKit`**：`VideoPlayer` 和 `AVPlayerViewController`，控件是自己的：播放、前后十秒、进度、速度、静音、全屏，播放三秒后自己收起。
- **`Sources/QuickLook`**：`quickLookPreview` 和 `QLPreviewController`：图片、视频、声音、文字在 App 里显示；网页和 PDF 放在盖住那一块的 `<iframe>` 里，网页里的脚本不会运行，也不会从网络上取任何东西（写它的人不会知道有人打开了），里面的链接在新标签页打开，PDF 要浏览器有自己的阅读器。别的文件显示名字、大小和共享按钮。
- **`Sources/CoreLocation`**：位置。`requestWhenInUseAuthorization`、`liveUpdates` 时才由浏览器问用户，在那之前 `startUpdatingLocation` 只是记着；授权状态就是浏览器的，不安全的网页是 `restricted`，「总是允许」只能得到「使用期间」。距离按 WGS84 椭球算。`trueHeading` 总是 -1（没有磁偏角的数据）。没有 `CLGeocoder`（要一个地址服务）、区域监测、信标和后台更新。
- **`Sources/MapKit`**：地图。SwiftUI 的 `Map`（相机、标记、标注、用户位置、线、面、圆、选中、控件、`MapReader`）、旧的 `Map(coordinateRegion:)` 一族、`MKMapView`，和 `MKMapPoint`、`MKMapRect`、`MKCoordinateRegion` 的墨卡托算法。**底图由页面画，其余都在 App 里画**：`valdi_glass/web/page_map.mjs` 让 MapLibre GL JS（BSD-3-Clause，原样放在 `web/maplibre/`，第一次出现地图时才载入）按 App 给的相机画一张图，和相机、视频的画面走同一条路交给引擎；同一帧里标记按同一个相机放好，所以手指拖得再快两边也不会错开，SwiftUI 的标注、玻璃和裁剪照常盖在地图上。手势、惯性、滚轮和飞行都由这个模块算，不用那个库的。地名按 App 的语言（中文、英文等），用设备的字体，深浅色跟随 App。
  - 没有写明来源时用 OpenFreeMap（OpenStreetMap 的数据，免费、不用密钥，**不保证一直可用**）。**换来源不用改 App**：把 `<meta name="neovaldi-map">` 写成 TileJSON 的地址、一个 `.pmtiles` 文件的地址（自己放一个文件就行，服务器要支持按范围读），或者一份完整的 MapLibre 样式；`stage_web.sh` 从 `MAP_SOURCE` 填它。前两种要用 OpenMapTiles 的图层命名。来源的署名一直显示在地图上，App 去不掉。地图露面之前不请求任何东西；**地图露面后，看的是哪一块会告诉来源的服务器**。
  - 没有网络、来源拒绝、浏览器画不了时，地图上写明是哪一种，标记和 App 自己的线、面、圆照样在；网络回来会自己再试。来源迟迟不回答时写着正在载入，只缺一部分时下面有一行小字。
  - 不用手指也能用：地图是一个可以用 Tab 走到的元素，方向键移动、`+` 和 `-` 缩放，读屏软件有同样的动作；能选中的标记是按钮。页面上有很多地图时，同时在画的最多 8 张，别的保持上一张画面，动到时再画。
  - 只有 `.standard` 这一种地图样式：没有卫星图、路况和真实地形的数据，`elevation: .realistic` 显示的是立体的房子。也没有搜索、地址、路线和街景（要另外的服务），用到它们的 App 编不过。`MKMapView` 没有聚合、拖动标注和自己画的 `MKOverlayRenderer.draw`，标注视图用 `dequeueReusableAnnotationView(withIdentifier:)`，没有登记类的那一种。坐标都当作 WGS 84；中国大陆的坐标偏移没有处理。
- **`Sources/CoreMotion`**：设备怎么拿、怎么动，来自浏览器的 `devicemotion` 和 `deviceorientation`。要问用户的浏览器在 `start…` 时问；Safari 要用户碰一下才肯问，就等他们下一次碰页面；拒绝了是 `CMErrorNotAuthorized`，没有传感器是 `CMErrorNotAvailable`。只有 `xArbitraryZVertical` 一种参考系；磁力计不可用，没有计步器、高度计和活动识别。
- **`Sources/UserNotifications`**：App 自己发的通知，时间间隔和日历两种触发。**还没到时间的通知只在网页开着时算数**：网页关掉，等着的就没了，App 下次启动要重新加；看不见的网页里时间走得粗，手机可能让整页停下，醒来后补上（重复的只补一次）。已经显示的由页面的 `sw.js` 收点按，网页关了再点会重新打开 App，但 App 听不到是哪一条。动作按钮只有带 `foreground` 的才把网页带到前面。声音是系统的通知声，指定的声音文件放不了。没有推送、按地点触发、`provisional` 和在通知里打字。
- **`Sources/Network`**：只有 `NWPathMonitor`。浏览器不说是哪种网络时，接口类型是 `other`；`isConstrained` 是用户要求省流量。网页没有套接字，所以没有 `NWConnection`。
- **`Sources/SafariServices`**：`SFSafariViewController` 在浏览器的新标签页里打开网站，App 里留一页等用户回来：多数网站不许放进别人的框里，而且被拒绝时没有人知道。
- **`Sources/StoreKit`**：只有请用户评分。苹果的说明里它也只在合适时才问，不是从 App Store 来的不问；网页就是这样，日志里打印一行。没有内购。
- **`Sources/SystemScreens`**：系统替 UIKit 显示的画面，现在是 `UIImagePickerController` 的相机、选照片和裁方形，用 SwiftUI 和上面两个模块做成。
- **系统的手势**：`defersSystemGestures` 让从那几条边进来的手指归 App，浏览器不拿它去翻上一页（`page_edges.mjs`）。没有浏览器会说触控笔被点了两下或捏了一下，所以 `onPencilDoubleTap`、`onPencilSqueeze` 从不发生；`persistentSystemOverlays` 只是愿望，浏览器不听。
- **把文件交出去**：`fileExporter` 的各种写法和 `fileMover` 在有保存对话框的浏览器里把文件写到用户选的地方，别的浏览器是下载；App 看不到那个地方，结果里的 `URL` 是移走之后 App 还能读的那一份。`fileDialogCustomizationID` 和 `fileDialogDefaultDirectory` 决定对话框从哪里开始；只对 macOS 有效的那些（按钮和文件名的说法等等）和在手机上一样不起作用。`ShareLink` 的链接和文字用系统的分享面板，没有时给一个文本文件。
- **App 的文件**：重新加载网页后还在。规则照苹果的文档：`Documents` 和 `Library`（`Application Support`、`Preferences`）一直留着；`Library/Caches` 也留着，但空间很少时在 App 启动前清空，运行时从不清；`tmp` 只在这一页里有。文件的树只有一份，在页面的 `valdi_glass/web/page_files.mjs`；留到下一页由三个文件做：`page_kept_files.mjs` 把 App 一口气做完的改动作为一次提交，`page_files_worker.mjs` 在浏览器的私有文件系统（OPFS）里写，`page_files_store.mjs` 是写法。
  - 只往后写，不覆盖：一次改动写完校验过才算数，所以网页在任何时刻关掉，下一页看到的是改动之前或之后的样子，不会是一半，不管 App 是不是用 `.atomic` 写的。网页藏起来或关掉时还没写完的（最多约 4 MB）当场放进 `localStorage`，下一页接着做，就像是它自己改的：还是写不下时，那些内容照样读得到，用户也会再听到一次；再大的，浏览器会先问用户要不要离开。网页正在关掉的那一刻，浏览器什么都不再取：App 在最后一次保存里能写，但读不出还没读过的大文件（4 MB 以上），那次读得到读写错误。
  - App 从第一行起就能读：启动时只读目录和小文件，大文件在 App 读它时才当场取，一次最多 1 MB，不整个放进内存。OPFS 的同步读写只在 worker 里有，而 App 跑在页面的线程上，页面不许等 worker，所以读走的是对 Blob 的同步请求；不许这样请求的浏览器在启动前全部读进内存，App 自己写的也留在内存里。在大文件里零散地改几个字节，只取、只写那几处。交给用户的文件（共享、下载）是当时的样子，App 随后删了它也不影响。
  - 一个 App 同时只有一页能改文件（Web Locks 的 `neovaldi-files:<名字>`），先打开的那页有。别的页面照样能用，看到的是它启动时的文件：改 `Documents` 和 `Library` 会得到 `CocoaError.fileWriteVolumeReadOnly`，`Caches` 和 `tmp` 只在它自己的内存里改；页面底部说明这件事，按「改在这里使用」就把文件要过来并重新加载，别的页面不动；拿着文件的那页如果还有存不下的东西就不给，仍这样提示。那页关掉后，剩下的页面会说一声，重新加载就能保存；它不会自己接着写，因为它看到的可能已经是旧的。
  - 没有空间时写入得到 `CocoaError.fileWriteOutOfSpace`，算上还没写完的所有改动；从 `tmp` 移进来、把文件加长也一样。第一次打开就没有空间时也是这样。有的浏览器为了不让网站认出用户，报的剩余空间比实际多：这时头一次写已经成功返回，一会儿才发现写不下，页面告诉用户（一次），之后的写入才得到这个错误；有了空间会自动补上，下次启动前也会先清空 `Caches` 腾地方；App 删掉那些写不下的，后面的写入马上就有地方。
  - 不许网页存文件的浏览器（有的无痕窗口）照常运行，文件只在内存里，日志里说一行。能存却打不开时（读写出错、一直没有回答）不当作没有文件：`Documents` 和 `Library` 只读，页面底部说明。App 存过用户的东西、用户也碰过页面之后，才请浏览器别自动清掉它（`navigator.storage.persist`），只问一次。
  - 同一个网址下的几个 App 各有各的文件，默认按网页所在的文件夹分；`stage_web.sh` 的 `APP_ID`（网页里的 `neovaldi-app-id`）给一个固定的名字，换了文件夹也找得到。**有了用户之后不要再改它。**
  - `UserDefaults` 在这里要有人叫才写进文件，页面在 App 做过事后半秒和网页藏起来时叫一次（`swiftui_settle`）。`@SceneStorage` 是每个标签页自己的，不在 App 的文件里，而在浏览器的 `sessionStorage`（`page_scene_values.mjs`）：重新加载、离开再回来、浏览器恢复标签页时还在，不能改文件的那一页也一样；标签页关掉就没了，和苹果说的「窗口关掉，数据也没了」一样。
- **视频**：`UIKit/Video.swift` 的 `_VideoDecoder`，是页面的 `video` 服务，用浏览器的解码器做。解出来的画面留在页面。
- **`Sources/NeoValdiHost`**、**`Sources/CNeoValdi`**：和引擎之间的 C 接口。网页上由 `valdi_glass/web/page_native_app.mjs` 接起来。
- **`web_system`**：Swift 在网页的 wasm 里缺的系统部分，单独一个包，只在为网页编译时用。`WebTasks` 让 Swift 的任务在网页的事件循环里轮流跑（网页只有一个线程，不许等待）；`Dispatch` 是同一条线程上的 `DispatchQueue`、定时器等：`sync` 和苹果的一样，先把排在前面的做完再轮到自己（网页关掉前的最后一次保存靠的就是它），等不到结果的等待会带着说明停下；`RunLoops` 补上 Foundation 的 `Timer` 底下缺的几个函数和 `RunLoop.main`，`Timer` 本身是苹果开源的原版（`Timer.publish` 在 `Sources/Combine/RunLoop+Scheduler.swift`），还有 `OperationQueue` 和按名字发、按名字听的通知（wasm 的 Foundation 只有按类型的）；`FoundationNetworking` 是苹果开源的原版，传输由浏览器的 `fetch` 和 `WebSocket` 来做；`LanguageData` 让 App 不带 Foundation 的语言数据（见下）。检查：`tools/check_web_system.sh`。
- **`Sources/XCUITest`**：苹果的界面测试接口（`XCUIApplication`、查询、点按、滑动、打字、截图），给没有它的 Linux 用。测试在本机跑，由 `tools/ui_test_page.mjs` 打开 App 的网页，靠无障碍镜像找控件，用真的触摸和键盘操作。
- **`Sources/Demo`**：示例应用。

## 用法

```sh
swift test                       # Linux 或 macOS，不需要引擎
valdi_swiftui/tools/stage_web.sh <输出目录>   # 编 Demo 并放进一份网页，需要 Swift 的 wasm SDK
tools/ci/swiftui_web_checks.sh   # 在仓库根目录：检查网页上的系统模块，再编 Demo、在 Chromium 里用一遍，并跑下面各页的检查；CI 里也跑它
```

### 把一个现有的 App 原样编成网页

```sh
SWIFT_WASM_SDK=<swift sdk list 里的名字> valdi_swiftui/tools/run_app.sh <输出目录> [<模块名>=]<源码文件夹>...
```

给出的文件夹里所有 Swift 文件编成一个模块，和 Xcode 的一个 target 一样；其余文件放进 App 的 bundle。源码不改，只有条件编译里的 `os(iOS)` 当作成立。`EXCLUDE` 跳过一些文件，`PACKAGES` 加上 App 依赖的 Swift 包，写法在脚本开头。文件夹前写了模块名的，是 App 自带、自己 `import` 的模块，有自己的 `Bundle.module`。

- 文字表（`.xcstrings`）由 `tools/compile_strings.py` 编成每种语言一份的普通文件，复数和按设备区分的写法都在里面；Xcode 会从它生成的名字也一起生成。
- 缺的框架（地图、内购这类）编不过，不会悄悄变成空的画面。想先看别的部分时，自己写一个替身包，用 `PACKAGES` 给进去。
- 输出目录里的 `licenses/` 要和网页一起发布：里面是 Swift、Foundation 和 ICU 的许可证。

### 图片和颜色的资源目录

```sh
python3 valdi_swiftui/tools/compile_assets.py <App 文件夹> <目录.xcassets>... [--swift <Assets.swift>] [--module]
```

自己画的图标（`.symbolset`）由 `tools/symbol_templates.py` 从模板读出：九种粗细、三种大小各取自己的那一份，模板只有三种粗细时在中间插值；颜色分层（单色、分级、调色、多色）和基线照模板。

它把目录变成 App 文件夹里的 `Assets.catalog`：普通的图片文件和一个 `index.json`，`Image("名字")`、`Color("名字")`、`UIImage(named:)` 等从这里找，按倍数、深浅、对比度和手机平板挑最合适的一份；`AccentColor` 就是 App 的强调色。`--swift` 另写一份 Xcode 会生成的名字（`Image(.logo)`、`Color.paper`）；Swift 包里的目录加 `--module`，放进这个目标的资源（`.copy("Assets.catalog")`），由 `Bundle.module` 找到。网页显示不了的（PDF）会在编译时说出来，不会放进去。找不到的名字在日志里说一次，什么也不画。

### 在网页上跑 App 现有的界面测试

测试目标依赖 `XCUITest`，照常 `import XCTest` 和 `XCUITest`。`UI_TEST_PAGE` 是 App 网页的地址，`NODE_PATH` 要能找到 Playwright；App 用到共享内存时，用 `valdi_glass/tools/serve_webgpu.py --isolated` 提供网页。

```sh
UI_TEST_PAGE=http://localhost:8794 swift test --filter MyUITests/testOne   # 一次一条：Linux 的 XCTest 失败后停不下一条测试，这里失败就结束进程
```

- 启动参数、环境变量和测试给的本地文件会带进网页；App 退出时浏览器里存下的文件留给下一次启动，和设备上一样：每条测试有一个自己的浏览器，`terminate()` 就是突然关掉网页。
- 每次操作前后都等画面停下来：滚动中的列表停下时才报新的位置。
- 画面只在截图时真画，所以测试不受软件渲染的速度拖累。

App 自带的文件放在网页旁边，用 `<meta name="neovaldi-app-files">` 指出清单，App 里从 `Bundle.main` 读；Swift 包的资源是其中的 `<包>_<目标>.bundle` 文件夹。读者的语言在 `UserDefaults` 的 `AppleLanguages` 里。wasm 版的 Foundation 有三处不同：`Locale.current` 不知道读者的地区，不写 `locale` 的 `value.formatted(…)` 按国际英语写（`Text` 和本库的格式不受影响）；`Bundle.main` 的文字总取英文，要自己选 `.lproj`；列目录时会丢掉 `Localizable.strings` 的最后一个字母，要另放一份 `Localizable.string`。

### 网页版的大小和语言数据

Foundation 自带约 34 MB 各国语言的数据（日期、数字、排序、地区名等），比 App 的其余部分还大。网页版的 App 不带它：`stage_web.sh` 用 `tools/language_packs.py` 从 SDK 里取出来，拆成网页旁边的 `languages/`，`valdi_glass/web/page_languages.mjs` 在 App 启动前下载公共部分和读者的语言，交给 Foundation。结果和带着完整数据时一样，没下载的语言会写成英文或通用格式。

- App 不管读者是谁都要写的语言，在 `<meta name="neovaldi-app-languages">` 里写出来，用空格分开；`stage_web.sh` 从 `APP_LANGUAGES` 填它。
- 同一处还能写另外两包：`encodings`（Unicode 以外的编码）、`transforms`（文字转写，如汉字转拼音）。它们大，用到的 App 少，所以默认不下载。
- 一次最多十包，公共部分算一包。先算 App 写明的，再算读者的。
- 依赖 `NeoValdiHost` 的 App 都是这样，自己放网页的要带上 `languages/`：`tools/sdk_language_packs.sh`。
- 装了 Binaryen 的 `wasm-opt` 时，`stage_web.sh` 会再压一遍代码，约小四分之一。

## 约定

- 签名照苹果的文档写，不为了让某个 App 通过而放宽。没做的就不声明，让它编译不过，不要写一个什么也不做的空壳。
- 没写 `spacing` 时，上下两段文字之间是 0，别的都是 8；容器要的距离是它边上那些视图要的，`VStack` 和 `VStackLayout` 一样。0 是从三张苹果的图量来的，都是小字；大字可能不同，还没有图可量。
- 布局的行为用 `Tests/SwiftUITests/LayoutTests.swift` 里的数字锁住，测量次数随嵌套深度怎么涨由 `CostTests` 锁住。
- 新的视图、修饰符或状态加进 `RebuildTests` 的模型：它随机改状态，每一步都要求画面和「同样状态从零建」的一样。改运行时之后用 `REBUILD_SEEDS=200` 多跑一些。
- `python3 tools/api_coverage.py --missing` 按苹果文档的目录说出还缺哪些声明；iPhone App 用不到的（别的系统、别的框架、小组件）和理由写在 `tools/api_scope.json`。
- 自动化测试靠无障碍信息找控件：`accessibilityIdentifier`、名称、值、选中和禁用都要到网页的镜像上（`data-testid`、`aria-label`、`data-value`、`aria-pressed`、`aria-disabled`）。新控件要有名称，只有图标的按钮由 `SymbolNames` 命名。
- 相机、照片和 UIKit 的选择器由 `node tools/system_check.mjs <网址>` 守着：它打开 Demo 的 `--gallery system`，用浏览器自带的假相机拍照、选图、裁图，再试一遍拒绝权限和没有相机。播放、录音、朗读和快速查看由 `tools/media_check.mjs` 守着（`--gallery media`），位置、通知、剪贴板、网络和交出文件由 `tools/device_check.mjs` 守着（`--gallery device`），前三者共用 `tools/gallery_checks.mjs`。文件留不留得住由 `tools/files_check.mjs` 守着：随机地改文件，随时关掉、重新加载或弄垮网页，再和应有的样子比，然后用 `--gallery files` 试一遍 App；同一个随机模型在 `node --test valdi_glass/tools/page_kept_files_test.mjs` 里配一块随时会断的假磁盘。页面这边的逻辑有 `node --test valdi_glass/tools/page_*test.mjs`。
- 空间里的图由 `node tools/space_check.mjs <网址>` 守着：它打开 Demo 的 `--gallery space`，用手指和按钮转动图，在图上选中，再读出标记。
- 地图由 `node tools/map_check.mjs <网址>` 守着：它打开 Demo 的 `--gallery map`，地图来自脚本自己造的一小块世界（`map_tiles.mjs`），用手指和滚轮移动它，并在画面上量标记和底图差多少；页面那一半（署名、虚线、很多地图、不回答的来源）不用 App，由 `node valdi_glass/tools/page_map_check.mjs` 守着；`REAL=1` 再看一眼 OpenFreeMap。
- 读屏、按键、快捷键和鼠标悬停由 `node tools/assisted_check.mjs <网址>` 守着：它打开 Demo 的 `--gallery assisted`，用镜像上的元素和真的键盘操作。引擎只把手指碰得到的控件当控件，碰不到的（`accessibilityRepresentation` 里的）它当普通视图，由页面按 `SpokenDetails` 说明它是什么。转子、成对的标签、念法、代替手势的动作、拖放和放大由 `node tools/places_check.mjs <网址> [放图的文件夹]` 守着（`--gallery places`）。
- 控件的外观照 iOS 26：系统颜色、标签栏、导航栏按钮、面板的尺寸和深浅是从真机截图上量的（402×874 的窗口，深浅两色）。玻璃在浅色里另有一套参数（`GlassPaint.isBright`）：白底上看不见边上的光，所以四周有一圈细的影子，融在一起的玻璃则描一条淡边。列表的行高、边距、分隔线、段头段尾、角标、开关和滑块，还有菜单、整页的面板和窗口底部的栏，也照浅色截图量过；浅色的弹窗和浮着的面板用菜单的参数，还没有对过真机。
- 滚到栏后面的内容由滚动视图用引擎的 `ValdiVariableBlurView` 模糊掉，只有一种样子：状态栏、导航栏和各边的 `safeAreaBar` 后面都是它，各边有没有、到哪里为止由 `SafeArea.blurs` 说；`safeAreaInset` 不是栏，后面照原样看得见。底部的标签栏、工具栏和搜索框后面什么都没有，内容在它们的玻璃周围一直清楚到窗口末尾，深浅两色都在真机截图上量过。数是在导航栏后面量的，单独的状态栏和 `safeAreaBar` 由它推出，没有对过真机（`EdgeBlur`；`valdi_glass/glass_kit` 的 `GLASS_EDGE_BLUR` 是同一组数，要改就两边一起改），停在栏下的段头也垫一层；停在开头（底边是末尾）时不画，自己有底色的栏后面也不画。窗口底部的按钮和搜索框比顶部的大一圈（48），离三边都是 28，键盘上方和标签页里除外。App 在导航或标签页外面用 `safeAreaInset`、`safeAreaBar` 在底边放了东西时，底部的栏站在它上面（`SafeArea.below`），不再按窗口的末尾算。
- 菜单从点开它的控件里展开、盖住它（控件的玻璃这时就是菜单的玻璃；从导航栏的按钮里展开时和按钮顶端对齐），菜单里的菜单盖在它那一行上，尺寸和深浅量自真机的截图和录屏。弹窗的排法还没有对过真机。
- 从真机截图上量来的颜色、玻璃的边和图标的大小由 `node tools/looks.mjs <网址>` 守着：它打开 Demo 的 `--looks` 页和浅色的 `--looks-light` 页（后面加 `form`、`list`、`menu`、`sheet`、`slider`、`bars` 或 `search` 是一整页），按像素和真机的数字比，差得多就报错。改了玻璃、颜色或图标之后要跑；量到了新的数字，在 `Sources/Demo/LooksView.swift` 里加一样东西，再在那里加一行。
- 网页上的文字：苹果的系统上用它自己的字体，其他系统上的英文用 Inter（和苹果的字体宽窄、行高最接近），中文总是由浏览器画，页面不带中文字体。
- 图标只有一份，在 `valdi_glass/glass_kit/src/GlassIconOutlines.ts`；改了之后跑 `tools/generate_icon_outlines.py`。SF Symbols 的图形只许在苹果系统上用，这里只用它的名字。

## 观感上的规则

量一张系统截图得到的数，要先找出它背后的规则，再拿没用来调参的 App 核对。目前定下的：

- **相邻的玻璃**：`GlassEffectContainer` 里两块玻璃按各自边界的距离融成一块，连接处的半径是 `spacing` 的 0.8 倍；不在容器里的用引擎默认值。
- **侧边栏列表**：在平板上是贴着玻璃的整行，在手机上是一张张卡片，图标用大号；标题下第一个分组不再加分组间距。
- **行里的图标**：占 24 宽的位置并居中，标题从同一处开始；更宽的图标向两边伸出，离标题不足 8 时才把标题推开。
- **渐变怎么混色**：两种颜色之间按眼睛看到的来混（Oklab），线性、放射、环形的渐变、`Color.gradient`、图表和画布上的都一样；写明 `colorSpace(.device)` 才用屏幕的数字混，画布的 `.linearColor` 按光来混。颜色按各自的不透明度计入，往透明去的一端只变淡，不变灰。混色由引擎做：`GradientPaint.Mixing` 写成 `in oklab`、`in srgb-linear` 或什么都不写，不要在 Swift 里添停靠点；这里要用到中间某处的颜色时（仪表的指针）问 `GradientPaint.color(at:)`，它和引擎算得一样。
- **环形渐变的角度**：按把所在的框拉成正方形之后的来算（`conic-gradient(ellipse …)`），所以在宽框里颜色的分界指向框的角；画布上的渐变以点为单位，不拉伸。
- **人形符号**（名字以 `figure` 开头）：头实心、四肢加粗，由一条规则从线条图标得出，不单独画。
- **符号的效果**：一个符号由几层画成（底板、图标、斜线，或会显示数值的每一道波纹，见 `SymbolLayer`）。`byLayer` 让每一层比前一层晚 0.1 秒开始，`individually` 等前一层做完；转动只转图标，不转它的底板。换符号时两个符号共有的层留在原处，斜线画上或擦掉，其余的按 `downUp`、`upUp`、`offUp` 换。效果的种类在 `Sources/Symbols`，动作在 `API/Effects/SymbolEffects.swift`。
- **减弱动态效果**：转场若有移动（`TransitionProperties.hasMotion`，默认有），用户要求少动时一律改成淡入淡出。
- **最小高度**：在不限高的地方（如滚动视图里），`frame(minHeight:)` 把这个高度给它的内容。
- **页中的导航栈**：导航栈只是页面的一部分时，它的标题和按钮留在自己那里，不影响外层页面。
- **动画归谁**：框架只给自己画的东西加动画（按下的底色、手机上推入的页面）。应用状态的变化是否带动画，由应用决定；分栏里的页面直接替换。
