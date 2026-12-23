import { GLASS_METRICS } from 'glass_kit/src/GlassMetrics';
import { GlassPlatter } from 'glass_kit/src/GlassPlatter';
import { GlassThemeSource } from 'glass_kit/src/GlassThemeProvider';
import { Component } from 'valdi_core/src/Component';

const { radius, spacing, type } = GLASS_METRICS;

/**
 * How a specimen is laid out: rows of cases, a case being a caption over one variant or state
 * of the component. Every row has a height that is known before anything is built, so the
 * height of a specimen is a sum (`rowsHeight`), which is what lets the catalogue build it later
 * and scroll to it without measuring. The cases of a row share its width equally, whatever the
 * width is.
 */

/** Height of a case's caption, and the space between it and the case's content. */
const CAPTION_HEIGHT = type.caption.height;
const CAPTION_GAP = spacing.rowGap;
/** Space between two rows of a specimen. */
export const SPECIMEN_ROW_GAP = spacing.gap;

/** Height of a row whose cases have content `content` points high. */
export function caseHeight(content: number): number {
  return CAPTION_HEIGHT + CAPTION_GAP + content;
}

/** Height of rows stacked with the gap between them, each given by the height of its cases' content. */
export function rowsHeight(...contents: number[]): number {
  return contents.reduce((sum, content) => sum + caseHeight(content), 0) + SPECIMEN_ROW_GAP * Math.max(0, contents.length - 1);
}

export interface SpecimenRowViewModel {
  /** Height of the content of the row's cases. */
  height: number;
  /** Whether nothing follows the row in its specimen. Defaults to false: the row keeps the gap to the next. */
  last?: boolean;
  children?: unknown;
}

/** One row of cases. */
export class SpecimenRow extends Component<SpecimenRowViewModel> {
  onRender(): void {
    const { height, last } = this.viewModel;
    <layout flexDirection="row" width="100%" height={caseHeight(height)} marginBottom={last ? 0 : SPECIMEN_ROW_GAP}>
      <slot />
    </layout>;
  }
}

export interface SpecimenCaseViewModel {
  /** What the case shows: the attribute and value that make it this variant. */
  caption: string;
  /** Height of the content, which is centred in it. */
  height: number;
  /** Whether the content sits in a recess of the card, for a specimen with no surface of its own. Defaults to false. */
  well?: boolean;
  /** How the content is placed across the case. Defaults to `stretch`, for a component that fills its parent. */
  align?: 'stretch' | 'flex-start' | 'center';
  /** Whether the case is the last of its row. Defaults to false: the case keeps the gap to the next. */
  last?: boolean;
  children?: unknown;
}

/** A caption over one variant or state of a component. */
export class SpecimenCase extends Component<SpecimenCaseViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { caption, height, well, last } = this.viewModel;
    const align = this.viewModel.align ?? 'stretch';
    const { secondaryText } = this.themeSource.resolve();
    <layout flexGrow={1} flexShrink={1} flexBasis={0} flexDirection="column" marginRight={last ? 0 : spacing.gap}>
      <label {...type.caption} value={caption} color={secondaryText} />
      {well ? (
        <GlassPlatter
          // Not the key of the plain content: the two are different elements.
          key="well"
          height={height}
          marginTop={CAPTION_GAP}
          borderRadius={radius.inset}
          flexDirection="column"
          justifyContent="center"
          alignItems={align}
        >
          <slot />
        </GlassPlatter>
      ) : (
        <layout key="plain" height={height} marginTop={CAPTION_GAP} flexDirection="column" justifyContent="center" alignItems={align}>
          <slot />
        </layout>
      )}
    </layout>;
  }
}

export interface SpecimenNoteViewModel {
  /** The lines of the note, each short enough for one line of a narrow card. */
  lines: readonly string[];
}

/** Height of a note of `lineCount` lines. */
export function noteHeight(lineCount: number): number {
  return lineCount * type.label.height;
}

/** A few lines said in place of a specimen, or under one. */
export class SpecimenNote extends Component<SpecimenNoteViewModel> {
  private readonly themeSource = new GlassThemeSource(this);

  onRender(): void {
    const { secondaryText } = this.themeSource.resolve();
    <layout flexDirection="column" width="100%" height={noteHeight(this.viewModel.lines.length)}>
      {this.viewModel.lines.forEach(line => {
        <label {...type.label} value={line} color={secondaryText} />;
      })}
    </layout>;
  }
}
