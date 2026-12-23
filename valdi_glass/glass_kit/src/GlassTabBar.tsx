import { Component, StatefulComponent } from 'valdi_core/src/Component';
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

export interface GlassTabBarItem {
  label: string;
  /** Icon shown before the label while the bar is minimized. */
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
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** What a screen reader says of the bar as a whole; each tab says its own label. */
  accessibilityLabel?: string;
  /** Collapses the bar to a single pill showing the selected tab. */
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
}

export class GlassTabBar extends StatefulComponent<GlassTabBarViewModel, GlassTabBarState> {
  state: GlassTabBarState = { lensIndex: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  onViewModelUpdate(): void {
    // A selection the owner made itself, or the one a tap already sent the lens to.
    if (this.state.lensIndex !== this.viewModel.selectedIndex) {
      this.state = { lensIndex: this.viewModel.selectedIndex };
    }
  }

  onRender(): void {
    const { items, minimized, mergeGroup, glassMaterial } = this.viewModel;
    const selectedIndex = this.state.lensIndex;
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
      {minimized ? (
        <LiquidGlass
          {...GlassMaterials.selection}
          // A lens rather than frosted, so the bar's own glass shows through the pill.
          glassMode="lens"
          glassBlurRadius={GlassMaterials.lens.glassBlurRadius}
          height={LENS_HEIGHT}
          borderRadius={pillRadius(LENS_HEIGHT)}
          glassTint={theme.selectionTint}
          justifyContent="center"
          touchAreaExtensionTop={TOUCH_EXTENSION}
          touchAreaExtensionBottom={TOUCH_EXTENSION}
          accessibilityCategory="button"
          accessibilityLabel={selected.label}
          onTap={this.onExpand}
        >
          <layout flexDirection="row" justifyContent="center" alignItems="center">
            {selected.icon !== undefined ? (
              <GlassIcon name={selected.icon} size={14} color={theme.selectionText} marginRight={4} />
            ) : undefined}
            <label {...GLASS_METRICS.type.labelStrong} value={selected.label} color={theme.selectionText} />
          </layout>
        </LiquidGlass>
      ) : (
        <layout flexDirection="row" height={LENS_HEIGHT}>
          <LiquidGlass
            {...GlassMaterials.selection}
            position="absolute"
            left={`${(selectedIndex * 100) / items.length}%`}
            top={0}
            width={`${100 / items.length}%`}
            height={LENS_HEIGHT}
            borderRadius={pillRadius(LENS_HEIGHT)}
            glassTint={theme.selectionTint}
          />
          {items.forEach((item, index) => {
            <GlassTab
              key={`tab-${index}`}
              index={index}
              item={item}
              selected={index === selectedIndex}
              theme={theme}
              onSelect={this.onSelect}
            />;
          })}
        </layout>
      )}
    </LiquidGlass>;
  }

  private onSelect = (index: number): void => {
    if (index === this.viewModel.selectedIndex) {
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
  theme: GlassTheme;
  onSelect: (index: number) => void;
}

class GlassTab extends Component<GlassTabViewModel> {
  onRender(): void {
    const { item, selected, theme } = this.viewModel;
    <GlassPressable
      flexGrow={1}
      flexShrink={1}
      flexBasis={0}
      height={LENS_HEIGHT}
      justifyContent="center"
      touchAreaExtensionTop={TOUCH_EXTENSION}
      touchAreaExtensionBottom={TOUCH_EXTENSION}
      accessibilityLabel={item.label}
      accessibilityStateSelected={selected}
      enabled={item.enabled}
      onTap={this.onTap}
    >
      <label
        {...(selected ? GLASS_METRICS.type.labelStrong : GLASS_METRICS.type.label)}
        value={item.label}
        textAlign="center"
        color={selected ? theme.selectionText : theme.secondaryText}
      />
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
