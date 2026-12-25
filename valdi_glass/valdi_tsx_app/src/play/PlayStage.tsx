import { GlassFocusRing } from 'glass_kit/src/GlassFocusRing';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { MeshGradient, OpticalView } from 'glass_kit/src/GlassSurface';
import { GlassThemeProvider, GlassThemeStore } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemFont } from 'valdi_core/src/SystemFont';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { chatPalette } from '../chat/ChatPalette';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { HEADER_HEIGHT, LiquidHeader } from '../liquid/LiquidHeader';
import { liquidSurfaces } from '../liquid/LiquidSurface';

export interface PlayStageViewModel {
  safeAreaTop?: number;
  safeAreaBottom?: number;
}

interface PlayStageState {
  width: number;
  height: number;
  play: number;
  dark: boolean;
  slow: boolean;
}

const COLUMN_WIDTH = 430;
const BODY_HEIGHT = 68;
const SLOWNESS = 4;

/** One of the ways a stage has, by the name on its tab and what to do with it. */
export interface PlayTab {
  label: string;
  hint: string;
}

/** A screen of a few things to play with, one at a time, on the gallery's wallpaper under one header. */
export abstract class PlayStage extends StatefulComponent<PlayStageViewModel, PlayStageState> {
  state: PlayStageState = { width: 0, height: 0, play: 0, dark: true, slow: false };

  protected abstract readonly title: string;
  protected abstract readonly tabs: readonly PlayTab[];
  protected abstract renderPlay(play: number, viewModel: LiquidDropsViewModel): void;

  private readonly themeStore = new GlassThemeStore(chatPalette(true).theme);

  private onRootLayout = (frame: ElementFrame): void => {
    if (frame.width !== this.state.width || frame.height !== this.state.height) {
      this.setState({ width: frame.width, height: frame.height });
    }
  };
  private onPlay = (play: number): void => this.setState({ play });
  private onToggleSlow = (): void => this.setState({ slow: !this.state.slow });
  private onToggleDark = (): void => {
    const dark = !this.state.dark;
    this.setState({ dark });
    this.themeStore.set(chatPalette(dark).theme);
  };

  onRender(): void {
    const { width, height, play, dark, slow } = this.state;
    const palette = chatPalette(dark);
    const top = Math.max(12, (this.viewModel?.safeAreaTop ?? 0) + 6);
    <GlassThemeProvider value={this.themeStore}>
      <view width="100%" height="100%" alignItems="center" onLayout={this.onRootLayout}>
        <MeshGradient
          compositorLayer="background"
          position="absolute"
          left={0}
          top={0}
          width="100%"
          height="100%"
          meshColors={palette.theme.wallpaper}
        />
        <layout width="100%" maxWidth={COLUMN_WIDTH} height="100%">
          {width > 0 && height > 0
            ? this.renderPlay(play, {
                stage: {
                  width: Math.min(width, COLUMN_WIDTH),
                  height,
                  outset: Math.max(0, (width - COLUMN_WIDTH) / 2),
                  bottomInset: this.viewModel?.safeAreaBottom ?? 0,
                  keyboardInset: 0,
                  top: top + HEADER_HEIGHT + BODY_HEIGHT,
                },
                palette,
                surfaces: liquidSurfaces('glass', palette),
                slowness: slow ? SLOWNESS : 1,
              })
            : undefined}
          <OpticalView key="header" compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
            <LiquidHeader
              title={this.title}
              top={top}
              palette={palette}
              dark={dark}
              slow={slow}
              onToggleDark={this.onToggleDark}
              onToggleSlow={this.onToggleSlow}
              open={true}
              bodyHeight={BODY_HEIGHT}
            >
              <GlassSegmentedControl
                labels={this.tabs.map(({ label }) => label)}
                selectedIndex={play}
                onChange={this.onPlay}
                accessibilityLabel="玩法"
              />
              <label value={this.tabs[play].hint} font={systemFont(12)} color={palette.ink} marginTop={7} textAlign="center" />
            </LiquidHeader>
          </OpticalView>
        </layout>
        <GlassFocusRing />
      </view>
    </GlassThemeProvider>;
  }
}
