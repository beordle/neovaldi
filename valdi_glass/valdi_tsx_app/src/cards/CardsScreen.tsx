import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage } from '../play/PlayStage';
import { AlbumPlay } from './AlbumPlay';
import { FinishPlay } from './FinishPlay';
import { HandPlay } from './HandPlay';
import { PackPlay } from './PackPlay';

/** Eight cards under eight kinds of holographic foil, and the packs they come in. */
export class CardsScreen extends PlayStage {
  protected readonly title = '炫光卡包';
  protected readonly tabs = [
    { label: '拆包', hint: '沿封口从左往右撕开，再一张张翻' },
    { label: '箔面', hint: '按住卡片左右晃，光会跟着走' },
    { label: '手牌', hint: '手指划过去挑一张，往上抽出来' },
    { label: '卡册', hint: '八种箔面一起看；点一张拿近' },
  ];

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <PackPlay key="pack" {...viewModel} />;
        return;
      case 1:
        <FinishPlay key="finish" {...viewModel} />;
        return;
      case 2:
        <HandPlay key="hand" {...viewModel} />;
        return;
      default:
        <AlbumPlay key="album" {...viewModel} />;
    }
  }
}
