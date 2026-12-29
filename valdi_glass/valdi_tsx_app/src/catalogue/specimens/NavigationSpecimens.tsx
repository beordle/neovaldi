import { GlassFluidShellItemContext, GlassFluidShellWall } from 'glass_kit/src/GlassFluidShellWall';
import { computeFluidShellGridLayout, fluidShellTokens } from 'glass_kit/src/GlassFluidShellTokens';
import { FOCUS_RING_GAP, FOCUS_RING_WIDTH, GlassFocusStore } from 'glass_kit/src/GlassFocus';
import { GlassFocusRing } from 'glass_kit/src/GlassFocusRing';
import { GLASS_CONTROL_SIZES, GLASS_METRICS, pillRadius } from 'glass_kit/src/GlassMetrics';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassTabBar, GlassTabBarItem } from 'glass_kit/src/GlassTabBar';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { SpecimenCase, SpecimenNote, SpecimenRow, noteHeight, rowsHeight } from './Specimen';

/** Height of the tab bar, which the kit draws at one size. */
const TAB_BAR_HEIGHT = GLASS_CONTROL_SIZES.tabBar.height;
/** Width of the bar while it is minimized to one pill. */
const MINIMIZED_BAR_WIDTH = GLASS_METRICS.space(33);

// --- GlassTabBar ---

const TABS_THREE: GlassTabBarItem[] = [
  { label: '收件', icon: 'mail' },
  { label: '星标', icon: 'star' },
  { label: '安全', icon: 'shield', badged: true },
];
const TABS_FIVE: GlassTabBarItem[] = [
  { label: '控制', icon: 'sparkle' },
  { label: '控件', icon: 'layers' },
  { label: '弹窗', icon: 'bolt' },
  { label: '列表', icon: 'target' },
  { label: '互动', icon: 'record', enabled: false },
];

export const GLASS_TAB_BAR_SPECIMEN_HEIGHT = rowsHeight(TAB_BAR_HEIGHT, TAB_BAR_HEIGHT, TAB_BAR_HEIGHT);

interface TabBarSpecimenState {
  three: number;
  five: number;
  collapsing: number;
  minimized: boolean;
}

/**
 * The tab bar with three items, one of them badged, with five, one of them out of use, and minimized to the pill of its
 * selected item. The last expands when its pill is tapped and minimizes again when an item is chosen.
 */
export class GlassTabBarSpecimen extends StatefulComponent<{}, TabBarSpecimenState> {
  state: TabBarSpecimenState = { three: 0, five: 2, collapsing: 1, minimized: true };

  private onThree = (index: number): void => {
    this.setState({ three: index });
  };

  private onFive = (index: number): void => {
    this.setState({ five: index });
  };

  private onCollapsing = (index: number): void => {
    this.setState({ collapsing: index, minimized: true });
  };

  // Called inside the bar's own animation, so the bar widens on it.
  private onExpand = (): void => {
    this.setState({ minimized: false });
  };

  onRender(): void {
    const { three, five, collapsing, minimized } = this.state;
    <SpecimenRow height={TAB_BAR_HEIGHT}>
      <SpecimenCase caption="3 项 · 第三项 badged · showsIcons" height={TAB_BAR_HEIGHT} last={true}>
        <GlassTabBar items={TABS_THREE} selectedIndex={three} onChange={this.onThree} minimized={false} showsIcons={true} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={TAB_BAR_HEIGHT}>
      <SpecimenCase caption="5 项 · 第五项 enabled=false" height={TAB_BAR_HEIGHT} last={true}>
        <GlassTabBar items={TABS_FIVE} selectedIndex={five} onChange={this.onFive} minimized={false} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={TAB_BAR_HEIGHT} last={true}>
      <SpecimenCase
        caption={minimized ? 'minimized：点胶囊展开（onExpand）' : '已展开：选一项后收起'}
        height={TAB_BAR_HEIGHT}
        align="flex-start"
        last={true}
      >
        <layout width={minimized ? MINIMIZED_BAR_WIDTH : '100%'}>
          <GlassTabBar
            items={TABS_THREE}
            selectedIndex={collapsing}
            onChange={this.onCollapsing}
            minimized={minimized}
            onExpand={this.onExpand}
          />
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassPager ---

const PAGER_NOTE = [
  '这里没有样品：分页器把不在的页排在',
  '视口旁边，嵌进卡片会画到卡片外。',
  '实物是手机布局的六个页面：常驻，',
  '离开再回来，滚动位置和状态都在。',
];

export const GLASS_PAGER_SPECIMEN_HEIGHT = noteHeight(PAGER_NOTE.length);

/** The pager is shown by the page the catalogue is on, and said to be. */
export class GlassPagerSpecimen extends Component {
  onRender(): void {
    <SpecimenNote lines={PAGER_NOTE} />;
  }
}

// --- GlassFluidShellWall ---

const WALL_KEYS = ['晨雾', '砂岩', '夜航', '青瓷', '落日', '远山'];
/** Narrower than any card of the catalogue, so that the height is known before the wall is measured. */
const WALL_WIDTH = GLASS_METRICS.space(66);
const WALL_HEIGHT = computeFluidShellGridLayout(WALL_WIDTH, WALL_KEYS.length, fluidShellTokens()).totalHeight;

export const GLASS_FLUID_SHELL_WALL_SPECIMEN_HEIGHT = rowsHeight(WALL_HEIGHT);

interface FluidShellWallSpecimenState {
  opened?: string;
}

/** Six cards under one piece of glass: a tap brings the glass, a second one opens the card, which the caption tells. */
export class GlassFluidShellWallSpecimen extends StatefulComponent<{}, FluidShellWallSpecimenState> {
  private readonly themeSource = new GlassThemeSource(this);
  state: FluidShellWallSpecimenState = {};

  private onActivate = (index: number): void => {
    this.setState({ opened: WALL_KEYS[index] });
  };

  private renderCard = ({ index, width, height, palette }: GlassFluidShellItemContext): void => {
    <view
      width={width}
      height={height}
      background={`linear-gradient(${palette.background}, ${palette.backgroundEnd})`}
      flexDirection="column"
      justifyContent="center"
      alignItems="center"
    >
      <label {...GLASS_METRICS.type.labelStrong} value={WALL_KEYS[index]} color={palette.ink} />
    </view>;
  };

  onRender(): void {
    const { opened } = this.state;
    const caption = opened === undefined ? '点一下流过去 · 再点一下打开' : `打开了「${opened}」`;
    <SpecimenRow height={WALL_HEIGHT} last={true}>
      <SpecimenCase caption={caption} height={WALL_HEIGHT} align="center" last={true}>
        <GlassFluidShellWall
          count={WALL_KEYS.length}
          itemKeys={WALL_KEYS}
          width={WALL_WIDTH}
          dark={!this.themeSource.resolve().isLight}
          initialFocusedIndex={1}
          onActivateItem={this.onActivate}
          renderItem={this.renderCard}
        />
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassFocusRing ---

/** Height of the sample controls the rings are drawn around. */
const FOCUS_SAMPLE_HEIGHT = GLASS_METRICS.height.compact;
const FOCUS_SAMPLE_WIDTH = GLASS_METRICS.space(26);
/** Room around a sample for its ring: the ring's gap and its width. */
const FOCUS_SAMPLE_INSET = FOCUS_RING_GAP + FOCUS_RING_WIDTH;
const FOCUS_CASE_HEIGHT = FOCUS_SAMPLE_HEIGHT + FOCUS_SAMPLE_INSET * 2;

const FOCUS_NOTE = ['桌面布局里按 Tab 看实物：环跟着焦点走，', '按一下鼠标就收起。这里是它的两种形状。'];

export const GLASS_FOCUS_RING_SPECIMEN_HEIGHT = rowsHeight(FOCUS_CASE_HEIGHT) + noteHeight(FOCUS_NOTE.length);

/** A focus that stays on one sample: what the host reports while a key has put focus on a control. */
function focusOn(cornerRadius: number): GlassFocusStore {
  const store = new GlassFocusStore();
  store.report({ x: FOCUS_SAMPLE_INSET, y: FOCUS_SAMPLE_INSET, width: FOCUS_SAMPLE_WIDTH, height: FOCUS_SAMPLE_HEIGHT, cornerRadius });
  return store;
}

/**
 * The ring around a capsule and around a rounded rectangle. Each sample has a focus of its own
 * and its ring on the page's own layer, so that it scrolls with the card; the app's one ring
 * follows the real focus on the overlay layer.
 */
export class GlassFocusRingSpecimen extends Component {
  private readonly capsule = focusOn(pillRadius(FOCUS_SAMPLE_HEIGHT));
  private readonly rounded = focusOn(GLASS_METRICS.radius.inset);

  private renderSample(store: GlassFocusStore, cornerRadius: number, text: string): void {
    <view width={FOCUS_SAMPLE_WIDTH + FOCUS_SAMPLE_INSET * 2} height={FOCUS_CASE_HEIGHT}>
      <GlassPlatter
        position="absolute"
        left={FOCUS_SAMPLE_INSET}
        top={FOCUS_SAMPLE_INSET}
        width={FOCUS_SAMPLE_WIDTH}
        height={FOCUS_SAMPLE_HEIGHT}
        borderRadius={cornerRadius}
        justifyContent="center"
        alignItems="center"
      >
        <label {...GLASS_METRICS.type.label} value={text} color={this.themeSource.resolve().primaryText} />
      </GlassPlatter>
      <GlassFocusRing store={store} compositorLayer="content" />
    </view>;
  }

  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    <SpecimenRow height={FOCUS_CASE_HEIGHT}>
      <SpecimenCase caption="胶囊：环也是胶囊" height={FOCUS_CASE_HEIGHT} align="flex-start">
        {this.renderSample(this.capsule, pillRadius(FOCUS_SAMPLE_HEIGHT), '有焦点')}
      </SpecimenCase>
      <SpecimenCase caption="圆角矩形：同心" height={FOCUS_CASE_HEIGHT} align="flex-start" last={true}>
        {this.renderSample(this.rounded, GLASS_METRICS.radius.inset, '有焦点')}
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenNote lines={FOCUS_NOTE} />;
  }
}
