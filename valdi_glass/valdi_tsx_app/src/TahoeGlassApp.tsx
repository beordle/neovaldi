import { GlassAnchor, GlassAnchors, anchorsPresenting } from 'glass_kit/src/GlassAnchor';
import { GlassAppearance, GlassThemeController } from 'glass_kit/src/GlassAppearance';
import { GlassFocusRing } from 'glass_kit/src/GlassFocusRing';
import { GlassKeyboardProvider, GlassKeyboardStore } from 'glass_kit/src/GlassKeyboard';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassPager } from 'glass_kit/src/GlassPager';
import { GlassSelectHost } from 'glass_kit/src/GlassSelectHost';
import { GlassSelectProvider, GlassSelectStore } from 'glass_kit/src/GlassSelectStore';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { DEFAULT_THEME_RECIPE, GlassThemeRecipe } from 'glass_kit/src/GlassThemeGenerator';
import { GlassThemeProvider } from 'glass_kit/src/GlassThemeProvider';
import { AnimationCurve, PresetCurveAnimationOptions, SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { CatalogueActions } from './catalogue/CatalogueActions';
import { CataloguePage } from './catalogue/CataloguePage';
import { CATALOGUE_SWITCH_HEIGHT, CatalogueSwitch } from './catalogue/CatalogueSwitch';
import { ExhibitMemory } from './exhibits/Exhibit';
import { GALLERY_HEADER_HEIGHT, GalleryHeader, GalleryWallpaper } from './gallery/Chrome';
import { GalleryDock } from './gallery/Dock';
import { DOCK_HEIGHT, LayoutInsets, PAGE_MARGIN, anchoredMenuBounds, computeLayoutInsets } from './gallery/LayoutInsets';
import { GalleryOverlays } from './gallery/Overlays';
import { CommandPaletteOverlay } from './overlays/CommandPaletteOverlay';
import { OverlayId } from './overlays/OverlayId';
import { ControlCenterTab } from './pages/ControlCenterTab';
import { ControlsTab } from './pages/ControlsTab';
import { DesktopGallery } from './pages/DesktopGallery';
import { InteractiveTab } from './pages/InteractiveTab';
import { ListTab } from './pages/ListTab';
import { ModalsTab } from './pages/ModalsTab';
import { DateSelectionProvider, DateSelectionStore } from './stores/DateSelectionStore';
import { DisplaySettingsProvider, DisplaySettingsStore } from './stores/DisplaySettingsStore';
import { LoupeProvider, LoupeStore } from './stores/LoupeStore';
import { PullMenuProvider, PullMenuStore } from './stores/PullMenuStore';
import { SWATCH_COLORS, SwatchProvider, SwatchStore } from './stores/SwatchStore';
import { ThemeSelectionProvider, ThemeSelectionStore } from './stores/ThemeSelectionStore';
import { GalleryOpticsProvider, GalleryOpticsStore } from './theme/GalleryOptics';
import { GalleryThemeResolver } from './theme/GalleryThemeResolver';
import { CUSTOM_THEME_INDEX, GALLERY_THEMES, newThemeSeed } from './theme/themes';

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
  /**
   * The bottom edge of the field being edited, where it is laid out, measured down from the top of
   * the surface; of a field too tall to show above the keyboard, the bottom of the caret's line.
   * Only meaningful while the keyboard is up.
   */
  editingFieldBottom?: number;
}

/**
 * @Context
 * @ExportModel
 */
export interface TahoeGlassContext {}

/**
 * What the gallery root owns: which theme is selected and in which appearance, where the visitor is, which overlay is
 * presented, the banner and the undo toast, and the status line. The theme itself, the accent
 * the visitor picked in place of the theme's own, the optics and every value an exhibit shares
 * with an overlay live in the stores the root provides.
 */
interface TahoeGlassState {
  // Theme selection
  themeIndex: number; // into GALLERY_THEMES; CUSTOM_THEME_INDEX shows the theme customRecipe generates
  /** Whether the theme shows light, dark, or as the system is set. */
  appearance: GlassAppearance;
  /** The recipe of the custom theme. The theme lab shows and edits it. */
  customRecipe: GlassThemeRecipe;
  // Navigation and dock
  activeTab: number; // into PAGES
  /** Whether the controls tab shows the catalogue of the kit in place of its exhibits. */
  catalogueOpen: boolean;
  tabMinimized: boolean;
  searchExpanded: boolean;
  // Overlays
  /** The overlay taking the screen, if any. Presenting another replaces it. */
  presentedOverlay?: OverlayId;
  /** Where the element each overlay hangs from was when the overlay was last presented; none for one presented without. */
  overlayAnchors: GlassAnchors<OverlayId>;
  /** Size of the root, which anchored overlays stay inside and the list page fills. Zero until it is laid out. */
  rootWidth: number;
  rootHeight: number;
  // The banner and the undo toast float beside whatever is presented, so each has its own flag.
  bannerOpen: boolean;
  bannerTitle: string;
  undoToastOpen: boolean;
  /** The command palette, which comes over whatever is presented. */
  paletteOpen: boolean;
  undoToastMsg: string;
  undoToastCanUndo: boolean; // false when the toast only reports something
}

/** The spring an overlay arrives on if it is not `GlassMotion.open`. */
const OVERLAY_ARRIVAL: Partial<Record<OverlayId, SpringAnimationOptions>> = {
  sheet: GlassMotion.settle,
  menu: GlassMotion.select,
};

/**
 * The pages, one per dock tab and in the dock's order. They stay alive side by side: a page
 * keeps its exhibits and its scroll while another shows.
 */
const PAGES: readonly string[] = ['controlCenter', 'controls', 'modals', 'list', 'interactive'];
/** The tab that has a second page. */
const CONTROLS_TAB = PAGES.indexOf('controls');
/**
 * The catalogue of the kit: the second page of the controls tab, which the switch under that
 * tab's header shows in place of the exhibits. The dock has no tab for it: a sixth would leave
 * each tab 30 points wide on a 320 point screen.
 */
const CATALOGUE_PAGE = 'catalogue';
/** The pages the pager keeps alive, in the order it builds them ahead: the catalogue, the heaviest, last. */
const PAGER_PAGES: readonly string[] = [...PAGES, CATALOGUE_PAGE];

/** Space kept between the end of a page and the top of the dock when the page is scrolled to its end. */
const DOCK_CLEARANCE_GAP = 12;

/** How long the undo toast stays before it dismisses itself. */
const UNDO_TOAST_DURATION_MS = 4000;
/** How long the banner stays: it has more to read. */
const BANNER_DURATION_MS = 6000;
/** What the banner says when it is asked for by itself. */
const BANNER_TITLE = 'AirDrop · Liquid Glass 已就绪';

/** A theme change is a change of ambience, not a control's motion: a plain ease, no spring. */
const THEME_TRANSITION: PresetCurveAnimationOptions = { duration: 0.35, curve: AnimationCurve.EaseInOut };

/**
 * The gallery root. It owns the theme selection, the active tab, which overlay is presented, the
 * banner and the undo toast, and creates the stores it provides to everything below. Each exhibit
 * owns its own state, so a drag re-renders that exhibit alone.
 *
 * @Component
 * @ExportModel
 */
export class TahoeGlassApp extends StatefulComponent<TahoeGlassViewModel, TahoeGlassState, TahoeGlassContext> {
  state: TahoeGlassState = {
    themeIndex: 0,
    appearance: 'system',
    overlayAnchors: {},
    customRecipe: { ...DEFAULT_THEME_RECIPE, seed: newThemeSeed() },
    rootWidth: 0,
    rootHeight: 0,
    activeTab: 0,
    catalogueOpen: false,
    tabMinimized: false,
    searchExpanded: false,
    bannerOpen: false,
    bannerTitle: BANNER_TITLE,
    undoToastOpen: false,
    paletteOpen: false,
    undoToastMsg: '',
    undoToastCanUndo: false,
  };

  private readonly exhibitMemory = new ExhibitMemory();
  // The stores, each created once: a provider re-creates everything inside it when its value changes.
  private readonly themes = new GlassThemeController(GALLERY_THEMES[0].pair);
  private readonly themeResolver = new GalleryThemeResolver();
  private readonly themeSelectionStore = new ThemeSelectionStore();
  private readonly keyboardStore = new GlassKeyboardStore();
  private readonly opticsStore = new GalleryOpticsStore();
  private readonly swatchStore = new SwatchStore(GALLERY_THEMES[0].pair);
  private readonly dateSelectionStore = new DateSelectionStore();
  private readonly pullMenuStore = new PullMenuStore();
  private readonly displaySettingsStore = new DisplaySettingsStore();
  private readonly loupeStore = new LoupeStore();
  private readonly selectStore = new GlassSelectStore();
  private rootHeight = 0;
  /** How far each page is scrolled. Kept out of the state: only the popover menu's anchor follows it, when the menu is presented. */
  private readonly pageScrollY: { [page: string]: number | undefined } = {};

  /** The page showing: the active tab's, or the catalogue while the controls tab shows it. */
  private activePage(): string {
    const { activeTab, catalogueOpen } = this.state;
    return activeTab === CONTROLS_TAB && catalogueOpen ? CATALOGUE_PAGE : PAGES[activeTab];
  }

  private onPageScroll = (page: string, y: number): void => {
    this.pageScrollY[page] = y;
  };

  private onRootLayout = (frame: ElementFrame): void => {
    this.rootHeight = frame.height;
    if (frame.width !== this.state.rootWidth || frame.height !== this.state.rootHeight) {
      this.setState({ rootWidth: frame.width, rootHeight: frame.height });
    }
    this.syncKeyboard();
  };

  /** Passes on what the host reports about the keyboard, so the field being edited clears it. */
  private syncKeyboard(): void {
    const inset = this.viewModel?.keyboardInset ?? 0;
    const keyboard =
      inset > 0 && this.rootHeight > 0
        ? { top: this.rootHeight - inset, fieldBottom: this.viewModel?.editingFieldBottom ?? 0, cover: inset }
        : undefined;
    this.keyboardStore.report(keyboard);
  }

  onViewModelUpdate(previous?: TahoeGlassViewModel): void {
    if (
      previous?.keyboardInset !== this.viewModel?.keyboardInset ||
      previous?.editingFieldBottom !== this.viewModel?.editingFieldBottom
    ) {
      this.syncKeyboard();
    }
  }
  /** The wait after which the undo toast dismisses itself. */
  private readonly undoToastHiding = new GlassTask(this);
  /** The same for the banner. */
  private readonly bannerHiding = new GlassTask(this);
  private undoAction?: () => void;
  // Handed to the dock and the overlays; replaced only when a value in it changes, so a
  // component whose other inputs are unchanged is not rendered again.
  private layoutInsets?: LayoutInsets;

  private animateSpring(partial: Partial<TahoeGlassState>, motion: SpringAnimationOptions = GlassMotion.settle): void {
    this.animate(motion, () => {
      this.setState(partial);
    });
  }

  // --- Theme and global optics ---
  /**
   * Shows the theme of a selection, with the colour the visitor picked as its accent if there
   * is one.
   */
  private applyTheme(themeIndex: number, customRecipe: GlassThemeRecipe): void {
    const picked = this.swatchStore.current;
    const accent = picked === undefined ? undefined : SWATCH_COLORS[picked].hex;
    const { pair, own } = this.themeResolver.resolve(themeIndex, customRecipe, accent);
    this.swatchStore.ownTheme = own;
    this.themes.setPair(pair);
  }

  /** Selects a theme and shows it; the wallpaper and glass tints blend over. */
  private showTheme(themeIndex: number, customRecipe = this.state.customRecipe): void {
    this.animate(THEME_TRANSITION, () => {
      this.setState({ themeIndex, customRecipe });
      this.themeSelectionStore.set(themeIndex);
      this.applyTheme(themeIndex, customRecipe);
    });
  }

  /** The visitor picked another accent, or went back to the theme's own: the selected theme is made with it. */
  private onAccentPicked = (): void => {
    this.animate(THEME_TRANSITION, () => this.applyTheme(this.state.themeIndex, this.state.customRecipe));
  };

  private onSelectTheme = (index: number): void => {
    this.showTheme(index);
  };

  /** Shows the selected theme light, dark, or as the system is set. */
  private onChangeAppearance = (appearance: GlassAppearance): void => {
    this.animate(THEME_TRANSITION, () => {
      this.setState({ appearance });
      this.themes.setAppearance(appearance);
    });
  };

  /** Replaces the custom theme's recipe and shows the theme it generates. */
  private onChangeCustomRecipe = (recipe: GlassThemeRecipe): void => {
    this.showTheme(CUSTOM_THEME_INDEX, recipe);
  };

  /** Dismisses the presented overlay and puts every optical setting back to its default. */
  private onResetOptics = (): void => {
    this.animate(GlassMotion.dismiss, () => {
      this.setState({ presentedOverlay: undefined });
      this.opticsStore.reset();
      this.displaySettingsStore.resetRefractionLevel();
      this.loupeStore.reset();
    });
  };

  // --- Undo toast ---
  /** Shows the undo toast, with its undo button if `undo` is given, which then runs when it is tapped. It dismisses itself. */
  private showUndoToast = (message: string, undo?: () => void): void => {
    this.undoAction = undo;
    this.animateSpring({ undoToastOpen: true, undoToastMsg: message, undoToastCanUndo: undo !== undefined }, GlassMotion.open);
    // Shown again, the toast stays its whole time again.
    this.undoToastHiding.after(UNDO_TOAST_DURATION_MS, () => {
      this.animateSpring({ undoToastOpen: false }, GlassMotion.dismiss);
    });
  };

  private onDismissUndoToast = (): void => {
    this.undoToastHiding.cancel();
    this.undoAction = undefined;
    this.animateSpring({ undoToastOpen: false }, GlassMotion.dismiss);
  };

  private onUndo = (): void => {
    this.undoToastHiding.cancel();
    this.animateSpring({ undoToastOpen: false }, GlassMotion.dismiss);
    this.undoAction?.();
    this.undoAction = undefined;
  };

  // --- Overlays (one presented at a time; the banner beside it) ---
  /**
   * Presents `overlay` in place of whichever one is showing. It arrives on its own spring
   * unless `motion`, one of the `GlassMotion` tokens, is given.
   */
  private present = (overlay: OverlayId, motion?: SpringAnimationOptions, anchor?: GlassAnchor): void => {
    // The anchor is in place before the overlay animates in, so it arrives where it hangs rather than travelling there.
    this.setState({ overlayAnchors: anchorsPresenting(this.state.overlayAnchors, overlay, anchor) });
    this.animateSpring({ presentedOverlay: overlay }, motion ?? OVERLAY_ARRIVAL[overlay] ?? GlassMotion.open);
  };

  /** Presents `overlay`, or dismisses it if it is the one showing; either way on the spring `present` would use. */
  private toggle = (overlay: OverlayId, motion?: SpringAnimationOptions, anchor?: GlassAnchor): void => {
    if (this.state.presentedOverlay === overlay) {
      this.dismiss(motion ?? OVERLAY_ARRIVAL[overlay] ?? GlassMotion.open);
    } else {
      this.present(overlay, motion, anchor);
    }
  };

  /** Dismisses the presented overlay. `motion` defaults to `GlassMotion.dismiss`. */
  private dismiss = (motion: SpringAnimationOptions = GlassMotion.dismiss): void => {
    this.animateSpring({ presentedOverlay: undefined }, motion);
  };

  private onOpenPalette = (): void => {
    this.animateSpring({ paletteOpen: true }, GlassMotion.open);
  };

  private onDismissPalette = (): void => {
    this.animateSpring({ paletteOpen: false }, GlassMotion.dismiss);
  };

  private onToggleSheet = (): void => {
    this.toggle('sheet');
  };

  /** Drops the banner in with `title`, dismissing the presented overlay as it does. */
  private showBanner = (title: string): void => {
    this.animateSpring({ presentedOverlay: undefined, bannerOpen: true, bannerTitle: title }, GlassMotion.open);
    this.bannerHiding.after(BANNER_DURATION_MS, this.onDismissBanner);
  };

  private onToggleBanner = (): void => {
    if (this.state.bannerOpen) {
      this.onDismissBanner();
      return;
    }
    this.animateSpring({ bannerOpen: true, bannerTitle: BANNER_TITLE }, GlassMotion.open);
    this.bannerHiding.after(BANNER_DURATION_MS, this.onDismissBanner);
  };

  private onDismissBanner = (): void => {
    this.bannerHiding.cancel();
    this.animateSpring({ bannerOpen: false }, GlassMotion.dismiss);
  };

  // --- Navigation and dock (the controls animate the change themselves) ---
  /** The presented overlay, unless it is the popover menu, which does not outlive the page it was opened over. */
  private presentedWithoutMenu(): OverlayId | undefined {
    const { presentedOverlay } = this.state;
    return presentedOverlay === 'menu' ? undefined : presentedOverlay;
  }

  private onSelectTab = (index: number): void => {
    if (this.state.presentedOverlay === 'menu') {
      this.dismiss(GlassMotion.select);
    }
    // The page changes at once: only the dock's lens travels.
    this.setState({ activeTab: index });
  };

  /** Goes to a tab's own page, which for the controls tab is not the catalogue. */
  private onGoToPage = (index: number): void => {
    this.onSelectTab(index);
    if (index === CONTROLS_TAB) {
      this.setState({ catalogueOpen: false });
    }
  };

  private onReselectTab = (index: number): void => {
    if (index === CONTROLS_TAB && this.state.catalogueOpen) {
      this.onChangeCatalogueOpen(false);
    }
  };

  private onChangeCatalogueOpen = (catalogueOpen: boolean): void => {
    if (this.state.presentedOverlay === 'menu') {
      this.dismiss(GlassMotion.select);
    }
    // The page changes at once, as it does for a tab.
    this.setState({ catalogueOpen });
  };

  /** What the catalogue's specimens ask of the gallery. One object, so the catalogue is not rendered again for it. */
  private readonly catalogueActions: CatalogueActions = {
    present: (overlay, anchor) => this.present(overlay, undefined, anchor),
    toggleBanner: () => this.onToggleBanner(),
    openCommandPalette: () => this.onOpenPalette(),
    showToast: message => this.showUndoToast(message),
  };

  private onExpandTabBar = (): void => {
    this.setState({ tabMinimized: false });
  };

  private onToggleDockMinimized = (): void => {
    this.animateSpring({ tabMinimized: !this.state.tabMinimized, searchExpanded: false }, GlassMotion.dismiss);
  };

  private onOpenSearch = (): void => {
    this.animateSpring({ searchExpanded: true, presentedOverlay: this.presentedWithoutMenu() }, GlassMotion.open);
  };

  private onCloseSearch = (): void => {
    this.animateSpring({ searchExpanded: false }, GlassMotion.dismiss);
  };

  onCreate(): void {
    console.log('[TahoeGlassApp.tsx] Single-Ownership Valdi TSX Component mounted!');
    this.registerDisposable(this.themes.follow());
    this.registerDisposable(this.swatchStore.subscribe(this.onAccentPicked));
  }

  private currentLayoutInsets(): LayoutInsets {
    const vm = this.viewModel;
    const next = computeLayoutInsets(vm?.safeAreaTop, vm?.safeAreaBottom, vm?.safeAreaLeft, vm?.safeAreaRight);
    const last = this.layoutInsets;
    if (
      !last ||
      last.contentTop !== next.contentTop ||
      last.bannerTop !== next.bannerTop ||
      last.dockBottom !== next.dockBottom ||
      last.bottomInset !== next.bottomInset ||
      last.leftInset !== next.leftInset ||
      last.rightInset !== next.rightInset
    ) {
      this.layoutInsets = next;
      return next;
    }
    return last;
  }

  onRender(): void {
    <GlassThemeProvider value={this.themes.store}>
      <GlassKeyboardProvider value={this.keyboardStore}>
        <GalleryOpticsProvider value={this.opticsStore}>
          <SwatchProvider value={this.swatchStore}>
            <DateSelectionProvider value={this.dateSelectionStore}>
              <PullMenuProvider value={this.pullMenuStore}>
                <DisplaySettingsProvider value={this.displaySettingsStore}>
                  <LoupeProvider value={this.loupeStore}>
                    <ThemeSelectionProvider value={this.themeSelectionStore}>
                      <GlassSelectProvider value={this.selectStore}>
                        {this.viewModel?.compact ? this.renderCompact() : this.renderDesktop()}
                      </GlassSelectProvider>
                    </ThemeSelectionProvider>
                  </LoupeProvider>
                </DisplaySettingsProvider>
              </PullMenuProvider>
            </DateSelectionProvider>
          </SwatchProvider>
        </GalleryOpticsProvider>
      </GlassKeyboardProvider>
    </GlassThemeProvider>;
  }

  private renderDesktop(): void {
    const s = this.state;
    const insets = this.currentLayoutInsets();
    // The overlays take the whole window, as they take the whole screen of the phone.
    <view width="100%" height="100%" onLayout={this.onRootLayout}>
      <DesktopGallery
        title={this.viewModel?.title ?? 'Real TSX -> Official Valdi'}
        memory={this.exhibitMemory}
        themeIndex={s.themeIndex}
        appearance={s.appearance}
        customRecipe={s.customRecipe}
        catalogueOpen={s.catalogueOpen}
        catalogueActions={this.catalogueActions}
        onSelectTheme={this.onSelectTheme}
        onChangeAppearance={this.onChangeAppearance}
        onChangeCustomRecipe={this.onChangeCustomRecipe}
        onChangeCatalogueOpen={this.onChangeCatalogueOpen}
      />
      {this.renderOverlays(insets, 0, false)}
      <GlassFocusRing />
    </view>;
  }

  /** The overlay host, which both layouts mount last so that it covers them. */
  private renderOverlays(insets: LayoutInsets, pageScrollY: number, docked: boolean): void {
    const s = this.state;
    <GalleryOverlays
      insets={insets}
      pageScrollY={pageScrollY}
      presented={s.presentedOverlay}
      anchors={s.overlayAnchors}
      rootWidth={s.rootWidth}
      rootHeight={s.rootHeight}
      bannerOpen={s.bannerOpen}
      bannerTitle={s.bannerTitle}
      undoToastOpen={s.undoToastOpen}
      undoToastMsg={s.undoToastMsg}
      undoToastCanUndo={s.undoToastCanUndo}
      docked={docked}
      onPresent={this.present}
      onDismiss={this.dismiss}
      onShowBanner={this.showBanner}
      onDismissBanner={this.onDismissBanner}
      onSelectTheme={this.onSelectTheme}
      onChangeAppearance={this.onChangeAppearance}
      onResetOptics={this.onResetOptics}
      onUndo={this.onUndo}
      onDismissUndoToast={this.onDismissUndoToast}
    />;
    const { top, bottom, side } = anchoredMenuBounds(insets, s.rootWidth, s.rootHeight, docked);
    // Over the overlays: a select may sit in one, and a palette comes over whatever is there.
    <OpticalView key="pickers" compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
      <CommandPaletteOverlay
        open={s.paletteOpen}
        docked={docked}
        top={insets.contentTop}
        bottom={insets.dockBottom}
        onDismiss={this.onDismissPalette}
        onSelectTheme={this.onSelectTheme}
        onChangeAppearance={this.onChangeAppearance}
        onGoToPage={this.onGoToPage}
        onPresent={this.present}
        onToggleBanner={this.onToggleBanner}
      />
      <GlassSelectHost top={top} bottom={bottom} side={side} />
    </OpticalView>;
  }

  private renderCompact(): void {
    const s = this.state;
    const insets = this.currentLayoutInsets();
    <view
      width="100%"
      height="100%"
      flexDirection="column"
      paddingLeft={PAGE_MARGIN + insets.leftInset}
      paddingRight={PAGE_MARGIN + insets.rightInset}
      paddingTop={insets.contentTop}
      onLayout={this.onRootLayout}
    >
      {/* Background layer: the wallpaper */}
      <GalleryWallpaper />

      {/* Content layer: the pages side by side, of which the layer shows the active one */}
      {/* The layer reaches into the page margin and the scroll pads it back, so a card's shadow is not cut at the margin. */}
      <OpticalView
        compositorLayer="content"
        alignSelf="stretch"
        marginLeft={-PAGE_MARGIN}
        marginRight={-PAGE_MARGIN}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        flexDirection="column"
      >
        {this.renderPages(insets)}
      </OpticalView>

      {/* Overlay layer: the dock, then the sheets, menus, banner and toast */}
      <GalleryDock
        insets={insets}
        activeTab={s.activeTab}
        tabMinimized={s.tabMinimized}
        searchExpanded={s.searchExpanded}
        onSelectTab={this.onSelectTab}
        onExpandTabBar={this.onExpandTabBar}
        onOpenSearch={this.onOpenSearch}
        onCloseSearch={this.onCloseSearch}
        onToggleSheet={this.onToggleSheet}
        onReselectTab={this.onReselectTab}
      />
      {this.renderOverlays(insets, this.pageScrollY[this.activePage()] ?? 0, true)}
      <GlassFocusRing />
    </view>;
  }

  /**
   * The pages: on each the header and a tab's exhibits, scrolling together until the page's end
   * clears the dock. The pager keeps them alive side by side and shows the active one.
   */
  private renderPages(insets: LayoutInsets): void {
    const s = this.state;
    const memory = this.exhibitMemory;
    // What a page shows above the dock when it is scrolled to its top.
    const pageHeight = s.rootHeight - insets.contentTop - insets.dockBottom - DOCK_HEIGHT - DOCK_CLEARANCE_GAP;
    <GlassPager
      pages={PAGER_PAGES}
      activePage={this.activePage()}
      paddingLeft={PAGE_MARGIN}
      paddingRight={PAGE_MARGIN}
      paddingBottom={insets.dockBottom + DOCK_HEIGHT + DOCK_CLEARANCE_GAP}
      onScroll={this.onPageScroll}
    >
      <slotted slot="controlCenter">
        <GalleryHeader onSelectTheme={this.onSelectTheme} />
        <ControlCenterTab
          memory={memory}
          appearance={s.appearance}
          customRecipe={s.customRecipe}
          customThemeApplied={s.themeIndex === CUSTOM_THEME_INDEX}
          onChangeAppearance={this.onChangeAppearance}
          onChangeCustomRecipe={this.onChangeCustomRecipe}
          onToggleOverlay={this.toggle}
        />
      </slotted>
      <slotted slot="controls">
        <GalleryHeader onSelectTheme={this.onSelectTheme} />
        <CatalogueSwitch catalogueOpen={s.catalogueOpen} onChange={this.onChangeCatalogueOpen} />
        <ControlsTab
          memory={memory}
          tabMinimized={s.tabMinimized}
          menuOpen={s.presentedOverlay === 'menu'}
          onToggleDockMinimized={this.onToggleDockMinimized}
          onToggleOverlay={this.toggle}
        />
      </slotted>
      <slotted slot="modals">
        <GalleryHeader onSelectTheme={this.onSelectTheme} />
        <ModalsTab bannerOpen={s.bannerOpen} onPresent={this.present} onToggleBanner={this.onToggleBanner} />
      </slotted>
      <slotted slot="list">
        <GalleryHeader onSelectTheme={this.onSelectTheme} />
        <ListTab
          memory={memory}
          pageHeight={pageHeight}
          onPresent={this.present}
          showUndoToast={this.showUndoToast}
        />
      </slotted>
      <slotted slot="interactive">
        <GalleryHeader onSelectTheme={this.onSelectTheme} />
        <InteractiveTab memory={memory} showUndoToast={this.showUndoToast} />
      </slotted>
      <slotted slot={CATALOGUE_PAGE}>
        <GalleryHeader onSelectTheme={this.onSelectTheme} />
        <CatalogueSwitch catalogueOpen={s.catalogueOpen} onChange={this.onChangeCatalogueOpen} />
        <CataloguePage
          availableHeight={pageHeight - GALLERY_HEADER_HEIGHT - CATALOGUE_SWITCH_HEIGHT}
          actions={this.catalogueActions}
        />
      </slotted>
    </GlassPager>;
  }
}
