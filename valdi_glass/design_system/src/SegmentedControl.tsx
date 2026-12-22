import { AnimationCurve } from 'valdi_core/src/AnimationOptions';
import { StatefulComponent } from 'valdi_core/src/Component';
import { triggerHaptic } from './haptics';
import { radii, themeColors, type } from './tokens';

type Option = { id: string; title: string; disabled?: boolean };
type Props = { id: string; label: string; value: string; options: readonly Option[]; disabled?: boolean; dark?: boolean; onChange(value: string): void };
type State = { displayedIndex: number; pressingIndex: number; trackWidth: number };

const isWeb = typeof (globalThis as { document?: unknown }).document !== 'undefined';

export class SegmentedControl extends StatefulComponent<Props, State> {
  state: State = { displayedIndex: 0, pressingIndex: -1, trackWidth: 0 };
  private dragCommittedAt = 0;

  private resolveIndex(): number {
    return this.viewModel.options.findIndex(option => option.id === this.viewModel.value);
  }

  onCreate(): void {
    this.setState({ displayedIndex: this.resolveIndex() });
  }

  onViewModelUpdate(previousViewModel?: Readonly<Props>): void {
    const nextIndex = this.resolveIndex();
    if (!previousViewModel || (previousViewModel.value !== this.viewModel.value && nextIndex !== this.state.displayedIndex)) {
      this.setState({ displayedIndex: nextIndex });
    }
  }

  private setPressing(pressingIndex: number): void {
    if (this.state.pressingIndex === pressingIndex) return;
    this.animate({ duration: 0.1, curve: AnimationCurve.EaseOut }, () => {
      this.setState({ pressingIndex });
    });
  }

  private selectOption(index: number, id: string): void {
    if (index >= 0 && index !== this.state.displayedIndex) {
      triggerHaptic('selection');
      this.animate({ stiffness: 320, damping: 28 }, () => {
        this.setState({ displayedIndex: index });
      });
    }
    this.viewModel.onChange(id);
  }

  onRender(): void {
    const { id, label, value, options, disabled, dark } = this.viewModel;
    const c = themeColors(dark);
    const displayedIndex = this.state.displayedIndex;
    const pressingThumb = !isWeb && this.state.pressingIndex >= 0 && this.state.pressingIndex === displayedIndex;
    const segmentWidth = options.length ? 100 / options.length : 0;
    <view class="oc-segment-track" accessibilityId={id} accessibilityLabel={label}
      borderRadius={radii.pill} backgroundColor={c.trackSoft} padding={2} opacity={disabled ? 0.55 : 1}>
      <view class="oc-segment-options" flexDirection="row"
        onLayout={frame => {
          if (frame.width > 0 && frame.width !== this.state.trackWidth) {
            this.setState({ trackWidth: frame.width });
          }
        }}
        onDrag={!isWeb && !disabled ? event => {
          if (this.state.trackWidth <= 0 || options.length < 2) return;
          const index = Math.max(0, Math.min(options.length - 1, Math.floor((event.x / this.state.trackWidth) * options.length)));
          const target = options[index];
          if (event.state === 2) {
            this.setPressing(-1);
            if (target && !target.disabled) {
              this.dragCommittedAt = Date.now();
              this.selectOption(index, target.id);
            }
            return;
          }
          if (target && !target.disabled) {
            this.setPressing(index);
            if (index !== this.state.displayedIndex) {
              triggerHaptic('selection');
              this.animate({ stiffness: 320, damping: 28 }, () => {
                this.setState({ displayedIndex: index });
              });
            }
          }
        } : undefined}>
        {displayedIndex >= 0 && <view class="oc-segment-thumb" position="absolute" left={`${displayedIndex * segmentWidth}%`}
          width={`${segmentWidth}%`} top={0} bottom={0} borderRadius={radii.pill} backgroundColor={dark ? c.recessed : c.surface}
          scaleX={pressingThumb ? 1.03 : 1} scaleY={pressingThumb ? 1.06 : 1}
          boxShadow="complex 0 1 4 rgba(20, 20, 30, 0.14)" accessibilityNavigation="ignored" />}
        {options.forEach((option, index) => {
          const selected = displayedIndex >= 0 ? index === displayedIndex : option.id === value;
          const optionDisabled = disabled || option.disabled;
          const pressing = !isWeb && !optionDisabled && index === this.state.pressingIndex;
          <view key={option.id} class="oc-pill-button oc-segment-option"
            accessibilityId={`${id}-${option.id}`} accessibilityLabel={option.title}
            accessibilityCategory="button" accessibilityStateSelected={selected} accessibilityStateDisabled={optionDisabled}
            touchAreaExtension={4}
            onTouchStart={optionDisabled ? undefined : () => this.setPressing(index)}
            onTouchEnd={optionDisabled ? undefined : () => this.setPressing(-1)}
            onTap={optionDisabled ? undefined : () => {
              if (!isWeb && Date.now() - this.dragCommittedAt < 250) return;
              this.selectOption(index, option.id);
            }}
            flexGrow={1} flexBasis={0} minWidth={0} minHeight={44} padding={5} justifyContent="center" alignItems="center"
            scaleX={pressing && !selected ? 0.96 : 1} scaleY={pressing && !selected ? 0.96 : 1}
            opacity={pressing && !selected ? 0.72 : 1}
            borderRadius={radii.pill}>
            <label value={option.title} font={type.button} color={optionDisabled ? c.disabled : c.ink}
              textAlign="center" numberOfLines={0} />
          </view>;
        })}
      </view>
    </view>;
  }
}
