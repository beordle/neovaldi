import { LiquidDropsViewModel } from '../liquid/LiquidDrops';
import { PlayStage } from '../play/PlayStage';
import { CabinetPlay } from './CabinetPlay';
import { TreasurePlay } from './TreasurePlay';
import { BADGES, CRYSTALS, GEM, MEMBER_CARD } from './Treasures';

const CARDS = [MEMBER_CARD];
const GEMS = [GEM];

/** Things worth keeping: each with a thickness, a back, and a material that says how rare it is. */
export class TreasuresScreen extends PlayStage {
  protected readonly title = '藏品';
  protected readonly tabs = [
    { label: '藏品柜', hint: '点一件拿出来，拖着转' },
    { label: '水晶', hint: '拖着转，看光穿过玻璃；下面换材质' },
    { label: '徽章', hint: '点一下翻到背面；下面换材质' },
    { label: '黑卡', hint: '点一下翻到背面；下面换材质' },
    { label: '宝石', hint: '拖着转看火彩；下面换材质' },
  ];

  protected renderPlay(play: number, viewModel: LiquidDropsViewModel): void {
    switch (play) {
      case 0:
        <CabinetPlay key="cabinet" {...viewModel} />;
        return;
      case 1:
        <TreasurePlay key="crystal" {...viewModel} treasures={CRYSTALS} rank={0} />;
        return;
      case 2:
        <TreasurePlay key="badge" {...viewModel} treasures={BADGES} rank={2} />;
        return;
      case 3:
        <TreasurePlay key="card" {...viewModel} treasures={CARDS} rank={2} />;
        return;
      default:
        <TreasurePlay key="gem" {...viewModel} treasures={GEMS} rank={0} />;
    }
  }
}
