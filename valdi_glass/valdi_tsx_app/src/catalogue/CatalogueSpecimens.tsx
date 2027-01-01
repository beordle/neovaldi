import { BADGES, CRYSTALS, GEM } from '../treasures/Treasures';
import { CatalogueActions } from './CatalogueActions';
import { ComponentName } from './CatalogueEntries';
import {
  GLASS_BUTTON_SPECIMEN_HEIGHT,
  GLASS_ICON_BUTTON_SPECIMEN_HEIGHT,
  GLASS_PILL_BUTTON_SPECIMEN_HEIGHT,
  GLASS_PRESSABLE_SPECIMEN_HEIGHT,
  GlassButtonSpecimen,
  GlassIconButtonSpecimen,
  GlassPillButtonSpecimen,
  GlassPressableSpecimen,
} from './specimens/ButtonSpecimens';
import {
  GLASS_DEFERRED_SPECIMEN_HEIGHT,
  GLASS_OVERLAY_SPECIMEN_HEIGHT,
  GLASS_SELECT_HOST_SPECIMEN_HEIGHT,
  GLASS_DISCLOSURE_SPECIMEN_HEIGHT,
  GlassDisclosureSpecimen,
  GlassDeferredSpecimen,
  GLASS_MENU_HOST_SPECIMEN_HEIGHT,
  GlassMenuHostSpecimen,
  GlassSelectHostSpecimen,
  GlassOverlaySpecimen,
  GLASS_ACTION_SHEET_TRIGGERS,
  GLASS_ALERT_TRIGGERS,
  GLASS_BANNER_TRIGGERS,
  GLASS_COMMAND_PALETTE_TRIGGERS,
  GLASS_SHEET_TRIGGERS,
  GLASS_TOAST_TRIGGERS,
  SINGLE_TRIGGER_SPECIMEN_HEIGHT,
} from './specimens/ContainerSpecimens';
import {
  GLASS_ICON_SPECIMEN_HEIGHT,
  GLASS_MENU_ROW_SPECIMEN_HEIGHT,
  GLASS_PLATTER_SPECIMEN_HEIGHT,
  GlassIconSpecimen,
  GlassMenuRowSpecimen,
  GlassPlatterSpecimen,
  GLASS_GAUGE_SPECIMEN_HEIGHT,
  GLASS_TABLE_SPECIMEN_HEIGHT,
  GlassGaugeSpecimen,
  GLASS_SPINNER_SPECIMEN_HEIGHT,
  GlassSpinnerSpecimen,
  GlassTableSpecimen,
} from './specimens/ContentSpecimens';
import {
  GLASS_LINE_CHART_SPECIMEN_HEIGHT,
  GlassLineChartSpecimen,
  GLASS_BAR_CHART_SPECIMEN_HEIGHT,
  GlassBarChartSpecimen,
  GLASS_DONUT_CHART_SPECIMEN_HEIGHT,
  GlassDonutChartSpecimen,
  GLASS_SPARKLINE_SPECIMEN_HEIGHT,
  GlassSparklineSpecimen,
} from './specimens/ChartSpecimens';
import {
  GLASS_SIDEBAR_SPECIMEN_HEIGHT,
  GlassSidebarSpecimen,
  GLASS_TOOLTIP_SPECIMEN_HEIGHT,
  GlassTooltipSpecimen,
  GLASS_TOOLTIP_HOST_SPECIMEN_HEIGHT,
  GlassTooltipHostSpecimen,
} from './specimens/SidebarSpecimens';
import {
  GLASS_COVER_FLOW_SPECIMEN_HEIGHT,
  GLASS_MATCHED_PORTAL_SPECIMEN_HEIGHT,
  GLASS_POPOVER_SPECIMEN_HEIGHT,
  GlassCoverFlowSpecimen,
  GLASS_PICK_UP_SPECIMEN_HEIGHT,
  GlassPickUpSpecimen,
  GlassMatchedPortalSpecimen,
  GlassPopoverSpecimen,
} from './specimens/MotionSpecimens';
import {
  AURORA_SPECIMEN_HEIGHT,
  AuroraSpecimen,
  FOIL_SPECIMEN_HEIGHT,
  FoilSpecimen,
  POUCH_SPECIMEN_HEIGHT,
  PouchSpecimen,
  PUFFY_STICKER_SPECIMEN_HEIGHT,
  PuffyStickerSpecimen,
  InkSpecimen,
  MATERIAL_SPECIMEN_HEIGHT,
  MaterialSpecimen,
  TREASURE_SPECIMEN_HEIGHT,
  TreasureSpecimen,
  CARD_PACK_SPECIMEN_HEIGHT,
  CardPackSpecimen,
  DISSOLVE_SPECIMEN_HEIGHT,
  DissolveSpecimen,
  FLUID_GRADIENT_SPECIMEN_HEIGHT,
  FluidGradientSpecimen,
  HOLO_CARD_SPECIMEN_HEIGHT,
  HoloCardSpecimen,
  ICE_SHEET_SPECIMEN_HEIGHT,
  IceSheetSpecimen,
  LIGHT_BEAM_SPECIMEN_HEIGHT,
  LIGHT_BURST_SPECIMEN_HEIGHT,
  LightBeamSpecimen,
  OPTICAL_IMAGE_SPECIMEN_HEIGHT,
  OpticalImageSpecimen,
  LightBurstSpecimen,
} from './specimens/NatureSpecimens';
import {
  GLASS_LOUPE_SLIDER_SPECIMEN_HEIGHT,
  GLASS_RANGE_SLIDER_SPECIMEN_HEIGHT,
  GLASS_SEGMENTED_CONTROL_SPECIMEN_HEIGHT,
  GLASS_SLIDER_SPECIMEN_HEIGHT,
  GLASS_TEXT_AREA_SPECIMEN_HEIGHT,
  GLASS_TEXT_FIELD_SPECIMEN_HEIGHT,
  GLASS_TOGGLE_SPECIMEN_HEIGHT,
  GlassLoupeSliderSpecimen,
  GlassRangeSliderSpecimen,
  GlassSegmentedControlSpecimen,
  GlassSliderSpecimen,
  GlassTextAreaSpecimen,
  GlassTextFieldSpecimen,
  GlassToggleSpecimen,
  GLASS_CAPSULE_SLIDER_SPECIMEN_HEIGHT,
  GLASS_CHIP_SPECIMEN_HEIGHT,
  GLASS_CALENDAR_SPECIMEN_HEIGHT,
  GLASS_SELECT_SPECIMEN_HEIGHT,
  GLASS_STEPPER_SPECIMEN_HEIGHT,
  GlassCapsuleSliderSpecimen,
  GlassChipSpecimen,
  GlassCalendarSpecimen,
  GLASS_MENU_BUTTON_SPECIMEN_HEIGHT,
  GlassMenuButtonSpecimen,
  GlassSelectSpecimen,
  GlassStepperSpecimen,
  GLASS_WHEEL_PICKER_SPECIMEN_HEIGHT,
  GlassWheelPickerSpecimen,
} from './specimens/InputSpecimens';
import {
  GLASS_COLOR_PICKER_SPECIMEN_HEIGHT,
  GLASS_COLOR_WELL_SPECIMEN_HEIGHT,
  GLASS_DATE_FIELD_SPECIMEN_HEIGHT,
  GLASS_PANEL_HOST_SPECIMEN_HEIGHT,
  GLASS_SEARCH_FIELD_SPECIMEN_HEIGHT,
  GLASS_TIME_PICKER_SPECIMEN_HEIGHT,
  GlassColorPickerSpecimen,
  GlassColorWellSpecimen,
  GlassDateFieldSpecimen,
  GlassPanelHostSpecimen,
  GlassSearchFieldSpecimen,
  GlassTimePickerSpecimen,
} from './specimens/PickerSpecimens';
import {
  GLASS_LIST_ROW_SPECIMEN_HEIGHT,
  GLASS_LIST_SECTION_SPECIMEN_HEIGHT,
  GLASS_REFRESH_SCROLL_SPECIMEN_HEIGHT,
  GLASS_SWIPE_ROW_SPECIMEN_HEIGHT,
  GlassListRowSpecimen,
  GlassListSectionSpecimen,
  GlassRefreshScrollSpecimen,
  GlassSwipeRowSpecimen,
} from './specimens/ListSpecimens';
import {
  GLASS_FOCUS_RING_SPECIMEN_HEIGHT,
  GLASS_PAGER_SPECIMEN_HEIGHT,
  GLASS_TAB_BAR_SPECIMEN_HEIGHT,
  GLASS_FLUID_SHELL_WALL_SPECIMEN_HEIGHT,
  GlassFluidShellWallSpecimen,
  GlassFocusRingSpecimen,
  GlassPagerSpecimen,
  GlassTabBarSpecimen,
} from './specimens/NavigationSpecimens';
import {
  JFA_GLASS_SPECIMEN_HEIGHT,
  JfaGlassSpecimen,
  LIQUID_GLASS_SPECIMEN_HEIGHT,
  LiquidGlassSpecimen,
  MESH_GRADIENT_SPECIMEN_HEIGHT,
  MeshGradientSpecimen,
  OPTICAL_VIEW_SPECIMEN_HEIGHT,
  OpticalViewSpecimen,
  VARIABLE_BLUR_SPECIMEN_HEIGHT,
  VariableBlurSpecimen,
  GLASS_EDGE_FADE_SCRIM_SPECIMEN_HEIGHT,
  GlassEdgeFadeScrimSpecimen,
} from './specimens/SurfaceSpecimens';

/** The live specimen of a component: what the catalogue page shows under the component's entry. */
export interface Specimen {
  /** Height of the specimen, which is known before it is built. */
  height: number;
  /**
   * Whether the specimen stands on the wallpaper, under the entry's card, rather than in it.
   * True for a component that is glass or blurs what is behind it: glass does not sample glass,
   * so inside the card it would show as a tint and not as itself.
   */
  onWallpaper: boolean;
  /** Renders the specimen. `actions` is what the gallery around the catalogue offers, if it offers anything. */
  render: (actions?: CatalogueActions) => void;
}

/**
 * The specimen of every component of the registry. It names each `ComponentName`, so a component
 * entered in `CatalogueEntries.ts` does not compile until it has a specimen here, and a specimen
 * of something that is not entered does not compile either.
 */
export const SPECIMENS: Record<ComponentName, Specimen> = {
  OpticalView: {
    height: OPTICAL_VIEW_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <OpticalViewSpecimen />;
    },
  },
  LiquidGlass: {
    height: LIQUID_GLASS_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <LiquidGlassSpecimen />;
    },
  },
  JfaGlass: {
    height: JFA_GLASS_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <JfaGlassSpecimen />;
    },
  },
  VariableBlur: {
    height: VARIABLE_BLUR_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <VariableBlurSpecimen />;
    },
  },
  GlassEdgeFadeScrim: {
    height: GLASS_EDGE_FADE_SCRIM_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassEdgeFadeScrimSpecimen />;
    },
  },
  MeshGradient: {
    height: MESH_GRADIENT_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <MeshGradientSpecimen />;
    },
  },
  IceSheet: {
    height: ICE_SHEET_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <IceSheetSpecimen />;
    },
  },
  Foil: {
    height: FOIL_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <FoilSpecimen />;
    },
  },
  PuffySticker: {
    height: PUFFY_STICKER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <PuffyStickerSpecimen />;
    },
  },
  Material: {
    height: MATERIAL_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <MaterialSpecimen />;
    },
  },
  Ink: {
    height: MATERIAL_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <InkSpecimen />;
    },
  },
  Minted: {
    height: TREASURE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <TreasureSpecimen treasure={BADGES[0]} rank={2} />;
    },
  },
  Crystal: {
    height: TREASURE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <TreasureSpecimen treasure={CRYSTALS[0]} rank={0} />;
    },
  },
  Gem: {
    height: TREASURE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <TreasureSpecimen treasure={GEM} rank={1} />;
    },
  },
  Pouch: {
    height: POUCH_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <PouchSpecimen />;
    },
  },
  Aurora: {
    height: AURORA_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <AuroraSpecimen />;
    },
  },
  FluidGradient: {
    height: FLUID_GRADIENT_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <FluidGradientSpecimen />;
    },
  },
  OpticalImage: {
    height: OPTICAL_IMAGE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <OpticalImageSpecimen />;
    },
  },
  Dissolve: {
    height: DISSOLVE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <DissolveSpecimen />;
    },
  },
  HoloCard: {
    height: HOLO_CARD_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <HoloCardSpecimen />;
    },
  },
  CardPack: {
    height: CARD_PACK_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <CardPackSpecimen />;
    },
  },
  LightBurst: {
    height: LIGHT_BURST_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <LightBurstSpecimen />;
    },
  },
  LightBeam: {
    height: LIGHT_BEAM_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <LightBeamSpecimen />;
    },
  },
  GlassPressable: {
    height: GLASS_PRESSABLE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassPressableSpecimen />;
    },
  },
  GlassButton: {
    height: GLASS_BUTTON_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassButtonSpecimen />;
    },
  },
  GlassIconButton: {
    height: GLASS_ICON_BUTTON_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassIconButtonSpecimen />;
    },
  },
  GlassPillButton: {
    height: GLASS_PILL_BUTTON_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassPillButtonSpecimen />;
    },
  },
  GlassToggle: {
    height: GLASS_TOGGLE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassToggleSpecimen />;
    },
  },
  GlassSlider: {
    height: GLASS_SLIDER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassSliderSpecimen />;
    },
  },
  // The thumbs of the two sliders below and the pill of the segmented control are glass.
  GlassRangeSlider: {
    height: GLASS_RANGE_SLIDER_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassRangeSliderSpecimen />;
    },
  },
  GlassLoupeSlider: {
    height: GLASS_LOUPE_SLIDER_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassLoupeSliderSpecimen />;
    },
  },
  GlassSegmentedControl: {
    height: GLASS_SEGMENTED_CONTROL_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassSegmentedControlSpecimen />;
    },
  },
  GlassCapsuleSlider: {
    height: GLASS_CAPSULE_SLIDER_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassCapsuleSliderSpecimen />;
    },
  },
  GlassStepper: {
    height: GLASS_STEPPER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassStepperSpecimen />;
    },
  },
  GlassWheelPicker: {
    height: GLASS_WHEEL_PICKER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassWheelPickerSpecimen />;
    },
  },
  GlassChip: {
    height: GLASS_CHIP_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassChipSpecimen />;
    },
  },
  GlassTextField: {
    height: GLASS_TEXT_FIELD_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassTextFieldSpecimen />;
    },
  },
  GlassTextArea: {
    height: GLASS_TEXT_AREA_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassTextAreaSpecimen />;
    },
  },
  GlassSelect: {
    height: GLASS_SELECT_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassSelectSpecimen />;
    },
  },
  GlassMenuButton: {
    height: GLASS_MENU_BUTTON_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassMenuButtonSpecimen />;
    },
  },
  GlassTimePicker: {
    height: GLASS_TIME_PICKER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassTimePickerSpecimen />;
    },
  },
  GlassDateField: {
    height: GLASS_DATE_FIELD_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassDateFieldSpecimen />;
    },
  },
  GlassColorPicker: {
    height: GLASS_COLOR_PICKER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassColorPickerSpecimen />;
    },
  },
  GlassColorWell: {
    height: GLASS_COLOR_WELL_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassColorWellSpecimen />;
    },
  },
  GlassSearchField: {
    height: GLASS_SEARCH_FIELD_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassSearchFieldSpecimen />;
    },
  },
  GlassCalendar: {
    height: GLASS_CALENDAR_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassCalendarSpecimen />;
    },
  },
  GlassTabBar: {
    height: GLASS_TAB_BAR_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassTabBarSpecimen />;
    },
  },
  GlassPager: {
    height: GLASS_PAGER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassPagerSpecimen />;
    },
  },
  GlassCoverFlow: {
    height: GLASS_COVER_FLOW_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassCoverFlowSpecimen />;
    },
  },
  GlassPickUp: {
    height: GLASS_PICK_UP_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassPickUpSpecimen />;
    },
  },
  GlassFluidShellWall: {
    height: GLASS_FLUID_SHELL_WALL_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassFluidShellWallSpecimen />;
    },
  },
  GlassFocusRing: {
    height: GLASS_FOCUS_RING_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassFocusRingSpecimen />;
    },
  },
  GlassIcon: {
    height: GLASS_ICON_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassIconSpecimen />;
    },
  },
  GlassPlatter: {
    height: GLASS_PLATTER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassPlatterSpecimen />;
    },
  },
  GlassGauge: {
    height: GLASS_GAUGE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassGaugeSpecimen />;
    },
  },
  GlassSpinner: {
    height: GLASS_SPINNER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassSpinnerSpecimen />;
    },
  },
  GlassMenuRow: {
    height: GLASS_MENU_ROW_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassMenuRowSpecimen />;
    },
  },
  GlassListRow: {
    height: GLASS_LIST_ROW_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassListRowSpecimen />;
    },
  },
  GlassListSection: {
    height: GLASS_LIST_SECTION_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassListSectionSpecimen />;
    },
  },
  GlassSwipeRow: {
    height: GLASS_SWIPE_ROW_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassSwipeRowSpecimen />;
    },
  },
  GlassTable: {
    height: GLASS_TABLE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassTableSpecimen />;
    },
  },
  GlassLineChart: {
    height: GLASS_LINE_CHART_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassLineChartSpecimen />;
    },
  },
  GlassBarChart: {
    height: GLASS_BAR_CHART_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassBarChartSpecimen />;
    },
  },
  GlassDonutChart: {
    height: GLASS_DONUT_CHART_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassDonutChartSpecimen />;
    },
  },
  GlassSparkline: {
    height: GLASS_SPARKLINE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassSparklineSpecimen />;
    },
  },
  GlassSidebar: {
    height: GLASS_SIDEBAR_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassSidebarSpecimen />;
    },
  },
  GlassTooltip: {
    height: GLASS_TOOLTIP_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassTooltipSpecimen />;
    },
  },
  GlassTooltipHost: {
    height: GLASS_TOOLTIP_HOST_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassTooltipHostSpecimen />;
    },
  },
  GlassOverlay: {
    height: GLASS_OVERLAY_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: actions => {
      <GlassOverlaySpecimen actions={actions} />;
    },
  },
  GlassPopover: {
    height: GLASS_POPOVER_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassPopoverSpecimen />;
    },
  },
  GlassMatchedPortal: {
    height: GLASS_MATCHED_PORTAL_SPECIMEN_HEIGHT,
    onWallpaper: true,
    render: () => {
      <GlassMatchedPortalSpecimen />;
    },
  },
  GlassAlert: {
    height: SINGLE_TRIGGER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: actions => {
      <GlassOverlaySpecimen actions={actions} triggers={GLASS_ALERT_TRIGGERS} />;
    },
  },
  GlassActionSheet: {
    height: SINGLE_TRIGGER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: actions => {
      <GlassOverlaySpecimen actions={actions} triggers={GLASS_ACTION_SHEET_TRIGGERS} />;
    },
  },
  GlassSheet: {
    height: SINGLE_TRIGGER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: actions => {
      <GlassOverlaySpecimen actions={actions} triggers={GLASS_SHEET_TRIGGERS} />;
    },
  },
  GlassBanner: {
    height: SINGLE_TRIGGER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: actions => {
      <GlassOverlaySpecimen actions={actions} triggers={GLASS_BANNER_TRIGGERS} />;
    },
  },
  GlassToast: {
    height: SINGLE_TRIGGER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: actions => {
      <GlassOverlaySpecimen actions={actions} triggers={GLASS_TOAST_TRIGGERS} />;
    },
  },
  GlassCommandPalette: {
    height: SINGLE_TRIGGER_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: actions => {
      <GlassOverlaySpecimen actions={actions} triggers={GLASS_COMMAND_PALETTE_TRIGGERS} />;
    },
  },
  GlassMenuHost: {
    height: GLASS_MENU_HOST_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassMenuHostSpecimen />;
    },
  },
  GlassPanelHost: {
    height: GLASS_PANEL_HOST_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassPanelHostSpecimen />;
    },
  },
  GlassRefreshScroll: {
    height: GLASS_REFRESH_SCROLL_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassRefreshScrollSpecimen />;
    },
  },
  GlassSelectHost: {
    height: GLASS_SELECT_HOST_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassSelectHostSpecimen />;
    },
  },
  GlassDisclosure: {
    height: GLASS_DISCLOSURE_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassDisclosureSpecimen />;
    },
  },
  GlassDeferred: {
    height: GLASS_DEFERRED_SPECIMEN_HEIGHT,
    onWallpaper: false,
    render: () => {
      <GlassDeferredSpecimen />;
    },
  },
};
