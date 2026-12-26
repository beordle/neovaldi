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

export type PouchPrint = 'dots' | 'stripes' | 'rays' | 'waves';
/** The number the `pouch` effect knows each by. */
export const POUCH_PRINTS: Readonly<Record<PouchPrint, number>> = { dots: 0, stripes: 1, rays: 2, waves: 3 };

/** A series of packs: the first of its stickers is on the first volume, and so on. */
export interface Series {
  title: string;
  /** The film from top to bottom, and what is printed on it, as `#rrggbb`. */
  color: string;
  colorEnd: string;
  accent: string;
  print: PouchPrint;
  heroes: readonly [StickerName, StickerName, StickerName];
}

export const VOLUMES = 3;
export const SPILLED = 8;

export const SERIES: readonly Series[] = [
  { title: '花园', color: '#ff5c93', colorEnd: '#8f1d5c', accent: '#ff86b0', print: 'dots', heroes: ['flower', 'citrus', 'sun'] },
  { title: '太空', color: '#5a3df0', colorEnd: '#160c4a', accent: '#7f63ff', print: 'rays', heroes: ['planet', 'star', 'bolt'] },
  { title: '瓷器', color: '#e9f0ff', colorEnd: '#8fb0ff', accent: '#5f8bff', print: 'waves', heroes: ['vase', 'drop', 'flower'] },
  { title: '香氛', color: '#ffb14a', colorEnd: '#c2481c', accent: '#ffd08a', print: 'stripes', heroes: ['perfume', 'flower', 'drop'] },
  { title: '唱片', color: '#28e0b0', colorEnd: '#06564f', accent: '#0fae8d', print: 'rays', heroes: ['disc', 'bolt', 'star'] },
  { title: '晴天', color: '#4fb6ff', colorEnd: '#1450c4', accent: '#8bd4ff', print: 'dots', heroes: ['sun', 'cloud', 'citrus'] },
  { title: '雷雨', color: '#5b6b9a', colorEnd: '#171c38', accent: '#7f92c8', print: 'stripes', heroes: ['bolt', 'cloud', 'drop'] },
  { title: '果汁', color: '#b6ee3f', colorEnd: '#2f8a2a', accent: '#e4ff8a', print: 'waves', heroes: ['citrus', 'drop', 'sun'] },
  { title: '珠宝', color: '#ff8de0', colorEnd: '#6a1f9c', accent: '#ffc6f2', print: 'rays', heroes: ['gem', 'star', 'planet'] },
];

/** What falls out of volume `volume` of a series: its own three first, then others, no two alike. */
export function insideOfPack({ heroes }: Series, volume: number): StickerName[] {
  const first = [0, 1, 2].map(i => heroes[(volume + i) % heroes.length]);
  const others = STICKERS.filter(name => !first.includes(name));
  const rest = Array.from({ length: SPILLED - first.length }, (_, i) => others[(volume * 4 + i) % others.length]);
  return [...first, ...rest];
}
