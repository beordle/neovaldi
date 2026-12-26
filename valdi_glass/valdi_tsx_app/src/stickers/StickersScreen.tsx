import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage } from '../play/PlayStage';
import { PackWallPlay } from './PackWallPlay';
import { PeelPlay } from './PeelPlay';
import { PuzzlePlay } from './PuzzlePlay';
import { ShakePlay } from './ShakePlay';

/** Blown-up packs of puffy stickers, and what there is to do with what is in them. */
export class StickersScreen extends PlayStage {
  protected readonly title = '泡泡贴纸';
  protected readonly tabs = [
    { label: '卡包墙', hint: '任意一张图都能变成卡包，点一包拿起来' },
    { label: '摇一摇', hint: '按住卡包左右摇，贴纸会蹦出来' },
    { label: '拼贴', hint: '把下面的贴纸拖回自己的凹槽' },
    { label: '揭贴纸', hint: '从边上揭起一张，贴到网页上' },
  ];

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <PackWallPlay key="wall" {...viewModel} />;
        return;
      case 1:
        <ShakePlay key="shake" {...viewModel} />;
        return;
      case 2:
        <PuzzlePlay key="puzzle" {...viewModel} />;
        return;
      default:
        <PeelPlay key="peel" {...viewModel} />;
    }
  }
}
