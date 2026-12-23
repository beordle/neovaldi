import { GlassMaterial } from 'glass_kit/src/GlassAttributes';
import { GlassButton } from 'glass_kit/src/GlassButton';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassIconButton } from 'glass_kit/src/GlassIconButton';
import { GLASS_METRICS, pillRadius, touchArea, touchExtension } from 'glass_kit/src/GlassMetrics';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassRole } from 'glass_kit/src/GlassRole';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { StatefulComponent } from 'valdi_core/src/Component';
import { SPECIMEN_ROW_GAP, SpecimenCase, SpecimenRow, rowsHeight } from './Specimen';

const { height, spacing, type } = GLASS_METRICS;

/** The largest size a button is shown at: one step of the control height above the default. */
const LARGE_CONTROL_HEIGHT = height.control + GLASS_METRICS.space(2);
/** Height of the line under a specimen that says what was tapped last. */
const STATUS_HEIGHT = type.caption.height;

// --- GlassPressable ---

export const GLASS_PRESSABLE_SPECIMEN_HEIGHT = rowsHeight(height.control);

interface TapCountState {
  taps: number;
}

/** The tappable view: with a fill of its own, with content only, drawn smaller than its touch target, and out of use. */
export class GlassPressableSpecimen extends StatefulComponent<{}, TapCountState> {
  state: TapCountState = { taps: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  private onTap = (): void => {
    this.setState({ taps: this.state.taps + 1 });
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    <SpecimenRow height={height.control} last={true}>
      <SpecimenCase caption="带填充" height={height.control}>
        <GlassPressable
          height={height.compact}
          borderRadius={pillRadius(height.compact)}
          backgroundColor={theme.controlFill}
          justifyContent="center"
          touchAreaExtensionTop={touchExtension(height.compact)}
          touchAreaExtensionBottom={touchExtension(height.compact)}
          accessibilityLabel="带填充的可点视图"
          onTap={this.onTap}
        >
          <label {...type.labelStrong} value={`点按 ${this.state.taps}`} textAlign="center" color={theme.primaryText} />
        </GlassPressable>
      </SpecimenCase>
      <SpecimenCase caption="只有内容" height={height.control}>
        <GlassPressable
          height={height.control}
          flexDirection="row"
          justifyContent="center"
          alignItems="center"
          accessibilityLabel="只有内容的可点视图"
          onTap={this.onTap}
        >
          <GlassIcon name="refresh" size={16} color={theme.accentText} marginRight={spacing.rowGap} />
          <label {...type.body} value="刷新" color={theme.accentText} />
        </GlassPressable>
      </SpecimenCase>
      <SpecimenCase caption="小于 44 点" height={height.control} align="flex-start">
        <GlassPressable
          width={height.pill}
          height={height.pill}
          borderRadius={pillRadius(height.pill)}
          backgroundColor={theme.controlFill}
          justifyContent="center"
          alignItems="center"
          {...touchArea(height.pill, height.pill)}
          accessibilityLabel="小于触摸目标的可点视图"
          onTap={this.onTap}
        >
          <GlassIcon name="close" size={16} color={theme.primaryText} />
        </GlassPressable>
      </SpecimenCase>
      <SpecimenCase caption="enabled=false" height={height.control} last={true}>
        <GlassPressable
          height={height.compact}
          borderRadius={pillRadius(height.compact)}
          backgroundColor={theme.controlFill}
          justifyContent="center"
          enabled={false}
          accessibilityLabel="停用的可点视图"
          onTap={this.onTap}
        >
          <label {...type.labelStrong} value="停用" textAlign="center" color={theme.primaryText} />
        </GlassPressable>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassButton ---

const BUTTON_ROLES: Array<{ role: GlassRole; label: string }> = [
  { role: 'normal', label: '取消' },
  { role: 'accent', label: '确认' },
  { role: 'destructive', label: '删除' },
  { role: 'positive', label: '完成' },
  { role: 'warning', label: '注意' },
];
const BUTTON_HEIGHTS = [height.compact, height.control, LARGE_CONTROL_HEIGHT];

export const GLASS_BUTTON_SPECIMEN_HEIGHT = rowsHeight(height.control, LARGE_CONTROL_HEIGHT, height.control) + SPECIMEN_ROW_GAP + STATUS_HEIGHT;

interface LastTapState {
  /** What was tapped last, for the line under the specimen. */
  last: string;
}

/** The glass button in each role and at three heights. */
export class GlassButtonSpecimen extends StatefulComponent<{}, LastTapState> {
  state: LastTapState = { last: '还没有点按' };

  private readonly themeSource = new GlassThemeSource(this);

  private readonly roleHandlers = BUTTON_ROLES.map(item => () => this.setState({ last: `点按了 role=${item.role}` }));
  private readonly heightHandlers = BUTTON_HEIGHTS.map(size => () => this.setState({ last: `点按了 height=${size}` }));

  onRender(): void {
    const theme = this.themeSource.resolve();
    <SpecimenRow height={height.control}>
      {BUTTON_ROLES.forEach((item, index) => {
        <SpecimenCase caption={item.role} height={height.control} last={index === BUTTON_ROLES.length - 1}>
          <GlassButton label={item.label} role={item.role} onTap={this.roleHandlers[index]} />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
    <SpecimenRow height={LARGE_CONTROL_HEIGHT}>
      {BUTTON_HEIGHTS.forEach((size, index) => {
        <SpecimenCase
          caption={size === height.control ? `高 ${size} 默认` : `高 ${size}`}
          height={LARGE_CONTROL_HEIGHT}
          last={index === BUTTON_HEIGHTS.length - 1}
        >
          <GlassButton label="按钮" role="normal" height={size} onTap={this.heightHandlers[index]} />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
    <SpecimenRow height={height.control}>
      <SpecimenCase caption="enabled=false" height={height.control}>
        <GlassButton label="取消" enabled={false} onTap={this.roleHandlers[0]} />
      </SpecimenCase>
      <SpecimenCase caption="accent · enabled=false" height={height.control} last={true}>
        <GlassButton label="确认" role="accent" enabled={false} onTap={this.roleHandlers[1]} />
      </SpecimenCase>
    </SpecimenRow>;
    <label {...type.caption} value={this.state.last} color={theme.secondaryText} />;
  }
}

// --- GlassIconButton ---

const ICON_BUTTON_SIZES = [height.compact, height.control, LARGE_CONTROL_HEIGHT];
const ICON_BUTTON_MATERIALS: GlassMaterial[] = ['liquid', 'crystal', 'opal', 'acrylic', 'vinyl'];
/** The merge group of the pair shown fusing; no other glass of the gallery is in it. */
const SPECIMEN_MERGE_GROUP = 9;
/** Space between the two buttons of the pair, close enough for them to fuse. */
const MERGE_PAIR_GAP = 6;

/** The roles other than `normal`, which a control shows by a colour. */
const COLOURED_ROLES: GlassRole[] = ['accent', 'destructive', 'positive', 'warning'];

export const GLASS_ICON_BUTTON_SPECIMEN_HEIGHT = rowsHeight(LARGE_CONTROL_HEIGHT, height.control, height.control, height.control);

/** The round glass button at three sizes, in each material tier, in each role, and as a pair in one merge group. */
export class GlassIconButtonSpecimen extends StatefulComponent<{}, TapCountState> {
  state: TapCountState = { taps: 0 };

  private onTap = (): void => {
    this.setState({ taps: this.state.taps + 1 });
  };

  onRender(): void {
    <SpecimenRow height={LARGE_CONTROL_HEIGHT}>
      {ICON_BUTTON_SIZES.forEach((size, index) => {
        <SpecimenCase
          caption={size === height.control ? `${size} 默认` : `${size}`}
          height={LARGE_CONTROL_HEIGHT}
          align="flex-start"
          last={index === ICON_BUTTON_SIZES.length - 1}
        >
          <GlassIconButton icon="search" accessibilityLabel={`${size} 点的图标按钮`} size={size} glassMaterial="liquid" onTap={this.onTap} />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
    <SpecimenRow height={height.control}>
      {ICON_BUTTON_MATERIALS.forEach((material, index) => {
        <SpecimenCase caption={material} height={height.control} align="flex-start" last={index === ICON_BUTTON_MATERIALS.length - 1}>
          <GlassIconButton icon="star" accessibilityLabel={`${material} 材质的图标按钮`} glassMaterial={material} onTap={this.onTap} />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
    <SpecimenRow height={height.control}>
      {COLOURED_ROLES.forEach((role, index) => {
        <SpecimenCase caption={role} height={height.control} align="flex-start">
          <GlassIconButton icon="check" accessibilityLabel={`${role} 角色的图标按钮`} role={role} onTap={this.onTap} />
        </SpecimenCase>;
      })}
      <SpecimenCase caption="停用" height={height.control} align="flex-start" last={true}>
        <GlassIconButton icon="check" accessibilityLabel="停用的图标按钮" enabled={false} onTap={this.onTap} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.control} last={true}>
      <SpecimenCase caption={`mergeGroup：同组靠近时相融 · 点按 ${this.state.taps}`} height={height.control} align="flex-start" last={true}>
        <layout flexDirection="row" height={height.control}>
          <layout marginRight={MERGE_PAIR_GAP}>
            <GlassIconButton icon="minus" accessibilityLabel="融合的一对：减" mergeGroup={SPECIMEN_MERGE_GROUP} glassMaterial="liquid" onTap={this.onTap} />
          </layout>
          <GlassIconButton icon="plus" accessibilityLabel="融合的一对：加" mergeGroup={SPECIMEN_MERGE_GROUP} glassMaterial="liquid" onTap={this.onTap} />
        </layout>
      </SpecimenCase>
    </SpecimenRow>;
  }
}

// --- GlassPillButton ---

export const GLASS_PILL_BUTTON_SPECIMEN_HEIGHT = rowsHeight(height.compact, height.compact, height.compact, height.compact);

interface PillSpecimenState {
  /** Whether the pill that stands for a toggle is on. */
  on: boolean;
  taps: number;
}

/** The flat pill: in each role, as a toggle, with an icon on either side, in colours given to it, and stretched. */
export class GlassPillButtonSpecimen extends StatefulComponent<{}, PillSpecimenState> {
  state: PillSpecimenState = { on: true, taps: 0 };

  private readonly themeSource = new GlassThemeSource(this);

  private onTap = (): void => {
    this.setState({ taps: this.state.taps + 1 });
  };

  private onToggle = (): void => {
    this.setState({ on: !this.state.on });
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    const { on, taps } = this.state;
    <SpecimenRow height={height.compact}>
      <SpecimenCase caption="默认" height={height.compact} align="flex-start">
        <GlassPillButton label="重置" role="normal" onTap={this.onTap} />
      </SpecimenCase>
      <SpecimenCase caption="role=accent" height={height.compact} align="flex-start">
        <GlassPillButton label="完成" role="accent" onTap={this.onTap} />
      </SpecimenCase>
      <SpecimenCase caption={on ? '作开关：开' : '作开关：关'} height={height.compact} align="flex-start" last={true}>
        <GlassPillButton label="密文" role={on ? 'accent' : 'normal'} accessibilityStateSelected={on} onTap={this.onToggle} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.compact}>
      {COLOURED_ROLES.slice(1).forEach((role, index) => {
        <SpecimenCase caption={`role=${role}`} height={height.compact} align="flex-start" last={index === COLOURED_ROLES.length - 2}>
          <GlassPillButton label="动作" role={role} onTap={this.onTap} />
        </SpecimenCase>;
      })}
    </SpecimenRow>;
    <SpecimenRow height={height.compact}>
      <SpecimenCase caption="icon" height={height.compact} align="flex-start">
        <GlassPillButton label="刷新" icon="refresh" role="normal" onTap={this.onTap} />
      </SpecimenCase>
      <SpecimenCase caption="trailingIcon" height={height.compact} align="flex-start">
        <GlassPillButton label="更多" trailingIcon="chevronDown" role="normal" onTap={this.onTap} />
      </SpecimenCase>
      <SpecimenCase caption="fillColor" height={height.compact} align="flex-start" last={true}>
        <GlassPillButton label="已选" fillColor={theme.selectionTint} contentColor={theme.selectionText} onTap={this.onTap} />
      </SpecimenCase>
    </SpecimenRow>;
    <SpecimenRow height={height.compact} last={true}>
      <SpecimenCase caption="伸展到父宽（给了视图属性）" height={height.compact}>
        <GlassPillButton label={`点按 ${taps}`} role="normal" alignSelf="stretch" onTap={this.onTap} />
      </SpecimenCase>
      <SpecimenCase caption="enabled=false" height={height.compact} align="flex-start">
        <GlassPillButton label="重置" enabled={false} onTap={this.onTap} />
      </SpecimenCase>
      <SpecimenCase caption="accent · 停用" height={height.compact} align="flex-start" last={true}>
        <GlassPillButton label="完成" role="accent" enabled={false} onTap={this.onTap} />
      </SpecimenCase>
    </SpecimenRow>;
  }
}
