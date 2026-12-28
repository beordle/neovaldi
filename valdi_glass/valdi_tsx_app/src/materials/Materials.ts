import { MATERIAL_MARKS } from './materialMarks';

export type MaterialKind = 'cotton' | 'ceramic' | 'metal' | 'rubber' | 'leather' | 'velvet' | 'foil';

/** How one material is used for a card, a button and a switch: the same three of each, to compare. */
export interface MaterialLook {
  kind: MaterialKind;
  name: string;
  /** As it is said where there is little room. */
  short: string;
  /** What gives it away. */
  note: string;
  mark: string;
  /** The word on it stands out, or is pressed in where this is negative. */
  marked: number;
  card: string;
  button: string;
  radius: number;
  /** How round its edges are, in points. */
  edge: number;
  stitched?: boolean;
  off: string;
  on: string;
  knob: string;
}

/** Ink is not a thing but a mark on one, so it has a page of its own. */
export interface InkLook {
  kind: 'ink';
  name: string;
  short: string;
  note: string;
}

const MATERIAL: Readonly<Record<MaterialKind, MaterialLook>> = {
  cotton: { kind: 'cotton', name: '棉纸', short: '棉纸', note: '有纤维，有毛边，字是压进去的', mark: MATERIAL_MARKS.cotton, marked: -1, card: '#EFE9DC', button: '#F6F1E6', radius: 24, edge: 6, off: '#D8D0C0', on: '#9DB58A', knob: '#FBF8F0' },
  ceramic: { kind: 'ceramic', name: '陶瓷', short: '陶瓷', note: '釉在凹处积深，在边上露出陶土', mark: MATERIAL_MARKS.ceramic, marked: -1, card: '#8FB5A6', button: '#F2EEE4', radius: 26, edge: 9, off: '#C9C4B8', on: '#4E8C7A', knob: '#F5F1E8' },
  metal: { kind: 'metal', name: '拉丝金属', short: '金属', note: '一道光横着走过，按不动', mark: MATERIAL_MARKS.metal, marked: -1, card: '#B9BCC4', button: '#D9B36C', radius: 22, edge: 5, off: '#6E7178', on: '#C98F3C', knob: '#D6D8DE' },
  rubber: { kind: 'rubber', name: '软胶', short: '软胶', note: '按下去会陷，光从薄边透出来', mark: MATERIAL_MARKS.rubber, marked: 1, card: '#E8506A', button: '#FFB23E', radius: 40, edge: 18, off: '#D9A7AE', on: '#E8506A', knob: '#FFF2EE' },
  leather: { kind: 'leather', name: '皮革', short: '皮革', note: '细纹，缝线，按过的地方会变平', mark: MATERIAL_MARKS.leather, marked: -1.4, card: '#7A4526', button: '#2C3A36', radius: 24, edge: 5, stitched: true, off: '#5A3A28', on: '#A8642F', knob: '#C98A55' },
  velvet: { kind: 'velvet', name: '丝绒', short: '丝绒', note: '手指划过，绒毛倒向一边，留下痕迹', mark: MATERIAL_MARKS.velvet, marked: -1, card: '#6E1A35', button: '#1F5A4A', radius: 26, edge: 11, off: '#3A2A3E', on: '#8E2444', knob: '#D9A7B5' },
  foil: { kind: 'foil', name: '镭射箔', short: '箔', note: '灯一动就换颜色，只适合一小块', mark: MATERIAL_MARKS.foil, marked: -1, card: '#D8DAE4', button: '#D8DAE4', radius: 22, edge: 5, off: '#8E92A4', on: '#E3D6F2', knob: '#F2F3F8' },
};
const INK: InkLook = { kind: 'ink', name: '墨', short: '墨', note: '刚写下是湿的，会反光，然后干进纸里' };

export const MATERIALS = MATERIAL;

/** Every one, in the order it is offered. */
export const LOOKS: readonly (MaterialLook | InkLook)[] = [MATERIAL.cotton, INK, MATERIAL.ceramic, MATERIAL.metal, MATERIAL.rubber, MATERIAL.leather, MATERIAL.velvet, MATERIAL.foil];

/** The card the words of the materials were drawn for, and the button: their bodies, in points. */
export const CARD = { width: 282, height: 166 };
export const BUTTON = { width: 102, height: 44 };
