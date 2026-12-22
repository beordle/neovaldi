import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { setTimeoutUninterruptible } from 'valdi_core/src/SetTimeout';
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
}

/**
 * @Context
 * @ExportModel
 */
export interface TahoeGlassContext {}

/**
 * Single-Ownership Valdi TSX Architecture:
 * - ZERO JS `setTimeout` physics timers!
 * - Continuous drag (`onDrag` state 0/1) -> plain `this.setState(...)` -> 0.0ms 1:1 subpixel finger lock in C++!
 * - Discrete jumps, taps, droplet inflation & release snaps -> Official Valdi `this.animate({ stiffness, damping })`
 *   transaction driving C++ 120Hz analytical `SpringAnimation` with C^1 velocity inheritance!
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
    segPos: 0,
    segVel: 0,
    segLift: 0,
    switchPos: 1,
    switchStretch: 0,
    sliderPos: 0.72,
    sliderOver: 0,
    sliderDragging: false,
    mergeGap: 6,
    mergeVel: 0,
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
    loupeDragging: false,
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
    rangeActiveThumb: 0,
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
  private segDragging = false;
  private mergeDragBaseGap = 6;
  private pickerDragBaseIdx = 2;
  private swipeDragBaseX = 0;

  animateSpring = (partial: Partial<TahoeGlassState>, stiffness = 380, damping = 28): void => {
    this.animate({ stiffness, damping, beginFromCurrentState: true }, () => {
      this.setState(partial);
    });
  };

  // --- 1. Header Theme Segmented Pill (Instant tap + 1:1 drag droplet) ---
  onTapNav = (index: number): void => {
    const idx = Math.max(0, Math.min(2, index));
    const preset = NAV_ITEMS[idx]?.preset ?? 'aurora';
    this.segDragging = false;
    if (this.state.activeNav !== idx || this.state.meshPreset !== preset || this.state.segPos !== idx || this.state.segLift !== 0) {
      this.animateSpring({ activeNav: idx, meshPreset: preset, segPos: idx, segLift: 0 }, 460, 32);
    }
  };

  onSegTouchStart = (e: TouchPointEvent): void => {
    this.segDragging = false;
    const idx = Math.max(0, Math.min(2, Math.floor((e.x ?? 0) / 120)));
    const preset = NAV_ITEMS[idx]?.preset ?? 'aurora';
    if (this.state.activeNav !== idx || this.state.meshPreset !== preset || this.state.segPos !== idx) {
      this.animateSpring({ activeNav: idx, meshPreset: preset, segPos: idx, segLift: 0 }, 480, 34);
    }
  };

  onSegDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.segDragging = false;
      const idx = Math.max(0, Math.min(2, Math.round(((e.x ?? 60) - 60) / 116)));
      const preset = NAV_ITEMS[idx]?.preset ?? 'aurora';
      this.animateSpring({ activeNav: idx, meshPreset: preset, segPos: idx, segLift: 0 }, 440, 30);
      return;
    }
    const pos = Math.max(-0.06, Math.min(2.06, ((e.x ?? 60) - 60) / 116));
    const idx = Math.max(0, Math.min(2, Math.round(pos)));
    const preset = NAV_ITEMS[idx]?.preset ?? 'aurora';
    if (!this.segDragging) {
      this.segDragging = true;
      this.animateSpring({ segLift: 1.0 }, 420, 26);
    }
    // 0.0ms 1:1 finger tracking for segPos!
    this.setState({ segPos: pos, activeNav: idx, meshPreset: preset });
  };

  onSegTouchEnd = (): void => {
    if (this.segDragging) {
      this.segDragging = false;
      const idx = Math.max(0, Math.min(2, Math.round(this.state.segPos)));
      const preset = NAV_ITEMS[idx]?.preset ?? 'aurora';
      this.animateSpring({ activeNav: idx, meshPreset: preset, segPos: idx, segLift: 0 }, 440, 30);
    }
  };

  // --- 2. Control Center Refraction Slider (0.0ms 1:1 subpixel drag + spring tap/step) ---
  private computeSliderFromX(x: number): { clamped: number; over: number } {
    const raw = x / 224.0;
    const clamped = Math.max(0.0, Math.min(1.0, raw));
    const over = raw > 1.0 ? Math.min(10, (raw - 1.0) * 10) : (raw < 0.0 ? Math.max(-8, raw * 8) : 0);
    return { clamped, over };
  }

  onSliderTouchStart = (e: TouchPointEvent): void => {
    const { clamped } = this.computeSliderFromX(e.x ?? 0);
    this.setState({ sliderDragging: true, sliderPos: clamped, sliderOver: 0 });
  };

  onTapSlider = (e: TouchPointEvent): void => {
    const { clamped } = this.computeSliderFromX(e.x ?? 0);
    this.animateSpring({ sliderDragging: false, sliderPos: clamped, sliderOver: 0, sliderLevel: Math.round(clamped * 4) }, 420, 30);
  };

  onSliderDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onSliderTouchEnd();
      return;
    }
    const { clamped, over } = this.computeSliderFromX(e.x ?? 0);
    // Pure 0ms 1:1 subpixel finger tracking (no animator -> immediate setFrame)!
    this.setState({ sliderDragging: true, sliderPos: clamped, sliderOver: over });
  };

  onSliderTouchEnd = (): void => {
    if (!this.state.sliderDragging && this.state.sliderOver === 0) return;
    const clamped = Math.max(0.0, Math.min(1.0, this.state.sliderPos));
    this.animateSpring({ sliderDragging: false, sliderPos: clamped, sliderOver: 0, sliderLevel: Math.round(clamped * 4) }, 380, 28);
  };

  onStepSlider = (delta: number): void => {
    const nextLevel = Math.max(0, Math.min(4, this.state.sliderLevel + delta));
    const ratios = [0.06, 0.28, 0.52, 0.76, 1.0];
    this.animateSpring({ sliderLevel: nextLevel, sliderPos: ratios[nextLevel], sliderOver: 0, sliderDragging: false }, 400, 28);
  };

  // --- 3. Toggles & Calculator ---
  onToggleWifi = (): void => {
    this.animateSpring({ wifiOn: !this.state.wifiOn, wifiBloom: 0 }, 380, 26);
  };

  onToggleAirdrop = (): void => {
    this.animateSpring({ airdropOn: !this.state.airdropOn, airdropBloom: 0 }, 380, 26);
  };

  onToggleSwitch = (): void => {
    this.animateSpring({ toggleOn: !this.state.toggleOn }, 440, 26);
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
    this.animateSpring({ mergeBloom: 1.0 }, 420, 26);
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
    }, 340, 18);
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
    }, 340, 18);
  };

  onTapStar = (): void => {
    const nextOpen = !this.state.sheetOpen;
    this.animateSpring({ starPulse: 1.0, sheetOpen: nextOpen, sheetDragY: 0 }, 420, 22);
    setTimeoutUninterruptible(() => {
      this.animateSpring({ starPulse: 0.0 }, 320, 18);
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
    }, 360, 28);
  };

  onToggleSheet = (): void => {
    this.animateSpring({ sheetOpen: !this.state.sheetOpen, sheetDragY: 0, sheetDragging: false }, 360, 28);
  };

  // --- 6. iOS 26 Magnifying Clear-Glass Loupe Slider (Decoupled optical inflation + 0ms 1:1 thumb tracking!) ---
  onLoupeTouchStart = (e: TouchPointEvent): void => {
    const pos = Math.max(0.0, Math.min(1.0, (e.x ?? 0) / 296.0));
    this.setState({ loupePos: pos });
    if (!this.state.loupeDragging) {
      this.animateSpring({ loupeDragging: true }, 440, 26);
    }
  };

  onLoupeTap = (e: TouchPointEvent): void => {
    const pos = Math.max(0.0, Math.min(1.0, (e.x ?? 0) / 296.0));
    this.animateSpring({ loupeDragging: false, loupePos: pos }, 400, 28);
  };

  onLoupeDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onLoupeTouchEnd();
      return;
    }
    const pos = Math.max(0.0, Math.min(1.0, (e.x ?? 0) / 296.0));
    if (!this.state.loupeDragging) {
      this.animateSpring({ loupeDragging: true }, 440, 26);
    }
    // 0.0ms 1:1 subpixel finger lock (does NOT cancel optical droplet inflation animations!)
    this.setState({ loupePos: pos });
  };

  onLoupeTouchEnd = (): void => {
    if (!this.state.loupeDragging) return;
    const p = this.state.loupePos;
    const nearest = Math.round(p * 4) / 4;
    const snapped = Math.abs(p - nearest) < 0.045 ? nearest : p;
    this.animateSpring({ loupeDragging: false, loupePos: snapped }, 380, 26);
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
      this.animateSpring({ pickerIdx: nextIdx }, 420, 30);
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
    this.animateSpring({ swipeOffset: snap, swipeDragging: false }, 380, 26);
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
    if (this.state.brightOver !== 0) this.animateSpring({ brightOver: 0 }, 380, 24);
  };

  onVolTouchStart = (e: TouchPointEvent) => this.updateVertSlider('vol', e);
  onVolDrag = (e: TouchPointEvent) => {
    if (e.state === 2) this.onVolTouchEnd();
    else this.updateVertSlider('vol', e);
  };
  onVolTouchEnd = () => {
    if (this.state.volOver !== 0) this.animateSpring({ volOver: 0 }, 380, 24);
  };

  triggerRefreshDemo = (): void => {
    if (this.state.ptrRefreshing) return;
    this.animateSpring({ ptrPullY: 54, ptrRefreshing: true }, 360, 24);
    setTimeoutUninterruptible(() => {
      this.animateSpring({ ptrPullY: 0, ptrRefreshing: false, ptrCount: this.state.ptrCount + 1 }, 360, 26);
    }, 900);
  };

  onPtrTouchStart = (): void => {};

  onPtrDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onPtrTouchEnd();
      return;
    }
    const dy = Math.max(0, e.deltaY ?? 0);
    const damped = Math.min(62, dy * 0.65);
    this.setState({ ptrPullY: damped });
  };

  onPtrTouchEnd = (): void => {
    if (this.state.ptrPullY >= 38) {
      this.triggerRefreshDemo();
    } else if (this.state.ptrPullY !== 0) {
      this.animateSpring({ ptrPullY: 0 }, 380, 26);
    }
  };

  onReactionTouch = (e: TouchPointEvent): void => {
    const x = e.x ?? 160;
    const idx = Math.max(0, Math.min(REACTION_EMOJIS.length - 1, Math.floor(x / 52)));
    if (idx !== this.state.reactionIdx || !this.state.reactionHover) {
      this.animateSpring({ reactionIdx: idx, reactionHover: true }, 440, 24);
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
      this.animateSpring({ reactionHover: false }, 380, 26);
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
      this.animateSpring({ carouselPage: nextPage, carouselDragX: 0 }, 380, 28);
      return;
    }
    // 1:1 damped finger follow on Carousel card!
    this.setState({ carouselDragX: Math.max(-48, Math.min(48, dx * 0.35)) });
  };

  onRangeTouchStart = (e: TouchPointEvent): void => {
    const t = Math.max(0, Math.min(1, (e.x ?? 148) / 296.0));
    const dMin = Math.abs(t - this.state.rangeMin);
    const dMax = Math.abs(t - this.state.rangeMax);
    const which = dMin <= dMax ? 1 : 2;
    if (which === 1) {
      this.setState({ rangeActiveThumb: 1, rangeMin: Math.min(this.state.rangeMax - 0.12, t) });
    } else {
      this.setState({ rangeActiveThumb: 2, rangeMax: Math.max(this.state.rangeMin + 0.12, t) });
    }
  };

  onRangeDrag = (e: TouchPointEvent): void => {
    if (e.state === 2) {
      this.onRangeTouchEnd();
      return;
    }
    const t = Math.max(0, Math.min(1, (e.x ?? 148) / 296.0));
    let active = this.state.rangeActiveThumb;
    if (active === 0) {
      active = Math.abs(t - this.state.rangeMin) <= Math.abs(t - this.state.rangeMax) ? 1 : 2;
    }
    if (active === 1) {
      this.setState({ rangeActiveThumb: 1, rangeMin: Math.min(this.state.rangeMax - 0.12, t) });
    } else {
      this.setState({ rangeActiveThumb: 2, rangeMax: Math.max(this.state.rangeMin + 0.12, t) });
    }
  };

  onRangeTouchEnd = (): void => {
    if (this.state.rangeActiveThumb !== 0) {
      this.animateSpring({ rangeActiveThumb: 0 }, 400, 26);
    }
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
    const t = computeThemeTokens(s);
    const ctrl: TahoeGlassController = this;

    if (compact) {
      <view width="100%" height="100%" flexDirection="column" padding={16} paddingTop={42}>
        {/* Layer 0 (Background): Immutable 4-Mip Wallpaper */}
        {renderBackgroundLayer(s.meshPreset)}

        {/* Layer 1 (Content): Cached Main Page Chrome & Active Tab Content */}
        <custom-view
          iosClass="ValdiGlassView"
          androidClass="ValdiGlassView"
          macosClass="ValdiGlassView"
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
        </custom-view>

        {/* Layer 2 (Overlay): Isolated Floating Dock, Sheet, Modals, Banners & Toasts */}
        {renderFloatingDock(ctrl, t)}
        {renderGlassOverlays(ctrl, t)}
      </view>;
      return;
    }

    renderDesktopGallery(ctrl, t, title);
  }
}
