import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import {
  CAROUSEL_SLIDES,
  NAV_ITEMS,
  PICKER_MODES,
  REACTION_EMOJIS,
  TahoeGlassController,
  TahoeGlassState,
  TouchPointEvent,
  computeThemeTokens,
} from './theme/tokens';
import {
  renderBackgroundLayer,
  renderFloatingDock,
  renderGlassOverlays,
  renderHeaderAndSegmented,
} from './components/GlassKit';
import { renderControlCenterTab } from './pages/ControlCenterTab';
import { renderControlsTab } from './pages/ControlsTab';
import { renderModalsTab } from './pages/ModalsTab';
import { renderListTab } from './pages/ListTab';
import { renderInteractiveTab } from './pages/InteractiveTab';
import { renderDesktopGallery } from './pages/DesktopGallery';

/**
 * @ViewModel
 * @ExportModel
 */
export interface TahoeGlassViewModel {
  title?: string;
  compact?: boolean;
  /** Screen edges covered by system UI, in points. Backgrounds extend under them; content does not. */
  safeAreaTop?: number;
  safeAreaRight?: number;
  safeAreaBottom?: number;
  safeAreaLeft?: number;
}

/**
 * @Context
 * @ExportModel
 */
export interface TahoeGlassContext {}

/** How long the undo toast stays before it dismisses itself. */
const UNDO_TOAST_DURATION_MS = 4000;

/**
 * The gallery page. Drags follow the finger through plain `setState`; taps and releases are
 * animated through `animate()` transactions.
 *
 * @Component
 * @ExportModel
 */
export class TahoeGlassApp extends StatefulComponent<TahoeGlassViewModel, TahoeGlassState, TahoeGlassContext> {
  state: TahoeGlassState = {
    activeNav: 0,
    meshPreset: 'aurora',
    wifiOn: true,
    airdropOn: true,
    toggleOn: true,
    sliderLevel: 3,
    merged: true,
    calcDisplay: '2,048',
    mergeClicks: 0,
    sliderPos: 0.72,
    mergeGap: 6,
    mergeBloom: 0,
    starPulse: 0,
    wifiBloom: 0,
    airdropBloom: 0,
    pressedKey: '',
    mergeDragGap: -1,
    mergeDragging: false,
    sheetOpen: false,
    sheetDragY: 0,
    sheetDragging: false,
    glassMaterial: 0,
    activeTab: 0,
    tabMinimized: false,
    toolbarExpanded: false,
    prominentPress: false,
    glassBtnPress: false,
    actionToast: '点击或拖拽体验 iOS 26 原生控件',
    isPlaying: true,
    searchExpanded: false,
    searchFilter: '全部',
    menuOpen: false,
    loupePos: 0.62,
    stepperVal: 7,
    alertOpen: false,
    bannerOpen: false,
    pickerIdx: 2,
    actionSheetOpen: false,
    previewMenuOpen: false,
    navDetailOpen: false,
    swipeOffset: 0,
    swipeDragging: false,
    swipePinned: false,
    disclosureOpen: false,
    colorIdx: 0,
    progressVal: 0.45,
    chipMask: 11,
    selectedDay: 22,
    datePickerOpen: false,
    menuChoice: '空间音频',
    pullMenuOpen: false,
    badgeCount: 3,
    brightVal: 0.74,
    brightOver: 0,
    volVal: 0.56,
    volOver: 0,
    ptrPullY: 0,
    ptrRefreshing: false,
    ptrCount: 0,
    reactionIdx: 1,
    reactionHover: false,
    carouselPage: 0,
    carouselDragX: 0,
    inputFocused: false,
    inputSecure: false,
    inputText: 'Valdi Glass 26',
    rangeMin: 0.22,
    rangeMax: 0.78,
    undoToastOpen: false,
    undoToastMsg: '',
    listBenchMode: true,
    tableSortCol: 1,
    tableSortAsc: true,
    tableSelectedId: 3,
    outlineOpenMask: 3,
    sidebarCat: 0,
  };

  readonly benchScrollRef = new ElementRef();
  private benchScrollY = 0;
  private starPulseTimer?: number;
  private undoToastTimer?: number;
  private undoRestore: Partial<TahoeGlassState> = {};
  private mergeDragBaseGap = 6;
  private pickerDragBaseIdx = 2;
  private swipeDragBaseX = 0;

  animateSpring = (partial: Partial<TahoeGlassState>, motion: SpringAnimationOptions = GlassMotion.settle): void => {
    this.animate(motion, () => {
      this.setState(partial);
    });
  };

  // --- 1. Wallpaper theme ---
  onSelectNav = (index: number): void => {
    const preset = NAV_ITEMS[index]?.preset ?? 'aurora';
    this.setState({ activeNav: index, meshPreset: preset });
  };

  // --- 2. Control Center refraction slider ---
  onSliderChange = (value: number): void => {
    this.setState({ sliderPos: value });
  };

  onSliderChangeEnd = (value: number): void => {
    this.setState({ sliderLevel: Math.round(value * 4) });
  };

  onStepSlider = (delta: number): void => {
    const nextLevel = Math.max(0, Math.min(4, this.state.sliderLevel + delta));
    const ratios = [0.06, 0.28, 0.52, 0.76, 1.0];
    this.animateSpring({ sliderLevel: nextLevel, sliderPos: ratios[nextLevel] }, GlassMotion.select);
  };

  // --- 3. Toggles & Calculator ---
  onToggleWifi = (): void => {
    this.animateSpring({ wifiOn: !this.state.wifiOn, wifiBloom: 0 });
  };

  onToggleAirdrop = (): void => {
    this.animateSpring({ airdropOn: !this.state.airdropOn, airdropBloom: 0 });
  };

  onChangeSwitch = (value: boolean): void => {
    this.setState({ toggleOn: value });
  };

  // --- Undo toast ---
  showUndoToast = (message: string, restore: Partial<TahoeGlassState>): void => {
    this.undoRestore = restore;
    this.animateSpring({ undoToastOpen: true, undoToastMsg: message }, GlassMotion.open);
    clearTimeout(this.undoToastTimer);
    this.undoToastTimer = this.setTimeoutDisposable(() => {
      this.animateSpring({ undoToastOpen: false }, GlassMotion.dismiss);
    }, UNDO_TOAST_DURATION_MS);
  };

  onUndo = (): void => {
    clearTimeout(this.undoToastTimer);
    this.animateSpring({ ...this.undoRestore, undoToastOpen: false }, GlassMotion.dismiss);
    this.undoRestore = {};
  };

  // --- Overlays (each one animates its own arrival and departure) ---
  onDismissMenu = (): void => {
    this.setState({ menuOpen: false });
  };

  onDismissAlert = (): void => {
    this.setState({ alertOpen: false });
  };

  onConfirmAlert = (): void => {
    this.setState({ alertOpen: false });
    this.animateSpring({ bannerOpen: true }, GlassMotion.open);
  };

  onDismissActionSheet = (): void => {
    this.setState({ actionSheetOpen: false });
  };

  onDismissPreviewMenu = (): void => {
    this.setState({ previewMenuOpen: false });
  };

  onDismissDatePicker = (): void => {
    this.setState({ datePickerOpen: false });
  };

  onDismissPullMenu = (): void => {
    this.setState({ pullMenuOpen: false });
  };

  // --- Floating dock (the controls animate the change themselves) ---
  onSelectTab = (index: number): void => {
    this.setState({ activeTab: index, menuOpen: false });
  };

  onExpandTabBar = (): void => {
    this.setState({ tabMinimized: false });
  };

  onOpenSearch = (): void => {
    this.animateSpring({ searchExpanded: true, menuOpen: false }, GlassMotion.open);
  };

  onSelectListMode = (index: number): void => {
    this.setState({ listBenchMode: index === 1 });
  };

  onTapCalcKey = (key: string): void => {
    const cur = this.state.calcDisplay.replace(/,/g, '');
    let next = cur;
    if (key === '+') {
      next = String((parseInt(cur, 10) || 0) + 128);
    } else if (key === '-') {
      next = String(Math.max(0, (parseInt(cur, 10) || 0) - 128));
    } else if (key === 'x') {
      next = String((parseInt(cur, 10) || 1) * 2);
    } else {
      next = cur === '2048' || cur === '0' ? key : (cur + key).slice(0, 7);
    }
    const formatted = Number(next).toLocaleString('en-US');
    this.setState({ calcDisplay: formatted, pressedKey: '' });
  };

  // --- 4. Apple GlassEffectContainer Liquid Bridge (1:1 rubber-band drag + spring snap) ---
  onMergeTouchStart = (): void => {
    this.mergeDragBaseGap = this.state.merged ? 6 : 44;
    this.animateSpring({ mergeBloom: 1.0 }, GlassMotion.select);
  };

  onMergeDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onMergeTouchEnd();
      return;
    }
    const dx = e.deltaX ?? 0;
    let raw = this.mergeDragBaseGap + dx;
    if (raw > 52) {
      const over = raw - 52;
      raw = 52 + (1 - 1 / ((over * 0.55) / 40 + 1)) * 40;
    } else if (raw < 4) {
      const over = 4 - raw;
      raw = 4 - (1 - 1 / ((over * 0.55) / 12 + 1)) * 12;
    }
    this.setState({ mergeDragging: true, mergeDragGap: Math.max(1, raw) });
  };

  onMergeTouchEnd = (): void => {
    const gap = this.state.mergeDragGap;
    const nextMerged = gap >= 0 ? gap < 24 : this.state.merged;
    this.animateSpring({
      mergeDragging: false,
      mergeDragGap: -1,
      mergeBloom: 0,
      merged: nextMerged,
      mergeGap: nextMerged ? 6 : 44,
    }, GlassMotion.bouncy);
  };

  onToggleMerge = (): void => {
    const nextMerged = !this.state.merged;
    this.animateSpring({
      merged: nextMerged,
      mergeGap: nextMerged ? 6 : 44,
      mergeClicks: this.state.mergeClicks + 1,
      mergeBloom: 0,
      mergeDragging: false,
      mergeDragGap: -1,
    }, GlassMotion.bouncy);
  };

  onTapStar = (): void => {
    const nextOpen = !this.state.sheetOpen;
    this.animateSpring({ starPulse: 1.0, sheetOpen: nextOpen, sheetDragY: 0 }, GlassMotion.bouncy);
    // A second tap restarts the pulse instead of letting the first timer cut it short.
    clearTimeout(this.starPulseTimer);
    this.starPulseTimer = this.setTimeoutDisposable(() => {
      this.animateSpring({ starPulse: 0.0 }, GlassMotion.bouncy);
    }, 140);
  };

  // --- 5. Interactive PresentationDetent Sheet (1:1 drag + spring dismiss/snap) ---
  onSheetTouchStart = (): void => {
    this.setState({ sheetDragging: true });
  };

  onSheetDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onSheetTouchEnd();
      return;
    }
    const dy = e.deltaY ?? 0;
    const offset = dy < 0 ? -(1 - 1 / (((-dy) * 0.55) / 60 + 1)) * 60 : Math.min(280, dy);
    this.setState({ sheetDragging: true, sheetDragY: offset });
  };

  onSheetTouchEnd = (): void => {
    if (!this.state.sheetDragging && this.state.sheetDragY === 0) return;
    const dismiss = this.state.sheetDragY > 75;
    this.animateSpring({
      sheetDragging: false,
      sheetDragY: 0,
      sheetOpen: dismiss ? false : this.state.sheetOpen,
    });
  };

  onToggleSheet = (): void => {
    this.animateSpring({ sheetOpen: !this.state.sheetOpen, sheetDragY: 0, sheetDragging: false });
  };

  // --- 6. Loupe slider ---
  onLoupeChange = (value: number): void => {
    this.setState({ loupePos: value });
  };

  // --- 7. Wheel Picker, Swipe Row, Vertical Brightness/Volume Capsules, Pull-to-Refresh, Reaction, Carousel, Range ---
  onPickerTouchStart = (): void => {
    this.pickerDragBaseIdx = this.state.pickerIdx;
  };

  onPickerDrag = (e: TouchPointEvent): void => {
    const dy = e.deltaY ?? 0;
    const step = Math.round(-dy / 22);
    const nextIdx = Math.max(0, Math.min(PICKER_MODES.length - 1, this.pickerDragBaseIdx + step));
    if (nextIdx !== this.state.pickerIdx) {
      this.animateSpring({ pickerIdx: nextIdx }, GlassMotion.select);
    }
  };

  onSwipeTouchStart = (): void => {
    this.swipeDragBaseX = this.state.swipeOffset;
    this.setState({ swipeDragging: true });
  };

  onSwipeDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onSwipeTouchEnd();
      return;
    }
    const dx = e.deltaX ?? 0;
    let next = this.swipeDragBaseX + dx;
    if (next > 0) next = next * 0.28;
    if (next < -136) next = -136 + (next + 136) * 0.28;
    this.setState({ swipeDragging: true, swipeOffset: next });
  };

  onSwipeTouchEnd = (): void => {
    if (!this.state.swipeDragging) return;
    const snap = this.state.swipeOffset < -52 ? -128 : 0;
    this.animateSpring({ swipeOffset: snap, swipeDragging: false });
  };

  private updateVertSlider = (which: 'bright' | 'vol', e: TouchPointEvent) => {
    const y = e.y ?? 84;
    const raw = 1.0 - (y / 166.0);
    const clamped = Math.max(0.0, Math.min(1.0, raw));
    let over = 0;
    if (raw > 1.0) over = Math.min(1.0, (raw - 1.0) * 1.4);
    else if (raw < 0.0) over = Math.max(-1.0, raw * 1.4);
    if (which === 'bright') this.setState({ brightVal: clamped, brightOver: over });
    else this.setState({ volVal: clamped, volOver: over });
  };

  onBrightTouchStart = (e: TouchPointEvent) => this.updateVertSlider('bright', e);
  onBrightDrag = (e: TouchPointEvent) => {
    if (e.state === 2) this.onBrightTouchEnd();
    else this.updateVertSlider('bright', e);
  };
  onBrightTouchEnd = () => {
    if (this.state.brightOver !== 0) this.animateSpring({ brightOver: 0 });
  };

  onVolTouchStart = (e: TouchPointEvent) => this.updateVertSlider('vol', e);
  onVolDrag = (e: TouchPointEvent) => {
    if (e.state === 2) this.onVolTouchEnd();
    else this.updateVertSlider('vol', e);
  };
  onVolTouchEnd = () => {
    if (this.state.volOver !== 0) this.animateSpring({ volOver: 0 });
  };

  triggerRefreshDemo = (): void => {
    if (this.state.ptrRefreshing) return;
    this.animateSpring({ ptrPullY: 54, ptrRefreshing: true });
    this.setTimeoutDisposable(() => {
      this.animateSpring({ ptrPullY: 0, ptrRefreshing: false, ptrCount: this.state.ptrCount + 1 });
    }, 900);
  };

  onPtrTouchStart = (): void => {};

  onPtrDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onPtrTouchEnd();
      return;
    }
    if (this.state.ptrRefreshing) {
      // The droplet is held open by the running refresh.
      return;
    }
    const dy = Math.max(0, e.deltaY ?? 0);
    const damped = Math.min(62, dy * 0.65);
    this.setState({ ptrPullY: damped });
  };

  onPtrTouchEnd = (): void => {
    if (this.state.ptrRefreshing) {
      return;
    }
    if (this.state.ptrPullY >= 38) {
      this.triggerRefreshDemo();
    } else if (this.state.ptrPullY !== 0) {
      this.animateSpring({ ptrPullY: 0 });
    }
  };

  onReactionTouch = (e: TouchPointEvent): void => {
    const x = e.x ?? 160;
    const idx = Math.max(0, Math.min(REACTION_EMOJIS.length - 1, Math.floor(x / 52)));
    if (idx !== this.state.reactionIdx || !this.state.reactionHover) {
      this.animateSpring({ reactionIdx: idx, reactionHover: true }, GlassMotion.select);
    }
  };

  onReactionDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onReactionTouchEnd();
      return;
    }
    this.onReactionTouch(e);
  };

  onReactionTouchEnd = (): void => {
    if (this.state.reactionHover) {
      this.animateSpring({ reactionHover: false });
    }
  };

  onCarouselDrag = (e: TouchPointEvent): void => {
    const dx = e.deltaX ?? 0;
    if (e.state === 2) {
      let nextPage = this.state.carouselPage;
      const vx = e.velocityX ?? 0;
      if ((dx < -36 || vx < -220) && nextPage < CAROUSEL_SLIDES.length - 1) {
        nextPage += 1;
      } else if ((dx > 36 || vx > 220) && nextPage > 0) {
        nextPage -= 1;
      }
      this.animateSpring({ carouselPage: nextPage, carouselDragX: 0 });
      return;
    }
    // 1:1 damped finger follow on Carousel card!
    this.setState({ carouselDragX: Math.max(-48, Math.min(48, dx * 0.35)) });
  };

  onRangeChange = (lower: number, upper: number): void => {
    this.setState({ rangeMin: lower, rangeMax: upper });
  };

  onBenchScroll = (e: { x: number; y: number }): void => {
    this.benchScrollY = e.y;
  };

  scrollBenchBy = (dy: number): void => {
    const el = this.benchScrollRef.single();
    if (!el) return;
    let nextY = Math.max(0, this.benchScrollY + dy);
    if (el.getAttribute('contentOffsetY') === nextY) {
      nextY += 0.01;
    }
    el.setAttributes({
      contentOffsetX: 0,
      contentOffsetY: nextY,
      contentOffsetAnimated: true,
    });
  };

  scrollBenchToTop = (): void => {
    const el = this.benchScrollRef.single();
    if (!el) return;
    const topY = el.getAttribute('contentOffsetY') === 0 ? 0.001 : 0;
    el.setAttributes({
      contentOffsetX: 0,
      contentOffsetY: topY,
      contentOffsetAnimated: true,
    });
  };

  onCreate(): void {
    console.log('[TahoeGlassApp.tsx] Single-Ownership Valdi TSX Component mounted!');
  }

  onRender(): void {
    const title = this.viewModel?.title ?? 'Real TSX -> Official Valdi -> Metal';
    const compact = Boolean(this.viewModel?.compact);
    const s = this.state;
    const t = computeThemeTokens(s, this.viewModel?.safeAreaTop, this.viewModel?.safeAreaBottom);
    const ctrl: TahoeGlassController = this;

    if (compact) {
      <view width="100%" height="100%" flexDirection="column" padding={16} paddingTop={t.contentTop}>
        {/* Layer 0 (Background): Immutable 4-Mip Wallpaper */}
        {renderBackgroundLayer(s.meshPreset)}

        {/* Layer 1 (Content): Cached Main Page Chrome & Active Tab Content */}
        <OpticalView
          compositorLayer="content"
          width="100%"
          flexDirection="column"
        >
          {renderHeaderAndSegmented(ctrl, t)}
          {s.activeTab === 0 ? renderControlCenterTab(ctrl, t) : undefined}
          {s.activeTab === 1 ? renderControlsTab(ctrl, t) : undefined}
          {s.activeTab === 2 ? renderModalsTab(ctrl, t) : undefined}
          {s.activeTab === 3 ? renderListTab(ctrl, t) : undefined}
          {s.activeTab === 4 ? renderInteractiveTab(ctrl, t) : undefined}
        </OpticalView>

        {/* Layer 2 (Overlay): Isolated Floating Dock, Sheet, Modals, Banners & Toasts */}
        {renderFloatingDock(ctrl, t)}
        {renderGlassOverlays(ctrl, t)}
      </view>;
      return;
    }

    renderDesktopGallery(ctrl, t, title);
  }
}
