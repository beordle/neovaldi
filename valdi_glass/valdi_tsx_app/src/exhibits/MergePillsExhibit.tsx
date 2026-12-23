import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { JfaGlass, LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DRAG_ENDED, Exhibit, ExhibitViewModel, TouchPointEvent } from './Exhibit';

const { type } = GLASS_METRICS;

/** Gap between the two pills while fused and while apart, in points. */
const MERGED_GAP = 6;
const SPLIT_GAP = 44;
/** A drag released with the gap below this fuses the pills. */
const SNAP_THRESHOLD_GAP = 24;
/** How long the star stays swollen after a tap. */
const STAR_PULSE_MS = 140;

function mergeLabelFor(merged: boolean, mergeClicks: number): string {
  if (!merged) {
    return '点击吸附融合';
  }
  return mergeClicks > 0 ? `液态融合 · #${mergeClicks}` : '点击拉断液桥';
}

export interface MergePillsViewModel extends ExhibitViewModel {
  /** Toggles the material sheet, where the layout has one; the star then opens and closes it. */
  onToggleSheet?: () => void;
}

interface MergePillsState {
  merged: boolean;
  mergeClicks: number;
  mergeBloom: number;   // 0..1 light pulse while a finger is on the pills
  starPulse: number;    // 0..1 swell of the star after a tap
  mergeDragGap: number; // gap under the finger; negative while no drag is in progress
  mergeDragging: boolean;
}

/**
 * Two pills in one merge group that fuse into a droplet when close: drag the gap or tap to snap
 * it open and shut. The star next to them pulses when tapped and toggles the material sheet.
 */
export class MergePillsExhibit extends Exhibit<MergePillsViewModel, MergePillsState> {
  state: MergePillsState = {
    merged: true,
    mergeClicks: 0,
    mergeBloom: 0,
    starPulse: 0,
    mergeDragGap: -1,
    mergeDragging: false,
  };

  private dragBaseGap = MERGED_GAP;
  private starPulseTimer?: number;

  protected memoryKey(): string {
    return 'mergePills';
  }

  protected restingState(): Partial<MergePillsState> {
    return { mergeBloom: 0, starPulse: 0, mergeDragGap: -1, mergeDragging: false };
  }

  onDestroy(): void {
    clearTimeout(this.starPulseTimer);
    super.onDestroy();
  }

  private onTouchStart = (): void => {
    this.dragBaseGap = this.state.merged ? MERGED_GAP : SPLIT_GAP;
    this.animateSpring({ mergeBloom: 1.0 }, GlassMotion.select);
  };

  private onDrag = (e: TouchPointEvent): void => {
    if (e.state === DRAG_ENDED) {
      this.onTouchEnd();
      return;
    }
    const dx = e.deltaX ?? 0;
    let raw = this.dragBaseGap + dx;
    // Past either end the gap follows the finger with rubber-band resistance.
    if (raw > 52) {
      const over = raw - 52;
      raw = 52 + (1 - 1 / ((over * 0.55) / 40 + 1)) * 40;
    } else if (raw < 4) {
      const over = 4 - raw;
      raw = 4 - (1 - 1 / ((over * 0.55) / 12 + 1)) * 12;
    }
    this.setState({ mergeDragging: true, mergeDragGap: Math.max(1, raw) });
  };

  private onTouchEnd = (): void => {
    const gap = this.state.mergeDragGap;
    const nextMerged = gap >= 0 ? gap < SNAP_THRESHOLD_GAP : this.state.merged;
    this.animateSpring({
      mergeDragging: false,
      mergeDragGap: -1,
      mergeBloom: 0,
      merged: nextMerged,
    }, GlassMotion.bouncy);
  };

  private onToggleMerge = (): void => {
    this.animateSpring({
      merged: !this.state.merged,
      mergeClicks: this.state.mergeClicks + 1,
      mergeBloom: 0,
      mergeDragging: false,
      mergeDragGap: -1,
    }, GlassMotion.bouncy);
  };

  private onTapStar = (): void => {
    this.animateSpring({ starPulse: 1.0 }, GlassMotion.bouncy);
    this.viewModel.onToggleSheet?.();
    // A second tap restarts the pulse instead of letting the first timer cut it short.
    clearTimeout(this.starPulseTimer);
    this.starPulseTimer = setTimeout(() => {
      this.animateSpring({ starPulse: 0.0 }, GlassMotion.bouncy);
    }, STAR_PULSE_MS);
  };

  onRender(): void {
    const s = this.state;
    const { primaryText, controlFill } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const gap = s.mergeDragging && s.mergeDragGap >= 0 ? s.mergeDragGap : (s.merged ? MERGED_GAP : SPLIT_GAP);
    const pulse = Math.max(0, s.starPulse);
    const starSize = Math.max(58, Math.min(86, 70 + s.starPulse * 14));
    <view flexDirection="row" alignItems="center" height={86}>
      <LiquidGlass
        {...GlassMaterials.droplet}
        width={176}
        flexShrink={1}
        height={52}
        borderRadius={pillRadius(52)}
        glassTint={controlFill}
        refractStrength={16 + s.mergeBloom * 10}
        edrSpecularGain={1.45 + s.mergeBloom * 1.3}
        mergeGroup={1}
        glassMaterial={activeMaterial}
        justifyContent="center"
        alignItems="center"
        marginRight={gap}
        touchAreaExtensionTop={8}
        touchAreaExtensionBottom={8}
        onTouchStart={this.onTouchStart}
        onDrag={this.onDrag}
        onTouchEnd={this.onTouchEnd}
        accessibilityLabel={mergeLabelFor(s.merged, s.mergeClicks)}
        onTap={this.onToggleMerge}
      >
        <label {...type.title} value={mergeLabelFor(s.merged, s.mergeClicks)} textAlign="center" color={primaryText} width="100%" />
      </LiquidGlass>
      <LiquidGlass
        {...GlassMaterials.droplet}
        width={52}
        height={52}
        borderRadius={pillRadius(52)}
        glassTint={controlFill}
        refractStrength={16 + s.mergeBloom * 10}
        edrSpecularGain={1.45 + s.mergeBloom * 1.3}
        mergeGroup={1}
        glassMaterial={activeMaterial}
        justifyContent="center"
        alignItems="center"
        marginRight={14}
        touchAreaExtensionTop={8}
        touchAreaExtensionBottom={8}
        onTouchStart={this.onTouchStart}
        onDrag={this.onDrag}
        onTouchEnd={this.onTouchEnd}
        accessibilityLabel={s.merged ? '拉断液桥' : '吸附融合'}
        onTap={this.onToggleMerge}
      >
        <GlassIcon name="swap" size={24} color={primaryText} />
      </LiquidGlass>
      <JfaGlass
        width={starSize}
        height={starSize}
        marginLeft={(70 - starSize) * 0.5}
        jfaShapeKind={1}
        glassBlurRadius={Math.max(0.2, 1.15 - pulse * 0.65)}
        bevelWidth={14 + pulse * 6}
        refractStrength={14 + pulse * 14}
        rimIntensity={1.15 + pulse * 0.55}
        edrSpecularGain={1.45 + pulse * 1.35}
        onTap={this.onTapStar}
      />
    </view>;
  }
}
