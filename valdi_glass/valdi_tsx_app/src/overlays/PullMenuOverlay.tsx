import { withAlpha } from 'glass_kit/src/GlassColor';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GlassMotion } from 'glass_kit/src/GlassMotion';
import { GlassOverlay } from 'glass_kit/src/GlassOverlay';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { systemBoldFont, systemFont } from 'valdi_core/src/SystemFont';
import { MENU_CHOICES, PullMenuSource } from '../stores/PullMenuStore';
import { MODAL_SCRIM, OverlayViewModel, PresentedOverlay } from './PresentedOverlay';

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
    const { panelTint, primaryText, secondaryText, accent, destructive, accentText } = this.themeSource.resolve();
    const { activeMaterial } = this.opticsSource.resolve();
    const { choice: menuChoice, badgeCount } = this.pullMenuSource.resolve();
    const chosenFill = withAlpha(accent, 0.22);
    <GlassOverlay open={open} onDismiss={onDismiss} placement="center" scrimColor={MODAL_SCRIM}>
      <LiquidGlass
        {...GlassMaterials.menu}
        width={264}
        borderRadius={26}
        glassTint={panelTint}
        glassMaterial={activeMaterial}
        flexDirection="column"
        padding={14}
      >
        <view flexDirection="row" justifyContent="space-between" alignItems="center" height={24} marginBottom={10}>
          <label value="SwiftUI.Menu 声场选项" font={systemBoldFont(13)} color={secondaryText} width={160} height={18} />
          <label value={`未读 ${badgeCount}`} font={systemBoldFont(12)} textAlign="right" color={destructive} width={64} height={18} />
        </view>
        {MENU_CHOICES.forEach((mc, mi) => {
          const chosen = menuChoice === mc;
          <GlassPlatter
            width="100%"
            height={40}
            borderRadius={12}
            marginBottom={6}
            fillColor={chosen ? chosenFill : undefined}
            flexDirection="row"
            alignItems="center"
            justifyContent="space-between"
            paddingLeft={12}
            paddingRight={12}
            onTap={this.choiceHandlers[mi]}
          >
            <label value={mc} font={chosen ? systemBoldFont(14) : systemFont(14)} color={primaryText} width={160} height={18} />
            {chosen ? <GlassIcon name="check" size={18} color={accentText} /> : undefined}
          </GlassPlatter>;
        })}
        <view flexDirection="row" height={36} marginTop={4}>
          <GlassPressable
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={36}
            marginRight={6}
            borderRadius={14}
            backgroundColor={withAlpha(destructive, 0.22)}
            justifyContent="center"
            alignItems="center"
            onTap={this.onClearBadge}
          >
            <label value="清零徽标" font={systemBoldFont(12)} textAlign="center" color={destructive} width={96} height={16} />
          </GlassPressable>
          <GlassPressable
            flexGrow={1}
            flexShrink={1}
            flexBasis={0}
            height={36}
            borderRadius={14}
            backgroundColor={withAlpha(accent, 0.24)}
            justifyContent="center"
            alignItems="center"
            onTap={this.onAddBadge}
          >
            <label value="徽标 +1" font={systemBoldFont(12)} textAlign="center" color={accentText} width={96} height={16} />
          </GlassPressable>
        </view>
      </LiquidGlass>
    </GlassOverlay>;
  }
}
