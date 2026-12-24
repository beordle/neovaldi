import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { DragGesture, DragRelease, DragSample } from 'glass_kit/src/GlassDrag';
import { clamp, rubberBandClamp } from 'glass_kit/src/GlassGeometry';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { radius, spacing, type } = GLASS_METRICS;

/** Row offset with the trailing actions fully revealed, in points. */
const REVEALED_OFFSET = -128;
/** A release past this offset, or flicked past it, leaves the actions revealed. */
const REVEAL_THRESHOLD = -52;

/** How far the row goes on to the left as it is archived. */
const ARCHIVED_TRAVEL = 240;

export interface SwipeRowViewModel extends ExhibitViewModel {
  showUndoToast: (message: string, undo?: () => void) => void;
}

interface SwipeRowState {
  swipeOffset: number; // 0 (closed) .. REVEALED_OFFSET
  swipePinned: boolean;
  archived: boolean;
}

/** List row that slides left to reveal trailing action pills. */
export class SwipeRowExhibit extends Exhibit<SwipeRowViewModel, SwipeRowState> {
  state: SwipeRowState = { swipeOffset: 0, swipePinned: false, archived: false };

  private dragBaseX = 0;

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    // Either way along the row: closed, a pull to the right stretches it, which says it has an
    // edge there, and the page it sits in scrolls the other way, so no touch is kept from it.
    axis: 'horizontal',
    onBegin: () => {
      this.dragBaseX = this.state.swipeOffset;
    },
    onMove: sample => this.onDragMove(sample),
    onEnd: release => this.onDragEnd(release),
  });

  protected memoryKey(): string {
    return 'swipeRow';
  }

  protected restingState(): Partial<SwipeRowState> {
    return { swipeOffset: this.snapOffset() };
  }

  /** Where the row rests when let go at its present offset, `flick` points further along its way. */
  private snapOffset(flick = 0): number {
    return this.state.swipeOffset + flick < REVEAL_THRESHOLD ? REVEALED_OFFSET : 0;
  }

  /** The row follows the finger between closed and revealed, and stretches past either. */
  private onDragMove(sample: DragSample): void {
    this.setState({ swipeOffset: rubberBandClamp(this.dragBaseX + sample.deltaX, REVEALED_OFFSET, 0) });
  }

  private onDragEnd(release: DragRelease): void {
    this.setState({ swipeOffset: this.snapOffset(release.flickX) });
  }

  private onTogglePinned = (): void => {
    this.animateSpring({ swipePinned: !this.state.swipePinned, swipeOffset: 0 });
  };

  private onArchive = (): void => {
    this.animateSpring({ swipeOffset: 0, archived: true });
    this.viewModel.showUndoToast('已归档 1 条消息', this.onUnarchive);
  };

  private onUnarchive = (): void => {
    this.restoreState({ archived: false });
  };

  private onToggleRevealed = (): void => {
    this.animateSpring({ swipeOffset: this.state.swipeOffset < -40 ? 0 : REVEALED_OFFSET });
  };

  onRender(): void {
    const s = this.state;
    const { primaryText, secondaryText, accent, onAccent, warning, onWarning, warningTint, onWarningTint, destructiveTint, onDestructiveTint } =
      this.themeSource.resolve();
    <view width="100%" height={72} marginBottom={spacing.gap}>
      {/* Trailing action pills under the row. They stay mounted so they fade as the row closes. */}
      <view
        position="absolute"
        opacity={clamp(s.swipeOffset / REVEAL_THRESHOLD, 0, 1)}
        touchEnabled={s.swipeOffset < -2 && !s.archived}
        right={0}
        top={4}
        width={122}
        height={64}
        flexDirection="row"
        alignItems="center"
        justifyContent="flex-end"
      >
        <LiquidGlass
          {...GlassMaterials.chip}
          width={56}
          height={62}
          marginRight={spacing.rowGap}
          borderRadius={radius.tile}
          glassTint={warningTint}
          justifyContent="center"
          alignItems="center"
          onTap={this.onTogglePinned}
        >
          <label {...type.labelStrong} value={s.swipePinned ? '取消' : '置顶'} textAlign="center" color={onWarningTint} width={48} />
        </LiquidGlass>
        <LiquidGlass
          {...GlassMaterials.chip}
          width={56}
          height={62}
          borderRadius={radius.tile}
          glassTint={destructiveTint}
          justifyContent="center"
          alignItems="center"
          onTap={this.onArchive}
        >
          <label {...type.labelStrong} value="归档" textAlign="center" color={onDestructiveTint} width={48} />
        </LiquidGlass>
      </view>
      {/* What is left in the row's place, so that it can be had back after the undo toast is gone. */}
      <view
        position="absolute"
        left={0}
        top={0}
        width="100%"
        height="100%"
        justifyContent="center"
        alignItems="center"
        opacity={s.archived ? 1 : 0}
        touchEnabled={s.archived}
        accessibilityNavigation={s.archived ? undefined : 'ignored'}
      >
        <GlassPillButton label="移回已归档的消息" onTap={this.onUnarchive} />
      </view>
      {/* The row itself */}
      <ExhibitCard
        material="row"
        position="absolute"
        left={0}
        top={0}
        translationX={s.archived ? -ARCHIVED_TRAVEL : s.swipeOffset}
        opacity={s.archived ? 0 : 1}
        touchEnabled={!s.archived}
        accessibilityNavigation={s.archived ? 'ignored' : undefined}
        width="100%"
        height={72}
        flexDirection="row"
        alignItems="center"
        {...this.drag.handlers}
      >
        <view
          width={42}
          height={42}
          borderRadius={pillRadius(42)}
          backgroundColor={s.swipePinned ? warning : accent}
          justifyContent="center"
          alignItems="center"
          marginRight={12}
        >
          <GlassIcon name={s.swipePinned ? 'star' : 'mail'} size={22} color={s.swipePinned ? onWarning : onAccent} />
        </view>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} justifyContent="center">
          <layout flexDirection="row" alignItems="center" height={type.title.height}>
            {s.swipePinned ? <GlassIcon name="star" size={17} color={primaryText} marginRight={4} /> : undefined}
            <label
              {...type.title}
              value={s.swipePinned ? '已置顶 · swipeActions 列表行' : 'SwiftUI.swipeActions 列表行'}
              color={primaryText}
              flexShrink={1}
            />
          </layout>
          <label {...type.caption} value="向左滑动露出「置顶 / 归档」液态胶囊" color={secondaryText} />
        </view>
        <GlassPillButton
          label={s.swipeOffset < -40 ? '收起' : '滑'}
          icon={s.swipeOffset < -40 ? undefined : 'arrowLeft'}
          onTap={this.onToggleRevealed}
        />
      </ExhibitCard>
    </view>;
  }
}
