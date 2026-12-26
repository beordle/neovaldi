import { CARD_PICTURES } from './cardPictures';
import { PackOpeningWay } from './PackGeometry';

/** Finishes of the rare cards (`finish` of the effect holo_card). */
export type CardFinish = 'aurora' | 'shatter' | 'galaxy' | 'gold' | 'prism';

/** One pack: how it is opened, what it looks like, and what is in it. */
export interface Pack {
  name: string;
  tab: string;
  hint: string;
  opening: PackOpeningWay;
  wrapper: string;
  color: string;
  light: string;
  glow: string;
  finish: CardFinish;
  /** From the top; the last one is the rare one. */
  cards: readonly string[];
}

const { groveCommon, stormCommon, cosmosCommon, emberCommon, tideCommon } = CARD_PICTURES;

/** What every pack holds. */
export const CARDS_IN_PACK = 5;

export const PACKS: readonly Pack[] = [
  {
    name: '森之低语',
    tab: '撕开',
    hint: '按住封口，从左往右撕',
    opening: 'tear',
    wrapper: CARD_PICTURES.grovePack,
    color: '#1f9c6a',
    light: '#e8ff9a',
    glow: '#4cc26a',
    finish: 'aurora',
    cards: [tideCommon, emberCommon, stormCommon, groveCommon, CARD_PICTURES.groveRare],
  },
  {
    name: '裂空雷鸣',
    tab: '斩开',
    hint: '手指快速划过，一刀两断',
    opening: 'slash',
    wrapper: CARD_PICTURES.stormPack,
    color: '#4527b0',
    light: '#ffd84a',
    glow: '#8f7bff',
    finish: 'shatter',
    cards: [groveCommon, cosmosCommon, tideCommon, stormCommon, CARD_PICTURES.stormRare],
  },
  {
    name: '星穹远航',
    tab: '蓄爆',
    hint: '按住不放，蓄满力就会炸开',
    opening: 'burst',
    wrapper: CARD_PICTURES.cosmosPack,
    color: '#3a1f7a',
    light: '#ff9ae0',
    glow: '#7a6cf0',
    finish: 'galaxy',
    cards: [emberCommon, stormCommon, groveCommon, cosmosCommon, CARD_PICTURES.cosmosRare],
  },
  {
    name: '熔火之心',
    tab: '烧开',
    hint: '点哪里，就从哪里烧起来',
    opening: 'burn',
    wrapper: CARD_PICTURES.emberPack,
    color: '#b3200f',
    light: '#ffc45a',
    glow: '#ff6a2a',
    finish: 'gold',
    cards: [cosmosCommon, groveCommon, tideCommon, emberCommon, CARD_PICTURES.emberRare],
  },
  {
    name: '潮汐幻歌',
    tab: '剥开',
    hint: '从右上角往左下慢慢剥',
    opening: 'peel',
    wrapper: CARD_PICTURES.tidePack,
    color: '#0b6aa8',
    light: '#a8fff0',
    glow: '#3aa6ea',
    finish: 'prism',
    cards: [stormCommon, tideCommon, emberCommon, cosmosCommon, CARD_PICTURES.tideRare],
  },
];

export const CARD_BACK = CARD_PICTURES.back;
