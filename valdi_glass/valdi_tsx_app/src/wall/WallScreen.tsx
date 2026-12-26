import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage } from '../play/PlayStage';
import { BlocksPlay } from './BlocksPlay';
import { FilingsPlay } from './FilingsPlay';
import { PhotoPlay } from './PhotoPlay';
import { RecordPlay } from './RecordPlay';

/** Things that a finger draws as a magnet does. */
export class WallScreen extends PlayStage {
  protected readonly title = '磁力墙';
  protected readonly tabs = [
    { label: '唱片墙', hint: '手指划过去会吸起来，点一张来听' },
    { label: '照片流', hint: '左右拖，每张都会“咔”地停住' },
    { label: '铁屑', hint: '拖动磁铁；点一下换极' },
    { label: '拼接', hint: '把四步拼成一条流程' },
  ];

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <RecordPlay key="records" {...viewModel} />;
        return;
      case 1:
        <PhotoPlay key="photos" {...viewModel} />;
        return;
      case 2:
        <FilingsPlay key="filings" {...viewModel} />;
        return;
      default:
        <BlocksPlay key="blocks" {...viewModel} />;
    }
  }
}
