import { GlassAction } from 'glass_kit/src/GlassAction';
import { GlassTask } from 'glass_kit/src/GlassLifetime';
import { GlassListRow, LIST_ROW_HEIGHT } from 'glass_kit/src/GlassListRow';
import { GlassListSection } from 'glass_kit/src/GlassListSection';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassRefreshScroll } from 'glass_kit/src/GlassRefreshScroll';
import { GlassSwipeSide } from 'glass_kit/src/GlassSwipe';
import { GlassSwipeRow } from 'glass_kit/src/GlassSwipeRow';
import { GlassToggle } from 'glass_kit/src/GlassToggle';
import { StatefulComponent } from 'valdi_core/src/Component';
import { SPECIMEN_ROW_GAP, SpecimenCase, SpecimenRow, rowsHeight } from './Specimen';

const { height, radius, spacing, type } = GLASS_METRICS;
const { single, double } = LIST_ROW_HEIGHT;

// --- GlassListRow ---

export const GLASS_LIST_ROW_SPECIMEN_HEIGHT = rowsHeight(double, single, single, single);

/** A row that leads on, one with a control, one that is chosen, and one out of use. */
export class GlassListRowSpecimen extends StatefulComponent<{}, { on: boolean; chosen: boolean }> {
  state = { on: true, chosen: true };

  private onToggle = (on: boolean): void => {
    this.setState({ on });
  };

  private onChoose = (): void => {
    this.setState({ chosen: !this.state.chosen });
  };

  onRender(): void {
    const { on, chosen } = this.state;
    <SpecimenRow height={double}>
      <SpecimenCase caption="icon · subtitle · value · leads" height={double} last={true}>
        <GlassListRow title="无线局域网" subtitle="已连接" icon="wifi" value="Tahoe" leads={true} onTap={this.onChoose} accessibilityLabel="目录样品：无线局域网" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={single}>
      <SpecimenCase caption="子元素：GlassToggle" height={single} last={true}>
        <GlassListRow title="深色外观" icon="moon" iconRole="warning">
          <GlassToggle value={on} onChange={this.onToggle} accessibilityLabel="目录样品：行里的开关" />
        </GlassListRow>
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={single}>
      <SpecimenCase caption={`selected=${chosen}`} height={single} last={true}>
        <GlassListRow title="自动" selected={chosen} onTap={this.onChoose} accessibilityLabel="目录样品：单选行" />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={single} last={true}>
      <SpecimenCase caption="enabled=false" height={single} last={true}>
        <GlassListRow title="蜂窝网络" icon="globe" value="关闭" leads={true} enabled={false} onTap={this.onChoose} accessibilityLabel="目录样品：停用的行" />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassListSection ---

export const GLASS_LIST_SECTION_SPECIMEN_HEIGHT = type.captionStrong.height + spacing.rowGap * 2 + single * 3 + type.caption.height;

/** Three rows in a card, under a header and over a footer. */
export class GlassListSectionSpecimen extends StatefulComponent<{}, { sounds: boolean }> {
  state = { sounds: false };

  private onSounds = (sounds: boolean): void => {
    this.setState({ sounds });
  };

  onRender(): void {
    <GlassListSection header="通知" footer="在锁定屏幕上也会显示。">
      <GlassListRow title="声音" icon="music" divided={true}>
        <GlassToggle value={this.state.sounds} onChange={this.onSounds} accessibilityLabel="目录样品：分组里的声音" />
      </GlassListRow>
      <GlassListRow title="预览" icon="eye" value="始终" divided={true} />
      <GlassListRow title="删除全部通知" icon="trash" iconRole="destructive" role="destructive" />
    </GlassListSection>;
  }
}

// --- GlassSwipeRow ---

export const GLASS_SWIPE_ROW_SPECIMEN_HEIGHT = rowsHeight(double, double);

interface SwipeRowSpecimenState {
  revealed?: GlassSwipeSide;
  last: string;
}

/** Actions on both sides, the outer ones run by a full swipe; and a row that a button opens too. */
export class GlassSwipeRowSpecimen extends StatefulComponent<{}, SwipeRowSpecimenState> {
  state: SwipeRowSpecimenState = { last: '还没有' };

  private action(title: string, rest: Partial<GlassAction>): GlassAction {
    return { title, onTap: () => this.setState({ last: title }), ...rest };
  }

  private readonly leading = [this.action('已读', { icon: 'check', role: 'accent' })];
  private readonly trailing = [
    this.action('删除', { icon: 'trash', role: 'destructive' }),
    this.action('归档', { icon: 'archive', role: 'positive' }),
  ];

  private onReveal = (revealed: GlassSwipeSide | undefined): void => {
    this.setState({ revealed });
  };

  private onToggle = (): void => {
    this.setState({ revealed: this.state.revealed === undefined ? 'trailing' : undefined });
  };

  onRender(): void {
    const { revealed, last } = this.state;
    <SpecimenRow height={double}>
      <SpecimenCase caption={`两侧都有 · fullSwipe · 上一个：${last}`} height={double} last={true}>
        <GlassSwipeRow leading={this.leading} trailing={this.trailing} fullSwipe={true} closeLabel="关闭">
          <GlassListRow title="左右都能滑" subtitle="滑到底直接执行" icon="mail" />
        </GlassSwipeRow>
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={double} last={true}>
      <SpecimenCase caption={`revealed=${revealed ?? 'undefined'}`} height={double} last={true}>
        <GlassSwipeRow trailing={this.trailing} revealed={revealed} onReveal={this.onReveal} closeLabel="关闭">
          <GlassListRow title="按钮也能打开" subtitle="同时只有一行开着" icon="folder">
            <GlassPillButton label={revealed === undefined ? '操作' : '关闭'} onTap={this.onToggle} />
          </GlassListRow>
        </GlassSwipeRow>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassRefreshScroll ---

const REFRESH_BOX = 220;
const REFRESH_MS = 1200;
const LINES = ['第一条', '第二条', '第三条', '第四条', '第五条', '第六条'];

export const GLASS_REFRESH_SCROLL_SPECIMEN_HEIGHT = rowsHeight(REFRESH_BOX) + SPECIMEN_ROW_GAP + height.pill;

/** A scroll in a recess, refreshed by a pull or by the button under it. */
export class GlassRefreshScrollSpecimen extends StatefulComponent<{}, { refreshing: boolean; count: number }> {
  state = { refreshing: false, count: 0 };

  private readonly work = new GlassTask(this);

  private onRefresh = (): void => {
    if (this.state.refreshing) {
      return;
    }
    this.setState({ refreshing: true });
    this.work.after(REFRESH_MS, () => this.setState({ refreshing: false, count: this.state.count + 1 }));
  };

  onRender(): void {
    const { refreshing, count } = this.state;
    <SpecimenRow height={REFRESH_BOX}>
      <SpecimenCase caption={`refreshing=${refreshing} · 已刷新 ${count} 次`} height={REFRESH_BOX} last={true}>
        <GlassPlatter width="100%" height="100%" borderRadius={radius.inset} slowClipping={true} flexDirection="column">
          <GlassRefreshScroll refreshing={refreshing} onRefresh={this.onRefresh} refreshingLabel="目录样品：正在刷新">
            {LINES.forEach((line, index) => {
              <GlassListRow key={line} title={line} divided={index < LINES.length - 1} />;
            })}
          </GlassRefreshScroll>
        </GlassPlatter>
      </SpecimenCase>
    </SpecimenRow>;
    <layout flexDirection="row" height={height.pill}>
      <GlassPillButton label="刷新" icon="refresh" accessibilityLabel="目录样品：刷新" onTap={this.onRefresh} />
    </layout>;
  }
}
