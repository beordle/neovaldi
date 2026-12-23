import { DragGesture, DragSample } from 'glass_kit/src/GlassDrag';
import { clamp, rubberBand } from 'glass_kit/src/GlassGeometry';
import { GlassIcon, GlassIconName } from 'glass_kit/src/GlassIcon';
import { GlassMaterials } from 'glass_kit/src/GlassMaterials';
import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { LiquidGlass } from 'glass_kit/src/GlassSurface';
import { Exhibit, ExhibitViewModel } from './Exhibit';

/** Size of the capsule at rest; a touch maps to a value over this height. */
const CAPSULE_WIDTH = 66;
const CAPSULE_HEIGHT = 166;
/** How much a full overstretch narrows and lengthens the capsule, in points. */
const STRETCH_NARROWING = 6;
const STRETCH_LENGTHENING = 10;
const MIN_FILL_HEIGHT = 14;

export interface VerticalCapsuleViewModel extends ExhibitViewModel {
  /** Name the capsule's state is remembered under; one per capsule on the page. */
  name: string;
  initialValue: number;
  icon: GlassIconName;
}

/** The value from which the fill has risen behind the icon. */
const ICON_ON_FILL_VALUE = 0.25;

interface VerticalCapsuleState {
  value: number; // 0..1
  over: number;  // -1..1 rubber-band overstretch past either end; a full one is never quite reached
}

/** Vertical capsule slider: the accent fill follows the finger and the capsule stretches past either end. */
export class VerticalCapsuleExhibit extends Exhibit<VerticalCapsuleViewModel, VerticalCapsuleState> {
  state: VerticalCapsuleState = { value: this.viewModel.initialValue, over: 0 };

  protected memoryKey(): string {
    return this.viewModel.name;
  }

  protected restingState(): Partial<VerticalCapsuleState> {
    return { over: 0 };
  }

  // The capsule lies along the page's scroll, so its drag keeps the page still: giving the page
  // the touches along its axis would leave the capsule with none. A touch that keeps the page
  // still is never taken by it, so this drag has no cancel.
  private readonly drag = new DragGesture(this, {
    claimsScroll: true,
    onBegin: sample => this.follow(sample),
    onMove: sample => this.follow(sample),
    onEnd: () => {
      this.setState({ over: 0 });
    },
  });

  private follow(sample: DragSample): void {
    // How far the finger is past the top of the capsule, or, negative, past its bottom.
    const above = -sample.y;
    const below = sample.y - CAPSULE_HEIGHT;
    const past = above > 0 ? above : below > 0 ? -below : 0;
    this.setState({
      value: clamp(1 - sample.y / CAPSULE_HEIGHT, 0, 1),
      over: rubberBand(past, STRETCH_LENGTHENING) / STRETCH_LENGTHENING,
    });
  }

  onRender(): void {
    const theme = this.themeSource.resolve();
    const optics = this.opticsSource.resolve();
    const { value, over } = this.state;
    const { icon } = this.viewModel;
    const stretch = Math.abs(over);
    <LiquidGlass
      {...GlassMaterials.card}
      width={CAPSULE_WIDTH - stretch * STRETCH_NARROWING}
      height={CAPSULE_HEIGHT + stretch * STRETCH_LENGTHENING}
      borderRadius={GLASS_METRICS.radius.card}
      glassMode={optics.cardMode}
      glassBlurRadius={optics.cardBlur}
      glassTint={theme.trackFill}
      glassMaterial={optics.activeMaterial}
      clipToBounds={true}
      justifyContent="flex-end"
      alignItems="center"
      touchAreaExtensionLeft={4}
      touchAreaExtensionRight={4}
      {...this.drag.handlers}
    >
      <view
        width="100%"
        height={Math.max(MIN_FILL_HEIGHT, CAPSULE_HEIGHT * value)}
        backgroundColor={theme.accent}
      />
      <layout position="absolute" bottom={12}>
        <GlassIcon name={icon} size={24} color={value > ICON_ON_FILL_VALUE ? theme.onAccent : theme.primaryText} />
      </layout>
    </LiquidGlass>;
  }
}
