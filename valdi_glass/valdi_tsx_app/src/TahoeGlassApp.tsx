import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassKeyboardProvider, GlassKeyboardStore } from 'glass_kit/src/GlassKeyboard';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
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
import { DEFAULT_THEME_RECIPE, GlassThemeRecipe, generateGlassThemeSeed } from 'glass_kit/src/GlassThemeGenerator';
import { CUSTOM_THEME_INDEX, GALLERY_THEMES, newThemeSeed } from './theme/themes';
import {
  DEFAULT_BLUR_ON,
  DEFAULT_REFRACTION,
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
  /** How much of the bottom the on-screen keyboard covers, in points. */
  keyboardInset?: number;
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
    customRecipe: { ...DEFAULT_THEME_RECIPE, seed: newThemeSeed() },
    toggleOn: DEFAULT_BLUR_ON,
    refraction: DEFAULT_REFRACTION,
    glassMaterial: 0,
    activeTab: 0,
    tabMinimized: false,
    searchExpanded: false,
    listBenchMode: true,
    bannerOpen: false,
    undoToastOpen: false,
    undoToastMsg: '',
    undoToastCanUndo: false,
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
  private readonly keyboardStore = new GlassKeyboardStore();
  private rootHeight = 0;

  private onRootLayout = (frame: ElementFrame): void => {
    this.rootHeight = frame.height;
    this.syncKeyboard();
  };

  /** Tells the controls where the keyboard's top edge is, so the field being edited clears it. */
  private syncKeyboard(): void {
    const inset = this.viewModel?.keyboardInset ?? 0;
    const top = inset > 0 && this.rootHeight > 0 ? this.rootHeight - inset : undefined;
    this.animate(GlassMotion.settle, () => this.keyboardStore.set(top));
  }

  onViewModelUpdate(previous?: TahoeGlassViewModel): void {
    if (previous?.keyboardInset !== this.viewModel?.keyboardInset) {
      this.syncKeyboard();
    }
  }
  private undoToastTimer?: number;
  private undoAction?: () => void;
  // The token objects handed to exhibits and overlays. Each is replaced only when a value in it
  // changes, so a component whose other inputs are unchanged is not rendered again.
  private themeTokens?: ThemeTokens;
  private layoutInsets?: LayoutInsets;
  // The theme the custom recipe generates, kept until the recipe is replaced.
  private customTheme?: { recipe: GlassThemeRecipe; theme: GlassTheme };

  animateSpring = (partial: Partial<TahoeGlassState>, motion: SpringAnimationOptions = GlassMotion.settle): void => {
    this.animate(motion, () => {
      this.setState(partial);
    });
  };

  // --- Theme and global optics ---
  /** The theme a selection shows: the one `customRecipe` generates in the custom slot, otherwise the catalog's. */
  private themeOf(themeIndex: number, customRecipe: GlassThemeRecipe): GlassTheme {
    if (themeIndex !== CUSTOM_THEME_INDEX) {
      return (GALLERY_THEMES[themeIndex] ?? GALLERY_THEMES[0]).theme;
    }
    if (this.customTheme?.recipe !== customRecipe) {
      this.customTheme = { recipe: customRecipe, theme: makeGlassTheme(generateGlassThemeSeed(customRecipe)) };
    }
    return this.customTheme.theme;
  }

  private showTheme(themeIndex: number, customRecipe = this.state.customRecipe): void {
    this.animate(THEME_TRANSITION, () => {
      this.setState({ themeIndex, customRecipe });
      this.glassThemeStore.set(this.themeOf(themeIndex, customRecipe));
    });
  }

  onSelectTheme = (index: number): void => {
    this.showTheme(index);
  };

  onChangeCustomRecipe = (recipe: GlassThemeRecipe): void => {
    this.showTheme(CUSTOM_THEME_INDEX, recipe);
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
      toggleOn: DEFAULT_BLUR_ON,
      refraction: DEFAULT_REFRACTION,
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
    this.animateSpring({ undoToastOpen: true, undoToastMsg: message, undoToastCanUndo: undo !== undefined }, GlassMotion.open);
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
    const next = computeThemeTokens(this.themeOf(s.themeIndex, s.customRecipe), s.toggleOn, s.refraction, s.glassMaterial);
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
      <GlassKeyboardProvider value={this.keyboardStore}>
        {this.viewModel?.compact ? this.renderCompact(t) : this.renderDesktop(t)}
      </GlassKeyboardProvider>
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
    <view
      width="100%"
      height="100%"
      flexDirection="column"
      padding={16}
      paddingTop={insets.contentTop}
      onLayout={this.onRootLayout}
    >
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
            customRecipe={s.customRecipe}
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
        undoToastCanUndo={s.undoToastCanUndo}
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
