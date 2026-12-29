import { GlassAnchor, anchorOfTap } from 'glass_kit/src/GlassAnchor';
import { GlassDeferred } from 'glass_kit/src/GlassDeferred';
import { GlassDisclosure } from 'glass_kit/src/GlassDisclosure';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementFrame } from 'valdi_tsx/src/Geometry';
import { TouchEvent } from 'valdi_tsx/src/GestureEvents';
import { CatalogueActions } from '../CatalogueActions';
import { SPECIMEN_ROW_GAP, SpecimenCase, SpecimenNote, SpecimenRow, noteHeight, rowsHeight } from './Specimen';

const { height, radius, spacing, type } = GLASS_METRICS;

// --- GlassOverlay ---

/**
 * The gallery's overlays, each named by what it sets on `GlassOverlay`. A trigger that is
 * `anchored` hands over where it was tapped, and its overlay hangs from it.
 */
export interface OverlayTrigger {
  title: string;
  /** The placement, the transition and what else the overlay sets. */
  caption: string;
  anchored?: boolean;
  open: (actions: CatalogueActions, anchor?: GlassAnchor) => void;
}

const OVERLAY_TRIGGERS: OverlayTrigger[] = [
  { title: '提示框', caption: 'center · 压暗', open: actions => actions.present('alert') },
  { title: '材质面板', caption: 'bottom · 可拖走', open: actions => actions.present('sheet') },
  { title: '操作列表', caption: 'bottom · 压暗', open: actions => actions.present('actionSheet') },
  { title: '推入页', caption: 'right · slide', open: actions => actions.present('navDetail') },
  { title: '下拉菜单', caption: 'free · 压暗', anchored: true, open: (actions, anchor) => actions.present('pullMenu', anchor) },
  { title: '横幅', caption: 'top · 非模态', open: actions => actions.toggleBanner() },
  { title: '提示条', caption: 'bottom · 非模态', open: actions => actions.showToast('组件目录：这是一条提示') },
];

const TRIGGERS_PER_ROW = 2;
const TRIGGER_ROW_COUNT = Math.ceil(OVERLAY_TRIGGERS.length / TRIGGERS_PER_ROW);
const TRIGGER_ROWS = Array.from({ length: TRIGGER_ROW_COUNT }, (_, row) => row);
const TRIGGER_HEIGHT = height.control;

const NO_OVERLAYS_NOTE = ['这里没有挂浮层，无物可开。', '展馆的两种布局都挂了，', '那里这一格是打开各个浮层的按钮。'];

export const GLASS_OVERLAY_SPECIMEN_HEIGHT = TRIGGER_ROW_COUNT * TRIGGER_HEIGHT + (TRIGGER_ROW_COUNT - 1) * spacing.gap;

export interface GlassOverlaySpecimenViewModel {
  /** The gallery's overlays, where the layout mounts them. */
  actions?: CatalogueActions;
  /** The overlays to offer. Defaults to all of the gallery's. */
  triggers?: OverlayTrigger[];
}

/** Height of a specimen that offers `count` overlays. */
function triggersHeight(count: number): number {
  const rows = Math.ceil(count / TRIGGERS_PER_ROW);
  return rows * TRIGGER_HEIGHT + (rows - 1) * spacing.gap;
}

/**
 * The surfaces the kit builds on `GlassOverlay`, each shown by the gallery's use of it: a surface
 * that takes the screen is mounted at the root of a screen, which a card of the catalogue is not.
 */
export const GLASS_ALERT_TRIGGERS: OverlayTrigger[] = [
  { title: '提示框', caption: '标题 · 两行 · 两个按钮', open: actions => actions.present('alert') },
];
export const GLASS_ACTION_SHEET_TRIGGERS: OverlayTrigger[] = [
  { title: '操作列表', caption: '标题 · 三种角色 · 取消', open: actions => actions.present('actionSheet') },
];
export const GLASS_SHEET_TRIGGERS: OverlayTrigger[] = [
  { title: '材质面板', caption: '向下拖走 · 向上有阻尼', open: actions => actions.present('sheet') },
];
export const GLASS_BANNER_TRIGGERS: OverlayTrigger[] = [
  { title: '横幅', caption: 'icon · role=positive', open: actions => actions.toggleBanner() },
];
export const GLASS_TOAST_TRIGGERS: OverlayTrigger[] = [
  { title: '提示条', caption: '只有消息', open: actions => actions.showToast('组件目录：这是一条提示') },
];
export const GLASS_COMMAND_PALETTE_TRIGGERS: OverlayTrigger[] = [
  { title: '命令面板', caption: '展馆自己的命令 · 三组', open: actions => actions.openCommandPalette() },
];
export const SINGLE_TRIGGER_SPECIMEN_HEIGHT = triggersHeight(1);

/**
 * The overlay, shown by the gallery's own: each button presents one of them through the gallery
 * root, as the gallery's pages do. Nothing is mounted here.
 */
export class GlassOverlaySpecimen extends Component<GlassOverlaySpecimenViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  /** The size of each trigger, which an anchored overlay hangs from. */
  private readonly sizes = OVERLAY_TRIGGERS.map(() => ({ width: 0, height: TRIGGER_HEIGHT }));
  private readonly layoutHandlers = OVERLAY_TRIGGERS.map((_, index) => (frame: ElementFrame): void => {
    this.sizes[index] = { width: frame.width, height: frame.height };
  });
  private get triggers(): OverlayTrigger[] {
    return this.viewModel.triggers ?? OVERLAY_TRIGGERS;
  }

  private readonly tapHandlers = OVERLAY_TRIGGERS.map((_, index) => (event: TouchEvent): void => {
    const { actions } = this.viewModel;
    const trigger = this.triggers[index];
    if (actions !== undefined && trigger !== undefined) {
      trigger.open(actions, trigger.anchored ? anchorOfTap(event, this.sizes[index]) : undefined);
    }
  });

  onRender(): void {
    const theme = this.themeSource.resolve();
    if (this.viewModel.actions === undefined) {
      <SpecimenNote key="note" lines={NO_OVERLAYS_NOTE} />;
      return;
    }
    const triggers = this.triggers;
    const rowCount = Math.ceil(triggers.length / TRIGGERS_PER_ROW);
    TRIGGER_ROWS.slice(0, rowCount).forEach(row => {
      const lastRow = row === rowCount - 1;
      <layout key={`triggers${row}`} flexDirection="row" width="100%" height={TRIGGER_HEIGHT} marginBottom={lastRow ? 0 : spacing.gap}>
        {triggers.forEach((trigger, index) => {
          if (Math.floor(index / TRIGGERS_PER_ROW) !== row) {
            return;
          }
          const lastOfRow = index % TRIGGERS_PER_ROW === TRIGGERS_PER_ROW - 1 || index === triggers.length - 1;
          <GlassPlatter
            key={`trigger${index}`}
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={TRIGGER_HEIGHT}
            borderRadius={radius.inset}
            marginRight={lastOfRow ? 0 : spacing.gap}
            paddingLeft={spacing.tilePadding}
            paddingRight={spacing.tilePadding}
            flexDirection="column"
            justifyContent="center"
            accessibilityLabel={`打开${trigger.title}`}
            onLayout={this.layoutHandlers[index]}
            onTap={this.tapHandlers[index]}
          >
            <label {...type.labelStrong} value={trigger.title} color={theme.primaryText} />
            <label {...type.caption} value={trigger.caption} color={theme.secondaryText} />
          </GlassPlatter>;
        })}
      </layout>;
    });
  }
}

// --- GlassDeferred ---

/** The places shown, by how long each waits before it is built without having been seen. */
const DEFERRED_PLACES: Array<{ caption: string; buildAfterMs?: number }> = [
  { caption: '见到就建' },
  { caption: '1.5 秒后', buildAfterMs: 1500 },
  { caption: '4 秒后', buildAfterMs: 4000 },
];
const PLACE_HEIGHT = height.control;

export const GLASS_DEFERRED_SPECIMEN_HEIGHT = rowsHeight(PLACE_HEIGHT) + SPECIMEN_ROW_GAP + height.compact;

interface DeferredSpecimenState {
  /** How many times the places have been made again. */
  run: number;
}

/**
 * Three places of a known height: the recess is the place, the label its content. The first is
 * built when it is seen, the others when their time has passed and nobody is touching anything.
 * "重来" makes the three again.
 */
export class GlassDeferredSpecimen extends StatefulComponent<{}, DeferredSpecimenState> {
  state: DeferredSpecimenState = { run: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  private onAgain = (): void => {
    this.setState({ run: this.state.run + 1 });
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    const { run } = this.state;
    <SpecimenRow height={PLACE_HEIGHT}>
      {DEFERRED_PLACES.forEach((place, index) => {
        <SpecimenCase caption={place.caption} height={PLACE_HEIGHT} well={true} last={index === DEFERRED_PLACES.length - 1}>
          {/* A place is made again by a key it has not had. */}
          <GlassDeferred key={`run${run}`} height={PLACE_HEIGHT} buildAfterMs={place.buildAfterMs}>
            <layout width="100%" height={PLACE_HEIGHT} justifyContent="center">
              <label {...type.body} value="已构建" textAlign="center" color={theme.primaryText} />
            </layout>
          </GlassDeferred>
        </SpecimenCase>;
      })}
    </SpecimenRow>;
    <layout flexDirection="row" alignItems="center" height={height.compact}>
      <GlassPillButton label="重来" icon="refresh" role="normal" onTap={this.onAgain} />
      <label
        {...type.caption}
        value={`第 ${run + 1} 轮 · buildAfterMs`}
        color={theme.secondaryText}
        marginLeft={spacing.gap}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
      />
    </layout>;
  }
}

// --- GlassDisclosure ---

const DISCLOSED_LINES = ['内容第一次展开时才构建，', '高度由它自己量出，', '展开途中可以再点一次收回。'];
/** The row and what it discloses: the place is kept, since a specimen does not change its height. */
const DISCLOSURE_HEIGHT = height.control + spacing.gap + noteHeight(DISCLOSED_LINES.length);

export const GLASS_DISCLOSURE_SPECIMEN_HEIGHT = rowsHeight(DISCLOSURE_HEIGHT);

interface DisclosureSpecimenState {
  open: boolean;
}

/** A row that discloses three lines under it. */
export class GlassDisclosureSpecimen extends StatefulComponent<{}, DisclosureSpecimenState> {
  private readonly themeSource = new GlassThemeSource(this);
  state: DisclosureSpecimenState = { open: true };

  private onToggle = (): void => {
    this.setState({ open: !this.state.open });
  };

  onRender(): void {
    const { open } = this.state;
    const { primaryText } = this.themeSource.resolve();
    <SpecimenRow height={DISCLOSURE_HEIGHT} last={true}>
      <SpecimenCase caption={`open=${open}`} height={DISCLOSURE_HEIGHT} last={true}>
        <layout width="100%" height={DISCLOSURE_HEIGHT} flexDirection="column">
          <GlassPlatter
            height={height.control}
            borderRadius={radius.inset}
            paddingLeft={spacing.tilePadding}
            paddingRight={spacing.tilePadding}
            marginBottom={spacing.gap}
            flexDirection="row"
            alignItems="center"
            justifyContent="space-between"
            accessibilityLabel={open ? '收起' : '展开'}
            onTap={this.onToggle}
          >
            <label {...type.body} value="展开的一段内容" color={primaryText} />
            <GlassIcon name={open ? 'chevronUp' : 'chevronDown'} size={type.body.height} color={primaryText} />
          </GlassPlatter>
          <GlassDisclosure open={open}>
            <SpecimenNote lines={DISCLOSED_LINES} />
          </GlassDisclosure>
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassMenuHost ---

const MENU_HOST_NOTE = ['展馆的根上挂着一个，不在这一格里。', '「输入」类的 GlassMenuButton 长成的菜单', '就是它画的。'];

export const GLASS_MENU_HOST_SPECIMEN_HEIGHT = noteHeight(MENU_HOST_NOTE.length);

/** One for the app, as the select's is. */
export class GlassMenuHostSpecimen extends Component<{}> {
  onRender(): void {
    <SpecimenNote lines={MENU_HOST_NOTE} />;
  }
}

// --- GlassSelectHost ---

const SELECT_HOST_NOTE = ['展馆的根上挂着一个，不在这一格里。', '「输入」类的 GlassSelect 打开的列表', '就是它显示的。'];

export const GLASS_SELECT_HOST_SPECIMEN_HEIGHT = noteHeight(SELECT_HOST_NOTE.length);

/** The host is one for the app, at its root, so here it is only said where to see it. */
export class GlassSelectHostSpecimen extends Component<{}> {
  onRender(): void {
    <SpecimenNote lines={SELECT_HOST_NOTE} />;
  }
}
