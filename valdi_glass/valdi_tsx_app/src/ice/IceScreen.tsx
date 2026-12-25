import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage, PlayTab } from '../play/PlayStage';
import { Backdrop, IcePlay } from './IcePlay';

const BACKDROPS: readonly (PlayTab & { backdrop: Backdrop })[] = [
  { backdrop: 'poster', label: '图文', hint: '字和图形还在，只是隔着一层冰' },
  { backdrop: 'aurora', label: '极光', hint: '按住天空拖动，光幕会被手指牵过来' },
  { backdrop: 'gradient', label: '渐变', hint: '最普通的渐变背景，盖一层冰就有了质感' },
  { backdrop: 'picture', label: '照片', hint: '换成你自己的图，冰会照样长上去' },
];

/**
 * Any background, turned to ice: each tab is another one under the same sheet.
 *
 * @Component
 */
export class IceScreen extends PlayStage {
  protected readonly title = '冰面';
  protected readonly tabs = BACKDROPS;

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    const { backdrop } = BACKDROPS[play];
    <IcePlay key={backdrop} {...viewModel} backdrop={backdrop} />;
  }
}
