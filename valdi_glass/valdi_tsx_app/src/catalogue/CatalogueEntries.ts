/**
 * The catalogue's registry: everything `glass_kit/src/index.ts` exports, once.
 *
 * A component the kit exports has an entry of kind `component`, in one of the visual layers, and
 * a specimen of the same name in `CatalogueSpecimens.tsx` (the type checker refuses a component
 * entry without one). Everything else the kit exports that is a value has an entry of another
 * kind in one of the other layers, and shows as a row of the index. A type the kit exports is
 * listed in the `types` of the entry it belongs to.
 *
 * `valdi_tsx_app/test/Catalogue.spec.ts` reads the kit's sources and fails when an export is
 * missing here, when a name here is not exported, and when an entry's kind is not what the
 * source declares. To add an export to the kit is therefore to add it here.
 */

/** What an export is, as its declaration in the kit says. */
export type CatalogueKind =
  /** A class that can be rendered: it is not abstract and extends `Component` or `StatefulComponent`. */
  | 'component'
  /** An abstract class that components extend. */
  | 'base'
  /** Any other class. */
  | 'class'
  | 'function'
  /** A provider component: `createProviderComponentWithKeyName(...)`. */
  | 'provider'
  | 'constant';

export interface CatalogueLayer<Id extends string = string> {
  id: Id;
  /** Two characters, for the category index. */
  label: string;
  title: string;
}

function layer<Id extends string>(id: Id, label: string, title: string): CatalogueLayer<Id> {
  return { id, label, title };
}

/** The layers of the components, in the order the page shows them. */
export const VISUAL_LAYERS = [
  layer('surface', '表面', '表面原语'),
  layer('button', '按钮', '按压与按钮'),
  layer('input', '输入', '开关、滑块、步进、标签与文本'),
  layer('navigation', '导航', '导航：标签栏与分页'),
  layer('content', '内容', '图标、凹陷、量条与菜单行'),
  layer('container', '容器', '浮层、对话框、面板与提示'),
];

/** The layers of everything else, after the kit guide's sections. */
export const INDEX_LAYERS = [
  layer('material', '材质', '材质预设与内置轮廓'),
  layer('press', '按压', '按压的基类与控件的角色'),
  layer('anchor', '锚点', '挂在元素上的表面的位置'),
  layer('theme', '主题', '主题：求解、生成、审计、提供'),
  layer('color', '颜色', '颜色运算'),
  layer('metrics', '尺寸', '尺寸'),
  layer('motion', '动效', '动效与几何'),
  layer('store', '仓库', '状态仓库与键盘'),
  layer('focus', '焦点', '键盘焦点与按键'),
  layer('rank', '排序', '查找与排序'),
  layer('date', '日期', '日期运算'),
  layer('gesture', '手势', '手势'),
  layer('paging', '构建', '分页记账、交互与构建'),
];

export type VisualLayerId = (typeof VISUAL_LAYERS)[number]['id'];
export type IndexLayerId = (typeof INDEX_LAYERS)[number]['id'];

export interface CatalogueEntry<Name extends string = string> {
  /** The identifier `glass_kit/src/index.ts` exports. */
  name: Name;
  kind: CatalogueKind;
  layer: VisualLayerId | IndexLayerId;
  /** One line. */
  summary: string;
  /** The exported types that belong to it: its view model, the types of its fields. */
  types: readonly string[];
}

export interface ComponentEntry<Name extends string = string> extends CatalogueEntry<Name> {
  kind: 'component';
  layer: VisualLayerId;
}

export interface IndexEntry extends CatalogueEntry {
  kind: Exclude<CatalogueKind, 'component'>;
  layer: IndexLayerId;
}

function component<Name extends string>(
  name: Name,
  layerId: VisualLayerId,
  summary: string,
  ...types: string[]
): ComponentEntry<Name> {
  return { name, kind: 'component', layer: layerId, summary, types };
}

function indexed(
  name: string,
  kind: IndexEntry['kind'],
  layerId: IndexLayerId,
  summary: string,
  ...types: string[]
): IndexEntry {
  return { name, kind, layer: layerId, summary, types };
}

/** The components, each with a live specimen on the page. */
export const COMPONENT_ENTRIES = [
  // 表面原语
  component('OpticalView', 'surface', '普通容器：渐变、阴影、合成层路由', 'OpticalViewModel', 'OpticalAttributes', 'CompositorLayer', 'SurfaceViewAttributes'),
  component('OpticalImage', 'surface', '带 GPU 滤镜的图片：黑白、双色调、颗粒、光晕', 'OpticalImageViewModel'),
  component('LiquidGlass', 'surface', '折射的液态玻璃表面，可点时有按压反馈', 'LiquidGlassViewModel', 'LiquidGlassOptics', 'GlassMode', 'GlassMaterial', 'GlassHoverLook'),
  component('JfaGlass', 'surface', '内置轮廓形状的液态玻璃', 'JfaGlassViewModel', 'GlassJfaShapeKind'),
  component('VariableBlur', 'surface', '背景模糊沿渐变加深的带子', 'VariableBlurViewModel'),
  component('GlassEdgeFadeScrim', 'surface', '滚到页眉后面的内容被模糊；底部的栏不用它', 'GlassEdgeFadeScrimViewModel', 'GlassEdgeFadeEdge', 'ResolvedEdgeFadeScrim'),
  component('MeshGradient', 'surface', '九个控制色的网格渐变，常作壁纸', 'MeshGradientViewModel'),
  component('IceSheet', 'surface', '盖在背景上的一层冰', 'IceViewModel'),
  component('Foil', 'surface', '随倾斜变色的炫光箔，八种箔面', 'FoilViewModel', 'FoilPattern'),
  component('Aurora', 'surface', '极光光幕，会被手指牵动', 'AuroraViewModel'),
  component('FluidGradient', 'surface', '特效包：五种颜色互相流动，玻璃会折射它', 'FluidGradientViewModel', 'FluidGradientParams', 'GlassAnimatedEffectViewModel', 'GlassEffectViewModel'),
  component('Dissolve', 'surface', '特效包：图片烧成碎块散去，露出另一张', 'DissolveViewModel', 'DissolveParams', 'GlassEffectImage'),
  component('PuffySticker', 'surface', '特效包：鼓起来的软胶贴纸，能从边上揭开', 'PuffyStickerViewModel', 'PuffyStickerParams'),
  component('Material', 'surface', '特效包：棉纸、陶瓷、金属、软胶、皮革、丝绒、箔', 'MaterialViewModel', 'MaterialParams'),
  component('Ink', 'surface', '特效包：一笔墨，写时湿亮，干了渗进纸里', 'InkViewModel', 'InkParams'),
  component('Minted', 'surface', '特效包：把图铸成有厚度的金属徽章或卡片', 'MintedViewModel', 'MintedParams'),
  component('Crystal', 'surface', '特效包：把一张图封进厚水晶，光逐面折射', 'CrystalViewModel', 'CrystalParams'),
  component('Gem', 'surface', '特效包：切面宝石，光在里面来回反射', 'GemViewModel', 'GemParams'),
  component('Pouch', 'surface', '特效包：把任意一张图变成充气卡包，顶上能撕开', 'PouchViewModel', 'PouchParams'),
  component('HoloCard', 'surface', '特效包：五种工艺的闪卡，随触摸和倾斜变色', 'HoloCardViewModel', 'HoloCardParams'),
  component('CardPack', 'surface', '特效包：锡箔卡包，有五种打开方式', 'CardPackViewModel', 'CardPackParams'),
  component('LightBurst', 'surface', '特效包：光芒、火花和一圈爆开的光', 'LightBurstViewModel', 'LightBurstParams'),
  component('LightBeam', 'surface', '会被玻璃折弯、分色的一束光', 'LightBeamViewModel'),
  // 按压与按钮
  component('GlassPressable', 'button', '可点的视图：按下变暗，鼠标悬停蒙一层', 'GlassPressableViewModel'),
  component('GlassButton', 'button', '胶囊玻璃按钮，占满父宽', 'GlassButtonViewModel', 'GlassButtonOptics'),
  component('GlassIconButton', 'button', '装一个图标的圆形浮动玻璃按钮', 'GlassIconButtonViewModel'),
  component('GlassPillButton', 'button', '玻璃表面上次要动作用的扁平小胶囊', 'GlassPillButtonViewModel'),
  // 开关、滑块、分段与文本
  component('GlassToggle', 'input', '胶囊开关，旋钮在两个位置间走弹簧', 'GlassToggleViewModel'),
  component('GlassSlider', 'input', '胶囊滑块，填充跟随手指', 'GlassSliderViewModel'),
  component('GlassRangeSlider', 'input', '两个玻璃拇指选一段范围', 'GlassRangeSliderViewModel'),
  component('GlassLoupeSlider', 'input', '细轨滑块，按住的拇指变成放大水滴', 'GlassLoupeSliderViewModel'),
  component('GlassSegmentedControl', 'input', '互斥分段，带玻璃选中胶囊', 'GlassSegmentedControlViewModel'),
  component('GlassCapsuleSlider', 'input', '竖立的玻璃胶囊滑块，过端会拉长', 'GlassCapsuleSliderViewModel'),
  component('GlassStepper', 'input', '两半的胶囊，一步步减或加一个值', 'GlassStepperViewModel'),
  component('GlassWheelPicker', 'input', '几行选项的滚轮，跟着手指转，停在一行上', 'GlassWheelPickerViewModel'),
  component('GlassChip', 'input', '选中或不选中的玻璃小胶囊', 'GlassChipViewModel'),
  component('GlassTextField', 'input', '玻璃胶囊里的单行文本框', 'GlassTextFieldViewModel'),
  component('GlassTextArea', 'input', '随文字长高的多行文本框，到上限后滚动', 'GlassTextAreaViewModel'),
  component('GlassSelect', 'input', '显示当前选择、点开一列选项的字段', 'GlassSelectViewModel', 'GlassSelectOption'),
  component('GlassMenuButton', 'input', '圆玻璃按钮，点开时自己长成菜单', 'GlassMenuButtonViewModel', 'GlassMenuItem'),
  component('GlassSearchField', 'input', '带放大镜和清空按钮的搜索框', 'GlassSearchFieldViewModel'),
  component('GlassColorPicker', 'input', '用网格、光谱、滑杆或色值选一个颜色', 'GlassColorPickerViewModel', 'GlassColorPickerLabels'),
  component('GlassColorWell', 'input', '显示一个颜色、点开颜色选择器的圆钮', 'GlassColorWellViewModel'),
  component('GlassTimePicker', 'input', '时、分（和上下午）的滚轮，选一个时刻', 'GlassTimePickerViewModel'),
  component('GlassDateField', 'input', '显示日期或时间、点开日历或时钟的字段', 'GlassDateFieldViewModel'),
  component('GlassCalendar', 'input', '一个月的日期，选中一天', 'GlassCalendarViewModel'),
  // 导航
  component('GlassTabBar', 'navigation', '浮动玻璃标签栏，透镜滑到选中项', 'GlassTabBarViewModel', 'GlassTabBarItem'),
  component('GlassSidebar', 'navigation', '宽窗口一侧的导航栏：分组可折叠，可收成图标栏', 'GlassSidebarViewModel', 'GlassSidebarItem', 'GlassSidebarSection'),
  component('GlassPager', 'navigation', '并排常驻的若干页，显示其中一页', 'GlassPagerViewModel'),
  component('GlassCoverFlow', 'navigation', '一排封面左右翻，中间那张最大', 'GlassCoverFlowViewModel'),
  component('GlassPickUp', 'navigation', '一堆东西拿起一件细看，再放回原处', 'GlassPickUpViewModel', 'GlassHeld', 'GlassPickUpId', 'GlassTurn'),
  component('GlassFluidShellWall', 'navigation', '一墙卡片共用一块玻璃，点到哪张流到哪张', 'GlassFluidShellWallViewModel', 'GlassFluidShellItemContext'),
  component('GlassFocusRing', 'navigation', '键盘焦点环：围着有焦点的控件，随它的形状', 'GlassFocusRingViewModel'),
  // 图标、凹陷与菜单行
  component('GlassIcon', 'content', '库内图标集里的线条图标', 'GlassIconViewModel', 'GlassIconName'),
  component('GlassPlatter', 'content', '玻璃表面里的凹陷区域：磁贴、按键、行', 'GlassPlatterViewModel'),
  component('GlassGauge', 'content', '只显示一个值的量条：进度、刻度', 'GlassGaugeViewModel'),
  component('GlassSpinner', 'content', '转动的开口圆环：不知要多久的事正在进行', 'GlassSpinnerViewModel'),
  component('GlassMenuRow', 'content', '菜单、气泡或操作列表里的一行', 'GlassMenuRowViewModel'),
  component('GlassListRow', 'content', '列表的一行：图标、标题、值或控件', 'GlassListRowViewModel'),
  component('GlassListSection', 'content', '装若干行的玻璃卡片，带页眉和页脚', 'GlassListSectionViewModel'),
  component('GlassSwipeRow', 'content', '左右滑开、露出操作的一行', 'GlassSwipeRowViewModel', 'GlassSwipeSide'),
  component('GlassTable', 'content', '可排序、可选行的表格，只构建露出的行', 'GlassTableViewModel', 'GlassTableColumn'),
  component('GlassLineChart', 'content', '折线图：曲线、面积、缺口，逐点读数', 'GlassLineChartViewModel', 'GlassPlotViewModel', 'GlassChartSeries'),
  component('GlassBarChart', 'content', '柱状图：并排或堆叠，负值在零线下', 'GlassBarChartViewModel'),
  component('GlassDonutChart', 'content', '环形图：各部分占多少，中间是总数', 'GlassDonutChartViewModel', 'GlassChartSlice'),
  component('GlassSparkline', 'content', '一行文字高的迷你线，放在数字旁边', 'GlassSparklineViewModel'),
  // 浮层与延迟构建
  component('GlassOverlay', 'container', '把内容呈现在其余内容之上的一层', 'GlassOverlayViewModel', 'GlassOverlayPlacement', 'GlassOverlayTransition'),
  component('GlassPopover', 'container', '从按钮一角长出来的气泡，里面可以换页', 'GlassPopoverViewModel', 'GlassPopoverAnchorOrigin'),
  component('GlassMatchedPortal', 'container', '画正从一处飞向另一处的元素的那一层', 'GlassMatchedPortalViewModel', 'MatchedPortalFrame'),
  component('GlassAlert', 'container', '屏幕中央问一件事的对话框', 'GlassAlertViewModel', 'GlassAction'),
  component('GlassActionSheet', 'container', '从底边升起的操作列表与取消胶囊', 'GlassActionSheetViewModel'),
  component('GlassSheet', 'container', '可拖走的底部面板，装给它的内容', 'GlassSheetViewModel'),
  component('GlassBanner', 'container', '从屏幕上方落下的一条消息', 'GlassBannerViewModel'),
  component('GlassToast', 'container', '底边升起、报告一件事的胶囊', 'GlassToastViewModel'),
  component('GlassCommandPalette', 'container', '搜索并执行命令的模态面板', 'GlassCommandPaletteViewModel', 'GlassCommand'),
  component('GlassMenuHost', 'container', '在根上画从按钮长出来的菜单', 'GlassMenuHostViewModel'),
  component('GlassPanelHost', 'container', '在根上显示打开着的那块面板', 'GlassPanelHostViewModel'),
  component('GlassTooltip', 'container', '给里面的控件一句悬停提示，长按也能看', 'GlassTooltipViewModel'),
  component('GlassTooltipHost', 'container', '在根上显示正在提示的那一句', 'GlassTooltipHostViewModel'),
  component('GlassRefreshScroll', 'container', '下拉可以刷新的纵向滚动', 'GlassRefreshScrollViewModel'),
  component('GlassSelectHost', 'container', '在根上显示打开着的那列选项', 'GlassSelectHostViewModel'),
  component('GlassDisclosure', 'container', '展开与收起的一段内容，高度走弹簧', 'GlassDisclosureViewModel'),
  component('GlassDeferred', 'container', '高度已知、内容稍后才构建的位置', 'GlassDeferredViewModel'),
];

/** The name of a component the kit exports. */
export type ComponentName = (typeof COMPONENT_ENTRIES)[number]['name'];

/** Everything else the kit exports that is a value, shown as rows of the index. */
export const INDEX_ENTRIES: readonly IndexEntry[] = [
  // 材质预设
  indexed('GlassMaterials', 'constant', 'material', '按角色命名的十六个光学预设，展开到表面上', 'GlassMaterialName'),
  indexed('GLASS_JFA_SHAPES', 'constant', 'material', 'JfaGlass 的内置轮廓：星与心'),
  indexed('fluidShellTokens', 'function', 'material', '流体壳在深色或浅色下的全部令牌', 'GlassFluidShellTokens', 'GlassFluidShellOptics'),
  indexed('GLASS_FLUID_SHELL_TOKENS_DARK', 'constant', 'material', '流体壳的深色令牌'),
  indexed('GLASS_FLUID_SHELL_TOKENS_LIGHT', 'constant', 'material', '流体壳的浅色令牌'),
  indexed('GLASS_EDGE_BLUR', 'constant', 'material', '导航栏后面那条模糊的规律：在系统上量得的四个数'),
  indexed('GlassScrolledEdges', 'class', 'material', '滚动视图的上下两端各有没有内容滚到了栏后面'),
  indexed('resolveEdgeFadeScrim', 'function', 'material', '边缘模糊的渐变方向、级别与罩色'),
  indexed('wallpaperVeil', 'function', 'material', '壁纸上那条模糊的罩色，淡到不改壁纸的颜色'),
  // 按压
  indexed('PressableComponent', 'base', 'press', '显示按下态的元素的基类', 'TappableViewModel', 'PressState'),
  indexed('PRESSED_DIM', 'constant', 'press', '自带填充的元素按下时的不透明度倍数'),
  indexed('glassRoleColors', 'function', 'press', '一个角色在主题里的五种颜色', 'GlassRole', 'GlassRoleColors'),
  // 锚点
  indexed('anchorOfTap', 'function', 'anchor', '由一次点击算出被点元素的位置', 'GlassAnchor'),
  indexed('hangFrom', 'function', 'anchor', '表面挂在锚点下方并留在边界之内的位置', 'GlassAnchorBounds'),
  indexed('placeBeside', 'function', 'anchor', '表面立在锚点一侧的位置，放不下换对侧', 'GlassAnchorSide'),
  indexed('anchorsPresenting', 'function', 'anchor', '更新各次呈现的锚点表', 'GlassAnchors'),
  indexed('selectListHeight', 'function', 'anchor', '一列选项挂在字段旁边时有多高'),
  indexed('resizeDismisses', 'function', 'anchor', '挂着的浮层尺寸变了是否该收起'),
  // 主题
  indexed('makeGlassTheme', 'function', 'theme', '由种子求出主题的每个令牌', 'GlassTheme', 'GlassThemeSeed'),
  indexed('glassThemeOf', 'function', 'theme', '种子的主题，第一次问时才求解并记住'),
  indexed('darkGlassTheme', 'function', 'theme', '库自带的深色主题，也是控件的兜底'),
  indexed('lightGlassTheme', 'function', 'theme', '库自带的浅色主题'),
  indexed('DARK_GLASS_SEED', 'constant', 'theme', '深色主题的种子'),
  indexed('LIGHT_GLASS_SEED', 'constant', 'theme', '浅色主题的种子'),
  indexed('GLASS_THEME_PAIR', 'constant', 'theme', '库自带的主题，深浅一对', 'GlassThemePair'),
  indexed('GLASS_CONTRAST', 'constant', 'theme', '主题求解遵守的对比度下限'),
  indexed('GLASS_DIMMING', 'constant', 'theme', '遮罩后面页面保留多少明度'),
  indexed('glassBackdrops', 'function', 'theme', '壁纸模糊成的两个背景色：整体与最难的一端'),
  indexed('glassColor', 'function', 'theme', '玻璃色调在该种子的壁纸上显示成的不透明色'),
  indexed('auditGlassTheme', 'function', 'theme', '只凭令牌把主题的每一对颜色重新量一遍', 'GlassThemeCheck'),
  indexed('generateGlassThemePair', 'function', 'theme', '由配方生成深浅一对主题种子', 'GlassThemeRecipe'),
  indexed('canPickPicture', 'function', 'theme', '平台能不能让人选图'),
  indexed('pickPicture', 'function', 'theme', '让人选一张图片'),
  indexed('findSourceColors', 'function', 'theme', '取出一张图片的主色'),
  indexed('sourceColorsOf', 'function', 'theme', '由像素算出图片的主色'),
  indexed('themeRecipeOf', 'function', 'theme', '由一个颜色得到主题配方'),
  indexed('generateGlassThemeSeed', 'function', 'theme', '由配方生成浅色或深色的一个主题种子'),
  indexed('DEFAULT_THEME_RECIPE', 'constant', 'theme', '邻近色相的默认配方，不含随机种子'),
  indexed('GlassThemeController', 'class', 'theme', '决定显示哪个主题、哪一面，并跟随系统的深浅', 'GlassAppearance'),
  indexed('glassSystemDark', 'constant', 'theme', '系统是否设为深色，由宿主报告'),
  indexed('followSystemDark', 'function', 'theme', '让宿主把系统的深浅报告给 glassSystemDark'),
  indexed('GlassThemeStore', 'class', 'theme', '装着控件所用主题的仓库'),
  indexed('GlassThemeProvider', 'provider', 'theme', '把主题仓库提供给里面的每个控件'),
  indexed('GlassThemeSource', 'class', 'theme', '控件一侧读主题：属性、提供者或兜底'),
  // 颜色运算
  indexed('INK', 'constant', 'color', '白字读不出时用的深色墨'),
  indexed('renderedOver', 'function', 'color', '半透明色画在不透明背景上显示成的颜色'),
  indexed('glassOver', 'function', 'color', '带色调的玻璃在它模糊的背景上显示成的颜色'),
  indexed('contrast', 'function', 'color', '两个不透明色呈现后的 WCAG 对比度'),
  indexed('luminance', 'function', 'color', 'WCAG 相对亮度'),
  indexed('lightness', 'function', 'color', '呈现后的 CIE L* 明度，0 到 100'),
  indexed('readableOn', 'function', 'color', '该填充上的文字色：白或墨'),
  indexed('oklchToHex', 'function', 'color', 'OKLCH 转 #RRGGBB'),
  indexed('oklchOf', 'function', 'color', '颜色的 OKLCH 明度、彩度与色相', 'Oklch'),
  indexed('mixColors', 'function', 'color', '在线性光里混合两个颜色'),
  indexed('blurredColor', 'function', 'color', '这些颜色模糊成的颜色（线性光均值）'),
  indexed('averageColor', 'function', 'color', '这些颜色在 sRGB 数值上的平均'),
  indexed('chartColor', 'function', 'color', '图表里第几组数据用什么颜色'),
  indexed('shade', 'function', 'color', '亮度乘以一个因子，色相不变'),
  indexed('withAlpha', 'function', 'color', '该颜色在给定 alpha 下的 rgba() 串'),
  indexed('opaque', 'function', 'color', '颜色的不透明部分'),
  indexed('GLASS_COVER_FLOW_PALETTES', 'constant', 'color', '封面流自带的八套配色', 'GlassCoverFlowPalette', 'GlassCoverFlowItem'),
  indexed('coverFlowPaletteFor', 'function', 'color', '一张封面按名字固定分到的配色'),
  indexed('GLASS_FLUID_SHELL_PALETTES', 'constant', 'color', '流体壳自带的卡片配色', 'GlassFluidShellPalette'),
  indexed('fluidShellPaletteFor', 'function', 'color', '一张卡片按键名固定分到的配色'),
  indexed('rgbNumber', 'function', 'color', '网格渐变要的 0xRRGGBB 数'),
  // 尺寸
  indexed('GLASS_METRICS', 'constant', 'metrics', '默认基数推出的整套尺寸，库和应用都用它'),
  indexed('GLASS_CONTROL_SIZES', 'constant', 'metrics', '只有一种尺寸的控件各自的尺寸'),
  indexed('SIDEBAR_WIDTH', 'constant', 'metrics', '侧边栏展开与收起时的宽度'),
  indexed('DEFAULT_METRICS_BASE', 'constant', 'metrics', '四个默认基数：单位、卡片圆角、字号、最小圆角'),
  indexed('colorPickerHeight', 'function', 'metrics', '颜色选择器有这么多色样时的高度'),
  indexed('TIME_PICKER_HEIGHT', 'constant', 'metrics', '时间选择器的高度'),
  indexed('LIST_ROW_HEIGHT', 'constant', 'metrics', '列表行一行字和两行字的高度'),
  indexed('makeGlassMetrics', 'function', 'metrics', '由四个基数推出整套尺寸', 'GlassMetrics', 'GlassMetricsBase'),
  indexed('concentricRadius', 'function', 'metrics', '内缩表面与外层同心的圆角'),
  indexed('pillRadius', 'function', 'metrics', '把该高度的表面变成胶囊的圆角'),
  indexed('lineHeight', 'function', 'metrics', '该字号的行框高度'),
  indexed('textStyle', 'function', 'metrics', '系统字体在该字号下的字体与行框', 'GlassTextStyle'),
  indexed('touchExtension', 'function', 'metrics', '触摸区域要向两边各伸出多少才到 44 点'),
  indexed('touchArea', 'function', 'metrics', '补足触摸目标的四个触摸区属性'),
  // 动效与几何
  indexed('glassReducedMotion', 'constant', 'motion', '系统是否设了减弱动态效果，由宿主报告'),
  indexed('followHostReducedMotion', 'function', 'motion', '让宿主把这项设置报告给 glassReducedMotion'),
  indexed('GlassReducedMotionStore', 'class', 'motion', 'glassReducedMotion 的类型'),
  indexed('GlassMotion', 'constant', 'motion', '每个玻璃控件用的七个弹簧'),
  indexed('GLASS_PICK_UP_VEIL', 'constant', 'motion', '拿起一件时，那层纱的 zIndex'),
  indexed('computeCoverFlowLayout', 'function', 'motion', '封面流在该宽度下每张多大、隔多远', 'GlassCoverFlowLayout', 'GlassCoverFlowLayoutOptions'),
  indexed('coverFlowCardPose', 'function', 'motion', '一张封面离中间多远时的大小、斜度与明暗', 'GlassCoverFlowPose', 'GlassCoverFlowPoseOptions'),
  indexed('coverFlowNearestIndex', 'function', 'motion', '滚到这里时最靠中间的是哪张封面'),
  indexed('coverFlowProjectedIndex', 'function', 'motion', '带着这个速度松手后该停在哪张封面'),
  indexed('computeFluidShellGridLayout', 'function', 'motion', '流体壳的墙在该宽度下的列、行与总高', 'GlassFluidShellGridLayout'),
  indexed('fluidShellCellRect', 'function', 'motion', '第几张卡片在墙上的位置', 'GlassFluidShellRect'),
  indexed('fluidShellIndexAt', 'function', 'motion', '手指下面是第几张卡片'),
  indexed('fluidShellRectAround', 'function', 'motion', '围着一张卡片的玻璃壳有多大'),
  indexed('fluidShellTailRect', 'function', 'motion', '跟在壳后面那块玻璃静止时的位置'),
  indexed('DEFAULT_DISCLOSURE_SPRING', 'constant', 'motion', '展开与收起默认的弹簧'),
  indexed('transitionDisclosureOnToggle', 'function', 'motion', '展开途中又要收起时，下一步怎么走', 'GlassDisclosurePhase', 'GlassDisclosureTransition'),
  indexed('createRectSpring', 'function', 'motion', '停在一处、可带初速度的矩形弹簧', 'RectSpringState'),
  indexed('stepRectSpring', 'function', 'motion', '矩形弹簧朝目标走一小步', 'MatchedSpringConfig'),
  indexed('rectSpringSettled', 'function', 'motion', '矩形弹簧是否已停在目标上'),
  indexed('MATCHED_SPRING_LIQUID', 'constant', 'motion', '飞行默认的弹簧，略有过冲'),
  indexed('MATCHED_SPRING_SNAPPY', 'constant', 'motion', '更硬、更快到位的飞行弹簧'),
  indexed('clamp', 'function', 'motion', '把值夹在两端之间'),
  indexed('steppedValue', 'function', 'motion', '把值移动若干步并夹在两端之间'),
  indexed('gaugeFill', 'function', 'motion', '量条填充的百分比，不小于一个下限'),
  indexed('chartNumber', 'function', 'motion', '图表默认怎么写数：1,284、12.9K、4.2M'),
  indexed('donutChartHeight', 'function', 'motion', '几个部分的环形图有多高'),
  indexed('rubberBand', 'function', 'motion', '拉过行程尽头时元素伸出多远'),
  indexed('rubberBandClamp', 'function', 'motion', '被拖元素显示的位置，过端橡皮筋'),
  indexed('RUBBER_BAND_LIMIT', 'constant', 'motion', '橡皮筋默认伸出上限'),
  indexed('Track', 'class', 'motion', '拇指、填充或胶囊走的水平行程'),
  // 状态仓库与键盘
  indexed('GlassStore', 'class', 'store', '活在控件之外、变了会告诉读者的值', 'GlassStoreListener'),
  indexed('GlassStoreReader', 'class', 'store', '控件对最近的被提供仓库的视图'),
  indexed('GlassAnimatedRenders', 'class', 'store', '仓库带动画地变时一起渲染的那批控件'),
  indexed('animateChange', 'function', 'store', '带动画地改状态，正在重画时也有效', 'GlassAnimatedOwner'),
  indexed('GlassPresenceStore', 'class', 'store', '树的某一部分是否在屏幕上'),
  indexed('GlassPresenceProvider', 'provider', 'store', '在保活的那部分外面提供在场仓库'),
  indexed('watchPartAway', 'function', 'store', '组件所在的部分每次离开时调一次'),
  indexed('GlassGeometryNamespace', 'class', 'store', '元素此刻各在哪、哪些正在飞', 'MatchedAnchor', 'MatchedWaypoint', 'MatchedFlightRequest', 'ActiveMatchedFlight', 'GeometryNamespaceSnapshot'),
  indexed('GlassKeyboardStore', 'class', 'store', '屏幕键盘和它正在输入的文本框', 'GlassKeyboard'),
  indexed('GlassKeyboardProvider', 'provider', 'store', '在应用外层提供键盘仓库'),
  indexed('GlassTask', 'class', 'store', '组件在等的一件事，随组件销毁而取消', 'GlassOwner', 'GlassTimers', 'GlassWait'),
  indexed('GlassMenuStore', 'class', 'store', '应用里从按钮长出来的那个菜单，和它的按键', 'GlassMenuPresentation', 'GlassMenuFace'),
  indexed('GlassMenuProvider', 'provider', 'store', '把菜单仓库提供给菜单按钮和宿主'),
  indexed('GlassPanelStore', 'class', 'store', '应用里打开着的那一块面板', 'GlassPanelPresentation', 'GlassPanelSource'),
  indexed('GlassPanelProvider', 'provider', 'store', '把面板仓库提供给字段和宿主'),
  indexed('GlassPanelOpener', 'class', 'store', '控件打开自己的面板时用的那一半'),
  indexed('GlassTooltipStore', 'class', 'store', '应用里正在显示的那一句提示', 'GlassTooltipPresentation', 'GlassTooltipContent'),
  indexed('GlassTooltipProvider', 'provider', 'store', '提供 GlassTooltipStore'),
  indexed('GlassTooltipTrigger', 'class', 'store', '控件显示自己的提示时用的那一半'),
  indexed('GlassHoverScopeProvider', 'provider', 'store', '让外层知道指针在里面哪个控件上', 'GlassHoverScope', 'GlassPointerPlace'),
  indexed('GlassSelectStore', 'class', 'store', '应用里打开着的那一列选项，和它的按键', 'GlassSelectPresentation', 'GlassSelectSource'),
  indexed('GlassSelectProvider', 'provider', 'store', '把选项仓库提供给选择框和宿主'),
  // 键盘焦点与按键
  indexed('glassFocus', 'constant', 'focus', '本应用的键盘焦点：宿主报告、焦点环读取'),
  indexed('GlassFocusStore', 'class', 'focus', '显示键盘焦点的那个控件在哪、多圆', 'GlassFocusFrame'),
  indexed('followHostFocus', 'function', 'focus', '让宿主把键盘焦点报告给 glassFocus'),
  indexed('focusRingGeometry', 'function', 'focus', '焦点环的位置与圆角：与控件同心', 'GlassFocusRingGeometry'),
  indexed('FOCUS_RING_GAP', 'constant', 'focus', '焦点环内沿离控件多远'),
  indexed('FOCUS_RING_WIDTH', 'constant', 'focus', '焦点环多粗'),
  indexed('glassKeys', 'constant', 'focus', '本应用的按键：浮层的 Escape 与快捷键'),
  indexed('GlassKeys', 'class', 'focus', '按键处理器的栈，后加的先问', 'GlassKey', 'GlassKeyPress', 'GlassKeyHandler'),
  indexed('GlassFocusKeys', 'class', 'focus', '有键盘焦点的控件自己的按键', 'GlassElementRef'),
  indexed('valueMoveOf', 'function', 'focus', '一次按键要一个值怎么动：几步，或到哪一端', 'GlassValueMove'),
  indexed('movedValue', 'function', 'focus', '一个值这样动之后是多少'),
  indexed('sliderValueAfter', 'function', 'focus', '0 到 1 的滑块在一次按键之后的值'),
  indexed('rangeAfter', 'function', 'focus', '双滑块的一个拇指在一次按键之后的区间'),
  indexed('toggleAfter', 'function', 'focus', '开关在一次按键之后是开是关'),
  indexed('SLIDER_KEY_STEP', 'constant', 'focus', '没有步长的滑块一次方向键走轨道的多少'),
  indexed('listMoveOf', 'function', 'focus', '一次按键要列表里的高亮怎么动', 'GlassListMove'),
  indexed('movedHighlight', 'function', 'focus', '高亮跳过停用的项、到头停住之后在哪'),
  indexed('scrollShowing', 'function', 'focus', '让一项完整露出来最少要滚到哪'),
  indexed('GlassListScroll', 'class', 'focus', '高亮由键盘移动的列表的滚动'),
  indexed('GlassTypeAhead', 'class', 'focus', '在列表里打字找到以它开头的那一项'),
  indexed('TYPE_AHEAD_PAUSE_MS', 'constant', 'focus', '停多久之后打的字算新的一个词'),
  // 查找与排序
  indexed('rankCommands', 'function', 'rank', '回答查询的命令，最好的在前，分组', 'GlassCommandGroup'),
  indexed('coverFlowMonogram', 'function', 'rank', '没有图的封面中央写的一两个字'),
  indexed('commandScore', 'function', 'rank', '一条命令有多符合查询'),
  indexed('placeCommands', 'function', 'rank', '各条命令在列表里的位置', 'GlassCommandPlace'),
  indexed('sortedRows', 'function', 'rank', '按表格的一列排好的行，相等的保持原序'),
  indexed('nextSort', 'function', 'rank', '点一下列头之后按哪一列、朝哪边排', 'GlassTableSort'),
  // 日期运算
  indexed('dayNumberOf', 'function', 'date', '日期是 1970-01-01 起的第几天', 'GlassDate'),
  indexed('dateOfDayNumber', 'function', 'date', '第几天是哪一天'),
  indexed('dateAt', 'function', 'date', '某一刻在某个时区是哪一天'),
  indexed('localDate', 'function', 'date', '某一刻在本机所在时区是哪一天'),
  indexed('addDays', 'function', 'date', '几天之后或之前'),
  indexed('addMonths', 'function', 'date', '几个月之后，没有那一天就取月末'),
  indexed('addToMonth', 'function', 'date', '几个月之后是哪个月', 'GlassMonth'),
  indexed('compareDates', 'function', 'date', '两个日期谁在前'),
  indexed('sameDate', 'function', 'date', '是否同一天，或都没有'),
  indexed('weekdayOf', 'function', 'date', '星期几：0 是星期日', 'GlassWeekday'),
  indexed('isLeapYear', 'function', 'date', '是否闰年'),
  indexed('daysInMonth', 'function', 'date', '这个月有几天'),
  indexed('weeksOfMonth', 'function', 'date', '一个月排成的几周，月外的格子空着'),
  indexed('isDateUsable', 'function', 'date', '这一天能不能选', 'GlassDateLimits'),
  indexed('isMonthInLimits', 'function', 'date', '这个月里有没有落在两端之间的一天'),
  indexed('dateAfterKey', 'function', 'date', '日历在一次按键之后选中哪一天'),
  indexed('sameTime', 'function', 'date', '两个时刻是不是同一刻', 'GlassTime', 'GlassHourCycle'),
  indexed('compareTimes', 'function', 'date', '两个时刻谁在前'),
  indexed('localTime', 'function', 'date', '设备所在地此刻的时分'),
  indexed('clockText', 'function', 'date', '把时刻写成 09:05'),
  indexed('calendarHeight', 'function', 'date', '显示这么多周的日历有多高'),
  // 手势
  indexed('DragGesture', 'class', 'gesture', '一根手指拖一个元素：开始、跟随、松手', 'DragGestureConfig', 'DragHandlers', 'DragSample', 'DragStart', 'DragRelease', 'DragAxis', 'DragDirection'),
  indexed('DraggableComponent', 'base', 'gesture', '沿轨道被拖的元素的基类', 'DragState'),
  // 分页记账、交互与构建
  indexed('GlassPagePresence', 'class', 'paging', '一起保活的页里哪一页在显示'),
  indexed('GlassPagePrebuild', 'class', 'paging', '一次等待建一页的提前构建', 'GlassPagePrebuildConfig'),
  indexed('nextPageToBuild', 'function', 'paging', '下一个该建的页'),
  indexed('pagesBuiltWith', 'function', 'paging', '加上一页之后的已建列表'),
  indexed('PAGE_PREBUILD_INTERVAL_MS', 'constant', 'paging', '提前构建每页之前等的毫秒数'),
  indexed('GlassInteraction', 'class', 'paging', '人是否正在触摸或滚动，等他停下才做的构建', 'GlassInteractionClock'),
  indexed('glassInteraction', 'constant', 'paging', '应用里唯一的那个交互状态'),
  indexed('GlassHold', 'class', 'paging', '组件说有手指按着它，组件销毁时自己松开'),
  indexed('GlassScrollActivity', 'class', 'paging', '应用自己的滚动视图向交互报告用'),
  indexed('INTERACTION_QUIET_MS', 'constant', 'paging', '最后一次动作后仍算忙的毫秒数'),
  indexed('INTERACTION_HOLD_LIMIT_MS', 'constant', 'paging', '一次按住最长算多久'),
  indexed('rowWindow', 'function', 'paging', '长列表滚到某处时该建哪些行', 'GlassRowWindow'),
  indexed('BUILD_STEP_MS', 'constant', 'paging', '排队的构建每件之间隔的毫秒数'),
];

/** Every entry: the components, then the rest. */
export const CATALOGUE_ENTRIES: readonly CatalogueEntry[] = [...COMPONENT_ENTRIES, ...INDEX_ENTRIES];

/** How many types the entries list between them. */
export const CATALOGUE_TYPE_COUNT = CATALOGUE_ENTRIES.reduce((count, entry) => count + entry.types.length, 0);

/**
 * Whether an entry is one a visitor looking for `query` wants: its name or one of its types
 * holds the query, whatever the case. Every entry matches an empty query.
 */
export function entryMatches(entry: CatalogueEntry, query: string): boolean {
  const wanted = query.trim().toLowerCase();
  if (wanted.length === 0) {
    return true;
  }
  return (
    entry.name.toLowerCase().indexOf(wanted) >= 0 || entry.types.some(type => type.toLowerCase().indexOf(wanted) >= 0)
  );
}

/** The entries of `layerId` among `entries`, in their order. */
export function entriesOfLayer<Entry extends CatalogueEntry>(entries: readonly Entry[], layerId: string): Entry[] {
  return entries.filter(entry => entry.layer === layerId);
}
