/** What is pressed into a foil, by the number `effects/foil` has for it. */
export const FOIL_PATTERNS = {
  /** Straight grooves all over: broad bands of the rainbow. */
  rainbow: 0,
  /** Grooves that wind like smoke: clouds of colour. */
  cloud: 1,
  /** Splinters, each with grooves of its own direction. */
  shatter: 2,
  /** Flakes that lie every way, of which few catch the light at a time. */
  glitter: 3,
  /** Grooves in circles, as a disc has: rays from the middle. */
  rings: 4,
  /** Rows of small pyramids. */
  prism: 5,
  /** No grooves but a film of uneven thickness, as oil on water. */
  film: 6,
  /** Metal brushed one way: a streak of light in the colour of the tint. */
  brushed: 7,
} as const;

export type FoilPattern = keyof typeof FOIL_PATTERNS;
