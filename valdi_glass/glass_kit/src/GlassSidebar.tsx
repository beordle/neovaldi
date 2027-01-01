import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { GlassMaterial } from './GlassAttributes';
import { GlassHoverScopeProvider } from './GlassHoverScope';
import { GlassIcon } from './GlassIcon';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_METRICS, pillRadius } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassPlatter } from './GlassPlatter';
import { GlassPressable } from './GlassPressable';
import { GlassSidebarItem, GlassSidebarSection, GlassSidebarSectionPlace, SIDEBAR_ITEM_HEIGHT, SIDEBAR_TITLE_HEIGHT, sidebarLayout, sidebarPlaceOf } from './GlassSidebarLayout';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';
import { GlassTooltipTrigger } from './GlassTooltipTrigger';

const { radius, spacing, type } = GLASS_METRICS;
const ICON_SIZE = 18;
const CHEVRON_SIZE = 14;
const DOT_SIZE = 7;
const HAIRLINE = 1;
const PADDING = spacing.menuPadding;

/** How wide a sidebar is unless it is told otherwise, and how wide a collapsed one is: an item and the padding around it. */
export const SIDEBAR_WIDTH = { open: GLASS_METRICS.space(58), collapsed: SIDEBAR_ITEM_HEIGHT + PADDING * 2 };

export interface GlassSidebarViewModel {
  sections: readonly GlassSidebarSection[];
  /** The `id` of the chosen item. None is marked when no item has it. */
  selectedId?: string;
  /** Called with the `id` of an item that is tapped and is not the chosen one. The pill travels to it by itself. */
  onSelect: (id: string) => void;
  /**
   * Narrows the sidebar to a rail of icons, whose labels are tooltips (`GlassTooltipHost`).
   * Change it inside `animate` to have it narrow before the eye. Defaults to false.
   */
  collapsed?: boolean;
  /**
   * Draws no glass and no padding of its own and is as wide as its parent: for a sidebar inside
   * another surface. Defaults to false.
   */
  flat?: boolean;
  /** Width in points while it is not collapsed. Defaults to `SIDEBAR_WIDTH.open`; a flat one is as wide as its parent. */
  width?: number;
  glassMaterial?: GlassMaterial;
  /** What a screen reader says of the sidebar as a whole; each item says its own label and badge. */
  accessibilityLabel?: string;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** What stays over the list, `header`, and under it, `footer`, while the list scrolls. */
  children?: unknown;
}

interface GlassSidebarState {
  /** The sections that are folded. */
  folded: ReadonlySet<string>;
  /** The item the pill is on: the chosen one, which it travels to when an item is tapped. */
  pillId?: string;
}

/**
 * The places of an app in a column at the side of a wide window: sections of items, one of which
 * is chosen and lies under a glass pill. It is as high as its parent, and its list scrolls where
 * it is higher. On a narrow screen the same sidebar goes into a
 * `GlassOverlay placement="left" transition="slide"`, and comes when it is asked for.
 *
 *     <GlassSidebar sections={SECTIONS} selectedId={this.state.page} onSelect={this.onPage}>
 *       <slotted slot="header"><label value="Mail" /></slotted>
 *     </GlassSidebar>
 */
export class GlassSidebar extends StatefulComponent<GlassSidebarViewModel, GlassSidebarState> {
  state: GlassSidebarState = { folded: new Set() };

  private readonly themeSource = new GlassThemeSource(this);

  onViewModelUpdate(): void {
    // A choice the owner made itself, or the one a tap already sent the pill to.
    if (this.state.pillId !== this.viewModel.selectedId) {
      this.state = { ...this.state, pillId: this.viewModel.selectedId };
    }
  }

  onRender(): void {
    const { collapsed, flat, width, glassMaterial, accessibilityLabel } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    if (flat) {
      <view key="flat" width="100%" flexGrow={1} flexShrink={1} flexDirection="column" accessibilityLabel={accessibilityLabel}>
        {this.renderContent(theme)}
      </view>;
      return;
    }
    <LiquidGlass
      {...GlassMaterials.pane}
      key="glass"
      width={collapsed ? SIDEBAR_WIDTH.collapsed : width ?? SIDEBAR_WIDTH.open}
      height="100%"
      borderRadius={radius.panel}
      glassTint={theme.surfaceTint}
      glassMaterial={glassMaterial}
      padding={PADDING}
      flexDirection="column"
      accessibilityLabel={accessibilityLabel}
    >
      {this.renderContent(theme)}
    </LiquidGlass>;
  }

  private renderContent(theme: GlassTheme): void {
    const collapsed = this.viewModel.collapsed === true;
    const layout = sidebarLayout(this.viewModel.sections, this.state.folded, collapsed);
    const chosen = sidebarPlaceOf(layout, this.state.pillId);
    <slot name="header" />;
    <scroll width="100%" flexGrow={1} flexShrink={1} flexBasis="auto" bounces={false}>
      {/* One parent for every item: the host moves the choice among those that share one. */}
      <view width="100%" height={layout.height}>
        {chosen !== undefined ? (
          <LiquidGlass
            key="pill"
            {...GlassMaterials.selection}
            position="absolute"
            left={0}
            top={chosen.top}
            width="100%"
            height={SIDEBAR_ITEM_HEIGHT}
            borderRadius={radius.row}
            glassTint={theme.selectionTint}
            opacity={chosen.item.enabled === false ? theme.disabledOpacity : 1}
          />
        ) : undefined}
        {layout.sections.forEach(place => this.renderSection(place, collapsed, theme))}
      </view>
    </scroll>;
    <slot name="footer" />;
  }

  private renderSection(place: GlassSidebarSectionPlace, collapsed: boolean, theme: GlassTheme): void {
    const { section, top, folded, line, items } = place;
    if (line) {
      // In the middle of the space between the two sections.
      <view
        key={`line-${section.id}`}
        position="absolute"
        left={spacing.gap}
        right={spacing.gap}
        top={top - (spacing.cardGap + HAIRLINE) / 2}
        height={HAIRLINE}
        backgroundColor={theme.separator}
        touchEnabled={false}
      />;
    }
    if (section.title !== undefined && !collapsed) {
      <GlassSidebarTitle
        key={`title-${section.id}`}
        id={section.id}
        title={section.title}
        top={top}
        folded={section.foldable === true ? folded : undefined}
        theme={theme}
        onToggle={this.onToggle}
      />;
    }
    items.forEach(({ item, top: itemTop }) => {
      <GlassSidebarRow
        key={`item-${item.id}`}
        item={item}
        top={itemTop}
        folded={folded}
        collapsed={collapsed}
        selected={item.id === this.viewModel.selectedId}
        theme={theme}
        onSelect={this.onSelect}
      />;
    });
  }

  private onToggle = (id: string): void => {
    const folded = new Set(this.state.folded);
    if (!folded.delete(id)) {
      folded.add(id);
    }
    this.animate(GlassMotion.settle, () => this.setState({ folded }));
  };

  private onSelect = (id: string): void => {
    if (id !== this.viewModel.selectedId) {
      this.animate(GlassMotion.select, () => this.setState({ pillId: id }));
      this.viewModel.onSelect(id);
    }
  };
}

interface GlassSidebarTitleViewModel {
  id: string;
  title: string;
  top: number;
  /** Undefined for a title that folds nothing. */
  folded?: boolean;
  theme: GlassTheme;
  onToggle: (id: string) => void;
}

class GlassSidebarTitle extends Component<GlassSidebarTitleViewModel> {
  private onTap = (): void => this.viewModel.onToggle(this.viewModel.id);

  onRender(): void {
    const { title, top, folded, theme } = this.viewModel;
    const place = {
      position: 'absolute',
      left: 0,
      top,
      width: '100%',
      height: SIDEBAR_TITLE_HEIGHT,
      paddingLeft: spacing.tilePadding,
      paddingRight: spacing.tilePadding,
      flexDirection: 'row',
      alignItems: 'center',
      accessibilityLabel: title,
    } as const;
    if (folded === undefined) {
      <view key="title" {...place} accessibilityCategory="header">
        {this.renderTitle(title, theme)}
      </view>;
      return;
    }
    <GlassPressable key="button" {...place} borderRadius={radius.well} onTap={this.onTap}>
      {this.renderTitle(title, theme)}
      <GlassIcon name="chevronDown" size={CHEVRON_SIZE} color={theme.secondaryText} rotation={folded ? -Math.PI / 2 : 0} />
    </GlassPressable>;
  }

  private renderTitle(title: string, theme: GlassTheme): void {
    <label {...type.captionStrong} value={title} color={theme.secondaryText} numberOfLines={1} flexGrow={1} flexShrink={1} />;
  }
}

interface GlassSidebarRowViewModel {
  item: GlassSidebarItem;
  top: number;
  folded: boolean;
  collapsed: boolean;
  selected: boolean;
  theme: GlassTheme;
  onSelect: (id: string) => void;
}

class GlassSidebarRow extends Component<GlassSidebarRowViewModel> {
  private readonly tooltip = new GlassTooltipTrigger(this, () =>
    this.viewModel.collapsed ? { text: this.viewModel.item.label, side: 'trailing' } : undefined,
  );

  private onTap = (): void => this.viewModel.onSelect(this.viewModel.item.id);

  onViewModelUpdate(): void {
    this.tooltip.changed();
  }

  onRender(): void {
    const { item, top, folded, collapsed, selected, theme } = this.viewModel;
    const { label, icon, badge } = item;
    const disabled = item.enabled === false;
    const color = selected ? theme.selectionText : theme.primaryText;
    const style = selected ? type.title : type.item;
    const opacity = disabled ? theme.disabledOpacity : 1;
    // No wrapper around the element: the items are children of one parent, which is what the
    // arrow keys move among.
    <GlassHoverScopeProvider value={this.tooltip}>
      <GlassPlatter
        flat={true}
        position="absolute"
        left={0}
        top={top}
        width="100%"
        height={SIDEBAR_ITEM_HEIGHT}
        borderRadius={radius.row}
        paddingLeft={collapsed ? 0 : spacing.tilePadding}
        paddingRight={collapsed ? 0 : spacing.tilePadding}
        flexDirection="row"
        alignItems="center"
        justifyContent={collapsed ? 'center' : 'flex-start'}
        opacity={folded ? 0 : 1}
        touchEnabled={!folded}
        accessibilityCategory="radio"
        accessibilityLabel={badge === undefined ? label : `${label}, ${badge}`}
        accessibilityStateSelected={selected}
        accessibilityStateDisabled={disabled || folded ? true : undefined}
        accessibilityNavigation={folded ? 'ignored' : undefined}
        onTap={disabled || folded ? undefined : this.onTap}
        {...this.tooltip.touch}
      >
        {icon !== undefined ? <GlassIcon key="icon" name={icon} size={ICON_SIZE} color={color} opacity={opacity} /> : undefined}
        {collapsed ? (
          icon === undefined ? (
            <label key="initial" {...style} value={label.charAt(0)} color={color} opacity={opacity} />
          ) : undefined
        ) : (
          <label
            key="label"
            {...style}
            value={label}
            color={color}
            opacity={opacity}
            numberOfLines={1}
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            marginLeft={icon === undefined ? 0 : spacing.gap}
          />
        )}
        {badge === undefined ? undefined : collapsed ? (
          <view
            key="dot"
            position="absolute"
            right={spacing.gap}
            top={spacing.gap}
            width={DOT_SIZE}
            height={DOT_SIZE}
            borderRadius={pillRadius(DOT_SIZE)}
            backgroundColor={theme.accent}
            touchEnabled={false}
          />
        ) : (
          <label key="badge" font={type.label.font} value={badge} color={selected ? theme.selectionText : theme.secondaryText} opacity={opacity} marginLeft={spacing.gap} />
        )}
      </GlassPlatter>
    </GlassHoverScopeProvider>;
  }
}
