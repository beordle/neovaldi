import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { GlassMaterial } from './GlassAttributes';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GlassMaterials } from './GlassMaterials';
import { GLASS_CONTROL_SIZES, GLASS_METRICS, pillRadius, touchExtension } from './GlassMetrics';
import { GlassMotion } from './GlassMotion';
import { GlassPressable } from './GlassPressable';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const { height: BAR_HEIGHT, padding: BAR_PADDING, lens: LENS_HEIGHT } = GLASS_CONTROL_SIZES.tabBar;
/** The touch area of a tab reaches this far above and below it, making it the smallest touch target high. */
const TOUCH_EXTENSION = touchExtension(LENS_HEIGHT);
const BADGE_SIZE = 5;
const ICON_SIZE = 14;
const ICON_GAP = GLASS_METRICS.space(1);

export interface GlassTabBarItem {
  label: string;
  /** Icon shown before the label while the bar is minimized, and in the open bar when it `showsIcons`. */
  icon?: GlassIconName;
  /** Shows an unread dot while the tab is not selected. */
  badged?: boolean;
  /** False leaves the tab in the bar and takes it out of use: dimmed, and deaf to taps. Defaults to true. */
  enabled?: boolean;
}

export interface GlassTabBarViewModel {
  items: GlassTabBarItem[];
  selectedIndex: number;
  /**
   * Called when a tab is tapped. Only the bar's own lens travels on a spring: what the owner
   * does in answer, such as showing another page, is not part of that motion.
   */
  onChange: (index: number) => void;
  /** Called when the selected tab is tapped again, which goes back to the root of its page. */
  onReselect?: (index: number) => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** What a screen reader says of the bar as a whole; each tab says its own label. */
  accessibilityLabel?: string;
  /**
   * Shows each tab's icon before its label in the open bar too, as the minimized pill does.
   * Defaults to false: the open bar is labels only.
   */
  showsIcons?: boolean;
  /** Collapses the bar to a single pill showing the selected tab. Change it inside `animate` to have the bar close over its tabs. */
  minimized?: boolean;
  /** Called when the minimized pill is tapped. */
  onExpand?: () => void;
  /** Glass surfaces sharing a merge group fuse into one liquid shape when close. */
  mergeGroup?: number;
  /** Material tier of the bar's glass. Defaults to `liquid`. */
  glassMaterial?: GlassMaterial;
}

/**
 * A floating glass tab bar. A glass lens slides to the selected tab.
 *
 * Fills the width of its parent; tabs share that width equally.
 */
interface GlassTabBarState {
  /** The tab the lens is on: the selected one, which the lens travels to when a tab is tapped. */
  lensIndex: number;
  /** Width of the row of tabs while the bar is open; 0 until it is known. */
  openWidth: number;
}

export class GlassTabBar extends StatefulComponent<GlassTabBarViewModel, GlassTabBarState> {
  state: GlassTabBarState = { lensIndex: 0, openWidth: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  onViewModelUpdate(): void {
    // A selection the owner made itself, or the one a tap already sent the lens to.
    if (this.state.lensIndex !== this.viewModel.selectedIndex) {
      this.state = { ...this.state, lensIndex: this.viewModel.selectedIndex };
    }
  }

  onRender(): void {
    const { items, minimized, mergeGroup, glassMaterial } = this.viewModel;
    const { lensIndex: selectedIndex, openWidth } = this.state;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const selected = items[selectedIndex];
    if (!selected) {
      // Nothing to show: no items, or a selection outside them.
      return;
    }

    <LiquidGlass
      {...GlassMaterials.chrome}
      height={BAR_HEIGHT}
      borderRadius={pillRadius(BAR_HEIGHT)}
      glassTint={theme.chromeTint}
      mergeGroup={mergeGroup}
      glassMaterial={glassMaterial}
      padding={BAR_PADDING}
      justifyContent="center"
      accessibilityLabel={this.viewModel.accessibilityLabel}
    >
      <layout flexDirection="row" height={LENS_HEIGHT} onLayout={this.onRowLayout}>
        {/* One lens for both shapes of the bar: on a tab, or grown over the whole of the minimized one. */}
        <LiquidGlass
          {...GlassMaterials.selection}
          // Over all of the bar it is a lens rather than frosted, so the bar's own glass shows through.
          glassMode={minimized ? 'lens' : GlassMaterials.selection.glassMode}
          glassBlurRadius={minimized ? GlassMaterials.lens.glassBlurRadius : GlassMaterials.selection.glassBlurRadius}
          position="absolute"
          left={minimized ? 0 : `${(selectedIndex * 100) / items.length}%`}
          top={0}
          width={minimized ? '100%' : `${100 / items.length}%`}
          height={LENS_HEIGHT}
          borderRadius={pillRadius(LENS_HEIGHT)}
          glassTint={theme.selectionTint}
          justifyContent="center"
          touchAreaExtensionTop={TOUCH_EXTENSION}
          touchAreaExtensionBottom={TOUCH_EXTENSION}
          // To the ends of the bar: its padding is not a place a tap can miss in.
          touchAreaExtensionLeft={BAR_PADDING}
          touchAreaExtensionRight={BAR_PADDING}
          accessibilityCategory={minimized ? 'button' : undefined}
          accessibilityLabel={minimized ? selected.label : undefined}
          onTap={minimized ? this.onExpand : undefined}
        >
          <view
            flexDirection="row"
            justifyContent="center"
            alignItems="center"
            opacity={minimized ? 1 : 0}
            touchEnabled={false}
            accessibilityNavigation="ignored"
          >
            {selected.icon !== undefined ? (
              <GlassIcon name={selected.icon} size={ICON_SIZE} color={theme.selectionText} marginRight={ICON_GAP} />
            ) : undefined}
            <label {...GLASS_METRICS.type.labelStrong} value={selected.label} color={theme.selectionText} />
          </view>
        </LiquidGlass>
        {/* The tabs stay where they are as the bar closes over them, and fade. */}
        <view
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          opacity={minimized ? 0 : 1}
          touchEnabled={!minimized}
          accessibilityNavigation={minimized ? 'ignored' : undefined}
        >
          <layout
            flexDirection="row"
            position="absolute"
            top={0}
            height="100%"
            {...(minimized && openWidth > 0
              ? { left: '50%', width: openWidth, marginLeft: -openWidth / 2 }
              : { left: 0, width: '100%', marginLeft: 0 })}
          >
            {items.forEach((item, index) => {
              <GlassTab
                key={`tab-${index}`}
                index={index}
                item={item}
                selected={index === selectedIndex}
                first={index === 0}
                last={index === items.length - 1}
                showsIcon={this.viewModel.showsIcons === true}
                theme={theme}
                onSelect={this.onSelect}
              />;
            })}
          </layout>
        </view>
      </layout>
    </LiquidGlass>;
  }

  private onRowLayout = (frame: ElementFrame): void => {
    if (this.viewModel.minimized !== true && frame.width !== this.state.openWidth) {
      this.setState({ openWidth: frame.width });
    }
  };

  private onSelect = (index: number): void => {
    if (index === this.viewModel.selectedIndex) {
      this.viewModel.onReselect?.(index);
      return;
    }
    this.animate(GlassMotion.select, () => {
      this.setState({ lensIndex: index });
    });
    this.viewModel.onChange(index);
  };

  private onExpand = (): void => {
    this.animate(GlassMotion.open, () => {
      this.viewModel.onExpand?.();
    });
  };
}

interface GlassTabViewModel {
  index: number;
  item: GlassTabBarItem;
  selected: boolean;
  /** Whether the tab is at an end of the bar, where its touch area reaches the bar's edge. */
  first: boolean;
  last: boolean;
  showsIcon: boolean;
  theme: GlassTheme;
  onSelect: (index: number) => void;
}

class GlassTab extends Component<GlassTabViewModel> {
  onRender(): void {
    const { item, selected, first, last, showsIcon, theme } = this.viewModel;
    const color = selected ? theme.selectionText : theme.secondaryText;
    const style = selected ? GLASS_METRICS.type.labelStrong : GLASS_METRICS.type.label;
    <GlassPressable
      flexGrow={1}
      flexShrink={1}
      flexBasis={0}
      height={LENS_HEIGHT}
      justifyContent="center"
      touchAreaExtensionTop={TOUCH_EXTENSION}
      touchAreaExtensionBottom={TOUCH_EXTENSION}
      touchAreaExtensionLeft={first ? BAR_PADDING : undefined}
      touchAreaExtensionRight={last ? BAR_PADDING : undefined}
      // One of several, of which one is chosen: with keyboard focus on a tab, the host moves it
      // to the next on the arrows and chooses that one.
      accessibilityCategory="radio"
      accessibilityLabel={item.label}
      accessibilityStateSelected={selected}
      enabled={item.enabled}
      onTap={this.onTap}
    >
      {showsIcon && item.icon !== undefined ? (
        <layout flexDirection="row" justifyContent="center" alignItems="center">
          <GlassIcon name={item.icon} size={ICON_SIZE} color={color} marginRight={ICON_GAP} />
          <label {...style} value={item.label} color={color} />
        </layout>
      ) : (
        <label {...style} value={item.label} textAlign="center" color={color} />
      )}
      {item.badged && !selected ? (
        <view
          position="absolute"
          right={5}
          top={5}
          width={BADGE_SIZE}
          height={BADGE_SIZE}
          borderRadius={BADGE_SIZE / 2}
          backgroundColor={theme.destructive}
        />
      ) : undefined}
    </GlassPressable>;
  }

  private onTap = (): void => {
    this.viewModel.onSelect(this.viewModel.index);
  };
}
