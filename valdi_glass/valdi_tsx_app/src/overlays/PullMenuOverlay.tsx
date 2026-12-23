import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMenuRow } from 'glass_kit/src/GlassMenuRow';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPillButton } from 'glass_kit/src/GlassPillButton';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { MENU_CHOICES, PullMenuSource } from '../stores/PullMenuStore';
import { MODAL_SCRIM, OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

const { radius, spacing, type } = GLASS_METRICS;

/**
 * Pull-down menu of single-choice rows, with two buttons that change the unread badge. The
 * choice and the badge are the pull menu store's, which the menu's trigger card and the dock show.
 */
export class PullMenuOverlay extends PresentedOverlay<OverlayViewModel> {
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
    const { open, onDismiss } = this.viewModel;
    const { panelTint, secondaryText, accent, destructive, accentText, destructiveText } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const { choice: menuChoice, badgeCount } = this.pullMenuSource.resolve();
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor={MODAL_SCRIM}>
      <LiquidGlass
        {...GlassMaterials.menu}
        width={264}
        borderRadius={radius.panel}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={spacing.menuPadding}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24} marginBottom={spacing.gap}>
          <label {...type.bodyStrong} value="SwiftUI.Menu 声场选项" color={secondaryText} width={160} />
          <label {...type.labelStrong} value={`未读 ${badgeCount}`} textAlign="right" color={destructiveText} width={64} />
        </view>
        {MENU_CHOICES.forEach((mc, mi) => {
          <GlassMenuRow
            title={mc}
            selected={menuChoice === mc}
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
            fillColor={withAlpha(destructive, 0.22)}
            contentColor={destructive}
            onTap={this.onClearBadge}
          />
          <GlassPillButton
            label="徽标 +1"
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            fillColor={withAlpha(accent, 0.24)}
            contentColor={accentText}
            onTap={this.onAddBadge}
          />
        </view>
      </LiquidGlass>
    </GlassOverlay>;
  }
}
