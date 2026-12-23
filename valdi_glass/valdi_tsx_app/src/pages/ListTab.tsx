import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { Component } from 'valdi_core/src/Component';
import { ColorPickerExhibit } from '../exhibits/ColorPickerExhibit';
import { DisclosureExhibit } from '../exhibits/DisclosureExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { FilterChipsExhibit } from '../exhibits/FilterChipsExhibit';
import { MacListBenchExhibit } from '../exhibits/MacListBenchExhibit';
import { PickerTriggersExhibit } from '../exhibits/PickerTriggersExhibit';
import { ProgressExhibit } from '../exhibits/ProgressExhibit';
import { SwipeRowExhibit } from '../exhibits/SwipeRowExhibit';
import { SWATCH_COLORS, TahoeGlassController, ThemeTokens } from '../theme/tokens';

const LIST_MODE_LABELS = ['表单与菜单', '访达与监视器 (120)'];

export interface ListTabViewModel {
  app: TahoeGlassController;
  t: ThemeTokens;
  memory: ExhibitMemory;
  /** Whether the page shows the 120-row list benchmark rather than the form controls. */
  listBenchMode: boolean;
  colorIdx: number;
  selectedDay: number;
  menuChoice: string;
  badgeCount: number;
}

/** The fourth page: the list benchmark, or the form controls a list is built from. */
export class ListTab extends Component<ListTabViewModel> {
  private onOpenDatePicker = (): void => {
    this.viewModel.app.present('datePicker');
  };

  private onOpenPullMenu = (): void => {
    this.viewModel.app.present('pullMenu');
  };

  onRender(): void {
    const { app, t, memory, listBenchMode, colorIdx, selectedDay, menuChoice, badgeCount } = this.viewModel;
    <view flexDirection="column" width="100%">
      <layout marginBottom={10}>
        <GlassSegmentedControl
          labels={LIST_MODE_LABELS}
          selectedIndex={listBenchMode ? 1 : 0}
          onChange={app.onSelectListMode}
          height={36}
        />
      </layout>

      {listBenchMode ? (
        <MacListBenchExhibit t={t} memory={memory} />
      ) : (
        <view flexDirection="column" width="100%">
          <SwipeRowExhibit
            t={t}
            memory={memory}
            accentColor={SWATCH_COLORS[colorIdx].hex}
            showUndoToast={app.showUndoToast}
          />
          <DisclosureExhibit t={t} memory={memory} />
          <ColorPickerExhibit t={t} colorIdx={colorIdx} onSelectColor={app.onSelectColor} />
          <ProgressExhibit t={t} memory={memory} colorIdx={colorIdx} />
          <FilterChipsExhibit t={t} memory={memory} colorIdx={colorIdx} />
          <PickerTriggersExhibit
            t={t}
            selectedDay={selectedDay}
            menuChoice={menuChoice}
            badgeCount={badgeCount}
            onOpenDatePicker={this.onOpenDatePicker}
            onOpenPullMenu={this.onOpenPullMenu}
          />
        </view>
      )}
    </view>;
  }
}
