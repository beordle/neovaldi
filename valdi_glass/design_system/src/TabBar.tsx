import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { Device } from 'valdi_core/src/Device';
import { systemFont, systemSemiboldFont } from 'valdi_core/src/SystemFont';
import { Icon, IconName } from './Icon';
import { triggerHaptic } from './haptics';
import { themeColors } from './tokens';

export type TabBarItem = {
  id: string;
  title: string;
  icon: IconName;
  badge?: string;
};

type Props = {
  id: string;
  label: string;
  items: readonly TabBarItem[];
  value: string;
  activeColor?: string;
  dark?: boolean;
  immediateOnTouch?: boolean;
  onChange(id: string): void;
};

type State = {
  displayedIndex: number;
  pressingIndex: number;
  trackWidth: number;
};

const isWeb = typeof (globalThis as { document?: unknown }).document !== 'undefined';

/** Cross-platform iOS 27 floating capsule tab bar with animated selection pill. */
export class TabBar extends StatefulComponent<Props, State> {
  state: State = { displayedIndex: 0, pressingIndex: -1, trackWidth: 0 };
  private touchHandledAt = 0;

  private resolveIndex(): number {
    return Math.max(0, this.viewModel.items.findIndex(item => item.id === this.viewModel.value));
  }

  onCreate(): void {
    this.setState({ displayedIndex: this.resolveIndex() });
  }

  onViewModelUpdate(previousViewModel?: Readonly<Props>): void {
    const nextIndex = this.resolveIndex();
    if (!previousViewModel || previousViewModel.items.length !== this.viewModel.items.length) {
      if (nextIndex !== this.state.displayedIndex) {
        this.setState({ displayedIndex: nextIndex });
      }
      return;
    }
    if (previousViewModel.value !== this.viewModel.value && nextIndex !== this.state.displayedIndex) {
      this.animate({ stiffness: 320, damping: 28 }, () => {
        this.setState({ displayedIndex: nextIndex });
      });
    }
  }

  private setPressing(pressingIndex: number): void {
    if (this.state.pressingIndex === pressingIndex) return;
    this.animate({ duration: 0.1, curve: AnimationCurve.EaseOut }, () => {
      this.setState({ pressingIndex });
    });
  }

  private selectTab(index: number, id: string): void {
    if (index !== this.state.displayedIndex) {
      triggerHaptic('selection');
      this.animate({ stiffness: 320, damping: 28 }, () => {
        this.setState({ displayedIndex: index });
      });
    } else {
      triggerHaptic('light');
    }
    this.viewModel.onChange(id);
  }

  private get immediateNativeTouch(): boolean {
    return Boolean(this.viewModel.immediateOnTouch) && !isWeb;
  }

  onRender(): void {
    const { id, label, items, activeColor, dark } = this.viewModel;
    const c = themeColors(dark);
    const android = Device.isAndroid();
    const tabWidth = items.length ? 100 / items.length : 0;
    const immediate = this.immediateNativeTouch;
    <glass accessibilityId={id} accessibilityLabel={label} width="100%" height={62} padding={4}
      borderRadius={31} glassStyle="regular"
      glassTintColor={dark ? 'rgba(28, 28, 32, 0.16)' : 'rgba(255, 255, 255, 0.08)'}
      backgroundColor={android ? (dark ? 'rgba(28, 28, 32, 0.92)' : 'rgba(255, 255, 255, 0.90)') : undefined}
      borderWidth={android ? 0.5 : undefined}
      borderColor={android ? (dark ? 'rgba(255, 255, 255, 0.12)' : 'rgba(17, 17, 24, 0.06)') : undefined}
      boxShadow="complex 0 8 24 rgba(20, 20, 30, 0.10)">
      <view width="100%" height="100%" flexDirection="row" alignItems="center"
        onLayout={frame => {
          if (frame.width > 0 && frame.width !== this.state.trackWidth) {
            this.setState({ trackWidth: frame.width });
          }
        }}
        onDrag={immediate ? event => {
          if (event.state === 2) {
            this.touchHandledAt = Date.now();
            this.setPressing(-1);
            return;
          }
          if (this.state.trackWidth <= 0 || !items.length) return;
          const target = Math.max(0, Math.min(items.length - 1, Math.floor((event.x / this.state.trackWidth) * items.length)));
          this.touchHandledAt = Date.now();
          this.setPressing(target);
          if (target !== this.state.displayedIndex) {
            this.selectTab(target, items[target].id);
          }
        } : undefined}>
        {items.length > 0 && <view class="oc-tab-indicator" position="absolute" top={0} bottom={0}
          left={`${this.state.displayedIndex * tabWidth}%`} width={`${tabWidth}%`}
          borderRadius={27} backgroundColor={dark ? 'rgba(120, 120, 128, 0.28)' : 'rgba(120, 120, 128, 0.16)'}
          accessibilityNavigation="ignored" />}
        {items.forEach((item, index) => {
          const selected = index === this.state.displayedIndex;
          const pressing = index === this.state.pressingIndex;
          const tint = selected ? (activeColor ?? c.accent) : c.ink;
          <view key={item.id} class="oc-pill-button" accessibilityId={`${id}-${item.id}`} accessibilityLabel={item.title}
            accessibilityCategory="button" accessibilityStateSelected={selected}
            touchAreaExtension={6}
            onTouchStart={() => {
              this.setPressing(index);
              if (immediate) {
                this.touchHandledAt = Date.now();
                this.selectTab(index, item.id);
              }
            }}
            onTouchEnd={() => {
              if (immediate) this.touchHandledAt = Date.now();
              this.setPressing(-1);
            }}
            onTap={() => {
              if (immediate && Date.now() - this.touchHandledAt < 350) return;
              this.selectTab(index, item.id);
            }}
            flexGrow={1} flexBasis={0} minWidth={0} height="100%" borderRadius={27}
            scaleX={pressing ? 0.95 : 1} scaleY={pressing ? 0.95 : 1}
            justifyContent="center" alignItems="center" gap={2}
            opacity={selected ? 1 : pressing ? 0.92 : 0.72}>
            <view width={26} height={24} justifyContent="center" alignItems="center">
              <Icon name={item.icon} size={22} color={tint} />
              {item.badge && <view position="absolute" top={-1} right={-7} paddingLeft={4} paddingRight={4}
                minWidth={15} height={15} borderRadius={8} backgroundColor={c.danger} justifyContent="center" alignItems="center">
                <label value={item.badge} font={systemSemiboldFont(10)} color="#FFFFFF" />
              </view>}
            </view>
            <label value={item.title} font={selected ? systemSemiboldFont(10) : systemFont(10)} color={tint}
              numberOfLines={1} />
          </view>;
        })}
      </view>
    </glass>;
  }
}
