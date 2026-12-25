import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage } from '../play/PlayStage';
import { HoldPlay } from './HoldPlay';
import { RingPlay } from './RingPlay';
import { SlantPlay } from './SlantPlay';
import { TimePlay } from './TimePlay';

/** Sites as pieces of acrylic, and four ways to hang them. */
export class SitesScreen extends PlayStage {
  protected readonly title = '网站墙';
  protected readonly tabs = [
    { label: '斜墙', hint: '上下拖，点一块拿到面前' },
    { label: '环廊', hint: '站在一圈网站中间，左右拖' },
    { label: '时光', hint: '往左拖，一版一版翻回去' },
    { label: '手里', hint: '拖着转，看边和厚度；点一下换一块' },
  ];

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <SlantPlay key="slant" {...viewModel} />;
        return;
      case 1:
        <RingPlay key="ring" {...viewModel} />;
        return;
      case 2:
        <TimePlay key="time" {...viewModel} />;
        return;
      default:
        <HoldPlay key="hold" {...viewModel} />;
    }
  }
}
