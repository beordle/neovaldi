import { SITES } from '../sites/Sites';
import { STICKER_PICTURES } from './stickerPictures';

export type StickerName = keyof typeof STICKER_PICTURES;

/** Every sticker, by what it is called. */
export const STICKER_LABELS: Readonly<Record<StickerName, string>> = {
  flower: '小花',
  planet: '行星',
  vase: '花瓶',
  perfume: '香水',
  disc: '唱片',
  sun: '太阳',
  cloud: '云朵',
  bolt: '闪电',
  star: '星星',
  drop: '水滴',
  citrus: '青柠',
  gem: '宝石',
};

export const STICKERS = Object.keys(STICKER_LABELS) as readonly StickerName[];

/** Packs of one kind: what is printed on them, and which stickers are always in them. */
export interface Series {
  title: string;
  /** Any picture: the pack is made of it. */
  picture: string;
  /** The light of it, as `#rrggbb`: most of it, and what is mixed in. */
  light: string;
  tint: string;
  first: readonly [StickerName, StickerName, StickerName];
}

export const SPILLED = 8;

const FIRST: readonly Series['first'][] = [
  ['vase', 'sun', 'gem'],
  ['disc', 'bolt', 'star'],
  ['flower', 'drop', 'sun'],
  ['planet', 'star', 'bolt'],
  ['citrus', 'drop', 'sun'],
  ['sun', 'cloud', 'planet'],
  ['drop', 'gem', 'cloud'],
  ['perfume', 'flower', 'drop'],
  ['vase', 'drop', 'flower'],
];

/** One for each of the made-up sites, with its page printed on it. */
export const SERIES: readonly Series[] = SITES.map(({ name, picture, light, tint }, i) => ({ title: name, picture, light, tint, first: FIRST[i] }));

/** What falls out of pack `index` of a series: its own three first, then others, no two alike. */
export function insideOfPack({ first }: Series, index: number): StickerName[] {
  const others = STICKERS.filter(name => !first.includes(name));
  return [...first, ...Array.from({ length: SPILLED - first.length }, (_, i) => others[(index * 4 + i) % others.length])];
}
