import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { radius, spacing, type } = GLASS_METRICS;

const HEADER_HEIGHT = type.title.height + type.caption.height;
const DETAIL_ROW_HEIGHT = 34;
const CLOSED_HEIGHT = spacing.cardPadding * 2 + HEADER_HEIGHT;
/** Open, the card adds a gap, the two detail rows and the gap between them. */
const OPEN_HEIGHT = CLOSED_HEIGHT + spacing.cardPadding + DETAIL_ROW_HEIGHT * 2 + spacing.rowGap;

interface DisclosureState {
  disclosureOpen: boolean;
}

/** Accordion card that springs open to show two detail rows. */
export class DisclosureExhibit extends Exhibit<ExhibitViewModel, DisclosureState> {
  state: DisclosureState = { disclosureOpen: false };

  protected memoryKey(): string {
    return 'disclosure';
  }

  private onToggle = (): void => {
    this.animateSpring({ disclosureOpen: !this.state.disclosureOpen });
  };

  onRender(): void {
    const open = this.state.disclosureOpen;
    const { primaryText, secondaryText, controlFill, platterFill, positiveText, accentText } = this.themeSource.resolve();
    <ExhibitCard
      material="row"
      width="100%"
      height={open ? OPEN_HEIGHT : CLOSED_HEIGHT}
      marginBottom={spacing.gap}
      flexDirection="column"
      clipToBounds={true}
    >
      <GlassPressable
        flexDirection="row"
        alignItems="center"
        justifyContent="space-between"
        height={HEADER_HEIGHT}
        accessibilityValue={open ? '已展开' : '已收起'}
        onTap={this.onToggle}
      >
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={HEADER_HEIGHT} justifyContent="center">
          <label {...type.title} value="DisclosureGroup · 折叠面板" color={primaryText} />
          <label {...type.caption} value={open ? '点击收起光学高级参数' : '点击弹簧展开内部选项'} color={secondaryText} />
        </view>
        <view
          width={32}
          height={32}
          borderRadius={16}
          backgroundColor={controlFill}
          justifyContent="center"
          alignItems="center"
        >
          <GlassIcon name="chevronRight" size={18} color={primaryText} rotation={open ? Math.PI / 2 : 0} />
        </view>
      </GlassPressable>
      {/* The rows stay mounted, so that they fade as the card closes over them. */}
      <view
        flexDirection="column"
        marginTop={spacing.cardPadding}
        opacity={open ? 1 : 0}
        touchEnabled={open}
        accessibilityNavigation={open ? undefined : 'ignored'}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={DETAIL_ROW_HEIGHT} borderRadius={radius.inset} backgroundColor={platterFill} paddingLeft={spacing.tilePadding} paddingRight={spacing.tilePadding} marginBottom={spacing.rowGap}>
          <label {...type.label} value="光学色散折射" color={secondaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
          <label {...type.labelStrong} value="开启 · 3 通道微偏" textAlign="right" color={positiveText} width={140} />
        </view>
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={DETAIL_ROW_HEIGHT} borderRadius={radius.inset} backgroundColor={platterFill} paddingLeft={spacing.tilePadding} paddingRight={spacing.tilePadding}>
          <label {...type.label} value="TBDR 脏矩形裁剪" color={secondaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
          <label {...type.labelStrong} value="Vulkan 1.1 · 0 降级" textAlign="right" color={accentText} width={140} />
        </view>
      </view>
    </ExhibitCard>;
  }
}
