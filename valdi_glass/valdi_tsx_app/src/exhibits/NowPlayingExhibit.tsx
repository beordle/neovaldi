import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass, OpticalView } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { Exhibit, ExhibitViewModel } from './Exhibit';

export interface NowPlayingViewModel extends ExhibitViewModel {
  showActionToast: (message: string) => void;
}

interface NowPlayingState {
  isPlaying: boolean;
}

/** Mini player capsule, as a tab view's bottom accessory shows it. */
export class NowPlayingExhibit extends Exhibit<NowPlayingViewModel, NowPlayingState> {
  state: NowPlayingState = { isPlaying: true };

  protected memoryKey(): string {
    return 'nowPlaying';
  }

  private onTogglePlaying = (): void => {
    const playing = !this.state.isPlaying;
    this.setState({ isPlaying: playing });
    this.viewModel.showActionToast(playing ? '正在播放：Tahoe 26 Theme' : '播放已暂停');
  };

  onRender(): void {
    const s = this.state;
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    <LiquidGlass
      {...GlassMaterials.card}
      width="100%"
      height={62}
      borderRadius={31}
      glassTint={theme.chromeTint}
      glassMaterial={activeMaterial}
      flexDirection="row"
      alignItems="center"
      paddingLeft={10}
      paddingRight={12}
    >
      {/* Album art: its colours are the record's, not the theme's. */}
      <OpticalView
        width={42}
        height={42}
        borderRadius={21}
        backgroundColor="#FF5E62"
        backgroundColorEnd="#FF9966"
        gradAngle={45}
        justifyContent="center"
        alignItems="center"
        marginRight={12}
      >
        <GlassIcon name="music" size={22} color="#FFFFFF" />
      </OpticalView>
      <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={36} justifyContent="center">
        <label value="Tahoe 26 · Liquid Glass" font={systemBoldFont(13)} color={primaryText} height={18} />
        <label value={s.isPlaying ? '正在播放 · TabViewBottomAccessory' : '已暂停 · 点击右侧继续'} font={systemFont(11)} color={secondaryText} height={15} />
      </view>
      <GlassPressable
        width={38}
        height={38}
        borderRadius={19}
        backgroundColor={s.isPlaying ? theme.accent : theme.controlFill}
        justifyContent="center"
        alignItems="center"
        accessibilityLabel={s.isPlaying ? '暂停' : '播放'}
        onTap={this.onTogglePlaying}
      >
        <GlassIcon name={s.isPlaying ? 'pause' : 'play'} size={18} color={s.isPlaying ? theme.onAccent : primaryText} />
      </GlassPressable>
    </LiquidGlass>;
  }
}
