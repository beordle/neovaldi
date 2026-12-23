import { GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DRAG_ENDED, Exhibit, ExhibitViewModel, TouchPointEvent } from './Exhibit';
import { ExhibitCard } from './ExhibitCard';

const { height, spacing, type } = GLASS_METRICS;

/** Pull distance the droplet is held at while refreshing, in points. */
const REFRESHING_PULL = 54;
/** A release at or past this pull starts a refresh. */
const TRIGGER_PULL = 38;
const MAX_PULL = 62;
/** Fraction of the finger's travel the pull follows. */
const PULL_RESISTANCE = 0.65;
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

  private refreshTimer?: number;

  protected memoryKey(): string {
    return 'pullToRefresh';
  }

  protected restingState(): Partial<PullToRefreshState> {
    // A refresh cut short by leaving the page does not count and does not resume.
    return { ptrPullY: 0, ptrRefreshing: false };
  }

  onDestroy(): void {
    clearTimeout(this.refreshTimer);
    super.onDestroy();
  }

  private onStartRefresh = (): void => {
    if (this.state.ptrRefreshing) return;
    this.animateSpring({ ptrPullY: REFRESHING_PULL, ptrRefreshing: true });
    this.refreshTimer = setTimeout(() => {
      this.animateSpring({ ptrPullY: 0, ptrRefreshing: false, ptrCount: this.state.ptrCount + 1 });
    }, REFRESH_DURATION_MS);
  };

  private onDrag = (e: TouchPointEvent): void => {
    if (e.state === DRAG_ENDED) {
      this.onTouchEnd();
      return;
    }
    if (this.state.ptrRefreshing) {
      // The droplet is held open by the running refresh.
      return;
    }
    const dy = Math.max(0, e.deltaY ?? 0);
    this.setState({ ptrPullY: Math.min(MAX_PULL, dy * PULL_RESISTANCE) });
  };

  private onTouchEnd = (): void => {
    if (this.state.ptrRefreshing) {
      return;
    }
    if (this.state.ptrPullY >= TRIGGER_PULL) {
      this.onStartRefresh();
    } else if (this.state.ptrPullY !== 0) {
      this.animateSpring({ ptrPullY: 0 });
    }
  };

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
      onDrag={this.onDrag}
      onTouchEnd={this.onTouchEnd}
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
          {s.ptrRefreshing ? <GlassIcon name="refresh" size={13} color={primaryText} marginRight={4} /> : undefined}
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
        glassTint={s.ptrRefreshing ? withAlpha(theme.positive, 0.62) : theme.accentTint}
        bevelWidth={12}
        refractStrength={20}
        mergeGroup={3}
        justifyContent="center"
        alignItems="center"
      >
        <GlassIcon name={s.ptrRefreshing ? 'check' : 'arrowDown'} size={17} color={s.ptrRefreshing ? theme.onStatus : theme.onAccent} />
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
