import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { ColorPickerExhibit } from '../exhibits/ColorPickerExhibit';
import { DisclosureExhibit } from '../exhibits/DisclosureExhibit';
import { ExhibitMemory } from '../exhibits/Exhibit';
import { FilterChipsExhibit } from '../exhibits/FilterChipsExhibit';
import { MacListBenchExhibit } from '../exhibits/MacListBenchExhibit';
import { PickerTriggersExhibit } from '../exhibits/PickerTriggersExhibit';
import { ProgressExhibit } from '../exhibits/ProgressExhibit';
import { SwipeRowExhibit } from '../exhibits/SwipeRowExhibit';
import { SWATCH_COLORS, TahoeGlassController, TahoeGlassState, ThemeTokens } from '../theme/tokens';

const LIST_MODE_LABELS = ['表单与菜单', '访达与监视器 (120)'];

export function renderListTab(
  s: TahoeGlassState,
  app: TahoeGlassController,
  t: ThemeTokens,
  memory: ExhibitMemory,
): void {
  <view flexDirection="column" width="100%">
    <layout marginBottom={10}>
      <GlassSegmentedControl
        labels={LIST_MODE_LABELS}
        selectedIndex={s.listBenchMode ? 1 : 0}
        onChange={app.onSelectListMode}
        theme={t.theme}
        height={36}
      />
    </layout>

    {s.listBenchMode ? (
      <MacListBenchExhibit t={t} memory={memory} />
    ) : (
      <view flexDirection="column" width="100%">
        <SwipeRowExhibit
          t={t}
          memory={memory}
          accentColor={SWATCH_COLORS[s.colorIdx].hex}
          showUndoToast={app.showUndoToast}
        />
        <DisclosureExhibit t={t} memory={memory} />
        <ColorPickerExhibit t={t} colorIdx={s.colorIdx} onSelectColor={app.onSelectColor} />
        <ProgressExhibit t={t} memory={memory} colorIdx={s.colorIdx} />
        <FilterChipsExhibit t={t} memory={memory} colorIdx={s.colorIdx} />
        <PickerTriggersExhibit
          t={t}
          selectedDay={s.selectedDay}
          menuChoice={s.menuChoice}
          badgeCount={s.badgeCount}
          onOpenDatePicker={app.onOpenDatePicker}
          onOpenPullMenu={app.onOpenPullMenu}
        />
      </view>
    )}
  </view>;
}
