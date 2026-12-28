import { GlassIconName } from 'glass_kit/src/GlassIcon';

/** One of the app's screens. */
export interface ShowroomEntry {
  /** What the app is started with to begin here (`?screen=` on the Web); the gallery's is empty. */
  readonly name: string;
  readonly label: string;
  readonly icon: GlassIconName;
}

/** Every screen of the app, in the order it is offered. */
export const SHOWROOMS = [
  { name: '', label: '展馆', icon: 'grid' },
  { name: 'console', label: '控制台', icon: 'chat' },
  { name: 'liquid', label: '液态六式', icon: 'sparkle' },
  { name: 'play', label: '新玩法', icon: 'smile' },
  { name: 'ice', label: '冰面', icon: 'layers' },
  { name: 'light', label: '光与玻璃', icon: 'bolt' },
  { name: 'optics', label: '光学原语', icon: 'sparkle' },
  { name: 'packs', label: '拆卡包', icon: 'sparkle' },
  { name: 'wall', label: '磁力墙', icon: 'record' },
  { name: 'sites', label: '网站墙', icon: 'cards' },
  { name: 'cards', label: '炫光卡包', icon: 'star' },
  { name: 'stickers', label: '泡泡贴纸', icon: 'smile' },
  { name: 'treasures', label: '藏品', icon: 'star' },
  { name: 'materials', label: '材质', icon: 'layers' },
  { name: 'workbench', label: '工作台', icon: 'list' },
] as const satisfies readonly ShowroomEntry[];

export type ShowroomName = (typeof SHOWROOMS)[number]['name'];

/** The screen called `name`; the gallery for a name there is none of. */
export function showroomNamed(name: string | undefined): ShowroomName {
  return SHOWROOMS.find(entry => entry.name === name)?.name ?? '';
}
