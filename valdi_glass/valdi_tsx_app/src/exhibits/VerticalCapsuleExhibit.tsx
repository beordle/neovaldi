import { GlassCapsuleSlider } from 'glass_kit/src/GlassCapsuleSlider';
import { GlassIconName } from 'glass_kit/src/GlassIcon';
import { Exhibit, ExhibitViewModel } from './Exhibit';

/** Size of the capsules on the page, which stand two abreast in a column 144 wide. */
const CAPSULE_WIDTH = 66;
const CAPSULE_HEIGHT = 166;

export interface VerticalCapsuleViewModel extends ExhibitViewModel {
  /** Name the capsule's state is remembered under; one per capsule on the page. */
  name: string;
  /** What a screen reader calls the capsule. */
  label: string;
  initialValue: number;
  icon: GlassIconName;
}

interface VerticalCapsuleState {
  value: number; // 0..1
}

/** The kit's capsule slider with the gallery's optics, its value remembered across page changes. */
export class VerticalCapsuleExhibit extends Exhibit<VerticalCapsuleViewModel, VerticalCapsuleState> {
  state: VerticalCapsuleState = { value: this.viewModel.initialValue };

  protected memoryKey(): string {
    return this.viewModel.name;
  }

  private onChange = (value: number): void => {
    this.setState({ value });
  };

  onRender(): void {
    const optics = this.opticsSource.resolve();
    <GlassCapsuleSlider
      value={this.state.value}
      onChange={this.onChange}
      icon={this.viewModel.icon}
      width={CAPSULE_WIDTH}
      height={CAPSULE_HEIGHT}
      accessibilityLabel={this.viewModel.label}
      glassMode={optics.cardMode}
      glassBlurRadius={optics.cardBlur}
      glassMaterial={optics.activeMaterial}
    />;
  }
}
