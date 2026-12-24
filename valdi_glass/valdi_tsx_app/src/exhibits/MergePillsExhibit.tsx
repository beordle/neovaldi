import { GLASS_JFA_SHAPES } from 'glass_kit/src/GlassAttributes';
import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { DragGesture, DragRelease, DragSample } from 'glass_kit/src/GlassDrag';
import { rubberBandClamp } from 'glass_kit/src/GlassGeometry';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { JfaGlass, LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';

const { type } = GLASS_METRICS;

/** Gap between the two pills while fused and while apart, in points. */
const MERGED_GAP = 6;
const SPLIT_GAP = 44;
/** The pills never quite touch, however far they are pushed together. */
const MIN_GAP = 1;
/** A drag released with the gap below this, or flicked below it, fuses the pills. */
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
  mergeBloom: number;   // 0..1 light pulse while a finger is on the right pill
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
  /** How long the star stays lit after a tap. */
  private readonly starPulse = new GlassTask(this);

  // The right pill drags the gap, being the one that moves. A drag is released with the same snap a tap gives.
  private readonly drag = new DragGesture(this, {
    begins: 'move',
    axis: 'horizontal',
    settle: GlassMotion.bouncy,
    onPress: pressed => this.onPress(pressed),
    onBegin: () => {
      this.dragBaseGap = this.state.merged ? MERGED_GAP : SPLIT_GAP;
    },
    onMove: sample => this.onDragMove(sample),
    onEnd: release => this.onDragEnd(release),
  });

  protected memoryKey(): string {
    return 'mergePills';
  }

  protected restingState(): Partial<MergePillsState> {
    return { mergeBloom: 0, starPulse: 0, mergeDragGap: -1, mergeDragging: false };
  }

  /** The pills light up while a finger is on the right one, whether it goes on to drag or lifts as a tap. */
  private onPress(pressed: boolean): void {
    if (pressed) {
      this.animateSpring({ mergeBloom: 1.0 }, GlassMotion.press);
    } else if (this.state.mergeBloom !== 0) {
      this.animateSpring({ mergeBloom: 0 }, GlassMotion.release);
    }
  }

  /** The gap follows the finger between fused and apart, and stretches past either. */
  private onDragMove(sample: DragSample): void {
    const gap = rubberBandClamp(this.dragBaseGap + sample.deltaX, MERGED_GAP, SPLIT_GAP);
    this.setState({ mergeDragging: true, mergeDragGap: Math.max(MIN_GAP, gap) });
  }

  private onDragEnd(release: DragRelease): void {
    const gap = this.state.mergeDragGap;
    this.setState({
      mergeDragging: false,
      mergeDragGap: -1,
      mergeBloom: 0,
      merged: gap >= 0 ? gap + release.flickX < SNAP_THRESHOLD_GAP : this.state.merged,
    });
  }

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
    this.starPulse.after(STAR_PULSE_MS, () => {
      this.animateSpring({ starPulse: 0.0 }, GlassMotion.bouncy);
    });
  };

  onRender(): void {
    const s = this.state;
    const { primaryText, controlTint } = this.themeSource.resolve();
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
        glassTint={controlTint}
        refractStrength={16 + s.mergeBloom * 10}
        edrSpecularGain={1.45 + s.mergeBloom * 1.3}
        mergeGroup={1}
        glassMaterial={activeMaterial}
        justifyContent="center"
        alignItems="center"
        marginRight={gap}
        touchAreaExtensionTop={8}
        touchAreaExtensionBottom={8}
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
        glassTint={controlTint}
        refractStrength={16 + s.mergeBloom * 10}
        edrSpecularGain={1.45 + s.mergeBloom * 1.3}
        mergeGroup={1}
        glassMaterial={activeMaterial}
        justifyContent="center"
        alignItems="center"
        marginRight={14}
        touchAreaExtensionTop={8}
        touchAreaExtensionBottom={8}
        {...this.drag.handlers}
        accessibilityLabel={s.merged ? '拉断液桥' : '吸附融合'}
        onTap={this.onToggleMerge}
      >
        <GlassIcon name="swap" size={24} color={primaryText} />
      </LiquidGlass>
      <JfaGlass
        width={starSize}
        height={starSize}
        marginLeft={(70 - starSize) * 0.5}
        jfaShapeKind={GLASS_JFA_SHAPES.star}
        glassBlurRadius={Math.max(0.2, 1.15 - pulse * 0.65)}
        bevelWidth={14 + pulse * 6}
        refractStrength={14 + pulse * 14}
        rimIntensity={1.15 + pulse * 0.55}
        edrSpecularGain={1.45 + pulse * 1.35}
        // A silhouette holds no text to be called by.
        accessibilityLabel={this.viewModel.onToggleSheet === undefined ? '星形玻璃' : '星形玻璃 · 材质面板'}
        onTap={this.onTapStar}
      />
    </view>;
  }
}
