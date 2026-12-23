import { GlassAnchorBounds, GlassAnchors, hangFrom } from 'glass_kit/src/GlassAnchor';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { SpringAnimationOptions } from 'valdi_core/src/AnimationOptions';
import { Device } from 'valdi_core/src/Device';
import { Component } from 'valdi_core/src/Component';
import { ActionSheetOverlay } from '../overlays/ActionSheetOverlay';
import { AlertOverlay } from '../overlays/AlertOverlay';
import { DatePickerOverlay } from '../overlays/DatePickerOverlay';
import { MaterialSheet } from '../overlays/MaterialSheet';
import { NavDetailOverlay } from '../overlays/NavDetailOverlay';
import { NotificationBanner } from '../overlays/NotificationBanner';
import { OverlayId } from '../overlays/OverlayId';
import { POPOVER_MENU_HEIGHT, POPOVER_MENU_PAGE_OFFSET, POPOVER_MENU_WIDTH, PopoverMenuOverlay } from '../overlays/PopoverMenuOverlay';
import { PreviewMenuOverlay } from '../overlays/PreviewMenuOverlay';
import { PullMenuOverlay } from '../overlays/PullMenuOverlay';
import { UndoToast } from '../overlays/UndoToast';
import { DOCK_HEIGHT, LayoutInsets, PAGE_MARGIN } from './LayoutInsets';

/** Gap between the top of the dock and the undo toast above it. */
const TOAST_DOCK_GAP = 8;
/** Gap between a menu and the card it hangs from. */
const ANCHOR_GAP = 8;
/** How far inside the page margin the popover menu's right edge sits. */
const POPOVER_MENU_INDENT = 4;

export interface GalleryOverlaysViewModel {
  insets: LayoutInsets;
  /** How far the page is scrolled, which moves the card the popover menu hangs under. */
  pageScrollY: number;
  /** The overlay taking the screen, if any. */
  presented?: OverlayId;
  /** Where the card each overlay hangs from was when it was presented: a menu hangs from its card. */
  anchors: GlassAnchors<OverlayId>;
  /** Size of the screen the overlays are laid out on. Zero until it is known. */
  rootWidth: number;
  rootHeight: number;
  bannerOpen: boolean;
  undoToastOpen: boolean;
  undoToastMsg: string;
  undoToastCanUndo: boolean;
  /** Whether the layout has a dock, which the toast rises above. Defaults to true. */
  docked?: boolean;
  /** Presents an overlay in place of the one showing. */
  onPresent: (overlay: OverlayId, motion?: SpringAnimationOptions) => void;
  /** Dismisses the presented overlay, on `motion` if given. */
  onDismiss: (motion?: SpringAnimationOptions) => void;
  /** Drops the banner in, dismissing the presented overlay as it does. */
  onShowBanner: () => void;
  onDismissBanner: () => void;
  onSelectTheme: (index: number) => void;
  /** Dismisses the presented overlay and puts every optical setting back to its default. */
  onResetOptics: () => void;
  onUndo: () => void;
}

/**
 * Where everything that floats above the page is mounted, on the compositor's overlay layer so
 * that animating it leaves the page and the wallpaper untouched. At most one of the presented
 * overlays shows at a time; the banner and the undo toast come and go beside it. Each stays
 * mounted while closed, so it can animate in and out, and keeps its own state in the store of
 * its feature.
 */
export class GalleryOverlays extends Component<GalleryOverlaysViewModel> {
  private onDismiss = (): void => {
    this.viewModel.onDismiss();
  };

  // The material sheet leaves on the spring it arrives on.
  private onDismissSheet = (): void => {
    this.viewModel.onDismiss(GlassMotion.settle);
  };

  private onOpenMaterialSheet = (): void => {
    this.viewModel.onPresent('sheet');
  };

  onRender(): void {
    const vm = this.viewModel;
    const { insets, presented, anchors } = vm;
    // A menu stays clear of the system UI and of the page margin, wherever its card is.
    const bounds: GlassAnchorBounds = {
      width: vm.rootWidth,
      height: vm.rootHeight,
      top: insets.contentTop,
      bottom: insets.dockBottom,
      side: PAGE_MARGIN + Math.max(insets.leftInset, insets.rightInset),
    };
    // An anchor places nothing until the screen is measured.
    const menuAnchor = vm.rootWidth > 0 ? anchors.menu : undefined;
    const pullMenuAnchor = vm.rootWidth > 0 ? anchors.pullMenu : undefined;
    // A popover presented without an anchor hangs where its card is on the controls page.
    const popover =
      menuAnchor !== undefined
        ? hangFrom(menuAnchor, POPOVER_MENU_WIDTH, POPOVER_MENU_HEIGHT, bounds, ANCHOR_GAP, Device.isRTL())
        : {
            left: Math.max(0, vm.rootWidth - PAGE_MARGIN - insets.rightInset - POPOVER_MENU_INDENT - POPOVER_MENU_WIDTH),
            top: insets.contentTop + POPOVER_MENU_PAGE_OFFSET - vm.pageScrollY,
          };
    <OpticalView
      compositorLayer="overlay"
      position="absolute"
      left={0}
      top={0}
      width="100%"
      height="100%"
    >
      <PopoverMenuOverlay
        open={presented === 'menu'}
        left={popover.left}
        top={popover.top}
        anchored={menuAnchor !== undefined}
        onDismiss={this.onDismiss}
        onSelectTheme={vm.onSelectTheme}
        onOpenMaterialSheet={this.onOpenMaterialSheet}
      />
      <MaterialSheet open={presented === 'sheet'} bottomInset={insets.bottomInset} onDismiss={this.onDismissSheet} />
      <NotificationBanner open={vm.bannerOpen} top={insets.bannerTop} onDismiss={vm.onDismissBanner} />
      <AlertOverlay open={presented === 'alert'} onDismiss={this.onDismiss} onConfirm={vm.onShowBanner} />
      <ActionSheetOverlay
        open={presented === 'actionSheet'}
        bottomInset={insets.bottomInset}
        onDismiss={this.onDismiss}
        onExport={vm.onShowBanner}
        onResetOptics={vm.onResetOptics}
      />
      <PreviewMenuOverlay
        open={presented === 'previewMenu'}
        onDismiss={this.onDismiss}
        onApply={vm.onShowBanner}
        onSelectTheme={vm.onSelectTheme}
      />
      <NavDetailOverlay
        open={presented === 'navDetail'}
        top={insets.contentTop}
        bottom={insets.dockBottom}
        onDismiss={this.onDismiss}
      />
      <DatePickerOverlay open={presented === 'datePicker'} onDismiss={this.onDismiss} />
      <PullMenuOverlay
        open={presented === 'pullMenu'}
        anchor={pullMenuAnchor}
        bounds={bounds}
        gap={ANCHOR_GAP}
        onDismiss={this.onDismiss}
      />
      <UndoToast
        open={vm.undoToastOpen}
        message={vm.undoToastMsg}
        canUndo={vm.undoToastCanUndo}
        bottom={vm.docked === false ? insets.dockBottom : insets.dockBottom + DOCK_HEIGHT + TOAST_DOCK_GAP}
        onUndo={vm.onUndo}
      />
    </OpticalView>;
  }
}
