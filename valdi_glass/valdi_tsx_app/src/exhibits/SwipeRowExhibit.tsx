import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { DRAG_ENDED, Exhibit, ExhibitViewModel, TouchPointEvent } from './Exhibit';

/** Row offset with the trailing actions fully revealed, in points. */
const REVEALED_OFFSET = -128;
/** How far the row may be dragged before it resists. */
const MAX_DRAG_OFFSET = -136;
/** A release past this offset leaves the actions revealed. */
const REVEAL_THRESHOLD = -52;
/** Fraction of the finger's travel the row follows past either end. */
const EDGE_RESISTANCE = 0.28;

export interface SwipeRowViewModel extends ExhibitViewModel {
  /** Colour of the row's avatar while it is not pinned. */
  accentColor: string;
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
    const { isLight, primaryText, subText, cardTint, liveRefract, activeMatFlags, cardBlur } = this.viewModel.t;
    <view width="100%" height={72} marginBottom={8}>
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
          width={56}
          height={62}
          marginRight={6}
          borderRadius={18}
          glassBlurRadius={1.2}
          glassTint="rgba(255,149,0,0.68)"
          bevelWidth={12}
          refractStrength={14}
          justifyContent="center"
          alignItems="center"
          onTap={this.onTogglePinned}
        >
          <label value={s.swipePinned ? '取消' : '置顶'} font={systemBoldFont(12)} textAlign="center" color="#FFFFFF" width={48} height={18} />
        </LiquidGlass>
        <LiquidGlass
          width={56}
          height={62}
          borderRadius={18}
          glassBlurRadius={1.2}
          glassTint="rgba(255,69,58,0.68)"
          bevelWidth={12}
          refractStrength={14}
          justifyContent="center"
          alignItems="center"
          onTap={this.onArchive}
        >
          <label value="归档" font={systemBoldFont(12)} textAlign="center" color="#FFFFFF" width={48} height={18} />
        </LiquidGlass>
      </view>
      {/* The row itself */}
      <LiquidGlass
        position="absolute"
        left={0}
        top={0}
        translationX={s.swipeOffset}
        width="100%"
        height={72}
        borderRadius={22}
        glassBlurRadius={cardBlur}
        glassTint={cardTint}
        bevelWidth={18}
        refractStrength={liveRefract}
        rimIntensity={1.0}
        materialFlags={activeMatFlags}
        flexDirection="row"
        alignItems="center"
        paddingLeft={16}
        paddingRight={14}
        onTouchStart={this.onTouchStart}
        onDrag={this.onDrag}
        onTouchEnd={this.onTouchEnd}
      >
        <view
          width={42}
          height={42}
          borderRadius={21}
          backgroundColor={s.swipePinned ? '#FF9500' : this.viewModel.accentColor}
          justifyContent="center"
          alignItems="center"
          marginRight={12}
        >
          <label value={s.swipePinned ? '★' : '✉'} font={systemBoldFont(18)} textAlign="center" color="#FFFFFF" width={26} height={22} />
        </view>
        <view flexDirection="column" flexGrow={1} flexShrink={1} flexBasis={0} height={44} justifyContent="center">
          <label
            value={s.swipePinned ? '★ 已置顶 · swipeActions 列表行' : 'SwiftUI.swipeActions 列表行'}
            font={systemBoldFont(14)}
            color={primaryText}
            height={20}
          />
          <label value="向左滑动露出「置顶 / 归档」液态胶囊" font={systemFont(11)} color={subText} height={16} />
        </view>
        <GlassPressable
          width={56}
          height={28}
          borderRadius={14}
          backgroundColor={isLight ? 'rgba(0,0,0,0.08)' : 'rgba(255,255,255,0.16)'}
          justifyContent="center"
          alignItems="center"
          onTap={this.onToggleRevealed}
        >
          <label value={s.swipeOffset < -40 ? '收起' : '← 滑'} font={systemBoldFont(11)} textAlign="center" color={primaryText} width={48} height={16} />
        </GlassPressable>
      </LiquidGlass>
    </view>;
  }
}
