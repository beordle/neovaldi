import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { systemFont } from 'valdi_core/src/SystemFont';
import { ChatPalette } from '../chat/ChatPalette';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { LIQUID_PAGE_START, LiquidPage, LiquidPageFrame, LiquidPageHeader, LiquidPageState } from '../liquid/LiquidPage';
import { liquidSurfaces } from '../liquid/LiquidSurface';
import { BloomPlay } from './BloomPlay';
import { EdgePlay } from './EdgePlay';
import { IslandPlay } from './IslandPlay';
import { LensPlay } from './LensPlay';
import { PullPlay } from './PullPlay';
import { TwinPlay } from './TwinPlay';

interface PlayScreenState extends LiquidPageState {
  play: number;
}

const PLAYS: readonly { label: string; hint: string }[] = [
  { label: '贴边', hint: '把右边那颗球拽出来，扔到另一边；点一下分出三滴' },
  { label: '绽放', hint: '按住任意一处不放，滑向一瓣，松手' },
  { label: '看穿', hint: '绿字是译文，黄字是解释；拖动镜片，靠近会融在一起' },
  { label: '下拉', hint: '按住页面往下拉，扯断那一滴再松手' },
  { label: '小岛', hint: '点底下的按钮多做一件事；点岛，点岛边的水滴' },
  { label: '分合', hint: '把回答往下扯成两份，再推回去' },
];
const BODY_HEIGHT = 68;

/**
 * Six ways to handle liquid glass, away from any composer: each has one gesture and its own page.
 *
 * @Component
 */
export class PlayScreen extends LiquidPage<PlayScreenState> {
  state: PlayScreenState = { ...LIQUID_PAGE_START, play: 0 };

  private onPlay = (play: number): void => this.setState({ play });

  protected header(): LiquidPageHeader {
    return { title: '六种手感', bodyHeight: BODY_HEIGHT };
  }

  protected renderPage({ stage, palette, slowness }: LiquidPageFrame): void {
    if (stage !== undefined) {
      this.renderPlay(this.state.play, { stage, palette, surfaces: liquidSurfaces('glass', palette), slowness });
    }
    <OpticalView key="header" compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
      {this.renderHeader()}
    </OpticalView>;
  }

  protected renderTrials(palette: ChatPalette): void {
    const { play } = this.state;
    <GlassSegmentedControl
      labels={PLAYS.map(({ label }) => label)}
      selectedIndex={play}
      onChange={this.onPlay}
      accessibilityLabel="玩法"
    />;
    <label value={PLAYS[play].hint} font={systemFont(12)} color={palette.ink} marginTop={7} textAlign="center" />;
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
