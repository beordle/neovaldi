import { HoloCard } from 'glass_kit/src/GlassEffects.generated';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { CARD_PICTURES } from '../packs/cardPictures';
import { CardFinish } from '../packs/Packs';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { spacing, type } = GLASS_METRICS;

const CARD = { width: 200, height: 280 };

const FINISHES: readonly { label: string; finish: CardFinish; image: string }[] = [
  { label: '极光', finish: 'aurora', image: CARD_PICTURES.groveRare },
  { label: '碎镜', finish: 'shatter', image: CARD_PICTURES.stormRare },
  { label: '星河', finish: 'galaxy', image: CARD_PICTURES.cosmosRare },
  { label: '黄金', finish: 'gold', image: CARD_PICTURES.emberRare },
  { label: '棱镜', finish: 'prism', image: CARD_PICTURES.tideRare },
];

interface HoloCardState {
  selected: number;
}

/** An effect package that goes by touch and tilt, `effects/holo_card`: it follows both without a render. */
export class HoloCardExhibit extends Exhibit<ExhibitViewModel, HoloCardState> {
  state: HoloCardState = { selected: 1 };

  protected memoryKey(): string {
    return 'holo-card';
  }

  private onSelect = (selected: number): void => {
    this.setState({ selected });
  };

  onRender(): void {
    const { selected } = this.state;
    const { primaryText, secondaryText } = this.themeSource.resolve();
    const { finish, image } = FINISHES[selected];
    <ExhibitCard material="card" width="100%" marginTop={spacing.cardGap} flexDirection="column">
      <label {...type.title} value="Effect · 全息卡片" color={primaryText} marginBottom={spacing.gap} />
      <GlassSegmentedControl labels={FINISHES.map(({ label }) => label)} selectedIndex={selected} onChange={this.onSelect} accessibilityLabel="工艺" />
      <view width="100%" alignItems="center" marginTop={spacing.gap}>
        <HoloCard {...CARD} borderRadius={10} image={image} finish={finish} shine={1} />
      </view>
      <label {...type.caption} value="手指在卡上移动，或倾斜手机，反光会跟着跑" color={secondaryText} marginTop={spacing.gap} textAlign="center" width="100%" />
    </ExhibitCard>;
  }
}
