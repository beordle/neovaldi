import { GlassAction } from 'glass_kit/src/GlassAction';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassListRow, LIST_ROW_HEIGHT } from 'glass_kit/src/GlassListRow';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassSwipeSide } from 'glass_kit/src/GlassSwipe';
import { GlassSwipeRow } from 'glass_kit/src/GlassSwipeRow';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { radius, spacing } = GLASS_METRICS;
const ROW_HEIGHT = LIST_ROW_HEIGHT.double;

/** How far the row goes on to the left as it is archived. */
const ARCHIVED_TRAVEL = 240;

export interface SwipeRowViewModel extends ExhibitViewModel {
  showUndoToast: (message: string, undo?: () => void) => void;
}

interface SwipeRowState {
  revealed?: GlassSwipeSide;
  pinned: boolean;
  archived: boolean;
}

/** A list row with actions under it: two on its trailing side, the outer one of which a full swipe runs. */
export class SwipeRowExhibit extends Exhibit<SwipeRowViewModel, SwipeRowState> {
  state: SwipeRowState = { pinned: false, archived: false };

  protected memoryKey(): string {
    return 'swipeRow';
  }

  private onReveal = (revealed: GlassSwipeSide | undefined): void => {
    this.setState({ revealed });
  };

  private onToggleRevealed = (): void => {
    this.setState({ revealed: this.state.revealed === undefined ? 'trailing' : undefined });
  };

  private onTogglePinned = (): void => {
    this.animateSpring({ pinned: !this.state.pinned });
  };

  private onArchive = (): void => {
    this.animateSpring({ archived: true });
    this.viewModel.showUndoToast('已归档 1 条消息', this.onUnarchive);
  };

  private onUnarchive = (): void => {
    this.restoreState({ archived: false });
  };

  onRender(): void {
    const { revealed, pinned, archived } = this.state;
    const actions: GlassAction[] = [
      { title: '归档', icon: 'archive', role: 'destructive', onTap: this.onArchive },
      { title: pinned ? '取消' : '置顶', icon: 'star', role: 'warning', onTap: this.onTogglePinned },
    ];
    <view width="100%" height={ROW_HEIGHT} marginBottom={spacing.gap}>
      {/* What is left in the row's place, so that it can be had back after the undo toast is gone. */}
      <view
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        justifyContent="center"
        alignItems="center"
        opacity={archived ? 1 : 0}
        touchEnabled={archived}
        accessibilityNavigation={archived ? undefined : 'ignored'}
      >
        <GlassPillButton label="移回已归档的消息" onTap={this.onUnarchive} />
      </view>
      <ExhibitCard
        material="row"
        padding={0}
        width="100%"
        height={ROW_HEIGHT}
        translationX={archived ? -ARCHIVED_TRAVEL : 0}
        opacity={archived ? 0 : 1}
        touchEnabled={!archived}
        accessibilityNavigation={archived ? 'ignored' : undefined}
      >
        <view width="100%" height="100%" borderRadius={radius.card} slowClipping={true}>
          <GlassSwipeRow trailing={actions} fullSwipe={true} revealed={revealed} onReveal={this.onReveal} closeLabel="收起">
            <GlassListRow
              title={pinned ? '已置顶 · 列表行' : 'GlassSwipeRow 列表行'}
              subtitle="向左滑动露出操作，滑到底直接归档"
              icon={pinned ? 'star' : 'mail'}
              iconRole={pinned ? 'warning' : 'accent'}
            >
              <GlassPillButton
                label={revealed === undefined ? '滑' : '收起'}
                icon={revealed === undefined ? 'arrowLeft' : undefined}
                onTap={this.onToggleRevealed}
              />
            </GlassListRow>
          </GlassSwipeRow>
        </view>
      </ExhibitCard>
    </view>;
  }
}
