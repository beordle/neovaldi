import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { systemFont, systemSemiboldFont } from 'valdi_core/src/SystemFont';
import { Icon } from './Icon';
import { triggerHaptic } from './haptics';
import { themeColors } from './tokens';

export type BentoGlyphName =
  | 'channel'
  | 'skill'
  | 'memory'
  | 'connectors'
  | 'files'
  | 'website'
  | 'model'
  | 'manage'
  | 'diagnostics'
  | 'settings'
  | 'botProfile';

/**
 * Multi-tone layered geometric Codex badge rendered purely with native Valdi views
 * for crisp Retina display across iOS UIKit, Android ValdiRootView, and Web.
 */
export class BentoGlyph extends Component<{ name: BentoGlyphName; muted?: boolean }> {
  onRender(): void {
    const { name, muted } = this.viewModel;
    <view width={30} height={30} justifyContent="center" alignItems="center"
      opacity={muted ? 0.46 : 1} accessibilityNavigation="ignored">
      {this.renderShape(name)}
    </view>;
  }

  private renderShape(name: BentoGlyphName): void {
    if (name === 'channel') {
      <view width={28} height={24} borderRadius={8} backgroundColor="rgba(56, 189, 248, 0.18)"
        justifyContent="center" alignItems="center">
        <view width={20} height={16} borderRadius={8} borderWidth={1.8} borderColor="#38BDF8"
          justifyContent="center" alignItems="center">
          <view width={12} height={10} borderRadius={5} borderWidth={1.8} borderColor="#0284C7"
            justifyContent="center" alignItems="center">
            <view width={5} height={5} borderRadius={3} backgroundColor="#0284C7" />
          </view>
        </view>
      </view>;
      return;
    }
    if (name === 'skill') {
      <view width={26} height={26} borderRadius={9} backgroundColor="#2563EB"
        justifyContent="center" alignItems="center">
        <view flexDirection="row" alignItems="flex-end" gap={2}>
          <label value="›" font={systemSemiboldFont(15)} color="#FFFFFF" />
          <view width={6} height={2.2} borderRadius={1} backgroundColor="#93C5FD" marginBottom={3} />
        </view>
      </view>;
      return;
    }
    if (name === 'memory') {
      <view width={26} height={24} justifyContent="center" alignItems="center">
        <view position="absolute" bottom={1} width={22} height={9} borderRadius={5} backgroundColor="#C4B5FD" />
        <view position="absolute" top={7} width={22} height={9} borderRadius={5} backgroundColor="#8B5CF6" />
        <view position="absolute" top={2} width={22} height={9} borderRadius={5} backgroundColor="#6D28D9"
          justifyContent="center" paddingLeft={4}>
          <view width={6} height={2} borderRadius={1} backgroundColor="rgba(255, 255, 255, 0.65)" />
        </view>
      </view>;
      return;
    }
    if (name === 'connectors') {
      <view width={26} height={26} borderRadius={13} borderWidth={2.4} borderColor="#2DD4BF"
        justifyContent="center" alignItems="center">
        <view width={11} height={11} borderRadius={4} backgroundColor="#0D9488"
          justifyContent="center" alignItems="center">
          <view width={4} height={4} borderRadius={2} backgroundColor="#CCFBF1" />
        </view>
      </view>;
      return;
    }
    if (name === 'files') {
      <view width={28} height={26}>
        <view position="absolute" right={2} top={2} width={17} height={20} borderRadius={4.5}
          backgroundColor="#F59E0B" />
        <view position="absolute" left={3} bottom={1} width={18} height={20} borderRadius={4.5}
          backgroundColor="#FDE047" paddingTop={5} paddingLeft={4}>
          <view width={9} height={2} borderRadius={1} backgroundColor="rgba(180, 83, 9, 0.38)" />
        </view>
      </view>;
      return;
    }
    if (name === 'website') {
      <view width={26} height={24} gap={3}>
        <view flexDirection="row" gap={3} flexGrow={1}>
          <view flexGrow={1} borderRadius={3.5} backgroundColor="#38BDF8" />
          <view width={9} borderRadius={3} backgroundColor="#BAE6FD" />
        </view>
        <view flexDirection="row" gap={3} flexGrow={1}>
          <view width={9} borderRadius={3} backgroundColor="#7DD3FC" />
          <view flexGrow={1} borderRadius={3.5} backgroundColor="#0EA5E9" />
        </view>
      </view>;
      return;
    }
    if (name === 'model') {
      <view width={26} height={22} justifyContent="space-between" paddingTop={3} paddingBottom={3}>
        <view width="100%" height={7} justifyContent="center">
          <view width="100%" height={2.4} borderRadius={1.2} backgroundColor="#A855F7" />
          <view position="absolute" left={5} width={8} height={8} borderRadius={4}
            backgroundColor="#FFFFFF" borderWidth={2.4} borderColor="#9333EA" />
        </view>
        <view width="100%" height={7} justifyContent="center">
          <view width="100%" height={2.4} borderRadius={1.2} backgroundColor="#A855F7" />
          <view position="absolute" right={5} width={8} height={8} borderRadius={4}
            backgroundColor="#FFFFFF" borderWidth={2.4} borderColor="#9333EA" />
        </view>
      </view>;
      return;
    }
    if (name === 'diagnostics') {
      <view width={26} height={26} borderRadius={13} backgroundColor="#FFE4E6"
        flexDirection="row" alignItems="center" justifyContent="center" gap={2}>
        <view width={2.5} height={7} borderRadius={1.5} backgroundColor="#FB7185" />
        <view width={2.5} height={14} borderRadius={1.5} backgroundColor="#E11D48" />
        <view width={2.5} height={10} borderRadius={1.5} backgroundColor="#F43F5E" />
        <view width={2.5} height={5} borderRadius={1.5} backgroundColor="#FB7185" />
      </view>;
      return;
    }
    if (name === 'settings') {
      <view width={26} height={26} borderRadius={13} backgroundColor="#EEF2FF"
        justifyContent="center" alignItems="center">
        <view width={11} height={11} borderRadius={6} borderWidth={2.4} borderColor="#4F46E5" />
      </view>;
      return;
    }
    if (name === 'botProfile') {
      <view width={26} height={26} borderRadius={13} backgroundColor="#F3E8FF"
        justifyContent="center" alignItems="center" gap={2}>
        <view width={7} height={7} borderRadius={4} backgroundColor="#7E22CE" />
        <view width={13} height={5} borderRadius={3} backgroundColor="#A855F7" />
      </view>;
      return;
    }
    // 'manage'
    <view width={26} height={24} borderRadius={7} backgroundColor="#F2F2F7"
      justifyContent="center" paddingLeft={6} paddingRight={6} gap={3.2}>
      <view width={13} height={2} borderRadius={1} backgroundColor="#6E6E77" />
      <view flexDirection="row" alignItems="center" justifyContent="space-between">
        <view width={8} height={2} borderRadius={1} backgroundColor="#6E6E77" />
        <view width={4} height={4} borderRadius={2} backgroundColor="#7063FE" />
      </view>
      <view width={11} height={2} borderRadius={1} backgroundColor="#6E6E77" />
    </view>;
  }
}

export type BentoCardProps = {
  id: string;
  title: string;
  status?: string;
  statusTone?: 'default' | 'warning';
  glyph: BentoGlyphName;
  compact?: boolean;
  mutedTitle?: boolean;
  expandable?: boolean;
  expanded?: boolean;
  locked?: boolean;
  disabled?: boolean;
  dark?: boolean;
  onPress(): void;
};

type State = { pressing: boolean };

/**
 * Codex-inspired 2-column Bento capability card:
 * top-left crisp title, top-right status/chevron, bottom-left colorful layered glyph,
 * and responsive spring press feedback.
 */
export class BentoCard extends StatefulComponent<BentoCardProps, State> {
  state: State = { pressing: false };

  private setPressing(pressing: boolean): void {
    if (this.state.pressing === pressing) return;
    this.animate({ duration: 0.1, curve: AnimationCurve.EaseOut }, () => {
      this.setState({ pressing });
    });
  }

  onRender(): void {
    const {
      id, title, status, statusTone = 'default', glyph, compact,
      mutedTitle, expandable, expanded, locked, disabled, dark, onPress,
    } = this.viewModel;
    const c = themeColors(dark);
    const pressing = this.state.pressing && !disabled;
    const titleColor = locked || disabled ? c.disabled : mutedTitle ? c.muted : c.ink;
    const statusColor = statusTone === 'warning' ? '#D97706' : c.muted;

    <view accessibilityId={id}
      accessibilityLabel={status ? `${title}，${status}` : title}
      accessibilityCategory="button"
      accessibilityStateDisabled={disabled}
      accessibilityStateSelected={expandable ? Boolean(expanded) : undefined}
      touchAreaExtension={3}
      onTouchStart={disabled ? undefined : () => this.setPressing(true)}
      onTouchEnd={disabled ? undefined : () => this.setPressing(false)}
      onTap={disabled ? undefined : () => {
        triggerHaptic(expandable ? 'selection' : 'light');
        onPress();
      }}
      width="100%" height={compact ? 92 : 102}
      padding={15} borderRadius={22}
      backgroundColor={locked
        ? (dark ? 'rgba(28, 28, 30, 0.62)' : 'rgba(255, 255, 255, 0.68)')
        : c.surface}
      borderWidth={0.5}
      borderColor={dark ? c.border : 'rgba(17, 17, 24, 0.05)'}
      boxShadow={locked ? undefined : 'complex 0 2 10 rgba(17, 17, 24, 0.025)'}
      justifyContent="space-between"
      scaleX={pressing ? 0.975 : 1} scaleY={pressing ? 0.975 : 1}
      opacity={disabled ? 0.48 : pressing ? 0.65 : 1}>

      {/* Top Row: Title + Right Status / Chevron */}
      <view width="100%" flexDirection="row" alignItems="center" justifyContent="space-between" gap={6}>
        <label value={title} font={systemSemiboldFont(compact ? 14.5 : 15.5)} color={titleColor}
          flexShrink={1} minWidth={0} numberOfLines={1} />
        {expandable ? (
          <view width={18} height={18} alignItems="flex-end" justifyContent="center"
            accessibilityNavigation="ignored">
            <Icon name={expanded ? 'chevronUp' : 'chevronRight'} size={14} color={c.muted} />
          </view>
        ) : status ? (
          <label value={status}
            font={statusTone === 'warning' ? systemSemiboldFont(11.5) : systemFont(11.5)}
            color={statusColor}
            maxWidth="54%" numberOfLines={1} textAlign="right" />
        ) : null}
      </view>

      {/* Bottom Row: Codex Colorful Glyph (+ optional compact status) */}
      <view width="100%" flexDirection="row" alignItems="flex-end" justifyContent="space-between" gap={6}>
        <BentoGlyph name={glyph} muted={locked || disabled} />
        {compact && status ? (
          <label value={status} font={systemFont(11)} color={c.muted}
            flexShrink={1} numberOfLines={1} textAlign="right" />
        ) : null}
      </view>
    </view>;
  }
}
