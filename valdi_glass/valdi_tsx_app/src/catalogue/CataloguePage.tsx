import { GlassDeferred } from 'glass_kit/src/GlassDeferred';
import { GlassIcon } from 'glass_kit/src/GlassIcon';
import { GlassScrollActivity } from 'glass_kit/src/GlassInteraction';
import { GLASS_METRICS, pillRadius, touchArea } from 'glass_kit/src/GlassMetrics';
import { GlassPressable } from 'glass_kit/src/GlassPressable';
import { GlassSegmentedControl } from 'glass_kit/src/GlassSegmentedControl';
import { GlassTextField } from 'glass_kit/src/GlassTextField';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component, StatefulComponent } from 'valdi_core/src/Component';
import { ElementRef } from 'valdi_core/src/ElementRef';
import { ExhibitCard } from '../exhibits/ExhibitCard';
import { CatalogueActions } from './CatalogueActions';
import {
  CATALOGUE_ENTRIES,
  CATALOGUE_TYPE_COUNT,
  COMPONENT_ENTRIES,
  CatalogueKind,
  CatalogueLayer,
  INDEX_ENTRIES,
  INDEX_LAYERS,
  IndexEntry,
  VISUAL_LAYERS,
  entriesOfLayer,
  entryMatches,
} from './CatalogueEntries';
import { CatalogueSection, sectionAt, sectionTop, stackSections } from './CatalogueLayout';
import { SPECIMENS } from './CatalogueSpecimens';

const { height, spacing, type } = GLASS_METRICS;

type KitComponentEntry = (typeof COMPONENT_ENTRIES)[number];

// --- What the list is made of, and how high each part is ---

/** The category of everything that is not a component, last in the category index. */
const INDEX_SECTION = 'index';
const INDEX_SECTION_LABEL = '索引';
/** The categories of the index, in the order of its segments. */
const SECTION_IDS: string[] = [...VISUAL_LAYERS.map(layer => layer.id as string), INDEX_SECTION];
const SECTION_LABELS: string[] = [...VISUAL_LAYERS.map(layer => layer.label), INDEX_SECTION_LABEL];

/** A category's heading: its title on one line, with the gap under it. */
const HEADING_HEIGHT = type.title.height + spacing.gap;
/** The text at the top of an entry's card: the identifier, the summary, the types. */
const ENTRY_TEXT_HEIGHT = type.title.height + type.caption.height * 2;
/** An entry's card around that text alone, which is all of the card of a specimen that stands on the wallpaper. */
const ENTRY_CARD_HEIGHT = spacing.cardPadding * 2 + ENTRY_TEXT_HEIGHT;
/** A row of the index: the identifier with its kind and types, and the summary under it. */
const INDEX_ROW_HEIGHT = type.label.height + type.caption.height;

/** Height of a component's entry with the gap after it: the card, the specimen, in the card or under it. */
function componentBlockHeight(specimenHeight: number): number {
  return ENTRY_CARD_HEIGHT + spacing.gap + specimenHeight + spacing.cardGap;
}

/** Height of the card of an index layer holding `rowCount` rows, with the gap after it. */
function indexCardHeight(rowCount: number): number {
  return (
    spacing.cardPadding * 2 +
    type.title.height +
    spacing.gap +
    rowCount * INDEX_ROW_HEIGHT +
    Math.max(0, rowCount - 1) * spacing.rowGap +
    spacing.cardGap
  );
}

/**
 * When the entries are built if the visitor has not scrolled to them first: one every
 * `BUILD_STEP_MS` once the page has been there for `BUILD_START_MS`, each in a moment when
 * nobody is touching anything (`GlassDeferred`). The order is the list's, whatever is filtered.
 */
const BUILD_START_MS = 600;
const BUILD_STEP_MS = 60;

/** One part of the list. Every part has its height before it is built. */
type ListBlock =
  | { kind: 'heading'; section: string; height: number; key: string; title: string; count: string }
  | { kind: 'component'; section: string; height: number; entry: KitComponentEntry; order: number }
  | { kind: 'index'; section: string; height: number; layer: CatalogueLayer; entries: IndexEntry[]; order: number };

interface ListPlan {
  blocks: ListBlock[];
  sections: CatalogueSection[];
  /** How many entries the filter leaves. */
  matching: number;
}

/** The list for a filter: the categories that have a matching entry, each under its heading. */
function planList(filter: string): ListPlan {
  const blocks: ListBlock[] = [];
  let order = 0;
  let matching = 0;
  for (const layer of VISUAL_LAYERS) {
    const all = entriesOfLayer(COMPONENT_ENTRIES, layer.id);
    const shown = all.filter(entry => entryMatches(entry, filter));
    if (shown.length > 0) {
      blocks.push({
        kind: 'heading',
        section: layer.id,
        height: HEADING_HEIGHT,
        key: layer.id,
        title: layer.title,
        count: shown.length === all.length ? `${all.length} 个组件` : `${shown.length} / ${all.length} 个组件`,
      });
    }
    all.forEach(entry => {
      if (shown.indexOf(entry) >= 0) {
        blocks.push({ kind: 'component', section: layer.id, height: componentBlockHeight(SPECIMENS[entry.name].height), entry, order });
      }
      order += 1;
    });
    matching += shown.length;
  }
  const indexed = INDEX_ENTRIES.filter(entry => entryMatches(entry, filter));
  if (indexed.length > 0) {
    blocks.push({
      kind: 'heading',
      section: INDEX_SECTION,
      height: HEADING_HEIGHT,
      key: INDEX_SECTION,
      title: '非视觉导出',
      count: indexed.length === INDEX_ENTRIES.length ? `${indexed.length} 项` : `${indexed.length} / ${INDEX_ENTRIES.length} 项`,
    });
  }
  for (const layer of INDEX_LAYERS) {
    const entries = entriesOfLayer(indexed, layer.id);
    if (entries.length > 0) {
      blocks.push({ kind: 'index', section: INDEX_SECTION, height: indexCardHeight(entries.length), layer, entries, order });
    }
    order += 1;
  }
  matching += indexed.length;
  return { blocks, sections: stackSections(blocks), matching };
}

// --- The parts ---

interface CatalogueHeadingViewModel {
  title: string;
  count: string;
}

/** The heading of a category: its title and how many entries it shows. It stands on the wallpaper, as a page's header does. */
class CatalogueHeading extends Component<CatalogueHeadingViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { primaryText, secondaryText } = this.themeSource.resolve();
    <layout flexDirection="row" alignItems="center" width="100%" height={type.title.height} marginBottom={spacing.gap}>
      <label {...type.title} value={this.viewModel.title} color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
      <label {...type.caption} value={this.viewModel.count} textAlign="right" color={secondaryText} marginLeft={spacing.gap} />
    </layout>;
  }
}

interface CatalogueComponentBlockViewModel {
  entry: KitComponentEntry;
  actions?: CatalogueActions;
}

/**
 * A component's entry: a card with the identifier a developer searches the kit for, what the
 * component is and the types exported with it, and the live specimen, in the card or, for a
 * component that is glass itself, on the wallpaper under it.
 */
class CatalogueComponentBlock extends Component<CatalogueComponentBlockViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  private renderText(): void {
    const { entry } = this.viewModel;
    const { primaryText, secondaryText } = this.themeSource.resolve();
    <label {...type.title} value={entry.name} color={primaryText} />;
    <label {...type.caption} value={entry.summary} color={secondaryText} />;
    <label {...type.caption} value={entry.types.join(' · ')} color={secondaryText} />;
  }

  onRender(): void {
    const { entry, actions } = this.viewModel;
    const specimen = SPECIMENS[entry.name];
    if (specimen.onWallpaper) {
      <ExhibitCard key="card" material="panel" width="100%" height={ENTRY_CARD_HEIGHT} flexDirection="column">
        {this.renderText()}
      </ExhibitCard>;
      <layout key="specimen" flexDirection="column" width="100%" height={specimen.height} marginTop={spacing.gap}>
        {specimen.render(actions)}
      </layout>;
      return;
    }
    <ExhibitCard
      key="card"
      material="panel"
      width="100%"
      height={ENTRY_CARD_HEIGHT + spacing.gap + specimen.height}
      flexDirection="column"
    >
      {this.renderText()}
      <layout flexDirection="column" width="100%" height={specimen.height} marginTop={spacing.gap}>
        {specimen.render(actions)}
      </layout>
    </ExhibitCard>;
  }
}

const KIND_LABELS: Record<CatalogueKind, string> = {
  component: '组件',
  base: '基类',
  class: '类',
  function: '函数',
  provider: '提供者',
  constant: '常量',
};

interface CatalogueIndexCardViewModel {
  layer: CatalogueLayer;
  /** The entries of the layer that are shown. The same array for as long as the filter is the same. */
  entries: IndexEntry[];
}

/** The exports of one layer that are not components, as plain rows: the identifier, what it is, the types with it, and one line on it. */
class CatalogueIndexCard extends Component<CatalogueIndexCardViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { layer, entries } = this.viewModel;
    const { primaryText, secondaryText } = this.themeSource.resolve();
    <ExhibitCard material="panel" width="100%" height={indexCardHeight(entries.length) - spacing.cardGap} flexDirection="column">
      <layout flexDirection="row" alignItems="center" height={type.title.height} marginBottom={spacing.gap}>
        <label {...type.title} value={layer.title} color={primaryText} flexGrow={1} flexShrink={1} flexBasis={0} />
        <label {...type.caption} value={`${entries.length} 项`} textAlign="right" color={secondaryText} marginLeft={spacing.gap} />
      </layout>
      {entries.forEach((entry, index) => {
        const detail = entry.types.length > 0 ? `${KIND_LABELS[entry.kind]} · ${entry.types.join(' · ')}` : KIND_LABELS[entry.kind];
        <layout
          key={entry.name}
          flexDirection="column"
          height={INDEX_ROW_HEIGHT}
          marginBottom={index === entries.length - 1 ? 0 : spacing.rowGap}
        >
          <layout flexDirection="row" alignItems="center" height={type.label.height}>
            <label {...type.labelStrong} value={entry.name} color={primaryText} />
            <label {...type.caption} value={detail} color={secondaryText} marginLeft={spacing.gap} flexGrow={1} flexShrink={1} flexBasis={0} />
          </layout>
          <label {...type.caption} value={entry.summary} color={secondaryText} />
        </layout>;
      })}
    </ExhibitCard>;
  }
}

// --- The page ---

/** Height of the line that says how much the catalogue holds. */
const SUMMARY_HEIGHT = type.caption.height;
/** Height of the kit's text field, which it draws at one size and does not export. */
const TEXT_FIELD_HEIGHT = 50;
/** The list is never shorter than this, however short the screen. */
const LIST_MIN_HEIGHT = 200;
/** What stands above the list, with the gaps: the summary, the filter field and the category index. */
const PAGE_CHROME_HEIGHT = SUMMARY_HEIGHT + spacing.gap + TEXT_FIELD_HEIGHT + spacing.gap + height.compact + spacing.gap;
/** How far the list has to move after the index sent it to a category before the index follows the list again. */
const PIN_RELEASE_DISTANCE = 16;

export interface CataloguePageViewModel {
  /**
   * Height the page may take, where what it stands in has no height of its own (a page of the
   * pager, which scrolls). Left out, the page fills what it stands in.
   */
  availableHeight?: number;
  /** The gallery's overlays, where the layout mounts them. The same object every time. */
  actions?: CatalogueActions;
}

interface CataloguePageState {
  /** What the visitor typed to narrow the list by name. */
  filter: string;
  /** The category the index shows as the one at the top of the list. */
  section: string;
}

/**
 * The catalogue: every component the kit exports with a live specimen, category by category,
 * then everything else it exports as an index. Above the list, which scrolls on its own, stay a
 * field that narrows it by name and the category index, which sends the list to a category and
 * follows it as it scrolls.
 *
 * Every part of the list has its height before it is built, so each entry is a `GlassDeferred`:
 * built when it is first seen, or in its turn while nobody is touching anything.
 */
export class CataloguePage extends StatefulComponent<CataloguePageViewModel, CataloguePageState> {
  state: CataloguePageState = { filter: '', section: SECTION_IDS[0] };

  private readonly themeSource = new GlassThemeSource(this);
  private readonly scrollRef = new ElementRef();
  // The list says when it is dragged, moves and settles, so that the entries still to be built wait for it.
  private readonly scrollActivity = new GlassScrollActivity(this);

  private plan: ListPlan = planList('');
  private plannedFilter = '';

  /** The category the index sent the list to, until the visitor moves the list on from there. */
  private pinned?: string;
  /** Where the list was when it had gone there. */
  private pinnedY?: number;

  /** The list for the filter, made again only when the filter changes, so that its parts are given the same objects. */
  private currentPlan(): ListPlan {
    if (this.plannedFilter !== this.state.filter) {
      this.plannedFilter = this.state.filter;
      this.plan = planList(this.state.filter);
    }
    return this.plan;
  }

  /** Puts the list at `y` at once. An animated scroll would show, and so build, every entry on the way. */
  private scrollTo(y: number): void {
    const list = this.scrollRef.single();
    if (!list) {
      return;
    }
    // Setting the offset it already has would be ignored, so nudge it.
    const offset = list.getAttribute('contentOffsetY') === y ? y + 0.01 : y;
    list.setAttributes({ contentOffsetX: 0, contentOffsetY: offset, contentOffsetAnimated: false });
  }

  /** The categories the filter leaves something of, in order. */
  private shownSections(): string[] {
    const { sections } = this.currentPlan();
    const shown = SECTION_IDS.filter(id => sectionTop(sections, id) !== undefined);
    // Nothing matches: the index stays whole rather than vanish.
    return shown.length > 0 ? shown : SECTION_IDS;
  }

  // The segmented control animates its own pill.
  private onSelectSection = (index: number): void => {
    const section = this.shownSections()[index];
    const top = sectionTop(this.currentPlan().sections, section);
    if (top === undefined) {
      // The filter leaves nothing of this category.
      return;
    }
    this.pinned = section;
    this.pinnedY = undefined;
    this.setState({ section });
    this.scrollTo(top);
  };

  private follow(y: number): void {
    if (this.pinned !== undefined) {
      if (this.pinnedY === undefined) {
        // The move the index asked for, which may end short of the category at the end of the list.
        this.pinnedY = y;
        return;
      }
      if (Math.abs(y - this.pinnedY) < PIN_RELEASE_DISTANCE) {
        return;
      }
      this.pinned = undefined;
      this.pinnedY = undefined;
    }
    const section = sectionAt(this.currentPlan().sections, y);
    if (section !== undefined && section !== this.state.section) {
      // The segmented control moves its pill to the segment it is given.
      this.setState({ section });
    }
  }

  private onScroll = (event: { x: number; y: number }): void => {
    this.scrollActivity.onScroll();
    this.follow(event.y);
  };

  private onScrollEnd = (event: { x: number; y: number }): void => {
    this.scrollActivity.onScrollEnd();
    this.follow(event.y);
  };

  private onFilter = (text: string): void => {
    if (text === this.state.filter) {
      return;
    }
    const first = planList(text).sections[0];
    this.pinned = undefined;
    this.pinnedY = undefined;
    this.setState({ filter: text, section: first === undefined ? this.state.section : first.id });
    this.scrollTo(0);
  };

  private onClearFilter = (): void => {
    this.onFilter('');
  };

  onRender(): void {
    const { availableHeight, actions } = this.viewModel;
    const { filter, section } = this.state;
    const shownSections = this.shownSections();
    const theme = this.themeSource.resolve();
    const plan = this.currentPlan();
    const total = CATALOGUE_ENTRIES.length;
    const summary =
      filter.trim().length === 0
        ? `共 ${COMPONENT_ENTRIES.length} 个组件 · 另有 ${INDEX_ENTRIES.length} 项非视觉导出、${CATALOGUE_TYPE_COUNT} 个类型`
        : plan.matching === 0
        ? `没有名字含「${filter.trim()}」的导出 · 共 ${total} 项`
        : `筛出 ${plan.matching} / ${total} 项`;
    <view
      flexDirection="column"
      width="100%"
      // A page of the pager is given its height; elsewhere the page fills what it stands in.
      height={availableHeight === undefined ? undefined : Math.max(LIST_MIN_HEIGHT + PAGE_CHROME_HEIGHT, availableHeight)}
      flexGrow={availableHeight === undefined ? 1 : 0}
      flexShrink={availableHeight === undefined ? 1 : 0}
      flexBasis={availableHeight === undefined ? 0 : undefined}
    >
      <label {...type.caption} value={summary} color={theme.secondaryText} marginBottom={spacing.gap} accessibilityLabel={summary} />
      <GlassTextField value={filter} placeholder="按名字筛选，如 Slider" accessibilityLabel="按名字筛选组件" returnKeyText="search" onChange={this.onFilter}>
        <GlassPressable
          width={height.pill}
          height={height.pill}
          borderRadius={pillRadius(height.pill)}
          backgroundColor={theme.platterFill}
          opacity={filter.length > 0 ? 1 : 0}
          {...touchArea(height.pill, height.pill)}
          justifyContent="center"
          alignItems="center"
          accessibilityLabel="清空筛选"
          onTap={this.onClearFilter}
        >
          <GlassIcon name="close" size={16} color={theme.primaryText} />
        </GlassPressable>
      </GlassTextField>
      <layout marginTop={spacing.gap} marginBottom={spacing.gap}>
        <GlassSegmentedControl
          labels={shownSections.map(id => SECTION_LABELS[SECTION_IDS.indexOf(id)])}
          selectedIndex={Math.max(0, shownSections.indexOf(section))}
          onChange={this.onSelectSection}
          height={height.compact}
        />
      </layout>
      <scroll
        ref={this.scrollRef}
        onDragStart={this.scrollActivity.onDragStart}
        onScroll={this.onScroll}
        onScrollEnd={this.onScrollEnd}
        paddingBottom={spacing.cardGap}
        flexGrow={1}
        flexShrink={1}
        flexBasis={0}
        showsVerticalScrollIndicator={true}
        bounces={true}
      >
        {plan.blocks.forEach(block => {
          if (block.kind === 'heading') {
            <CatalogueHeading key={`heading-${block.key}`} title={block.title} count={block.count} />;
          } else if (block.kind === 'component') {
            <GlassDeferred key={block.entry.name} height={block.height} buildAfterMs={BUILD_START_MS + block.order * BUILD_STEP_MS}>
              <CatalogueComponentBlock entry={block.entry} actions={actions} />
            </GlassDeferred>;
          } else {
            <GlassDeferred
              key={`index-${block.layer.id}`}
              height={block.height}
              buildAfterMs={BUILD_START_MS + block.order * BUILD_STEP_MS}
            >
              <CatalogueIndexCard layer={block.layer} entries={block.entries} />
            </GlassDeferred>;
          }
        })}
      </scroll>
    </view>;
  }
}
