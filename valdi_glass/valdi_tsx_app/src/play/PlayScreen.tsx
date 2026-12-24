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
import { BloomPlay } from './BloomPlay';
import { EdgePlay } from './EdgePlay';
import { IslandPlay } from './IslandPlay';
import { LensPlay } from './LensPlay';
import { PullPlay } from './PullPlay';
import { TwinPlay } from './TwinPlay';

export interface PlayScreenViewModel {
  safeAreaTop?: number;
  safeAreaBottom?: number;
}

interface PlayScreenState {
  width: number;
  height: number;
  play: number;
  dark: boolean;
  slow: boolean;
}

const PLAYS: readonly { label: string; hint: string }[] = [
  { label: '贴边', hint: '把右边那颗球拽出来，扔到另一边；点一下分出三滴' },
  { label: '绽放', hint: '按住任意一处不放，滑向一瓣，松手' },
  { label: '看穿', hint: '绿字是译文，黄字是解释；拖动镜片，靠近会融在一起' },
  { label: '下拉', hint: '按住页面往下拉，扯断那一滴再松手' },
  { label: '小岛', hint: '点底下的按钮多做一件事；点岛，点岛边的水滴' },
  { label: '分合', hint: '把回答往下扯成两份，再推回去' },
];
const COLUMN_WIDTH = 430;
const BODY_HEIGHT = 68;
const SLOWNESS = 4;

/**
 * Six ways to handle liquid glass, away from any composer: each has one gesture and its own page.
 *
 * @Component
 */
export class PlayScreen extends StatefulComponent<PlayScreenViewModel, PlayScreenState> {
  state: PlayScreenState = { width: 0, height: 0, play: 0, dark: true, slow: false };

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
              title="六种手感"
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
                labels={PLAYS.map(({ label }) => label)}
                selectedIndex={play}
                onChange={this.onPlay}
                accessibilityLabel="玩法"
              />
              <label value={PLAYS[play].hint} font={systemFont(12)} color={palette.ink} marginTop={7} textAlign="center" />
            </LiquidHeader>
          </OpticalView>
        </layout>
        <GlassFocusRing />
      </view>
    </GlassThemeProvider>;
  }

  private renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <EdgePlay key="edge" {...viewModel} />;
        return;
      case 1:
        <BloomPlay key="bloom" {...viewModel} />;
        return;
      case 2:
        <LensPlay key="lens" {...viewModel} />;
        return;
      case 3:
        <PullPlay key="pull" {...viewModel} />;
        return;
      case 4:
        <IslandPlay key="island" {...viewModel} />;
        return;
      default:
        <TwinPlay key="twin" {...viewModel} />;
    }
  }
}
