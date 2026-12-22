import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { systemFont, systemSemiboldFont } from 'valdi_core/src/SystemFont';
import { triggerHaptic } from './haptics';
import { themeColors } from './tokens';

export type ThumbnailStripItem = {
  id: string;
  title: string;
  surfaceColor: string;
  imageUri?: string;
  badge?: string;
  actionSlot?: boolean;
};

type Props = {
  id: string;
  label: string;
  items: readonly ThumbnailStripItem[];
  selectedIndex: number;
  showCaptions?: boolean;
  disabled?: boolean;
  dark?: boolean;
  onSelect(index: number, item: ThumbnailStripItem): void;
};

type State = {
  pressingIndex: number;
};

/**
 * 1:1 iOS Home-Screen-Icon-proportioned (64x64pt) squircle image thumbnail strip
 * with spring lift, selection ring, and tactile press feedback.
 */
export class ThumbnailStrip extends StatefulComponent<Props, State> {
  state: State = { pressingIndex: -1 };

  private setPressing(index: number): void {
    if (this.state.pressingIndex === index) return;
    this.animate({ duration: 0.1, curve: AnimationCurve.EaseOut }, () => {
      this.setState({ pressingIndex: index });
    });
  }

  onRender(): void {
    const { id, label, items, selectedIndex, showCaptions = true, disabled, dark, onSelect } = this.viewModel;
    const c = themeColors(dark);
    const ringColor = dark ? '#F5F5F7' : '#111111';

    <view accessibilityId={id} accessibilityLabel={label}
      width="100%" flexDirection="row" alignItems="flex-start" justifyContent="space-between"
      paddingLeft={6} paddingRight={6} opacity={disabled ? 0.52 : 1}>
      {items.forEach((item, index) => {
        const selected = index === selectedIndex;
        const pressing = !disabled && index === this.state.pressingIndex;
        const scale = pressing ? 0.92 : selected ? 1.03 : 1;
        const liftY = selected && !pressing ? -2 : 0;

        <view key={item.id} accessibilityId={`${id}-item-${item.id}`}
          accessibilityLabel={item.badge ? `${item.title}，${item.badge}` : item.title}
          accessibilityCategory="button"
          accessibilityStateSelected={selected}
          accessibilityStateDisabled={disabled}
          touchAreaExtension={4}
          onTouchStart={disabled ? undefined : () => this.setPressing(index)}
          onTouchEnd={disabled ? undefined : () => this.setPressing(-1)}
          onTap={disabled ? undefined : () => {
            triggerHaptic(selected ? 'light' : 'selection');
            this.animate({ stiffness: 340, damping: 24 }, () => {
              this.setState({ pressingIndex: -1 });
            });
            onSelect(index, item);
          }}
          alignItems="center" gap={6}
          scaleX={scale} scaleY={scale} translationY={liftY}>

          {/* Outer selection halo ring */}
          <view width={68} height={68} borderRadius={18}
            padding={2}
            borderWidth={selected ? 2 : 0}
            borderColor={selected ? ringColor : 'transparent'}
            boxShadow={selected
              ? 'complex 0 6 16 rgba(17, 17, 24, 0.12)'
              : 'complex 0 2 6 rgba(17, 17, 24, 0.04)'}
            justifyContent="center" alignItems="center">

            {/* 1:1 64pt Desktop Squircle Thumbnail */}
            <view width={64} height={64} borderRadius={16}
              backgroundColor={item.actionSlot ? (dark ? c.surface : '#FFFFFF') : item.surfaceColor}
              borderWidth={item.actionSlot ? 1 : (selected ? 0 : 0.5)}
              borderColor={item.actionSlot
                ? (dark ? 'rgba(235, 235, 245, 0.24)' : 'rgba(17, 17, 24, 0.14)')
                : (dark ? 'rgba(255, 255, 255, 0.10)' : 'rgba(17, 17, 24, 0.06)')}
              opacity={selected || item.actionSlot ? 1 : 0.8}
              justifyContent={item.actionSlot ? 'center' : 'flex-end'}
              alignItems="center"
              slowClipping={true}>

              {/* Specular top highlight */}
              {!item.actionSlot && (
                <view position="absolute" top={0} left={0} right={0} height={26}
                  backgroundColor="rgba(255, 255, 255, 0.34)" accessibilityNavigation="ignored" />
              )}

              {/* Active micro badge (e.g. 生效) */}
              {item.badge && (
                <view position="absolute" top={4} left={4}
                  paddingLeft={5} paddingRight={5} height={15} borderRadius={8}
                  backgroundColor="rgba(17, 17, 24, 0.80)"
                  justifyContent="center" alignItems="center"
                  accessibilityNavigation="ignored">
                  <label value={item.badge} font={systemSemiboldFont(9)} color="#FFFFFF" numberOfLines={1} />
                </view>
              )}

              {/* Content: Either geometric dice action icon or 3D mascot portrait */}
              {item.actionSlot ? (
                <view width={24} height={24} borderRadius={6}
                  borderWidth={1.8} borderColor={c.ink}
                  justifyContent="space-between" padding={4}
                  accessibilityNavigation="ignored">
                  <view flexDirection="row" justifyContent="space-between">
                    <view width={3.6} height={3.6} borderRadius={2} backgroundColor={c.ink} />
                    <view width={3.6} height={3.6} borderRadius={2} backgroundColor="transparent" />
                  </view>
                  <view alignItems="center">
                    <view width={4} height={4} borderRadius={2} backgroundColor="#7063FE" />
                  </view>
                  <view flexDirection="row" justifyContent="space-between">
                    <view width={3.6} height={3.6} borderRadius={2} backgroundColor="transparent" />
                    <view width={3.6} height={3.6} borderRadius={2} backgroundColor={c.ink} />
                  </view>
                </view>
              ) : item.imageUri ? (
                <image src={item.imageUri} width={52} height={52} objectFit="contain"
                  translationY={2} accessibilityNavigation="ignored" />
              ) : (
                <view width={34} height={34} borderRadius={17} marginBottom={12}
                  backgroundColor="rgba(255, 255, 255, 0.65)" accessibilityNavigation="ignored" />
              )}
            </view>
          </view>

          {showCaptions && (
            <label value={item.title}
              font={selected ? systemSemiboldFont(11.5) : systemFont(11.5)}
              color={selected ? c.ink : c.muted}
              numberOfLines={1} textAlign="center" />
          )}
        </view>;
      })}
    </view>;
  }
}
