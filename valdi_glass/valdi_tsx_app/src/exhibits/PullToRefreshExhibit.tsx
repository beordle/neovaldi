import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { DragGesture, DragSample } from 'glass_kit/src/GlassDrag';
import { clamp, rubberBandClamp } from 'glass_kit/src/GlassGeometry';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassSpinner } from 'glass_kit/src/GlassSpinner';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;

/** Pull distance the droplet is held at while refreshing, in points. */
const REFRESHING_PULL = 54;
/** The pull follows the finger this far, and a release at or past it starts a refresh. */
const TRIGGER_PULL = 38;
/** The pull stretches toward this, never reaching it, however far the finger goes on. */
const MAX_PULL = 62;
const REFRESH_DURATION_MS = 900;

interface PullToRefreshState {
  ptrPullY: number; // 0..MAX_PULL
  ptrRefreshing: boolean;
  ptrCount: number;
}

/**
 * Pull to refresh: a droplet hangs from the top bar in the same merge group, stretches as the
 * card is pulled down, and breaks off once the pull is far enough.
 */
export class PullToRefreshExhibit extends Exhibit<ExhibitViewModel, PullToRefreshState> {
  state: PullToRefreshState = { ptrPullY: 0, ptrRefreshing: false, ptrCount: 0 };

  /** The length of a refresh. */
  private readonly refresh = new GlassTask(this);

  private readonly drag = new DragGesture(this, {
    begins: 'move',
    // Only a pull down does anything, and none does during a refresh: the page scrolls otherwise.
    direction: 'down',
    enabled: () => !this.state.ptrRefreshing,
    onMove: sample => this.onDragMove(sample),
    onEnd: () => this.onDragEnd(),
  });

  protected memoryKey(): string {
    return 'pullToRefresh';
  }

  protected restingState(): Partial<PullToRefreshState> {
    // A refresh cut short by leaving the page does not count and does not resume.
    return { ptrPullY: 0, ptrRefreshing: false };
  }

  private onStartRefresh = (): void => {
    if (this.state.ptrRefreshing) return;
    this.animate(GlassMotion.settle, () => this.startRefresh());
  };

  /** Holds the droplet open for the length of a refresh. Called inside an animation. */
  private startRefresh(): void {
    this.setState({ ptrPullY: REFRESHING_PULL, ptrRefreshing: true });
    this.refresh.after(REFRESH_DURATION_MS, () => {
      this.animateSpring({ ptrPullY: 0, ptrRefreshing: false, ptrCount: this.state.ptrCount + 1 });
    });
  }

  private onDragMove(sample: DragSample): void {
    if (this.state.ptrRefreshing) {
      // The droplet is held open by the running refresh.
      return;
    }
    const pull = rubberBandClamp(Math.max(0, sample.deltaY), 0, TRIGGER_PULL, MAX_PULL - TRIGGER_PULL);
    this.setState({ ptrPullY: pull });
  }

  /** Runs inside the settle animation: the droplet springs to where it is held, or back up. */
  private onDragEnd(): void {
    if (this.state.ptrRefreshing) {
      return;
    }
    if (this.state.ptrPullY >= TRIGGER_PULL) {
      this.startRefresh();
    } else {
      this.setState({ ptrPullY: 0 });
    }
  }

  onRender(): void {
    const s = this.state;
    const theme = this.themeSource.resolve();
    const { primaryText, secondaryText, surfaceTint } = theme;
    const { activeMaterial } = this.opticsSource.resolve();
    <view
      flexGrow={1}
      flexShrink={1}
      flexBasis={0}
      height={178}
      flexDirection="column"
      alignItems="center"
      {...this.drag.handlers}
    >
      {/* Top anchor bar */}
      <LiquidGlass
        {...GlassMaterials.chip}
        width="100%"
        height={34}
        borderRadius={pillRadius(34)}
        glassTint={surfaceTint}
        mergeGroup={3}
        glassMaterial={activeMaterial}
        justifyContent="center"
        alignItems="center"
      >
        <layout flexDirection="row" alignItems="center">
          {s.ptrRefreshing ? <GlassSpinner size={13} color={primaryText} marginRight={4} /> : undefined}
          <label {...type.captionStrong} value={s.ptrRefreshing ? '液态水滴刷新中…' : `refreshable · 已刷新 ${s.ptrCount} 次`} color={primaryText} />
        </layout>
      </LiquidGlass>
      {/* Hanging droplet; it leaves the bar's droplet once pulled far enough */}
      <LiquidGlass
        position="absolute"
        top={28}
        translationY={s.ptrPullY * 0.72}
        width={s.ptrRefreshing ? 36 : 30}
        height={s.ptrRefreshing ? 36 : 30}
        borderRadius={18}
        glassBlurRadius={0.6}
        glassTint={s.ptrRefreshing ? theme.positiveTint : theme.accentTint}
        bevelWidth={12}
        refractStrength={20}
        mergeGroup={3}
        justifyContent="center"
        alignItems="center"
      >
        {s.ptrRefreshing ? (
          <GlassSpinner size={17} color={theme.onPositiveTint} />
        ) : (
          // The arrow turns over as the pull nears where letting go refreshes.
          <GlassIcon name="arrowDown" size={17} color={theme.onAccentTint} rotation={Math.PI * clamp(s.ptrPullY / TRIGGER_PULL, 0, 1)} />
        )}
      </LiquidGlass>
      {/* Content card that is pulled down */}
      <ExhibitCard
        material="card"
        position="absolute"
        top={76}
        translationY={s.ptrPullY * 0.45}
        width="100%"
        height={100}
        flexDirection="column"
        justifyContent="center"
        alignItems="center"
        onTap={this.onStartRefresh}
      >
        <label {...type.title} value="下拉水滴拉断刷新" textAlign="center" color={primaryText} width={156} marginBottom={spacing.rowGap} />
        <label {...type.caption} value="向下拖拽或点击演示液桥" textAlign="center" color={secondaryText} width={156} marginBottom={spacing.gap} />
        <view width={86} height={height.pill} borderRadius={pillRadius(height.pill)} backgroundColor={theme.controlFill} flexDirection="row" justifyContent="center" alignItems="center">
          {s.ptrRefreshing ? undefined : <GlassIcon name="arrowDown" size={13} color={primaryText} marginRight={3} />}
          <label {...type.captionStrong} value={s.ptrRefreshing ? '加载中…' : '下拉演示'} color={primaryText} />
        </view>
      </ExhibitCard>
    </view>;
  }
}
