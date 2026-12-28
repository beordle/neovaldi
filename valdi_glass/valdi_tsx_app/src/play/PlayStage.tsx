import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { OpticalView } from 'glass_kit/src/GlassSurface';
import { systemFont } from 'valdi_core/src/SystemFont';
import { ChatPalette } from '../chat/ChatPalette';
import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { LIQUID_PAGE_START, LiquidPage, LiquidPageFrame, LiquidPageHeader, LiquidPageState } from '../liquid/LiquidPage';
import { liquidSurfaces } from '../liquid/LiquidSurface';

interface PlayStageState extends LiquidPageState {
  play: number;
}

const BODY_HEIGHT = 68;

/** One of the ways a stage has, by the name on its tab and what to do with it. */
export interface PlayTab {
  label: string;
  hint: string;
}

/** A screen of a few things to play with, one at a time, on the gallery's wallpaper under one header. */
export abstract class PlayStage extends LiquidPage<PlayStageState> {
  state: PlayStageState = { ...LIQUID_PAGE_START, play: 0 };

  protected abstract readonly title: string;
  protected abstract readonly tabs: readonly PlayTab[];
  protected abstract renderPlay(play: number, viewModel: LiquidDropsViewModel): void;

  protected readonly onPlay = (play: number): void => this.setState({ play });

  protected header(): LiquidPageHeader {
    return { title: this.title, bodyHeight: BODY_HEIGHT };
  }

  protected renderPage({ stage, palette, slowness }: LiquidPageFrame): void {
    this.renderPlay(this.state.play, { stage, palette, surfaces: liquidSurfaces('glass', palette), slowness });
    <OpticalView key="header" compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
      {this.renderHeader()}
    </OpticalView>;
  }

  protected renderTrials(palette: ChatPalette): void {
    const { play } = this.state;
    <GlassSegmentedControl
      labels={this.tabs.map(({ label }) => label)}
      selectedIndex={play}
      onChange={this.onPlay}
      accessibilityLabel="玩法"
    />;
    <label value={this.tabs[play].hint} font={systemFont(12)} color={palette.ink} marginTop={7} textAlign="center" />;
  }
}
