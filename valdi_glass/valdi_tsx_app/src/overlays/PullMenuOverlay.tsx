import { Device } from 'valdi_core/src/Device';
import { GlassAnchor, GlassAnchorBounds, hangFrom } from 'glass_kit/src/GlassAnchor';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMenuRow } from 'glass_kit/src/GlassMenuRow';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { MENU_CHOICES, PullMenuSource } from '../stores/PullMenuStore';
import { OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { height, radius, spacing, type } = GLASS_METRICS;

const MENU_WIDTH = 264;
const HEADER_HEIGHT = 24;
/** The menu's own height: its header, a row for each choice and the two buttons, inside its padding. */
const MENU_HEIGHT =
  spacing.menuPadding * 2 +
  HEADER_HEIGHT +
  spacing.gap +
  height.menuRow * MENU_CHOICES.length +
  spacing.rowGap * (MENU_CHOICES.length - 1) +
  spacing.gap +
  height.pill;

export interface PullMenuViewModel extends OverlayViewModel {
  /** Where the card that opened the menu was, which it hangs from. Without one the menu is centred. */
  anchor?: GlassAnchor;
  /** The screen the menu stays on, and the gap it keeps to its card. */
  bounds: GlassAnchorBounds;
  gap: number;
}

/**
 * Pull-down menu of single-choice rows, with two buttons that change the unread badge. The
 * choice and the badge are the pull menu store's, which the menu's trigger card and the dock show.
 */
export class PullMenuOverlay extends PresentedOverlay<PullMenuViewModel> {
  private readonly pullMenuSource = new PullMenuSource(this);

  private readonly choiceHandlers = MENU_CHOICES.map(choice => () => {
    this.viewModel.onDismiss();
    this.animate(GlassMotion.dismiss, () => this.pullMenuSource.store?.choose(choice));
  });

  private onClearBadge = (): void => {
    this.viewModel.onDismiss();
    this.animate(GlassMotion.dismiss, () => this.pullMenuSource.store?.clearBadge());
  };

  private onAddBadge = (): void => {
    this.pullMenuSource.store?.addBadge();
  };

  onRender(): void {
    const { open, anchor, bounds, gap, onDismiss } = this.viewModel;
    const place = anchor === undefined ? undefined : hangFrom(anchor, MENU_WIDTH, MENU_HEIGHT, bounds, gap, Device.isRTL());
    const { panelTint, secondaryText, accentText, destructiveText, modalScrim } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const { choice: menuChoice, badgeCount } = this.pullMenuSource.resolve();
    <GlassOverlay
      open={open}
      onDismiss={onDismiss}
      placement={place === undefined ? 'center' : 'free'}
      anchored={place !== undefined}
      scrimColor={modalScrim}
    >
      <LiquidGlass
        {...GlassMaterials.menu}
        position={place === undefined ? undefined : 'absolute'}
        left={place?.left}
        top={place?.top}
        width={MENU_WIDTH}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.menuPadding}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={HEADER_HEIGHT} marginBottom={spacing.gap}>
          <label {...type.bodyStrong} value="SwiftUI.Menu 声场选项" color={secondaryText} width={160} />
          <label {...type.labelStrong} value={`未读 ${badgeCount}`} textAlign="right" color={destructiveText} width={64} />
        </view>
        {MENU_CHOICES.forEach((mc, mi) => {
          <GlassMenuRow
            title={mc}
            selected={menuChoice === mc}
            divided={mi < MENU_CHOICES.length - 1}
            marginBottom={mi < MENU_CHOICES.length - 1 ? spacing.rowGap : 0}
            onTap={this.choiceHandlers[mi]}
          />;
        })}
        <view flexDirection="row" marginTop={spacing.gap}>
          <GlassPillButton
            label="清零徽标"
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            marginRight={spacing.gap}
            contentColor={destructiveText}
            onTap={this.onClearBadge}
          />
          <GlassPillButton
            label="徽标 +1"
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            contentColor={accentText}
            onTap={this.onAddBadge}
          />
        </view>
      </LiquidGlass>
    </GlassOverlay>;
  }
}
