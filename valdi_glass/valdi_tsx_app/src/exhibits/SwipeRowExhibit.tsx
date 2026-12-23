import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DRAG_ENDED, Exhibit, ExhibitViewModel, TouchPointEvent } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { radius, spacing, type } = GLASS_METRICS;

/** Row offset with the trailing actions fully revealed, in points. */
const REVEALED_OFFSET = -128;
/** How far the row may be dragged before it resists. */
const MAX_DRAG_OFFSET = -136;
/** A release past this offset leaves the actions revealed. */
const REVEAL_THRESHOLD = -52;
/** Fraction of the finger's travel the row follows past either end. */
const EDGE_RESISTANCE = 0.28;

export interface SwipeRowViewModel extends ExhibitViewModel {
  showUndoToast: (message: string, undo?: () => void) => void;
}

interface SwipeRowState {
  swipeOffset: number; // 0 (closed) .. REVEALED_OFFSET
  swipeDragging: boolean;
  swipePinned: boolean;
}

/** List row that slides left to reveal trailing action pills. */
export class SwipeRowExhibit extends Exhibit<SwipeRowViewModel, SwipeRowState> {
  state: SwipeRowState = { swipeOffset: 0, swipeDragging: false, swipePinned: false };

  private dragBaseX = 0;

  protected memoryKey(): string {
    return 'swipeRow';
  }

  protected restingState(): Partial<SwipeRowState> {
    return { swipeOffset: this.snapOffset(), swipeDragging: false };
  }

  private snapOffset(): number {
    return this.state.swipeOffset < REVEAL_THRESHOLD ? REVEALED_OFFSET : 0;
  }

  private onTouchStart = (): void => {
    this.dragBaseX = this.state.swipeOffset;
    this.setState({ swipeDragging: true });
  };

  private onDrag = (e: TouchPointEvent): void => {
    if (e.state === DRAG_ENDED) {
      this.onTouchEnd();
      return;
    }
    const dx = e.deltaX ?? 0;
    let next = this.dragBaseX + dx;
    if (next > 0) next = next * EDGE_RESISTANCE;
    if (next < MAX_DRAG_OFFSET) next = MAX_DRAG_OFFSET + (next - MAX_DRAG_OFFSET) * EDGE_RESISTANCE;
    this.setState({ swipeDragging: true, swipeOffset: next });
  };

  private onTouchEnd = (): void => {
    if (!this.state.swipeDragging) return;
    this.animateSpring({ swipeOffset: this.snapOffset(), swipeDragging: false });
  };

  private onTogglePinned = (): void => {
    this.animateSpring({ swipePinned: !this.state.swipePinned, swipeOffset: 0 });
  };

  private onArchive = (): void => {
    this.animateSpring({ swipeOffset: 0 });
    this.viewModel.showUndoToast('已归档 1 条消息');
  };

  private onToggleRevealed = (): void => {
    this.animateSpring({ swipeOffset: this.state.swipeOffset < -40 ? 0 : REVEALED_OFFSET });
  };

  onRender(): void {
    const s = this.state;
    const { primaryText, secondaryText, accent, onAccent, warning, destructive, onStatus } = this.themeSource.resolve();
    <view width="100%" height={72} marginBottom={spacing.gap}>
      {/* Trailing action pills under the row. They stay mounted so they fade as the row closes. */}
      <view
        position="absolute"
        opacity={s.swipeOffset < -2 ? 1 : 0}
        touchEnabled={s.swipeOffset < -2}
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
          glassTint={withAlpha(warning, 0.68)}
          justifyContent="center"
          alignItems="center"
          onTap={this.onTogglePinned}
        >
          <label {...type.labelStrong} value={s.swipePinned ? '取消' : '置顶'} textAlign="center" color={onStatus} width={48} />
        </LiquidGlass>
        <LiquidGlass
          {...GlassMaterials.chip}
          width={56}
          height={62}
          borderRadius={radius.tile}
          glassTint={withAlpha(destructive, 0.68)}
          justifyContent="center"
          alignItems="center"
          onTap={this.onArchive}
        >
          <label {...type.labelStrong} value="归档" textAlign="center" color={onStatus} width={48} />
        </LiquidGlass>
      </view>
      {/* The row itself */}
      <ExhibitCard
        material="row"
        position="absolute"
        left={0}
        top={0}
        translationX={s.swipeOffset}
        width="100%"
        height={72}
        flexDirection="row"
        alignItems="center"
        onTouchStart={this.onTouchStart}
        onDrag={this.onDrag}
        onTouchEnd={this.onTouchEnd}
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
          <GlassIcon name={s.swipePinned ? 'star' : 'mail'} size={22} color={s.swipePinned ? onStatus : onAccent} />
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
