import { SITE_PICTURES } from '../sites/sitePictures';
import { TREASURE_PICTURES } from './treasurePictures';

interface TreasureOf {
  name: string;
  /** What it is kept for. */
  note: string;
  /** The light its room is in, as `#rrggbb`. */
  light: string;
  tint: string;
}
/** A page held in a block of glass. */
export interface CrystalTreasure extends TreasureOf {
  kind: 'crystal';
  picture: string;
  /** What is engraved under the picture. */
  line?: string;
}
/** A badge or a card, struck in metal. */
export interface MintedTreasure extends TreasureOf {
  kind: 'badge' | 'card';
  art: string;
  relief: string;
  shape: 'round' | 'petal' | 'shield' | 'hexagon' | 'card';
}
export interface GemTreasure extends TreasureOf {
  kind: 'gem';
}
export type Treasure = CrystalTreasure | MintedTreasure | GemTreasure;

/** What each kind is made of, from the common to the rare. */
export const RANKS: Readonly<Record<Treasure['kind'], readonly [string, string, string, string]>> = {
  crystal: ['清透', '烟晶', '琥珀', '虹彩'],
  badge: ['铜', '银', '金', '虹彩'],
  card: ['铜', '银', '金', '虹彩'],
  gem: ['白钻', '蓝宝', '黄钻', '彩钻'],
};

/** How large each kind is, with the room it takes to turn. */
export const SIZES: Readonly<Record<Treasure['kind'], { width: number; height: number }>> = {
  crystal: { width: 260, height: 364 },
  badge: { width: 300, height: 300 },
  card: { width: 340, height: 214 },
  gem: { width: 260, height: 260 },
};

export const CRYSTALS: readonly CrystalTreasure[] = [
  { kind: 'crystal', name: 'Halden', note: '网站上线那天，封进一块水晶', picture: SITE_PICTURES.halden, line: TREASURE_PICTURES.haldenLine.art, light: '#ff8a55', tint: '#1f7d80' },
  { kind: 'crystal', name: 'Citro', note: '网站上线那天，封进一块水晶', picture: SITE_PICTURES.citro, line: TREASURE_PICTURES.citroLine.art, light: '#a6e02c', tint: '#0f7a45' },
  { kind: 'crystal', name: 'NOCT', note: '网站上线那天，封进一块水晶', picture: SITE_PICTURES.noct, line: TREASURE_PICTURES.noctLine.art, light: '#ff5a1c', tint: '#3b2230' },
];
export const BADGES: readonly MintedTreasure[] = [
  { kind: 'badge', name: '第一缕光', note: '第一个网站上线', shape: 'round', ...TREASURE_PICTURES.dawn, light: '#ff8a4a', tint: '#1c4a9a' },
  { kind: 'badge', name: '一百天', note: '连续更新一百天', shape: 'hexagon', ...TREASURE_PICTURES.ridge, light: '#8a5cff', tint: '#2a2580' },
  { kind: 'badge', name: '同一棵树', note: '和伙伴一起做完一个站', shape: 'shield', ...TREASURE_PICTURES.grove, light: '#58c07a', tint: '#0f5a55' },
];
export const MEMBER_CARD: MintedTreasure = { kind: 'card', name: '会员黑卡', note: '翻过来，背面有你的编号', shape: 'card', ...TREASURE_PICTURES.card, light: '#c9a15a', tint: '#2b2540' };
export const GEM: GemTreasure = { kind: 'gem', name: '切面宝石', note: '光在里面来回反射，转一转看火彩', light: '#8fb4ff', tint: '#3a2f6e' };

/** What stands in the cabinet, two to a shelf, and what each is made of there. */
export const COLLECTION: readonly { treasure: Treasure; rank: number }[] = [
  { treasure: CRYSTALS[0], rank: 0 },
  { treasure: BADGES[0], rank: 2 },
  { treasure: MEMBER_CARD, rank: 2 },
  { treasure: GEM, rank: 1 },
  { treasure: BADGES[1], rank: 1 },
  { treasure: BADGES[2], rank: 0 },
];
