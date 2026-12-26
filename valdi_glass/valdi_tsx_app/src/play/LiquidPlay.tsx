import { OpticalView } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { LiquidDrops, LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { Rect } from '../liquid/LiquidGeometry';

/** One way to handle glass, with a page of its own under it: the page is drawn first, and the glass bends it. */
export abstract class LiquidPlay<State extends object, ViewModel extends LiquidDropsViewModel = LiquidDropsViewModel> extends LiquidDrops<State, ViewModel> {
  protected abstract renderPage(): void;
  protected abstract renderGlass(): void;

  onRender(): void {
    <layout key="page" position="absolute" left={0} top={0} width="100%" height="100%">
      {this.renderPage()}
    </layout>;
    <OpticalView key="glass" compositorLayer="overlay" position="absolute" left={0} top={0} width="100%" height="100%">
      {this.renderGlass()}
    </OpticalView>;
  }

  /** A paragraph on a plain card. */
  protected renderCard(key: string, rect: Rect, title: string, text: string): void {
    const { palette } = this.viewModel;
    <view key={key} position="absolute" {...rect} borderRadius={22} backgroundColor={palette.ground} touchEnabled={false}>
      <layout padding={16}>
        <label value={title} font={systemBoldFont(17)} color={palette.ink} />
        <label value={text} font={systemFont(15)} color={palette.dimInk} numberOfLines={0} marginTop={6} />
      </layout>
    </view>;
  }
}
