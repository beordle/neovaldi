import { SHELL_RIM } from '../wall/WallGeometry';
import { SITE_PICTURES } from './sitePictures';

/** A made-up site, as someone would build one. */
export interface Site {
  name: string;
  /** Its page, 2 wide and 3 high. */
  picture: string;
  /** The light it gives off, as `#rrggbb`: most of it, and what is mixed in. */
  light: string;
  tint: string;
}

export const SITES: readonly Site[] = [
  { name: 'Halden', picture: SITE_PICTURES.halden, light: '#ff8a55', tint: '#1f7d80' },
  { name: 'NOCT', picture: SITE_PICTURES.noct, light: '#ff5a1c', tint: '#3b2230' },
  { name: 'Petale', picture: SITE_PICTURES.petal, light: '#ff5f8d', tint: '#8a1546' },
  { name: 'Orbita', picture: SITE_PICTURES.orbit, light: '#8a5cff', tint: '#e07a4a' },
  { name: 'Citro', picture: SITE_PICTURES.citro, light: '#a6e02c', tint: '#0f7a45' },
  { name: 'Sable', picture: SITE_PICTURES.sable, light: '#ff7a4a', tint: '#4a3f9a' },
  { name: 'Fluxa', picture: SITE_PICTURES.flux, light: '#8fa2ff', tint: '#e58fd0' },
  { name: 'Ambre', picture: SITE_PICTURES.ambre, light: '#ff9c3a', tint: '#9a3d14' },
  { name: 'Kiln & Co.', picture: SITE_PICTURES.kiln, light: '#3f6cff', tint: '#9cc4ff' },
];

export const siteAt = (index: number): Site => SITES[((index % SITES.length) + SITES.length) % SITES.length];

/** A shell `width` across, as high as shows the whole of a page. */
export const shellAround = (width: number): { width: number; height: number } => ({
  width,
  height: (width - SHELL_RIM * 2) * 1.5 + SHELL_RIM * 2,
});
