import { GLASS_JFA_SHAPES } from 'glass_kit/src/GlassAttributes';
import { GlassRole, glassRoleColors } from 'glass_kit/src/GlassRole';
import { GlassTheme, darkGlassTheme, lightGlassTheme } from 'glass_kit/src/GlassTheme';
import 'jasmine/src/jasmine';

const ROLES: GlassRole[] = ['normal', 'accent', 'destructive', 'positive', 'warning'];

describe('a role', () => {
  const themes: Array<[string, GlassTheme]> = [
    ['dark', darkGlassTheme()],
    ['light', lightGlassTheme()],
  ];

  it('is the family of tokens of its name, each in the form its surface takes', () => {
    for (const [, theme] of themes) {
      const tokens = theme as unknown as { [token: string]: string };
      for (const role of ROLES.slice(1)) {
        const capital = role[0].toUpperCase() + role.slice(1);
        expect(glassRoleColors(theme, role)).toEqual({
          tint: tokens[`${role}Tint`],
          onTint: tokens[`on${capital}Tint`],
          tintHover: tokens[`${role}TintHover`],
          fill: tokens[role],
          onFill: tokens[`on${capital}`],
          fillHover: tokens[`${role}Hover`],
          text: tokens[`${role}Text`],
        });
      }
    }
  });

  it('is a neutral control with primary text when it is normal, or when none is given', () => {
    for (const [, theme] of themes) {
      const neutral = {
        tint: theme.controlTint,
        onTint: theme.primaryText,
        tintHover: theme.controlTintHover,
        fill: theme.controlFill,
        onFill: theme.primaryText,
        text: theme.primaryText,
      };
      expect(glassRoleColors(theme, 'normal')).toEqual(neutral);
      expect(glassRoleColors(theme)).toEqual(neutral);
    }
  });

  it('never pairs the text of one form with the ground of another', () => {
    // A pastel tint over a light wallpaper takes dark text where the opaque fill takes white:
    // the two on-colours are different tokens, and a control that mixed them would not read.
    const accent = glassRoleColors(lightGlassTheme(), 'accent');
    expect(accent.onTint).not.toBe(accent.onFill);
  });
});

// --- The built-in silhouettes against the scene ABI (node only: the Valdi runtime has no file system) ---

interface NodeFs {
  existsSync(path: string): boolean;
  readFileSync(path: string, encoding: 'utf8'): string;
}

declare const process: { argv: string[]; cwd(): string; getBuiltinModule?(name: string): unknown } | undefined;

function sceneAbiOnDisk(): string | undefined {
  if (typeof process === 'undefined' || process === undefined || process.getBuiltinModule === undefined) {
    return undefined;
  }
  const fs = process.getBuiltinModule('fs') as NodeFs;
  const parent = (path: string): string => path.replace(/[\\/][^\\/]*$/, '');
  // The runner is valdi_glass/tools/kit_specs/run_specs.cjs; it may be started from anywhere.
  const candidates = [parent(parent(parent(process.argv[1] ?? ''))), process.cwd(), `${process.cwd()}/valdi_glass`];
  for (const candidate of candidates) {
    if (fs.existsSync(`${candidate}/abi/scene_abi.json`)) {
      return fs.readFileSync(`${candidate}/abi/scene_abi.json`, 'utf8');
    }
  }
  throw new Error(`abi/scene_abi.json was not found from ${candidates.join(', ')}`);
}

const sceneAbi = sceneAbiOnDisk();
if (sceneAbi !== undefined) {
  describe('GLASS_JFA_SHAPES', () => {
    it('names every silhouette the scene ABI has but the glyph mask, by the ABI\'s number', () => {
      // The enum is found by its name wherever the file keeps it.
      const block = /"name":\s*"JfaShapeKind"[\s\S]*?"values":\s*\[([\s\S]*?)\]/.exec(sceneAbi);
      expect(block).not.toBeNull();
      const declared: { [name: string]: number } = {};
      const value = /"name":\s*"(\w+)",\s*"value":\s*(\d+)/g;
      let match = value.exec(block?.[1] ?? '');
      while (match !== null) {
        if (match[1] !== 'GlyphMask') {
          declared[match[1].toLowerCase()] = Number(match[2]);
        }
        match = value.exec(block?.[1] ?? '');
      }
      const named: { [name: string]: number } = { ...GLASS_JFA_SHAPES };
      expect(named).toEqual(declared);
    });
  });
}
