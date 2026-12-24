import { anchorOfTap, GlassAnchor } from 'glass_kit/src/GlassAnchor';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';
import { DateSelectionSource } from '../stores/DateSelectionStore';
import { PullMenuSource } from '../stores/PullMenuStore';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;
/** Height of the unread badge, a circle for one digit: the title's line box. */
const BADGE_SIZE = type.title.height;

export interface PickerTriggersViewModel {
  onOpenDatePicker: () => void;
  /** Opens the pull-down menu under the card that was tapped. */
  onOpenPullMenu: (anchor: GlassAnchor) => void;
}

/** Two cards opening the calendar and the pull-down menu; each shows the overlay's current choice. */
export class PickerTriggersExhibit extends Component<PickerTriggersViewModel> {
  private readonly themeSource = new GlassThemeSource(this);
  private readonly dateSource = new DateSelectionSource(this);
  private readonly pullMenuSource = new PullMenuSource(this);
  /** The size of the card that opens the menu, which the menu hangs from. */
  private menuCard = { width: 0, height: height.tile };

  private onMenuCardLayout = (frame: ElementFrame): void => {
    this.menuCard = { width: frame.width, height: frame.height };
  };

  private onTapMenuCard = (event: TouchEvent): void => {
    this.viewModel.onOpenPullMenu(anchorOfTap(event, this.menuCard));
  };

  onRender(): void {
    const { year, month, day } = this.dateSource.resolve();
    const { choice: menuChoice, badgeCount } = this.pullMenuSource.resolve();
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText } = theme;
    <view flexDirection="row" height={height.tile}>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        marginRight={spacing.gap}
        flexDirection="column"
        justifyContent="center"
        onTap={this.viewModel.onOpenDatePicker}
      >
        <label {...type.title} value="DatePicker · 日历" color={primaryText} />
        <layout flexDirection="row" alignItems="center" height={type.caption.height}>
          <label {...type.caption} value={`${year}年${month}月${day}日`} color={theme.accentText} />
          <GlassIcon name="chevronDown" size={11} color={theme.accentText} marginLeft={2} />
        </layout>
      </ExhibitCard>
      <ExhibitCard
        material="tile"
        followsRefraction={false}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        height={height.tile}
        flexDirection="column"
        justifyContent="center"
        onLayout={this.onMenuCardLayout}
        onTap={this.onTapMenuCard}
      >
        <layout flexDirection="row" alignItems="center" height={type.title.height}>
          <label {...type.title} value="Menu · 下拉菜单" color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
          {badgeCount > 0 ? (
            <view
              minWidth={BADGE_SIZE}
              height={BADGE_SIZE}
              borderRadius={BADGE_SIZE / 2}
              marginLeft={spacing.rowGap}
              paddingLeft={5}
              paddingRight={5}
              backgroundColor={theme.destructive}
              justifyContent="center"
              alignItems="center"
            >
              <label {...type.captionStrong} value={`${badgeCount}`} textAlign="center" color={theme.onDestructive} />
            </view>
          ) : undefined}
        </layout>
        <layout flexDirection="row" alignItems="center" height={type.caption.height}>
          <label {...type.caption} value={menuChoice} color={secondaryText} />
          <GlassIcon name="chevronDown" size={11} color={secondaryText} marginLeft={2} />
        </layout>
      </ExhibitCard>
    </view>;
  }
}
