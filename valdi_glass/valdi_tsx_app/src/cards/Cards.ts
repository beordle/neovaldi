import { FoilPattern } from 'glass_kit/src/GlassFoilPattern';
import { CARD_PICTURES } from './cardPictures';

/** A foil card of the made-up set. */
export interface Card {
  name: string;
  /** What its foil is called. */
  finish: string;
  picture: string;
  pattern: FoilPattern;
  /** The size of what is in the foil, in points of a card at its own size. */
  grain?: number;
  /** How much of its light the foil gives. */
  strength: number;
  tint?: string;
  /** The metal of its frame, from the light corner to the dark one, as `#rrggbb`. */
  metal: readonly [string, string];
  /** The light it stands in, as `#rrggbb`. */
  light: string;
}

/** A card at its own size, in points: as wide to high as a playing card. */
export const CARD = { width: 240, height: 336 };

export const CARDS: readonly Card[] = [
  { name: '盛放', finish: '云光', picture: CARD_PICTURES.bloom, pattern: 'cloud', grain: 120, strength: 0.72, metal: ['#ffd9e6', '#b8416f'], light: '#ff5f8d' },
  { name: '流银', finish: '镭射', picture: CARD_PICTURES.quicksilver, pattern: 'rainbow', strength: 0.62, metal: ['#f4f5ff', '#7d84b8'], light: '#8fa2ff' },
  { name: '青花', finish: '碎冰', picture: CARD_PICTURES.cobalt, pattern: 'shatter', grain: 40, strength: 0.9, metal: ['#e4efff', '#2f55b8'], light: '#3f6cff' },
  { name: '星环', finish: '星砂', picture: CARD_PICTURES.ring, pattern: 'glitter', grain: 8, strength: 0.95, metal: ['#cfc2ff', '#3a2a78'], light: '#8a5cff' },
  { name: '暗涌', finish: '唱纹', picture: CARD_PICTURES.undertow, pattern: 'rings', strength: 0.8, metal: ['#6b6470', '#17141b'], light: '#ff5a1c' },
  { name: '拱门', finish: '棱镜', picture: CARD_PICTURES.arch, pattern: 'prism', grain: 22, strength: 0.6, metal: ['#ffe6d2', '#c05a33'], light: '#ff8a55' },
  { name: '琥珀', finish: '油膜', picture: CARD_PICTURES.amber, pattern: 'film', grain: 130, strength: 0.5, metal: ['#ffe0a8', '#8a3d14'], light: '#ff9c3a' },
  { name: '沙海', finish: '拉丝', picture: CARD_PICTURES.dunes, pattern: 'brushed', grain: 4, strength: 0.75, tint: '#ffd58a', metal: ['#fff0c4', '#b07a2a'], light: '#ff7a4a' },
];

export const PACK_SIZE = 5;

/** What is in the pack opened after `opened` others: five different cards, and every card in time. */
export const packOf = (opened: number): Card[] =>
  Array.from({ length: PACK_SIZE }, (_, i) => CARDS[(opened * PACK_SIZE + i * 3) % CARDS.length]);
