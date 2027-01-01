import { GlassSidebarSection, SIDEBAR_ITEM_HEIGHT, SIDEBAR_TITLE_HEIGHT, sidebarLayout, sidebarPlaceOf } from 'glass_kit/src/GlassSidebarLayout';
import 'jasmine/src/jasmine';

const SECTIONS: GlassSidebarSection[] = [
  { id: 'main', items: [{ id: 'inbox', label: 'Inbox' }, { id: 'sent', label: 'Sent' }] },
  { id: 'labels', title: 'Labels', foldable: true, items: [{ id: 'work', label: 'Work' }, { id: 'home', label: 'Home' }] },
  { id: 'more', title: 'More', items: [{ id: 'bin', label: 'Bin' }] },
];
const NONE = new Set<string>();

describe('sidebarLayout', () => {
  it('puts nothing over anything else, folded or not, collapsed or not', () => {
    for (const folded of [NONE, new Set(['labels'])]) {
      for (const collapsed of [false, true]) {
        const layout = sidebarLayout(SECTIONS, folded, collapsed);
        let end = 0;
        for (const place of layout.sections) {
          expect(place.top).not.toBeLessThan(end);
          end = place.section.title !== undefined && !collapsed ? place.top + SIDEBAR_TITLE_HEIGHT : place.top;
          for (const item of place.items.filter(each => !each.folded)) {
            expect(item.top).not.toBeLessThan(end);
            end = item.top + SIDEBAR_ITEM_HEIGHT;
          }
        }
        expect(layout.height).toBe(end);
      }
    }
  });

  it('folds a section into its title', () => {
    const layout = sidebarLayout(SECTIONS, new Set(['labels']), false);
    const [, labels] = layout.sections;
    expect(labels.folded).toBe(true);
    expect(labels.items.every(({ top, folded }) => folded && top === labels.top)).toBe(true);
    expect(sidebarPlaceOf(layout, 'work')).toBeUndefined();
    expect(sidebarPlaceOf(layout, 'bin')).toBeDefined();
  });

  it('folds only what can be folded, and nothing without its title to bring it back', () => {
    expect(sidebarLayout(SECTIONS, new Set(['more']), false).sections[2].folded).toBe(false);
    expect(sidebarPlaceOf(sidebarLayout(SECTIONS, new Set(['labels']), true), 'work')).toBeDefined();
  });

  it('has no place for an item that is not in it', () => {
    expect(sidebarPlaceOf(sidebarLayout(SECTIONS, NONE, false), 'gone')).toBeUndefined();
    expect(sidebarPlaceOf(sidebarLayout(SECTIONS, NONE, false), undefined)).toBeUndefined();
  });
});
