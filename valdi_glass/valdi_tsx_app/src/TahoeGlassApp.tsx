import { StatefulComponent } from 'valdi_core/src/Component';
import { setTimeoutUninterruptible } from 'valdi_core/src/SetTimeout';
import {
  CAROUSEL_SLIDES,
  NAV_ITEMS,
  PICKER_MODES,
  REACTION_EMOJIS,
  SpringChannel,
  TahoeGlassController,
  TahoeGlassState,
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
    outlineOpenMask: 3, // QuartzCore & SwiftUI expanded by default
    sidebarCat: 0,
    scrollImpulseVal: 0,
  };

  private segSpring: SpringChannel = { value: 0, target: 0, vel: 0 };
  private segLiftSpring: SpringChannel = { value: 0, target: 0, vel: 0 };
  private switchSpring: SpringChannel = { value: 1, target: 1, vel: 0 };
  private sliderSpring: SpringChannel = { value: 0.72, target: 0.72, vel: 0 };
  private mergeSpring: SpringChannel = { value: 0, target: 0, vel: 0 }; // normalized 0..1 (6pt..44pt)
  private mergeBloomSpring: SpringChannel = { value: 0, target: 0, vel: 0 };
  private starSpring: SpringChannel = { value: 0, target: 0, vel: 0 };
  private wifiBloomSpring: SpringChannel = { value: 0, target: 0, vel: 0 };
  private airdropBloomSpring: SpringChannel = { value: 0, target: 0, vel: 0 };
  segDragging = false;
  sliderDragging = false;
  private mergeDragStartX = 0;
  private mergeDragBaseGap = 6;
  private sheetDragStartY = 0;
  private pickerDragStartY = 0;
  private pickerDragBaseIdx = 2;
  private swipeDragStartX = 0;
  private swipeDragBaseX = 0;
  private ptrDragStartY = 0;
  private carouselDragStartX = 0;
  private lastTickMs = 0;
  private animTimer: number | undefined;

  onPickerTouchStart = (e: any) => {
    this.pickerDragStartY = e?.y ?? 0;
    this.pickerDragBaseIdx = this.state.pickerIdx;
  };

  onPickerTouchMove = (e: any) => {
    const dy = (e?.y ?? this.pickerDragStartY) - this.pickerDragStartY;
    const step = Math.round(-dy / 26);
    const nextIdx = Math.max(0, Math.min(PICKER_MODES.length - 1, this.pickerDragBaseIdx + step));
    if (nextIdx !== this.state.pickerIdx) {
      this.setState({ pickerIdx: nextIdx });
    }
  };

  onPickerTouchEnd = () => {};

  onSwipeTouchStart = (e: any) => {
    this.swipeDragStartX = e?.x ?? 0;
    this.swipeDragBaseX = this.state.swipeOffset;
    this.setState({ swipeDragging: true });
  };

  onSwipeTouchMove = (e: any) => {
    const dx = (e?.x ?? this.swipeDragStartX) - this.swipeDragStartX;
    let next = this.swipeDragBaseX + dx;
    if (next > 0) next = next * 0.28; // rubber-band right
    if (next < -136) next = -136 + (next + 136) * 0.28; // rubber-band left
    this.setState({ swipeOffset: next });
  };

  onSwipeTouchEnd = () => {
    const snap = this.state.swipeOffset < -52 ? -128 : 0;
    this.setState({ swipeOffset: snap, swipeDragging: false });
  };

  private updateVertSlider = (which: 'bright' | 'vol', e: any) => {
    const y = e?.y ?? 84;
    const raw = 1.0 - (y / 164.0);
    const clamped = Math.max(0.0, Math.min(1.0, raw));
    let over = 0;
    if (raw > 1.0) over = Math.min(1.0, (raw - 1.0) * 1.4);
    else if (raw < 0.0) over = Math.max(-1.0, raw * 1.4);
    if (which === 'bright') this.setState({ brightVal: clamped, brightOver: over });
    else this.setState({ volVal: clamped, volOver: over });
  };

  onBrightTouchStart = (e: any) => this.updateVertSlider('bright', e);
  onBrightTouchMove = (e: any) => this.updateVertSlider('bright', e);
  onBrightTouchEnd = () => this.setState({ brightOver: 0 });

  onVolTouchStart = (e: any) => this.updateVertSlider('vol', e);
  onVolTouchMove = (e: any) => this.updateVertSlider('vol', e);
  onVolTouchEnd = () => this.setState({ volOver: 0 });

  triggerRefreshDemo = () => {
    if (this.state.ptrRefreshing) return;
    this.setState({ ptrPullY: 54, ptrRefreshing: true });
    setTimeoutUninterruptible(() => {
      this.setState({ ptrPullY: 0, ptrRefreshing: false, ptrCount: this.state.ptrCount + 1 });
    }, 950);
  };

  onPtrTouchStart = (e: any) => {
    this.ptrDragStartY = e?.y ?? 0;
  };

  onPtrTouchMove = (e: any) => {
    const dy = Math.max(0, (e?.y ?? this.ptrDragStartY) - this.ptrDragStartY);
    const damped = Math.min(62, dy * 0.65);
    this.setState({ ptrPullY: damped });
  };

  onPtrTouchEnd = () => {
    if (this.state.ptrPullY >= 38) {
      this.triggerRefreshDemo();
    } else {
      this.setState({ ptrPullY: 0 });
    }
  };

  onReactionTouch = (e: any) => {
    const x = e?.x ?? 160;
    const idx = Math.max(0, Math.min(REACTION_EMOJIS.length - 1, Math.floor(x / 52)));
    this.setState({ reactionIdx: idx, reactionHover: true });
  };

  onReactionTouchEnd = () => {
    this.setState({ reactionHover: false });
  };

  onCarouselTouchStart = (e: any) => {
    this.carouselDragStartX = e?.x ?? 0;
  };

  onCarouselTouchEnd = (e: any) => {
    const dx = (e?.x ?? this.carouselDragStartX) - this.carouselDragStartX;
    if (dx < -32 && this.state.carouselPage < CAROUSEL_SLIDES.length - 1) {
      this.setState({ carouselPage: this.state.carouselPage + 1 });
    } else if (dx > 32 && this.state.carouselPage > 0) {
      this.setState({ carouselPage: this.state.carouselPage - 1 });
    }
  };

  onRangeTouchStart = (e: any) => {
    const t = Math.max(0, Math.min(1, (e?.x ?? 148) / 296.0));
    const dMin = Math.abs(t - this.state.rangeMin);
    const dMax = Math.abs(t - this.state.rangeMax);
    const which = dMin <= dMax ? 1 : 2;
    if (which === 1) {
      this.setState({ rangeActiveThumb: 1, rangeMin: Math.min(this.state.rangeMax - 0.14, t) });
    } else {
      this.setState({ rangeActiveThumb: 2, rangeMax: Math.max(this.state.rangeMin + 0.14, t) });
    }
  };

  onRangeTouchMove = (e: any) => {
    const t = Math.max(0, Math.min(1, (e?.x ?? 148) / 296.0));
    if (this.state.rangeActiveThumb === 1) {
      this.setState({ rangeMin: Math.min(this.state.rangeMax - 0.14, t) });
    } else if (this.state.rangeActiveThumb === 2) {
      this.setState({ rangeMax: Math.max(this.state.rangeMin + 0.14, t) });
    }
  };

  onRangeTouchEnd = () => {
    this.setState({ rangeActiveThumb: 0 });
  };

  onCreate(): void {
    console.log('[TahoeGlassApp.tsx] Stateful TSX Component mounted inside Official Snapchat Valdi!');
  }

  onDestroy(): void {
    if (this.animTimer !== undefined) {
      clearTimeout(this.animTimer);
      this.animTimer = undefined;
    }
  }

  private stepSpring(ch: SpringChannel, stiffness: number, damping: number, dt: number): boolean {
    // 2-substep semi-implicit Euler for unconditionally crisp spring physics even on 30-60Hz jitter
    const sub = dt > 0.02 ? 2 : 1;
    const h = dt / sub;
    for (let i = 0; i < sub; i++) {
      const force = (ch.target - ch.value) * stiffness;
      const damp = -ch.vel * damping;
      ch.vel += (force + damp) * h;
      ch.value += ch.vel * h;
    }
    const settled = Math.abs(ch.target - ch.value) < 0.003 && Math.abs(ch.vel) < 0.008;
    if (settled) {
      ch.value = ch.target;
      ch.vel = 0;
    }
    return !settled;
  }

  private ensureSpringLoop(): void {
    if (this.animTimer !== undefined) return;
    this.lastTickMs = Date.now();
    const tick = () => {
      this.animTimer = undefined;
      const now = Date.now();
      const dt = Math.max(0.004, Math.min(0.04, (now - this.lastTickMs) / 1000));
      this.lastTickMs = now;

      const a1 = this.stepSpring(this.segSpring, this.segDragging ? 520 : 350, this.segDragging ? 34 : 20, dt);
      // Lift pill into a crisp magnifying water droplet whenever dragging OR sliding fast!
      const segSpeed = Math.abs(this.segSpring.vel);
      this.segLiftSpring.target = (this.segDragging || segSpeed > 0.35) ? 1.0 : 0.0;
      const a1b = this.stepSpring(this.segLiftSpring, 420, 26, dt);

      const a2 = this.stepSpring(this.switchSpring, 420, 21, dt);
      const a3 = this.stepSpring(this.sliderSpring, this.sliderDragging ? 580 : 300, this.sliderDragging ? 36 : 22, dt);
      // Underdamped elastic liquid-bridge snap-apart & recoil!
      const a4 = this.stepSpring(this.mergeSpring, 340, 15, dt);
      const a5 = this.stepSpring(this.mergeBloomSpring, 260, 22, dt);
      const a6 = this.stepSpring(this.starSpring, 380, 14, dt);
      const a7 = this.stepSpring(this.wifiBloomSpring, 260, 22, dt);
      const a8 = this.stepSpring(this.airdropBloomSpring, 260, 22, dt);

      // Map normalized spring velocities to real pt/s for shader Liquid Squish (valdi_glass.wgsl expects ~100..450 pt/s!)
      const segVelPts = Math.max(-450, Math.min(450, this.segSpring.vel * 116));
      const mergeVelPts = Math.max(-450, Math.min(450, this.mergeSpring.vel * 160));
      const switchStretch = Math.min(9.5, Math.abs(this.switchSpring.vel) * 2.4);
      const gap = 6 + this.mergeSpring.value * 38;
      const clampedSlider = Math.max(0.08, Math.min(1.0, this.sliderSpring.value));
      const sliderOver = this.sliderSpring.value > 1.0
        ? Math.min(10, (this.sliderSpring.value - 1.0) * 32)
        : (this.sliderSpring.value < 0.08 ? Math.max(-8, (this.sliderSpring.value - 0.08) * 28) : 0);

      this.setState({
        segPos: Math.max(-0.08, Math.min(2.08, this.segSpring.value)),
        segVel: segVelPts,
        segLift: Math.max(0, Math.min(1.15, this.segLiftSpring.value)),
        switchPos: Math.max(-0.06, Math.min(1.06, this.switchSpring.value)),
        switchStretch,
        sliderPos: clampedSlider,
        sliderOver,
        mergeGap: Math.max(2, gap),
        mergeVel: mergeVelPts,
        mergeBloom: Math.max(0, Math.min(1.2, this.mergeBloomSpring.value)),
        starPulse: Math.max(-0.2, Math.min(1.3, this.starSpring.value)),
        wifiBloom: Math.max(0, Math.min(1.0, this.wifiBloomSpring.value)),
        airdropBloom: Math.max(0, Math.min(1.0, this.airdropBloomSpring.value)),
      });

      if (a1 || a1b || a2 || a3 || a4 || a5 || a6 || a7 || a8 || this.segDragging || this.sliderDragging) {
        this.animTimer = setTimeoutUninterruptible(tick, 16);
      }
    };
    this.animTimer = setTimeoutUninterruptible(tick, 16);
  }

  onTapNav = (index: number): void => {
    const preset = NAV_ITEMS[index]?.preset ?? 'aurora';
    this.segSpring.target = index;
    this.setState({ activeNav: index, meshPreset: preset });
    this.ensureSpringLoop();
  };

  onSegTouchStart = (e: { x: number; y: number }): void => {
    this.segDragging = true;
    const pos = Math.max(0, Math.min(2, (e.x - 58) / 116));
    this.segSpring.target = pos;
    this.segLiftSpring.target = 1.0;
    this.ensureSpringLoop();
  };

  onSegTouchMove = (e: { x: number; y: number }): void => {
    if (!this.segDragging) return;
    const pos = Math.max(-0.08, Math.min(2.08, (e.x - 58) / 116));
    this.segSpring.target = pos;
    this.ensureSpringLoop();
  };

  onSegTouchEnd = (e: { x: number; y: number }): void => {
    this.segDragging = false;
    const rawIdx = Math.round((e.x - 58) / 116);
    const idx = Math.max(0, Math.min(2, rawIdx));
    const preset = NAV_ITEMS[idx]?.preset ?? 'aurora';
    this.segSpring.target = idx;
    this.segLiftSpring.target = 0.0;
    this.setState({ activeNav: idx, meshPreset: preset });
    this.ensureSpringLoop();
  };

  onSliderTouchStart = (e: { x: number; y: number }): void => {
    this.sliderDragging = true;
    this.sliderSpring.target = Math.max(0.06, Math.min(1.04, e.x / 224));
    this.ensureSpringLoop();
  };

  onSliderTouchMove = (e: { x: number; y: number }): void => {
    if (!this.sliderDragging) return;
    const raw = e.x / 224;
    // Apple rubber-band resistance past [0.08, 1.0]
    const target = raw > 1.0 ? 1.0 + (raw - 1.0) * 0.25 : (raw < 0.08 ? 0.08 + (raw - 0.08) * 0.25 : raw);
    this.sliderSpring.target = Math.max(-0.08, Math.min(1.18, target));
    this.ensureSpringLoop();
  };

  onSliderTouchEnd = (): void => {
    this.sliderDragging = false;
    const clamped = Math.max(0.08, Math.min(1.0, this.sliderSpring.target));
    this.sliderSpring.target = clamped;
    this.setState({ sliderLevel: Math.round(clamped * 4) });
    this.ensureSpringLoop();
  };

  onToggleWifi = (): void => {
    const next = !this.state.wifiOn;
    this.wifiBloomSpring.value = 1.0;
    this.wifiBloomSpring.target = 0.0;
    this.setState({ wifiOn: next });
    this.ensureSpringLoop();
  };

  onToggleAirdrop = (): void => {
    const next = !this.state.airdropOn;
    this.airdropBloomSpring.value = 1.0;
    this.airdropBloomSpring.target = 0.0;
    this.setState({ airdropOn: next });
    this.ensureSpringLoop();
  };

  onToggleSwitch = (): void => {
    // 100% C++ VSync-locked AppleSpring: single setState -> 0 JS timer ticks!
    this.setState({ toggleOn: !this.state.toggleOn });
  };

  onStepSlider = (delta: number): void => {
    const nextLevel = Math.max(0, Math.min(4, this.state.sliderLevel + delta));
    const ratios = [0.16, 0.36, 0.56, 0.78, 1.0];
    this.sliderSpring.value = ratios[nextLevel];
    this.sliderSpring.target = ratios[nextLevel];
    this.setState({ sliderLevel: nextLevel, sliderPos: ratios[nextLevel], sliderOver: 0 });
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

  onMergeTouchStart = (e: { x: number; y: number }): void => {
    this.mergeDragStartX = e.x;
    this.mergeDragBaseGap = this.state.merged ? 6 : 44;
    this.setState({ mergeDragging: true, mergeBloom: 1.0, mergeDragGap: this.mergeDragBaseGap });
  };

  onMergeTouchMove = (e: { x: number; y: number }): void => {
    if (!this.state.mergeDragging) return;
    const dx = e.x - this.mergeDragStartX;
    let raw = this.mergeDragBaseGap + dx;
    // Apple 0.55 rubber-band resistance beyond [4, 52]
    if (raw > 52) {
      const over = raw - 52;
      raw = 52 + (1 - 1 / ((over * 0.55) / 40 + 1)) * 40;
    } else if (raw < 4) {
      const over = 4 - raw;
      raw = 4 - (1 - 1 / ((over * 0.55) / 12 + 1)) * 12;
    }
    this.setState({ mergeDragGap: Math.max(1, raw) });
  };

  onMergeTouchEnd = (): void => {
    const gap = this.state.mergeDragGap;
    const nextMerged = gap >= 0 ? gap < 24 : this.state.merged;
    this.setState({
      mergeDragging: false,
      mergeDragGap: -1,
      mergeBloom: 0,
      merged: nextMerged,
    });
  };

  onToggleMerge = (): void => {
    // 100% C++ VSync-locked AppleSpring (0.44s, bounce=0.30) + auto vel_x Liquid Squish -> 0 JS ticks!
    const nextMerged = !this.state.merged;
    const nextClicks = this.state.mergeClicks + 1;
    this.setState({ merged: nextMerged, mergeClicks: nextClicks, mergeBloom: 0, mergeDragging: false, mergeDragGap: -1 });
  };

  onSheetTouchStart = (e: { x: number; y: number }): void => {
    this.sheetDragStartY = e.y;
    this.setState({ sheetDragging: true, sheetDragY: 0 });
  };

  onSheetTouchMove = (e: { x: number; y: number }): void => {
    if (!this.state.sheetDragging) return;
    const dy = e.y - this.sheetDragStartY;
    // Apple 0.55 rubber-band when pulling upward past detent (dy < 0)
    const offset = dy < 0 ? -(1 - 1 / (((-dy) * 0.55) / 60 + 1)) * 60 : Math.min(280, dy);
    this.setState({ sheetDragY: offset });
  };

  onSheetTouchEnd = (): void => {
    const dismiss = this.state.sheetDragY > 75;
    this.setState({
      sheetDragging: false,
      sheetDragY: 0,
      sheetOpen: dismiss ? false : this.state.sheetOpen,
    });
  };

  onToggleSheet = (): void => {
    this.setState({ sheetOpen: !this.state.sheetOpen, sheetDragY: 0, sheetDragging: false });
  };

  onLoupeTouchStart = (e: { x: number; y: number }): void => {
    const pos = Math.max(0.0, Math.min(1.0, e.x / 296));
    this.setState({ loupeDragging: true, loupePos: pos });
  };

  onLoupeTouchMove = (e: { x: number; y: number }): void => {
    if (!this.state.loupeDragging) return;
    const pos = Math.max(0.0, Math.min(1.0, e.x / 296));
    this.setState({ loupePos: pos });
  };

  onLoupeTouchEnd = (): void => {
    // Gentle magnetic snap to nearest 0.25 tick if within 0.04
    const p = this.state.loupePos;
    const nearest = Math.round(p * 4) / 4;
    const snapped = Math.abs(p - nearest) < 0.04 ? nearest : p;
    this.setState({ loupeDragging: false, loupePos: snapped });
  };

  onTapStar = (): void => {
    // Elastic jelly bounce impulse on JFA 4-point star + toggle Glass Material Sheet!
    this.starSpring.vel = 9.5;
    this.starSpring.target = 0.0;
    this.setState({ sheetOpen: !this.state.sheetOpen, sheetDragY: 0 });
    this.ensureSpringLoop();
  };

  onRender(): void {
    const title = this.viewModel?.title ?? 'Real TSX -> Official Valdi -> Metal';
    const compact = Boolean(this.viewModel?.compact);
    const s = this.state;
    const t = computeThemeTokens(s);
    const ctrl: TahoeGlassController = this;

    if (compact) {
      <view width="100%" height="100%" flexDirection="column" padding={16} paddingTop={42}>
        {/* Layer 0 (Background): Immutable 4-Mip Wallpaper & Refraction Ribbon */}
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
