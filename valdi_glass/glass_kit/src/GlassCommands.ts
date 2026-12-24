import { GlassIconName } from './GlassIconOutlines';

/** Something a person can do, as a command palette offers it. */
export interface GlassCommand {
  /** Tells the command from every other. */
  id: string;
  title: string;
  /** The heading it is listed under. Commands without one come together, under none. */
  group?: string;
  /** Drawn before the title. */
  icon?: GlassIconName;
  /** Shown at the end of the row, in secondary text: the shortcut that does the same, or the current state. */
  detail?: string;
  /** Other words it is found by: a synonym, the name in another language. */
  keywords?: readonly string[];
  /** False shows the command without letting it be run. Defaults to true. */
  enabled?: boolean;
  onRun: () => void;
}

/** The commands of one heading, in the order they are shown. */
export interface GlassCommandGroup {
  title?: string;
  commands: readonly GlassCommand[];
}

// How well a word of the query fits a text, best first. The steps between them are wider than
// what is taken off within one, so a worse kind of match is never ranked over a better.
const WHOLE = 1000;
const BEGINS = 800;
const BEGINS_WORD = 600;
const INSIDE = 400;
const SCATTERED = 200;
const MOST_TAKEN_OFF = 150;
/** What a match in a keyword and in the heading counts for, next to one in the title. */
const KEYWORD_SHARE = 0.7;
const GROUP_SHARE = 0.4;

/** Whether a word begins at `index`: after a space or a sign, at a capital after a small letter, and at any Chinese or Japanese character. */
function beginsWord(text: string, index: number): boolean {
  if (index === 0 || text.charCodeAt(index) >= 0x2e80) {
    return true;
  }
  const before = text.charAt(index - 1);
  const character = text.charAt(index);
  const isLetterOrDigit = (value: string): boolean => value.toLowerCase() !== value.toUpperCase() || (value >= '0' && value <= '9');
  if (!isLetterOrDigit(before)) {
    return isLetterOrDigit(character);
  }
  return before === before.toLowerCase() && character !== character.toLowerCase();
}

/**
 * How well the letters of `word` are found one after another in `text`, from the beginning of a
 * word on, as `gb` is in "Go Back": undefined when they are not. Letters that begin words and
 * letters close together count for more.
 */
function scatteredScore(word: string, text: string, lower: string): number | undefined {
  let best: number | undefined;
  for (let start = lower.indexOf(word.charAt(0)); start >= 0; start = lower.indexOf(word.charAt(0), start + 1)) {
    if (!beginsWord(text, start)) {
      continue;
    }
    let at = start;
    let takenOff = 0;
    for (let index = 1; index < word.length && at >= 0; index++) {
      const letter = word.charAt(index);
      const next = lower.indexOf(letter, at + 1);
      let wordStart = next;
      while (wordStart >= 0 && !beginsWord(text, wordStart)) {
        wordStart = lower.indexOf(letter, wordStart + 1);
      }
      if (next === at + 1) {
        at = next;
      } else if (wordStart >= 0) {
        at = wordStart;
        takenOff += 4;
      } else {
        takenOff += 10 + (next - at);
        at = next;
      }
    }
    if (at >= 0) {
      const score = SCATTERED - Math.min(MOST_TAKEN_OFF, takenOff);
      best = best === undefined ? score : Math.max(best, score);
    }
  }
  return best;
}

/** How well `word`, in lower case, fits `text`; undefined when it does not. */
function wordScore(word: string, text: string): number | undefined {
  const lower = text.toLowerCase();
  if (lower === word) {
    return WHOLE;
  }
  const extra = Math.min(MOST_TAKEN_OFF, text.length - word.length);
  let inside: number | undefined;
  for (let index = lower.indexOf(word); index >= 0; index = lower.indexOf(word, index + 1)) {
    if (index === 0) {
      return BEGINS - extra;
    }
    if (beginsWord(text, index)) {
      return BEGINS_WORD - extra;
    }
    inside = INSIDE - extra;
  }
  // One letter found anywhere says nothing about what is looked for.
  return inside ?? (word.length > 1 ? scatteredScore(word, text, lower) : undefined);
}

/** The words of a query, in lower case. */
function wordsOf(query: string): string[] {
  return query
    .toLowerCase()
    .split(/\s+/)
    .filter(word => word.length > 0);
}

/**
 * How well a command answers `query`: the higher the better, undefined when it does not. Every
 * word of the query has to be found, in any order, in the title, a keyword or the heading; the
 * title counts most. Every command answers an empty query, equally.
 */
export function commandScore(command: GlassCommand, query: string): number | undefined {
  const words = wordsOf(query);
  let total = 0;
  for (const word of words) {
    let best = wordScore(word, command.title);
    const consider = (text: string, share: number): void => {
      const score = wordScore(word, text);
      if (score !== undefined) {
        best = Math.max(best ?? 0, score * share);
      }
    };
    command.keywords?.forEach(keyword => consider(keyword, KEYWORD_SHARE));
    if (command.group !== undefined) {
      consider(command.group, GROUP_SHARE);
    }
    if (best === undefined) {
      return undefined;
    }
    total += best;
  }
  return words.length === 0 ? 0 : total / words.length;
}

/**
 * The commands that answer `query`, the best `limit` of them, under their headings. The heading
 * with the best command comes first, and so does the best command under each; what is equally
 * good stays in the order it was given. An empty query shows the commands as they were given.
 */
export function rankCommands(commands: readonly GlassCommand[], query: string, limit = 50): GlassCommandGroup[] {
  const found: Array<{ command: GlassCommand; score: number; index: number }> = [];
  commands.forEach((command, index) => {
    const score = commandScore(command, query);
    if (score !== undefined) {
      found.push({ command, score, index });
    }
  });
  found.sort((a, b) => b.score - a.score || a.index - b.index);
  const groups = new Map<string | undefined, GlassCommand[]>();
  // From the best down, so a heading takes the place of its best command.
  for (const { command } of found.slice(0, Math.max(0, limit))) {
    const group = groups.get(command.group);
    if (group === undefined) {
      groups.set(command.group, [command]);
    } else {
      group.push(command);
    }
  }
  return Array.from(groups.entries()).map(([title, ranked]) => ({ title, commands: ranked }));
}

/** Where a command is in the palette's list. */
export interface GlassCommandPlace {
  command: GlassCommand;
  /** The top of its row, from the top of the list. */
  top: number;
}

/** The commands of `groups` one after another, and where each is when headings are `headingHeight` high and rows `rowStep` apart. */
export function placeCommands(groups: readonly GlassCommandGroup[], headingHeight: number, rowStep: number): GlassCommandPlace[] {
  const places: GlassCommandPlace[] = [];
  let top = 0;
  for (const group of groups) {
    top += group.title === undefined ? 0 : headingHeight;
    for (const command of group.commands) {
      places.push({ command, top });
      top += rowStep;
    }
  }
  return places;
}
