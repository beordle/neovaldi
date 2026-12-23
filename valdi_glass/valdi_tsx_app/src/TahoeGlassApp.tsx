import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { AnimationCurve, PresetCurveAnimationOptions, SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ExhibitMemory } from './exhibits/Exhibit';
import { GalleryHeader, GalleryWallpaper } from './gallery/Chrome';
import { GalleryDock } from './gallery/Dock';
import { GalleryOverlays } from './gallery/Overlays';
import { ControlCenterTab } from './pages/ControlCenterTab';
import { ControlsTab } from './pages/ControlsTab';
import { DesktopGallery } from './pages/DesktopGallery';
import { InteractiveTab } from './pages/InteractiveTab';
import { ListTab } from './pages/ListTab';
import { ModalsTab } from './pages/ModalsTab';
import { GlassTheme, makeGlassTheme } from 'glass_kit/src/GlassTheme';
import { DEFAULT_THEME_RECIPE, generateGlassThemeSeed } from 'glass_kit/src/GlassThemeGenerator';
import { CUSTOM_THEME_INDEX, GALLERY_THEMES } from './theme/themes';
import {
  LayoutInsets,
  OverlayId,
  TahoeGlassController,
  TahoeGlassState,
  ThemeTokens,
  computeLayoutInsets,
  computeThemeTokens,
} from './theme/tokens';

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

/** The spring an overlay arrives on if it is not `GlassMotion.open`. */
const OVERLAY_ARRIVAL: Partial<Record<OverlayId, SpringAnimationOptions>> = {
  sheet: GlassMotion.settle,
  menu: GlassMotion.select,
};

/** How long the undo toast stays before it dismisses itself. */
const UNDO_TOAST_DURATION_MS = 4000;

/** The theme a state shows: the generated one in the custom slot, otherwise the catalog's. */
function themeOf(themeIndex: number, customTheme: GlassTheme | undefined): GlassTheme {
  if (themeIndex === CUSTOM_THEME_INDEX && customTheme !== undefined) {
    return customTheme;
  }
  return (GALLERY_THEMES[themeIndex] ?? GALLERY_THEMES[0]).theme;
}

/** A theme change is a change of ambience, not a control's motion: a plain ease, no spring. */
const THEME_TRANSITION: PresetCurveAnimationOptions = { duration: 0.35, curve: AnimationCurve.EaseInOut };

/**
 * The gallery root. It owns the theme, the active tab, which overlay is presented and the undo toast;
 * each exhibit owns its own state, so a drag re-renders that exhibit alone.
 *
 * @Component
 * @ExportModel
 */
export class TahoeGlassApp
  extends StatefulComponent<TahoeGlassViewModel, TahoeGlassState, TahoeGlassContext>
  implements TahoeGlassController
{
  state: TahoeGlassState = {
    themeIndex: 0,
    toggleOn: true,
    refraction: 0.72,
    glassMaterial: 0,
    activeTab: 0,
    tabMinimized: false,
    searchExpanded: false,
    listBenchMode: true,
    bannerOpen: false,
    undoToastOpen: false,
    undoToastMsg: '',
    actionToast: '点击或拖拽体验 iOS 26 原生控件',
    pickerIdx: 2,
    stepperVal: 7,
    colorIdx: 0,
    selectedDay: 22,
    menuChoice: '空间音频',
    badgeCount: 3,
    opticsResetCount: 0,
  };

  private readonly exhibitMemory = new ExhibitMemory();
  private readonly glassThemeStore = new GlassThemeStore(GALLERY_THEMES[0].theme);
  private undoToastTimer?: number;
  private undoAction?: () => void;
  // The token objects handed to exhibits and overlays. Each is replaced only when a value in it
  // changes, so a component whose other inputs are unchanged is not rendered again.
  private themeTokens?: ThemeTokens;
  private layoutInsets?: LayoutInsets;

  animateSpring = (partial: Partial<TahoeGlassState>, motion: SpringAnimationOptions = GlassMotion.settle): void => {
    this.animate(motion, () => {
      this.setState(partial);
    });
  };

  // --- Theme and global optics ---
  private showTheme(themeIndex: number, customTheme = this.state.customTheme): void {
    if (themeIndex === CUSTOM_THEME_INDEX && customTheme === undefined) {
      // The custom slot was picked before the lab made anything: start it with a theme of its own.
      customTheme = makeGlassTheme(
        generateGlassThemeSeed({ ...DEFAULT_THEME_RECIPE, seed: Math.floor(Math.random() * 100000) }),
      );
    }
    this.animate(THEME_TRANSITION, () => {
      this.setState({ themeIndex, customTheme });
      this.glassThemeStore.set(themeOf(themeIndex, customTheme));
    });
  }

  onSelectTheme = (index: number): void => {
    this.showTheme(index);
  };

  onApplyCustomTheme = (theme: GlassTheme): void => {
    this.showTheme(CUSTOM_THEME_INDEX, theme);
  };

  onChangeSwitch = (value: boolean): void => {
    this.setState({ toggleOn: value });
  };

  onRefractionChange = (value: number): void => {
    this.setState({ refraction: value });
  };

  onResetOptics = (): void => {
    this.animateSpring({
      presentedOverlay: undefined,
      stepperVal: 7,
      glassMaterial: 0,
      opticsResetCount: this.state.opticsResetCount + 1,
    }, GlassMotion.dismiss);
  };

  // --- Values an exhibit shares with an overlay or the dock ---
  onPickerChange = (index: number): void => {
    this.setState({ pickerIdx: index });
  };

  onStepperChange = (value: number): void => {
    this.setState({ stepperVal: value });
  };

  onSelectColor = (index: number): void => {
    this.setState({ colorIdx: index });
  };

  showActionToast = (message: string): void => {
    this.setState({ actionToast: message });
  };

  // --- Undo toast ---
  showUndoToast = (message: string, undo?: () => void): void => {
    this.undoAction = undo;
    this.animateSpring({ undoToastOpen: true, undoToastMsg: message }, GlassMotion.open);
    clearTimeout(this.undoToastTimer);
    this.undoToastTimer = setTimeout(() => {
      this.animateSpring({ undoToastOpen: false }, GlassMotion.dismiss);
    }, UNDO_TOAST_DURATION_MS);
  };

  onUndo = (): void => {
    clearTimeout(this.undoToastTimer);
    this.animateSpring({ undoToastOpen: false }, GlassMotion.dismiss);
    this.undoAction?.();
    this.undoAction = undefined;
  };

  // --- Overlays (one presented at a time; the banner beside it) ---
  present = (overlay: OverlayId, motion?: SpringAnimationOptions): void => {
    this.animateSpring({ presentedOverlay: overlay }, motion ?? OVERLAY_ARRIVAL[overlay] ?? GlassMotion.open);
  };

  toggle = (overlay: OverlayId, motion?: SpringAnimationOptions): void => {
    if (this.state.presentedOverlay === overlay) {
      this.dismiss(motion ?? OVERLAY_ARRIVAL[overlay] ?? GlassMotion.open);
    } else {
      this.present(overlay, motion);
    }
  };

  dismiss = (motion: SpringAnimationOptions = GlassMotion.dismiss): void => {
    this.animateSpring({ presentedOverlay: undefined }, motion);
  };

  showBanner = (): void => {
    this.animateSpring({ presentedOverlay: undefined, bannerOpen: true }, GlassMotion.open);
  };

  onToggleBanner = (): void => {
    this.animateSpring({ bannerOpen: !this.state.bannerOpen });
  };

  // --- Navigation and dock (the controls animate the change themselves) ---
  /** The presented overlay, unless it is the popover menu, which does not outlive the page it was opened over. */
  private presentedWithoutMenu(): OverlayId | undefined {
    const { presentedOverlay } = this.state;
    return presentedOverlay === 'menu' ? undefined : presentedOverlay;
  }

  onSelectTab = (index: number): void => {
    this.setState({ activeTab: index, presentedOverlay: this.presentedWithoutMenu() });
  };

  onExpandTabBar = (): void => {
    this.setState({ tabMinimized: false });
  };

  onToggleDockMinimized = (): void => {
    this.animateSpring({ tabMinimized: !this.state.tabMinimized, searchExpanded: false }, GlassMotion.dismiss);
  };

  onOpenSearch = (): void => {
    this.animateSpring({ searchExpanded: true, presentedOverlay: this.presentedWithoutMenu() }, GlassMotion.open);
  };

  onSelectListMode = (index: number): void => {
    this.setState({ listBenchMode: index === 1 });
  };

  onCreate(): void {
    console.log('[TahoeGlassApp.tsx] Single-Ownership Valdi TSX Component mounted!');
  }

  onDestroy(): void {
    clearTimeout(this.undoToastTimer);
  }

  private currentThemeTokens(): ThemeTokens {
    const s = this.state;
    const next = computeThemeTokens(themeOf(s.themeIndex, s.customTheme), s.toggleOn, s.refraction, s.glassMaterial);
    const last = this.themeTokens;
    if (
      !last ||
      last.theme !== next.theme ||
      last.blurOn !== next.blurOn ||
      last.liveRefract !== next.liveRefract ||
      last.activeMaterial !== next.activeMaterial ||
      last.cardBlur !== next.cardBlur
    ) {
      this.themeTokens = next;
      return next;
    }
    return last;
  }

  private currentLayoutInsets(): LayoutInsets {
    const next = computeLayoutInsets(this.viewModel?.safeAreaTop, this.viewModel?.safeAreaBottom);
    const last = this.layoutInsets;
    if (
      !last ||
      last.contentTop !== next.contentTop ||
      last.bannerTop !== next.bannerTop ||
      last.dockBottom !== next.dockBottom ||
      last.bottomInset !== next.bottomInset
    ) {
      this.layoutInsets = next;
      return next;
    }
    return last;
  }

  onRender(): void {
    const t = this.currentThemeTokens();
    // Every kit control below takes its theme from this store.
    <GlassThemeProvider value={this.glassThemeStore}>
      {this.viewModel?.compact ? this.renderCompact(t) : this.renderDesktop(t)}
    </GlassThemeProvider>;
  }

  private renderDesktop(t: ThemeTokens): void {
    const s = this.state;
    <DesktopGallery
      t={t}
      title={this.viewModel?.title ?? 'Real TSX -> Official Valdi -> Metal'}
      themeIndex={s.themeIndex}
      onSelectTheme={this.onSelectTheme}
    />;
  }

  private renderCompact(t: ThemeTokens): void {
    const s = this.state;
    const insets = this.currentLayoutInsets();
    const memory = this.exhibitMemory;
    <view width="100%" height="100%" flexDirection="column" padding={16} paddingTop={insets.contentTop}>
      {/* Background layer: the wallpaper */}
      <GalleryWallpaper colors={t.theme.wallpaper} />

      {/* Content layer: the header and the active page */}
      <OpticalView
        compositorLayer="content"
        width="100%"
        flexDirection="column"
      >
        <GalleryHeader
          primaryText={t.primaryText}
          subText={t.subText}
          blurOn={s.toggleOn}
          themeIndex={s.themeIndex}
          onChangeBlur={this.onChangeSwitch}
          onSelectTheme={this.onSelectTheme}
        />
        {s.activeTab === 0 ? (
          <ControlCenterTab
            app={this}
            t={t}
            memory={memory}
            customThemeApplied={s.themeIndex === CUSTOM_THEME_INDEX}
            refraction={s.refraction}
          />
        ) : undefined}
        {s.activeTab === 1 ? (
          <ControlsTab
            app={this}
            t={t}
            memory={memory}
            actionToast={s.actionToast}
            tabMinimized={s.tabMinimized}
            menuOpen={s.presentedOverlay === 'menu'}
          />
        ) : undefined}
        {s.activeTab === 2 ? (
          <ModalsTab
            app={this}
            t={t}
            memory={memory}
            opticsResetCount={s.opticsResetCount}
            stepperVal={s.stepperVal}
            pickerIdx={s.pickerIdx}
            bannerOpen={s.bannerOpen}
          />
        ) : undefined}
        {s.activeTab === 3 ? (
          <ListTab
            app={this}
            t={t}
            memory={memory}
            listBenchMode={s.listBenchMode}
            colorIdx={s.colorIdx}
            selectedDay={s.selectedDay}
            menuChoice={s.menuChoice}
            badgeCount={s.badgeCount}
          />
        ) : undefined}
        {s.activeTab === 4 ? <InteractiveTab app={this} t={t} memory={memory} /> : undefined}
      </OpticalView>

      {/* Overlay layer: the dock, then the sheets, menus, banner and toast */}
      <GalleryDock
        app={this}
        t={t}
        bottom={insets.dockBottom}
        activeTab={s.activeTab}
        tabMinimized={s.tabMinimized}
        searchExpanded={s.searchExpanded}
        badged={s.badgeCount > 0}
      />
      <GalleryOverlays
        app={this}
        t={t}
        insets={insets}
        presented={s.presentedOverlay}
        bannerOpen={s.bannerOpen}
        undoToastOpen={s.undoToastOpen}
        undoToastMsg={s.undoToastMsg}
        glassMaterial={s.glassMaterial}
        pickerIdx={s.pickerIdx}
        stepperVal={s.stepperVal}
        selectedDay={s.selectedDay}
        colorIdx={s.colorIdx}
        menuChoice={s.menuChoice}
        badgeCount={s.badgeCount}
      />
    </view>;
  }
}
