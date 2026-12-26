import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage } from '../play/PlayStage';
import { DriftPlay } from './DriftPlay';
import { FlowPlay } from './FlowPlay';
import { FocusPlay } from './FocusPlay';

/** Sites in shells of glass on a wall, and three ways to go over it. */
export class SitesScreen extends PlayStage {
  protected readonly title = '网站墙';
  protected readonly tabs = [
    { label: '焦点墙', hint: '随便拖，停在中间的会浮出来；再点一下拿近看' },
    { label: '流动墙', hint: '它自己会走，点一个拿到面前' },
    { label: '流体壳', hint: '整面墙只有一块玻璃，手指到哪它流到哪' },
  ];

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <FocusPlay key="focus" {...viewModel} />;
        return;
      case 1:
        <DriftPlay key="drift" {...viewModel} />;
        return;
      default:
        <FlowPlay key="flow" {...viewModel} />;
    }
  }
}
