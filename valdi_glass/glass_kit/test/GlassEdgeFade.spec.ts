import 'jasmine/src/jasmine';
import { GLASS_EDGE_BLUR, GlassScrolledEdges, resolveEdgeFadeScrim, wallpaperEdgeColor } from 'glass_kit/src/GlassEdgeFade';

describe('resolveEdgeFadeScrim', () => {
  it('blurs evenly from the top to 0.7 of the height, under a veil of the page, and is gone at the end', () => {
    const top = resolveEdgeFadeScrim({ edge: 'top', height: 72 });
    expect(top.top).toBe(0);
    expect(top.bottom).toBeUndefined();
    expect(top.varBlurGradY0).toBe(0.7);
    expect(top.varBlurGradY1).toBe(1);
    expect(top.varBlurMaxLod).toBe(3);
    expect(top.glassTint).toBe('rgba(245, 247, 253, 0.6)');
  });

  it('is the same at the bottom, mirrored', () => {
    const bottom = resolveEdgeFadeScrim({ edge: 'bottom', height: 84, offset: 16, dark: true });
    expect(bottom.top).toBeUndefined();
    expect(bottom.bottom).toBe(16);
    expect(bottom.varBlurGradY0).toBeCloseTo(0.3, 6);
    expect(bottom.varBlurGradY1).toBe(0);
    expect(bottom.varBlurMaxLod).toBe(3);
    expect(bottom.glassTint).toBe('rgba(14, 17, 23, 0.6)');
  });

  it('takes a colour of the page at the veil, and a whole colour and a level as they are', () => {
    expect(resolveEdgeFadeScrim({ edge: 'top', height: 60, tintColor: '1, 2, 3' }).glassTint).toBe('rgba(1, 2, 3, 0.6)');
    const custom = resolveEdgeFadeScrim({ edge: 'top', height: 60, tintColor: 'rgba(20, 30, 40, 0.5)', maxLod: 2 });
    expect(custom.glassTint).toBe('rgba(20, 30, 40, 0.5)');
    expect(custom.varBlurMaxLod).toBe(2);
  });
});

describe('wallpaperEdgeColor', () => {
  it('is what the wallpaper has along that edge', () => {
    const wallpaper = [0x102030, 0x102030, 0x102030, 0xffffff, 0xffffff, 0xffffff, 0x000001, 0x000001, 0x000001];
    expect(wallpaperEdgeColor(wallpaper, 'top')).toBe('16, 32, 48');
    expect(wallpaperEdgeColor(wallpaper, 'bottom')).toBe('0, 0, 1');
  });
});

describe('GlassScrolledEdges', () => {
  it('says what is under a bar at either end, and only when that changes', () => {
    const told: string[] = [];
    const edges: GlassScrolledEdges = new GlassScrolledEdges(() => told.push(`${edges.top} ${edges.bottom}`));
    edges.sized({ content: 1000 });
    expect(told).toEqual([]);
    edges.sized({ viewport: 400 });
    expect(told).toEqual(['false true']);
    edges.moved(0.4);
    edges.moved(-30);
    expect(told.length).toBe(1);
    edges.moved(0.5);
    edges.moved(300);
    expect(told.slice(1)).toEqual(['true true']);
    // At the end, and stretched past it.
    edges.moved(600);
    edges.moved(640);
    expect(told.slice(2)).toEqual(['true false']);
    // Something more came in at the end.
    edges.sized({ content: 1200 });
    expect(told.slice(3)).toEqual(['true true']);
  });

  it('has nothing under either bar where all of it shows', () => {
    const edges = new GlassScrolledEdges(() => fail('nothing changed'));
    edges.sized({ content: 300, viewport: 400 });
    edges.moved(0);
    expect(edges.top || edges.bottom).toBe(false);
  });
});

// --- The same numbers in valdi_swiftui (node only: the Valdi runtime has no file system) ---

interface NodeFs {
  existsSync(path: string): boolean;
  readFileSync(path: string, encoding: 'utf8'): string;
}

declare const process: { argv: string[]; cwd(): string; getBuiltinModule?(name: string): unknown } | undefined;

function swiftEdgeBlurOnDisk(): string | undefined {
  if (typeof process === 'undefined' || process === undefined || process.getBuiltinModule === undefined) {
    return undefined;
  }
  const fs = process.getBuiltinModule('fs') as NodeFs;
  const parent = (path: string): string => path.replace(/[\\/][^\\/]*$/, '');
  // The runner is valdi_glass/tools/kit_specs/run_specs.cjs; it may be started from anywhere.
  const candidates = [parent(parent(parent(parent(process.argv[1] ?? '')))), process.cwd(), parent(process.cwd())];
  for (const candidate of candidates) {
    const path = `${candidate}/valdi_swiftui/Sources/SwiftUI/API/ScrollView.swift`;
    if (fs.existsSync(path)) {
      const source = fs.readFileSync(path, 'utf8');
      return source.slice(source.indexOf('enum EdgeBlur {'));
    }
  }
  throw new Error(`valdi_swiftui's ScrollView.swift was not found from ${candidates.join(', ')}`);
}

const swift = swiftEdgeBlurOnDisk();
if (swift !== undefined) {
  describe('GLASS_EDGE_BLUR', () => {
    it('has the numbers of EdgeBlur in valdi_swiftui', () => {
      const number = (pattern: RegExp): number => Number(pattern.exec(swift)?.[1]);
      expect({
        start: number(/static let start: CGFloat = ([\d.]+)/),
        maxLod: number(/"varBlurMaxLod": \.number\(([\d.]+)\)/),
        veil: number(/"glassTint": .*?\.opacity\(([\d.]+)\)/),
        full: number(/"varBlurGradY0": \.number\(endsBelow \? 1 : ([\d.]+)\)/),
      }).toEqual({ ...GLASS_EDGE_BLUR });
      expect(number(/"varBlurGradY1": \.number\(endsBelow \? 2 : ([\d.]+)\)/)).toBe(resolveEdgeFadeScrim({ edge: 'top', height: 1 }).varBlurGradY1);
    });
  });
}
