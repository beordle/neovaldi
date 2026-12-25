import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage, PlayTab } from '../play/PlayStage';
import { CutPlay } from './CutPlay';
import { FibrePlay } from './FibrePlay';
import { LeapPlay } from './LeapPlay';
import { SplitPlay } from './SplitPlay';

const PLAYS: readonly PlayTab[] = [
  { label: '光纤', hint: '拖上面那滴，把光路弯过来；点「传」再送一次' },
  { label: '切割', hint: '手指从上往下划过玻璃，切口会从白热慢慢变红、熄灭' },
  { label: '分光', hint: '拖动水滴，让白光擦着它的边过去' },
  { label: '隔空', hint: '把上面那块玻璃拖近，别碰到' },
];

/**
 * Light and liquid glass: the light is traced through the glasses of every frame by the laws of
 * optics, so it bends, stays in, is split and gets over as they are moved.
 *
 * @Component
 */
export class LightScreen extends PlayStage {
  protected readonly title = '光与玻璃';
  protected readonly tabs = PLAYS;

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <FibrePlay key="fibre" {...viewModel} />;
        return;
      case 1:
        <CutPlay key="cut" {...viewModel} />;
        return;
      case 2:
        <SplitPlay key="split" {...viewModel} />;
        return;
      default:
        <LeapPlay key="leap" {...viewModel} />;
    }
  }
}
