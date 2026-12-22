import { DARK_GLASS_THEME, GlassTheme, LIGHT_GLASS_THEME } from 'glass_kit/src/GlassTheme';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { ElementRef } from 'valdi_core/src/ElementRef';

export interface TahoeGlassState {
  activeNav: number;
  meshPreset: 'aurora' | 'midnight' | 'mist';
  wifiOn: boolean;
  airdropOn: boolean;
  toggleOn: boolean;
  sliderLevel: number; // 0..4 steps -> 0.15..1.0
  merged: boolean;
  calcDisplay: string;
  mergeClicks: number;
  // Live spring-interpolated visual channels (auto-stop when settled -> 0% idle CPU/GPU!)
  sliderPos: number;    // 0..1
  mergeGap: number;     // 6pt (fused) .. 46pt (snapped apart)
  mergeBloom: number;   // 0..1 tactile press light-field pulse
  starPulse: number;    // 0..1 jelly bounce & specular pulse on JFA star
  wifiBloom: number;    // 0..1 press bloom
  airdropBloom: number; // 0..1 press bloom
  pressedKey: string;   // active calculator key press highlight
  // Apple iOS 26 GlassEffectContainer drag-to-snap + GlassEffectTransition Interactive Sheet
  mergeDragGap: number; // live finger drag gap (null/negative = use merged state)
  mergeDragging: boolean;
  sheetOpen: boolean;
  sheetDragY: number;   // live finger drag offset on interactive glass sheet
  sheetDragging: boolean;
  glassMaterial: number; // 0=Regular Liquid, 1=Faceted Crystal, 2=Frosted Opal, 3=Clear Lens
  // Apple iOS 26 Floating Glass TabBar (tabBarMinimizeBehavior) + Morphing Action Capsule (glassEffectID)
  activeTab: number;     // 0=控制中心, 1=iOS 26 控件库
  tabMinimized: boolean;
  toolbarExpanded: boolean;
  prominentPress: boolean;
  glassBtnPress: boolean;
  actionToast: string;
  // Apple iOS 26 TabViewBottomAccessory (Now Playing) + SearchToolbarBehavior.minimize + Glass Popover Menu
  isPlaying: boolean;
  searchExpanded: boolean;
  searchFilter: string;
  menuOpen: boolean;
  // Tab 2: iOS 26 Loupe Slider + Glass Stepper/Gauge + Glass Alert Modal + Dynamic Banner
  loupePos: number;      // 0..1
  stepperVal: number;    // 0..10
  alertOpen: boolean;
  bannerOpen: boolean;
  // Tab 2 Extended: Wheel Picker + confirmationDialog ActionSheet + contextMenu(preview:) + NavigationStack
  pickerIdx: number;     // 0..4
  actionSheetOpen: boolean;
  previewMenuOpen: boolean;
  navDetailOpen: boolean;
  // Tab 3: swipeActions + DisclosureGroup + ColorPicker + ProgressView
  swipeOffset: number;   // 0 (closed) .. -128 (revealed trailing actions)
  swipeDragging: boolean;
  swipePinned: boolean;
  disclosureOpen: boolean;
  colorIdx: number;      // 0..5
  progressVal: number;   // 0..1
  // Tab 3 Extended: ButtonToggleStyle Chips + Graphical DatePicker + Pull-Down Menu + Badge/LabeledContent
  chipMask: number;      // 4-bit mask for HDR / 色散 / 水滴桥 / 120Hz
  selectedDay: number;   // 1..31 (Dec 2026)
  datePickerOpen: boolean;
  menuChoice: string;
  pullMenuOpen: boolean;
  badgeCount: number;
  // Tab 4: Control Center Vertical Sliders + Pull-to-Refresh Droplet + Emoji Reaction Pill + Carousel PageControl
  brightVal: number;     // 0..1
  brightOver: number;    // -1..1 rubber-band overstretch
  volVal: number;        // 0..1
  volOver: number;       // -1..1 rubber-band overstretch
  ptrPullY: number;      // 0..64pt pull-to-refresh droplet stretch
  ptrRefreshing: boolean;
  ptrCount: number;
  reactionIdx: number;   // 0..5 selected/hovered emoji
  reactionHover: boolean;
  carouselPage: number;  // 0..2
  carouselDragX: number; // live 1:1 finger drag offset on carousel card
  // Tab 4 Extended: TextField/SecureField + Dual-Thumb Range Slider + Undo Toast Snackbar
  inputFocused: boolean;
  inputSecure: boolean;
  inputText: string;
  rangeMin: number;      // 0..1
  rangeMax: number;      // 0..1
  undoToastOpen: boolean;
  undoToastMsg: string;
  // macOS 26 Native List / Table / OutlineGroup + 120-Row Big-Canvas Stress Benchmark
  listBenchMode: boolean; // false = 7 basic controls, true = 120-row macOS Big-Canvas List/Table/Outline
  tableSortCol: number;   // 0=name, 1=gpuMs, 2=memMb
  tableSortAsc: boolean;
  tableSelectedId: number;
  outlineOpenMask: number;// bit 0..2 for 3 collapsible macOS Finder/Xcode folders
  sidebarCat: number;     // 0=全部(120), 1=光学层, 2=硬件RHI
}

export const REACTION_EMOJIS: Array<{ icon: string; name: string; color: string }> = [
  { icon: '👍', name: '赞同', color: '#0A84FF' },
  { icon: '♥',  name: '喜欢', color: '#FF2D55' },
  { icon: '★',  name: '收藏', color: '#FF9500' },
  { icon: '⚡', name: '震撼', color: '#AF52DE' },
  { icon: '✦',  name: '惊艳', color: '#5AC8FA' },
  { icon: '🔥', name: '燃爆', color: '#FF453A' },
];

export const CAROUSEL_SLIDES: Array<{ title: string; sub: string; tint: string; badge: string }> = [
  { title: 'Tahoe 26 · 光线折射内核', sub: 'WGSL SSOT · 4-Mip 共享模糊金字塔', tint: 'rgba(10,132,255,0.42)', badge: 'OPTICS' },
  { title: 'AppleSpring · 3 区间解析弹簧', sub: 'C++ VSync 零跨线程抖动 · 速度耦合挤压', tint: 'rgba(175,82,222,0.44)', badge: 'SPRING' },
  { title: 'Vulkan 1.1 · TBDR 零降级', sub: '4 块脏矩形裁剪 · 骁龙 660 满帧稳跑', tint: 'rgba(48,209,88,0.40)', badge: 'ENGINE' },
];

export const FILTER_CHIPS: string[] = ['HDR', '色散', '水滴桥', '120Hz'];
export const MENU_CHOICES: string[] = ['空间音频', '自适应降噪', '通透模式', '关闭声场'];
// Dec 2026 calendar rows (Sun..Sat; Dec 1 = Tue)
export const CAL_WEEKS: number[][] = [
  [0, 0, 1, 2, 3, 4, 5],
  [6, 7, 8, 9, 10, 11, 12],
  [13, 14, 15, 16, 17, 18, 19],
  [20, 21, 22, 23, 24, 25, 26],
  [27, 28, 29, 30, 31, 0, 0],
];

export const SWATCH_COLORS: Array<{ name: string; hex: string; tint: string }> = [
  { name: '海湾蓝', hex: '#0A84FF', tint: 'rgba(10,132,255,0.46)' },
  { name: '星云紫', hex: '#AF52DE', tint: 'rgba(175,82,222,0.46)' },
  { name: '绯红粉', hex: '#FF2D55', tint: 'rgba(255,45,85,0.46)' },
  { name: '落日橙', hex: '#FF9500', tint: 'rgba(255,149,0,0.46)' },
  { name: '翡翠绿', hex: '#30D158', tint: 'rgba(48,209,88,0.46)' },
  { name: '冰川青', hex: '#5AC8FA', tint: 'rgba(90,200,250,0.46)' },
];

export const PICKER_MODES: string[] = [
  '60Hz · 节能标准',
  '90Hz · 顺滑响应',
  '120Hz · ProMotion',
  '144Hz · 电竞高刷',
  '240Hz · 极限低延迟',
];

export const GLASS_MATERIALS: Array<{ label: string; flags: number; blur: number }> = [
  { label: 'Regular', flags: 0, blur: 1.5 },
  { label: 'Crystal', flags: 2, blur: 1.2 },
  { label: 'Opal',    flags: 4, blur: 2.1 },
  { label: 'Clear',   flags: 6, blur: 0.35 },
];

export const NAV_ITEMS: Array<{ label: string; shortLabel: string; preset: 'aurora' | 'midnight' | 'mist' }> = [
  { label: 'Tahoe Aurora', shortLabel: '极光', preset: 'aurora' },
  { label: 'Midnight Glass', shortLabel: '暗夜', preset: 'midnight' },
  { label: 'Morning Mist', shortLabel: '晨雾', preset: 'mist' },
];

export const CALC_ROWS: string[][] = [
  ['7', '8', '9', 'x'],
  ['4', '5', '6', '-'],
  ['1', '2', '3', '+'],
];


export interface TouchPointEvent {
  x: number;
  y: number;
  state?: number;
  deltaX?: number;
  deltaY?: number;
  velocityX?: number;
  velocityY?: number;
}

export interface TahoeGlassController {
  state: TahoeGlassState;
  setState(partial: Partial<TahoeGlassState>): void;
  /** Applies a state change as a spring animation. `motion` is one of the `GlassMotion` tokens; defaults to `settle`. */
  animateSpring(partial: Partial<TahoeGlassState>, motion?: SpringAnimationOptions): void;
  onSelectNav(index: number): void;
  onSelectTab(index: number): void;
  onExpandTabBar(): void;
  onOpenSearch(): void;
  onSelectListMode(index: number): void;
  onChangeSwitch(value: boolean): void;
  onDismissMenu(): void;
  /** Shows the undo toast; `restore` is the state the undo button puts back. It dismisses itself. */
  showUndoToast(message: string, restore: Partial<TahoeGlassState>): void;
  onUndo(): void;
  onDismissAlert(): void;
  onConfirmAlert(): void;
  onDismissActionSheet(): void;
  onDismissPreviewMenu(): void;
  onDismissDatePicker(): void;
  onDismissPullMenu(): void;
  onToggleWifi(): void;
  onToggleAirdrop(): void;
  onStepSlider(delta: number): void;
  onSliderChange(value: number): void;
  onSliderChangeEnd(value: number): void;
  onLoupeChange(value: number): void;
  onRangeChange(lower: number, upper: number): void;
  onTapCalcKey(key: string): void;
  onToggleMerge(): void;
  onTapStar(): void;
  onToggleSheet(): void;
  triggerRefreshDemo(): void;
  onMergeTouchStart(e: TouchPointEvent): void;
  onMergeDrag(e: TouchPointEvent): void;
  onMergeTouchEnd(): void;
  onSheetTouchStart(e: TouchPointEvent): void;
  onSheetDrag(e: TouchPointEvent): void;
  onSheetTouchEnd(): void;
  onPickerTouchStart(e: TouchPointEvent): void;
  onPickerDrag(e: TouchPointEvent): void;
  onSwipeTouchStart(e: TouchPointEvent): void;
  onSwipeDrag(e: TouchPointEvent): void;
  onSwipeTouchEnd(): void;
  onBrightTouchStart(e: TouchPointEvent): void;
  onBrightDrag(e: TouchPointEvent): void;
  onBrightTouchEnd(): void;
  onVolTouchStart(e: TouchPointEvent): void;
  onVolDrag(e: TouchPointEvent): void;
  onVolTouchEnd(): void;
  onPtrTouchStart(e: TouchPointEvent): void;
  onPtrDrag(e: TouchPointEvent): void;
  onPtrTouchEnd(): void;
  onReactionTouch(e: TouchPointEvent): void;
  onReactionDrag(e: TouchPointEvent): void;
  onReactionTouchEnd(): void;
  onCarouselDrag(e: TouchPointEvent): void;
  readonly benchScrollRef: ElementRef;
  onBenchScroll(e: { x: number; y: number }): void;
  scrollBenchBy(dy: number): void;
  scrollBenchToTop(): void;
}

export interface ThemeTokens {
  theme: GlassTheme;
  isLight: boolean;
  primaryText: string;
  subText: string;
  cardTint: string;
  mergeLabel: string;
  liveRefract: number;
  activeMatFlags: number;
  cardBlur: number;
  starSize: number;
  starPad: number;
  activeMergeGap: number;
  /** Top of the page content, of the banner, and bottom of the dock, clear of system UI. */
  contentTop: number;
  bannerTop: number;
  dockBottom: number;
  /** Height of the covered strip at the bottom: surfaces anchored there extend through it, their content stops above it. */
  bottomInset: number;
  sheetH: number;
  sheetBottom: number;
  sheetProgress: number;
}

/**
 * `safeAreaTop` and `safeAreaBottom` are the screen edges covered by system UI. A host that
 * does not report them leaves them undefined and gets a fixed allowance for a status bar;
 * a host that reports zero gets the plain margin.
 */
export function computeThemeTokens(s: TahoeGlassState, safeAreaTop?: number, safeAreaBottom?: number): ThemeTokens {
  const contentTop = safeAreaTop === undefined ? 42 : Math.max(16, safeAreaTop + 10);
  const bannerTop = safeAreaTop === undefined ? 38 : Math.max(12, safeAreaTop + 4);
  const bottomInset = safeAreaBottom ?? 0;
  const dockBottom = Math.max(18, bottomInset);
  const isLight = s.meshPreset === 'mist';
  const theme = isLight ? LIGHT_GLASS_THEME : DARK_GLASS_THEME;
  const primaryText = isLight ? '#16161E' : '#FFFFFF';
  const subText = isLight ? 'rgba(22,22,30,0.56)' : 'rgba(255,255,255,0.62)';
  const cardTint = theme.surfaceTint;
  const mergeLabel = s.merged
    ? (s.mergeClicks > 0 ? `液态融合 · #${s.mergeClicks}` : '点击拉断液桥')
    : '点击吸附融合';
  const liveRefract = 6 + s.sliderPos * 10;
  const matPreset = GLASS_MATERIALS[s.glassMaterial] ?? GLASS_MATERIALS[0];
  const activeMatFlags = matPreset.flags;
  const cardBlur = s.toggleOn ? matPreset.blur : Math.min(0.7, matPreset.blur);
  const starSize = Math.max(58, Math.min(86, 70 + s.starPulse * 14));
  const starPad = (70 - starSize) * 0.5;
  const activeMergeGap = s.mergeDragging && s.mergeDragGap >= 0 ? s.mergeDragGap : (s.merged ? 6 : 44);
  const sheetH = 236;
  const sheetBottom = s.sheetOpen ? (-s.sheetDragY) : (-sheetH - bottomInset - 32);
  const sheetProgress = s.sheetOpen ? Math.max(0, Math.min(1, 1 - s.sheetDragY / sheetH)) : 0;
  return {
    theme, isLight, primaryText, subText, cardTint, mergeLabel,
    liveRefract, activeMatFlags, cardBlur,
    starSize, starPad, activeMergeGap, contentTop, bannerTop, dockBottom, bottomInset, sheetH, sheetBottom, sheetProgress,
  };
}
