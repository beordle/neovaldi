import { pickImage, sampleImage } from 'glass_kit/src/GlassHostBridge';
import { Asset, AssetOutputType, AssetSubscription, addAssetLoadObserver } from 'valdi_core/src/Asset';
import { oklchOf, Oklch } from './GlassColor';
import { DEFAULT_THEME_RECIPE, GlassThemeRecipe } from './GlassThemeGenerator';

/**
 * Finds the colours a picture is remembered by, and makes a theme of a colour.
 *
 *     picture -> its source colours -> a recipe -> a theme, light and dark
 */

/** How many pixels each way a picture is reduced to. Its colours are asked for, not its detail. */
const SAMPLE_SIDE = 48;
/** Below this chroma a colour is a grey with a cast, and says nothing of the picture's hues. */
const LEAST_COLOURFUL = 0.035;
/** How far apart, in degrees, two hues are that count as two. */
const HUE_APART = 40;
/** Pixels whose hues are this near are of one colour. */
const HUE_NEAR = 18;
/** The least part of a picture a colour covers to be one of its source colours. */
const LEAST_SHARE = 0.015;

function hueDistance(a: number, b: number): number {
  return Math.abs(((a - b + 540) % 360) - 180);
}

interface Shade extends Oklch {
  hex: string;
  /** How many pixels have it. */
  count: number;
}

/** The colours of `rgba`, four bytes a pixel, those that are nearly the same as one. What is mostly transparent is left out. */
function shadesOf(rgba: Uint8Array): Shade[] {
  // Counted by the top four bits of each channel, so OKLCH is worked out for some hundred shades and not for each pixel.
  const sums = new Map<number, [number, number, number, number]>();
  for (let i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) {
      continue;
    }
    const key = ((rgba[i] >> 4) << 8) | ((rgba[i + 1] >> 4) << 4) | (rgba[i + 2] >> 4);
    const sum = sums.get(key);
    if (sum === undefined) {
      sums.set(key, [rgba[i], rgba[i + 1], rgba[i + 2], 1]);
    } else {
      sum[0] += rgba[i];
      sum[1] += rgba[i + 1];
      sum[2] += rgba[i + 2];
      sum[3]++;
    }
  }
  const shades: Shade[] = [];
  sums.forEach(([red, green, blue, count]) => {
    const rgb = (Math.round(red / count) << 16) | (Math.round(green / count) << 8) | Math.round(blue / count);
    const hex = `#${rgb.toString(16).padStart(6, '0').toUpperCase()}`;
    shades.push({ hex, count, ...oklchOf(hex) });
  });
  return shades;
}

/**
 * The colours a picture is remembered by, strongest first and each of a hue of its own, at most
 * `most` of them. `rgba` is its pixels, four bytes each, in any order. How much of the picture a
 * hue covers counts, and how colourful it is there: a large dull sky does not hide a red sail. A
 * picture with no colour gives its most common grey, and one with no pixels gives nothing.
 */
export function sourceColorsOf(rgba: Uint8Array, most = 3): string[] {
  const shades = shadesOf(rgba);
  const total = shades.reduce((sum, shade) => sum + shade.count, 0);
  if (total === 0) {
    return [];
  }
  const colourful = shades.filter(shade => shade.chroma >= LEAST_COLOURFUL);
  const scored = colourful
    .map(shade => {
      let near = 0;
      for (const other of colourful) {
        if (hueDistance(shade.hue, other.hue) <= HUE_NEAR) {
          near += other.count;
        }
      }
      const share = near / total;
      return { shade, share, score: Math.sqrt(share) * shade.chroma };
    })
    .filter(({ share }) => share >= LEAST_SHARE)
    // Of equal scores the hex decides, so that a picture always gives the same colours.
    .sort((a, b) => b.score - a.score || (a.shade.hex < b.shade.hex ? -1 : 1));
  const chosen: Shade[] = [];
  for (const { shade } of scored) {
    if (chosen.length < most && chosen.every(other => hueDistance(other.hue, shade.hue) >= HUE_APART)) {
      chosen.push(shade);
    }
  }
  if (chosen.length === 0) {
    return [shades.reduce((common, shade) => (shade.count > common.count ? shade : common)).hex];
  }
  return chosen.map(shade => shade.hex);
}

/**
 * The recipe of a theme made of `color`: its hue over the wallpaper and the glass, and as the
 * accent, unless `accent` names another colour for that. The same colours always give the same
 * theme. A grey gives a grey theme; any other colour gives one about as vivid as it is.
 */
export function themeRecipeOf(color: string, accent = color): GlassThemeRecipe {
  const main = oklchOf(color);
  const second = oklchOf(accent);
  return {
    ...DEFAULT_THEME_RECIPE,
    seed: 1,
    vividness: Math.min(1, main.chroma / 0.2),
    hue: main.hue,
    accentHue: second.hue,
    // A colour of a photograph is duller than what stands for it: a muted one still makes an accent.
    accentChroma: second.chroma * 2.5,
  };
}

/**
 * Finds the source colours of a picture, whatever an `<image>` can show: a URL or an asset. Calls
 * `onColors` once, later, with what `sourceColorsOf` gives, or with nothing when the picture
 * cannot be loaded or the host cannot read one. Returns the function that calls it off, which
 * fits `GlassTask.wait`.
 */
export function findSourceColors(picture: string | Asset, onColors: (colors: string[]) => void): () => void {
  let wanted = true;
  let subscription: AssetSubscription | undefined;
  const callOff = (): void => {
    wanted = false;
    // Observed for as long as it is read, so that it stays loaded.
    subscription?.unsubscribe();
    subscription = undefined;
  };
  const finish = (rgba: Uint8Array | undefined): void => {
    if (wanted) {
      callOff();
      onColors(rgba === undefined ? [] : sourceColorsOf(rgba));
    }
  };
  subscription = addAssetLoadObserver(
    picture,
    image => {
      if (image === undefined || sampleImage === undefined) {
        finish(undefined);
      } else {
        sampleImage(image, SAMPLE_SIDE, finish);
      }
    },
    AssetOutputType.IMAGE_SNAP_DRAWING,
  );
  if (!wanted) {
    // It was over before there was a subscription to end.
    callOff();
  }
  return callOff;
}

/** Whether the platform has a way for the person to choose an image. Offer none where it has not. */
export function canPickPicture(): boolean {
  return pickImage !== undefined;
}

/**
 * Lets the person choose an image, in the platform's own way, and calls `onPicked` with its URL,
 * which an `<image>` and `findSourceColors` take, or with nothing when they chose none. Call it from
 * a tap. Returns the function that calls it off: what is chosen after that is not told.
 */
export function pickPicture(onPicked: (url: string | undefined) => void): () => void {
  let wanted = true;
  const callOff = (): void => {
    wanted = false;
  };
  const finish = (url: string | undefined): void => {
    if (wanted) {
      callOff();
      onPicked(url);
    }
  };
  if (pickImage === undefined) {
    finish(undefined);
  } else {
    pickImage(finish);
  }
  return callOff;
}
