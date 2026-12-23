import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { GlassMaterial } from './GlassAttributes';
import { GlassIcon, GlassIconName } from './GlassIcon';
import { GlassMaterials } from './GlassMaterials';
import { GlassMotion } from './GlassMotion';
import { GlassPressable } from './GlassPressable';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';
import { GlassThemeSource } from './GlassThemeProvider';

const BAR_HEIGHT = 48;
const BAR_PADDING = 4;
const LENS_HEIGHT = 38;
/** The touch area of a tab reaches this far above and below it, making it 44pt high. */
const TOUCH_EXTENSION = (44 - LENS_HEIGHT) / 2;
const BADGE_SIZE = 5;
const BADGE_COLOR = '#FF453A';

export interface GlassTabBarItem {
  label: string;
  /** Icon shown before the label while the bar is minimized. */
  icon?: GlassIconName;
  /** Shows an unread dot while the tab is not selected. */
  badged?: boolean;
}

export interface GlassTabBarViewModel {
  items: GlassTabBarItem[];
  selectedIndex: number;
  onChange: (index: number) => void;
  /** Replaces the theme of the surrounding `GlassThemeProvider`. */
  theme?: GlassTheme;
  /** Collapses the bar to a single pill showing the selected tab. */
  minimized?: boolean;
  /** Called when the minimized pill is tapped. */
  onExpand?: () => void;
  /** Glass surfaces sharing a merge group fuse into one liquid shape when close. */
  mergeGroup?: number;
  /** Material tier of the bar's glass. Defaults to `liquid`. */
  material?: GlassMaterial;
}

/**
 * A floating glass tab bar. A glass lens slides to the selected tab.
 *
 * Fills the width of its parent; tabs share that width equally.
 */
export class GlassTabBar extends Component<GlassTabBarViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { items, selectedIndex, minimized, mergeGroup, material } = this.viewModel;
    const theme = this.themeSource.resolve(this.viewModel.theme);
    const selected = items[selectedIndex];
    if (!selected) {
      // Nothing to show: no items, or a selection outside them.
      return;
    }

    <LiquidGlass
      {...GlassMaterials.chrome}
      height={BAR_HEIGHT}
      borderRadius={BAR_HEIGHT / 2}
      glassTint={theme.chromeTint}
      mergeGroup={mergeGroup}
      glassMaterial={material}
      padding={BAR_PADDING}
      justifyContent="center"
    >
      {minimized ? (
        <LiquidGlass
          {...GlassMaterials.selection}
          // Clear rather than frosted, so the bar's own glass shows through the pill.
          glassBlurRadius={GlassMaterials.lens.glassBlurRadius}
          height={LENS_HEIGHT}
          borderRadius={LENS_HEIGHT / 2}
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
              <GlassIcon name={selected.icon} size={14} color={theme.primaryText} marginRight={4} />
            ) : undefined}
            <label value={selected.label} font={systemBoldFont(12)} color={theme.primaryText} height={18} />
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
            borderRadius={LENS_HEIGHT / 2}
            // Slightly denser than the theme's selection tint, to stand out against the bar's own glass.
            glassTint={theme.isLight ? 'rgba(255,255,255,0.86)' : 'rgba(255,255,255,0.24)'}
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
      this.viewModel.onChange(index);
    });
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
      onTap={this.onTap}
    >
      <label
        value={item.label}
        font={selected ? systemBoldFont(12) : systemFont(12)}
        textAlign="center"
        color={selected ? theme.primaryText : theme.secondaryText}
        height={16}
      />
      {item.badged && !selected ? (
        <view
          position="absolute"
          right={5}
          top={5}
          width={BADGE_SIZE}
          height={BADGE_SIZE}
          borderRadius={BADGE_SIZE / 2}
          backgroundColor={BADGE_COLOR}
        />
      ) : undefined}
    </GlassPressable>;
  }

  private onTap = (): void => {
    this.viewModel.onSelect(this.viewModel.index);
  };
}
