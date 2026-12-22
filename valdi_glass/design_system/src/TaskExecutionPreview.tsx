import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemFont, systemSemiboldFont } from 'valdi_core/src/SystemFont';
import { ActionSheet } from './ActionSheet';
import { Button } from './Button';
import { Icon, type IconName } from './Icon';
import { triggerHaptic } from './haptics';
import { radii, themeColors, type } from './tokens';

export type TaskExecutionPreviewProps = {
  zh?: boolean;
  dark?: boolean;
  topInset?: number;
  bottomInset?: number;
  reduceMotion?: boolean;
  closeSignal?: number;
  onBack?: () => void;
  onSheetChange?: (open: boolean) => void;
};

type Phase = 'ready' | 'queued' | 'running' | 'failed' | 'succeeded';

type State = {
  phase: Phase;
  attempt: number;
  expanded: boolean;
  pressing: boolean;
  retryOpen: boolean;
};

/** @Component */
export class TaskExecutionPreview extends StatefulComponent<TaskExecutionPreviewProps, State> {
  state: State = {
    phase: 'ready',
    attempt: 0,
    expanded: false,
    pressing: false,
    retryOpen: false,
  };

  private timer?: ReturnType<typeof setTimeout>;

  onDestroy(): void {
    clearTimeout(this.timer);
  }

  private text(zh: string, en: string): string {
    return this.viewModel.zh === false ? en : zh;
  }

  private change(patch: Partial<State>): void {
    if (this.viewModel.reduceMotion) {
      this.setState(patch);
      return;
    }
    this.animate({ duration: 0.26, curve: AnimationCurve.EaseInOut }, () => this.setState(patch));
  }

  private setPhase(phase: Phase, attempt: number): void {
    this.change({ phase, attempt });
  }

  private run(): void {
    if (this.state.phase === 'queued' || this.state.phase === 'running') return;
    const attempt = this.state.phase === 'failed' ? 2 : 1;
    this.setPhase('queued', attempt);
    this.timer = setTimeout(() => {
      this.setPhase('running', attempt);
      this.timer = setTimeout(() => {
        this.timer = undefined;
        this.setPhase(attempt === 1 ? 'failed' : 'succeeded', attempt);
      }, 2400);
    }, 1850);
  }

  private setRetryOpen(open: boolean): void {
    this.setState({ retryOpen: open });
    this.viewModel.onSheetChange?.(open);
  }

  private phaseTitle(phase: Phase): string {
    switch (phase) {
      case 'ready': return this.text('待试跑', 'Ready');
      case 'queued': return this.text('排队中', 'Queued');
      case 'running': return this.text('正在执行', 'Running');
      case 'failed': return this.text('执行失败', 'Failed');
      case 'succeeded': return this.text('已完成', 'Completed');
    }
  }

  private renderStage(icon: IconName, title: string, detail: string, color: string, last = false): void {
    const c = themeColors(this.viewModel.dark);
    <view flexDirection="row" gap={10}>
      <view width={28} flexShrink={0} alignItems="center">
        <view width={28} height={28} borderRadius={radii.pill} backgroundColor={c.trackSubtle}
          alignItems="center" justifyContent="center">
          <Icon name={icon} size={15} color={color} />
        </view>
        {!last && <view width={1} flexGrow={1} backgroundColor={c.trackSoft} />}
      </view>
      <view flexGrow={1} flexBasis={0} paddingTop={3} paddingBottom={last ? 0 : 13} gap={3}>
        <label value={title} font={systemSemiboldFont(14)} color={color} numberOfLines={0} />
        <label value={detail} font={type.detail} color={c.muted} numberOfLines={0} />
      </view>
    </view>;
  }

  private renderDetails(): void {
    const { phase, attempt } = this.state;
    const { dark } = this.viewModel;
    const c = themeColors(dark);
    const inFlight = phase === 'queued' || phase === 'running';
    const hasStarted = phase !== 'ready';
    const leftQueue = hasStarted && phase !== 'queued';
    const failed = phase === 'failed';
    const succeeded = phase === 'succeeded';
    <view paddingTop={15} paddingBottom={16} paddingLeft={16} paddingRight={16} gap={15}>
      <view gap={3}>
        <label value={this.text('执行详情', 'Run details')} font={type.section} color={c.ink}
          accessibilityCategory="header" />
        <label value={hasStarted
          ? this.text(`第 ${attempt} 次执行`, `Attempt ${attempt}`)
          : this.text('汇总模拟来源的更新，并生成一份简报。', 'Summarize updates from sample sources.')}
          font={type.detail} color={c.muted} numberOfLines={0} />
      </view>
      {hasStarted && <view>
        {this.renderStage(leftQueue ? 'check' : 'clock',
          leftQueue ? this.text('已出队', 'Dequeued') : this.phaseTitle('queued'),
          leftQueue ? this.text('任务已分配给执行器', 'Assigned to a runner') : this.text('等待执行器接单', 'Waiting for a runner'),
          leftQueue ? c.ink : c.accent)}
        {leftQueue && this.renderStage(failed ? 'warning' : succeeded ? 'check' : 'sliders',
          this.phaseTitle(phase),
          failed ? this.text('读取来源时超时，简报未生成。', 'Source lookup timed out. No brief was generated.')
            : succeeded ? this.text('已汇总 3 条更新，简报生成完成。', 'Brief generated from 3 updates.')
              : this.text('正在读取来源并整理更新', 'Reading sources and organizing updates'),
          failed ? c.danger : succeeded ? c.ink : c.accent, true)}
      </view>}
      <Button id="task-preview-run" title={inFlight ? this.phaseTitle(phase)
        : failed ? this.text('重试', 'Retry')
          : succeeded ? this.text('再演示一次', 'Replay') : this.text('试跑一次', 'Run once')}
        emphasis="ink" busy={inFlight} dark={dark}
        onPress={() => failed ? this.setRetryOpen(true) : this.run()} />
    </view>;
  }

  onRender(): void {
    const { expanded, phase, pressing, retryOpen } = this.state;
    const { dark, topInset = 0, bottomInset = 0, reduceMotion, closeSignal, onBack } = this.viewModel;
    const c = themeColors(dark);
    const status = this.phaseTitle(phase);
    const title = this.text('工作日晨间简报', 'Weekday morning brief');
    const schedule = this.text('工作日 · 09:00', 'Weekdays · 9:00 AM');
    const statusColor = phase === 'failed' ? c.danger
      : phase === 'ready' || phase === 'succeeded' ? c.muted : c.accent;
    <view width="100%" height="100%" backgroundColor={dark ? c.canvas : '#FAFAFA'}>
      <scroll flexGrow={1} width="100%" paddingTop={topInset + 12} paddingBottom={bottomInset + 24}
        paddingLeft={20} paddingRight={20} alignItems="center"
        accessibilityNavigation={retryOpen ? 'ignored' : 'passthrough'}>
        <view width="100%" maxWidth={520} gap={23}>
          {onBack && <view accessibilityId="task-preview-back" accessibilityLabel={this.text('返回', 'Back')}
            accessibilityCategory="button" width={44} height={44} borderRadius={radii.pill}
            backgroundColor={c.trackSoft} alignItems="center" justifyContent="center"
            onTap={() => { if (!retryOpen) onBack(); }}>
            <Icon name="chevronLeft" color={c.ink} size={20} />
          </view>}
          <view gap={5}>
            <label value={this.text('定时任务', 'Scheduled tasks')} font={type.display} color={c.ink}
              accessibilityCategory="header" numberOfLines={0} />
            <label value={this.text('执行详情小样 · 本地模拟', 'Run details preview · Local simulation')}
              font={systemFont(14)} color={c.muted} numberOfLines={0} />
          </view>
          <view backgroundColor={c.surface} borderRadius={radii.group} borderWidth={0.5}
            borderColor={c.border} slowClipping={true}>
            <view accessibilityId="task-preview-card" accessibilityCategory="button"
              accessibilityLabel={`${title}，${status}，${expanded ? this.text('收起详情', 'Collapse details') : this.text('展开详情', 'Expand details')}`}
              accessibilityStateSelected={expanded}
              minHeight={87} flexDirection="row" alignItems="center" gap={11}
              paddingLeft={15} paddingRight={15} paddingTop={14} paddingBottom={14}
              opacity={pressing ? 0.6 : 1}
              onTouchStart={() => this.setState({ pressing: true })}
              onTouchEnd={() => this.setState({ pressing: false })}
              onTap={() => {
                if (retryOpen) return;
                triggerHaptic('selection');
                this.change({ expanded: !this.state.expanded, pressing: false });
              }}>
              <view width={42} height={42} borderRadius={14} alignItems="center" justifyContent="center"
                backgroundColor={c.trackSoft}>
                <Icon name="clock" size={21} color={c.ink} />
              </view>
              <view flexGrow={1} flexBasis={0} gap={4}>
                <label value={title} font={type.section} color={c.ink} numberOfLines={0} />
                <label value={schedule} font={type.detail} color={c.muted} numberOfLines={0} />
              </view>
              <view gap={5} alignItems="flex-end">
                <label value={status} font={type.detail} color={statusColor} accessibilityStateLiveRegion={true} />
                <Icon name={expanded ? 'chevronUp' : 'chevronRight'} size={15} color={c.muted} />
              </view>
            </view>
            <view height={expanded ? undefined : 0} slowClipping={true}
              accessibilityNavigation={expanded ? 'passthrough' : 'ignored'}>
              <view flexShrink={0}>
                <view height={0.5} backgroundColor={c.border} />
                {this.renderDetails()}
              </view>
            </view>
          </view>
        </view>
      </scroll>
      {retryOpen && <ActionSheet id="task-preview-retry" dark={dark} bottomInset={bottomInset}
        reduceMotion={reduceMotion} closeSignal={closeSignal}
        cancelTitle={this.text('关闭', 'Close')} title={this.text('重试这次执行？', 'Retry this run?')}
        message={this.text('会重新排队并读取来源。任务的定时计划保持原样。', 'This queues a new attempt. The task schedule stays the same.')}
        actions={[]}
        primaryAction={{
          id: 'confirm', title: this.text('确认重试', 'Confirm retry'),
          onPress: () => {
            this.setRetryOpen(false);
            this.run();
          },
        }}
        onCancel={() => this.setRetryOpen(false)} />}
    </view>;
  }
}
