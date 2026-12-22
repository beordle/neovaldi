import { Component } from 'valdi_core/src/Component';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { GlassMotion } from './GlassMotion';
import { GlassPressable } from './GlassPressable';
import { LiquidGlass } from './GlassSurface';
import { GlassTheme } from './GlassTheme';

const BAR_HEIGHT = 48;
const BAR_PADDING = 4;
const LENS_HEIGHT = 38;
const BADGE_SIZE = 5;
const BADGE_COLOR = '#FF453A';

export interface GlassTabBarItem {
  label: string;
  /** Glyph shown before the label while the bar is minimized. */
  glyph?: string;
  /** Shows an unread dot while the tab is not selected. */
  badged?: boolean;
}

export interface GlassTabBarViewModel {
  items: GlassTabBarItem[];
  selectedIndex: number;
  onChange: (index: number) => void;
  theme: GlassTheme;
  /** Collapses the bar to a single pill showing the selected tab. */
  minimized?: boolean;
  /** Called when the minimized pill is tapped. */
  onExpand?: () => void;
  /** Glass surfaces sharing a merge group fuse into one liquid shape when close. */
  mergeGroup?: number;
  materialFlags?: number;
}

/**
 * A floating glass tab bar. A glass lens slides to the selected tab.
 *
 * Fills the width of its parent; tabs share that width equally.
 */
export class GlassTabBar extends Component<GlassTabBarViewModel> {
  onRender(): void {
    const { items, selectedIndex, theme, minimized, mergeGroup, materialFlags } = this.viewModel;
    const selected = items[selectedIndex];
    if (!selected) {
      // Nothing to show: no items, or a selection outside them.
      return;
    }

    <LiquidGlass
      height={BAR_HEIGHT}
      borderRadius={BAR_HEIGHT / 2}
      glassBlurRadius={1.45}
      glassTint={theme.chromeTint}
      bevelWidth={10}
      refractStrength={10}
      rimIntensity={0.85}
      mergeGroup={mergeGroup}
      materialFlags={materialFlags}
      padding={BAR_PADDING}
      justifyContent="center"
    >
      {minimized ? (
        <LiquidGlass
          height={LENS_HEIGHT}
          borderRadius={LENS_HEIGHT / 2}
          glassBlurRadius={0.28}
          glassTint={theme.selectionTint}
          bevelWidth={6}
          refractStrength={8}
          rimIntensity={0.92}
          justifyContent="center"
          accessibilityCategory="button"
          accessibilityLabel={selected.label}
          onTap={this.onExpand}
        >
          <label
            value={`${selected.glyph ?? ''} ${selected.label}`.trim()}
            font={systemBoldFont(12)}
            textAlign="center"
            color={theme.primaryText}
            height={18}
          />
        </LiquidGlass>
      ) : (
        <layout flexDirection="row" height={LENS_HEIGHT}>
          <LiquidGlass
            position="absolute"
            left={`${(selectedIndex * 100) / items.length}%`}
            top={0}
            width={`${100 / items.length}%`}
            height={LENS_HEIGHT}
            borderRadius={LENS_HEIGHT / 2}
            glassBlurRadius={0.75}
            glassTint={theme.isLight ? 'rgba(255,255,255,0.86)' : 'rgba(255,255,255,0.24)'}
            bevelWidth={6}
            refractStrength={9}
            rimIntensity={0.95}
            edrSpecularGain={1.55}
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
