import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { DRAG_ENDED, Exhibit, ExhibitViewModel, TouchPointEvent } from './Exhibit';

/** Size of the capsule at rest; a touch maps to a value over this height. */
const CAPSULE_WIDTH = 66;
const CAPSULE_HEIGHT = 166;
/** How much a full overstretch narrows and lengthens the capsule, in points. */
const STRETCH_NARROWING = 6;
const STRETCH_LENGTHENING = 10;
/** How quickly travel past either end turns into overstretch. */
const OVERSTRETCH_GAIN = 1.4;
const MIN_FILL_HEIGHT = 14;

export interface VerticalCapsuleViewModel extends ExhibitViewModel {
  /** Name the capsule's state is remembered under; one per capsule on the page. */
  name: string;
  initialValue: number;
  icon: GlassIconName;
  fillColor: string;
  /** Icon colour once the fill has risen behind it; the icon stays white without it. */
  iconColorOnFill?: string;
}

interface VerticalCapsuleState {
  value: number; // 0..1
  over: number;  // -1..1 rubber-band overstretch past either end
}

/** Vertical capsule slider: the fill follows the finger and the capsule stretches past either end. */
export class VerticalCapsuleExhibit extends Exhibit<VerticalCapsuleViewModel, VerticalCapsuleState> {
  state: VerticalCapsuleState = { value: this.viewModel.initialValue, over: 0 };

  protected memoryKey(): string {
    return this.viewModel.name;
  }

  protected restingState(): Partial<VerticalCapsuleState> {
    return { over: 0 };
  }

  private follow(e: TouchPointEvent): void {
    const raw = 1.0 - e.y / CAPSULE_HEIGHT;
    let over = 0;
    if (raw > 1.0) over = Math.min(1.0, (raw - 1.0) * OVERSTRETCH_GAIN);
    else if (raw < 0.0) over = Math.max(-1.0, raw * OVERSTRETCH_GAIN);
    this.setState({ value: Math.max(0.0, Math.min(1.0, raw)), over });
  }

  private onTouchStart = (e: TouchPointEvent): void => this.follow(e);

  private onDrag = (e: TouchPointEvent): void => {
    if (e.state === DRAG_ENDED) this.onTouchEnd();
    else this.follow(e);
  };

  private onTouchEnd = (): void => {
    if (this.state.over !== 0) this.animateSpring({ over: 0 });
  };

  onRender(): void {
    const theme = this.themeSource.resolve();
    const optics = this.opticsSource.resolve();
    const { value, over } = this.state;
    const { icon, fillColor, iconColorOnFill } = this.viewModel;
    const stretch = Math.abs(over);
    <LiquidGlass
      {...GlassMaterials.card}
      width={CAPSULE_WIDTH - stretch * STRETCH_NARROWING}
      height={CAPSULE_HEIGHT + stretch * STRETCH_LENGTHENING}
      borderRadius={26}
      glassBlurRadius={optics.cardBlur}
      glassTint={theme.isLight ? 'rgba(255,255,255,0.44)' : 'rgba(24,28,44,0.46)'}
      glassMaterial={optics.activeMaterial}
      clipToBounds={true}
      justifyContent="flex-end"
      alignItems="center"
      touchAreaExtensionLeft={4}
      touchAreaExtensionRight={4}
      onTouchStart={this.onTouchStart}
      onDrag={this.onDrag}
      onTouchEnd={this.onTouchEnd}
    >
      <view
        width="100%"
        height={Math.max(MIN_FILL_HEIGHT, CAPSULE_HEIGHT * value)}
        backgroundColor={fillColor}
      />
      <layout position="absolute" bottom={12}>
        <GlassIcon name={icon} size={24} color={iconColorOnFill !== undefined && value > 0.25 ? iconColorOnFill : '#FFFFFF'} />
      </layout>
    </LiquidGlass>;
  }
}
