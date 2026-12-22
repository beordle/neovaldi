// Real Valdi TSX Runtime Adapter for Valdi-Glass (Zero-DOM, Zero-Skia, Pure GPU)
// Implements Valdi's exact Component / StatefulComponent lifecycle, imperative JSX tree
// emission, Flexbox layout pass, reverse-Z hit-testing (onTap), and GlassScene flattening.

function srgbToLin(c) {
  return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

export function parseColorToLinear(str, defaultAlpha = 1.0) {
  if (!str) return [0, 0, 0, 0];
  if (Array.isArray(str)) return str;
  const s = String(str).trim();
  if (s.startsWith('#')) {
    let hex = s.slice(1);
    if (hex.length === 3) hex = hex[0] + hex[0] + hex[1] + hex[1] + hex[2] + hex[2];
    const r = parseInt(hex.slice(0, 2), 16) / 255;
    const g = parseInt(hex.slice(2, 4), 16) / 255;
    const b = parseInt(hex.slice(4, 6), 16) / 255;
    const a = hex.length === 8 ? parseInt(hex.slice(6, 8), 16) / 255 : defaultAlpha;
    return [srgbToLin(r), srgbToLin(g), srgbToLin(b), a];
  }
  const m = s.match(/rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)/i);
  if (m) {
    return [
      srgbToLin(Number(m[1]) / 255),
      srgbToLin(Number(m[2]) / 255),
      srgbToLin(Number(m[3]) / 255),
      m[4] !== undefined ? Number(m[4]) : 1.0,
    ];
  }
  return [1, 1, 1, 1];
}

export function createReusableCallback(fn) {
  return fn;
}

export const Device = {
  _darkMode: true,
  _listeners: new Set(),
  isDarkMode() { return this._darkMode; },
  isWeb() { return true; },
  setDarkMode(v) {
    this._darkMode = !!v;
    for (const cb of this._listeners) cb(this._darkMode);
  },
  observeDarkMode(cb) {
    this._listeners.add(cb);
    return { cancel: () => this._listeners.delete(cb) };
  },
};

// Imperative JSX Renderer matching Valdi's TSX compiler protocol (beginElement / endElement).
export class ValdiGlassRenderer {
  constructor() {
    this.rootNode = null;
    this._stack = [];
    this._rootComponent = null;
    this._dirty = true;
    this._nextId = 1;
  }

  mount(ComponentClass, viewModel = {}, context = {}) {
    this._rootComponent = new ComponentClass(this, viewModel, context);
    this._rootComponent.onCreate();
    this.renderComponent(this._rootComponent);
    return this._rootComponent;
  }

  renderComponent(comp) {
    this._stack = [];
    this.rootNode = null;
    this._nextId = 1;
    comp.onRender();
    this._dirty = true;
  }

  // Imperative Valdi JSX helper: <view ...>{children}</view> -> renderer.el('view', props, () => { ... })
  el(tag, props = {}, childrenFn = null) {
    const node = {
      id: this._nextId++,
      tag,
      props,
      children: [],
      frame: { x: 0, y: 0, width: 0, height: 0 },
    };
    if (this._stack.length === 0) {
      this.rootNode = node;
    } else {
      this._stack[this._stack.length - 1].children.push(node);
    }
    this._stack.push(node);
    if (childrenFn) childrenFn();
    this._stack.pop();
    return node;
  }

  // Flexbox layout pass (supports column/row, flexGrow, flexBasis, padding, margins, justifyContent, alignItems).
  layout(viewportW, viewportH) {
    if (!this.rootNode) return;
    this._layoutNode(this.rootNode, 0, 0, viewportW, viewportH);
  }

  _resolveDim(val, parentSize) {
    if (typeof val === 'number') return val;
    if (typeof val === 'string' && val.endsWith('%')) {
      return (parseFloat(val) / 100) * parentSize;
    }
    return undefined;
  }

  _layoutNode(node, x, y, availW, availH) {
    const p = node.props;
    const w = this._resolveDim(p.width, availW) ?? availW;
    const h = this._resolveDim(p.height, availH) ?? availH;
    node.frame = { x, y, width: w, height: h };

    if (p.onLayout) {
      p.onLayout({ x, y, width: w, height: h });
    }
    if (node.children.length === 0) return;

    const padL = p.paddingLeft ?? p.paddingHorizontal ?? p.padding ?? 0;
    const padR = p.paddingRight ?? p.paddingHorizontal ?? p.padding ?? 0;
    const padT = p.paddingTop ?? p.paddingVertical ?? p.padding ?? 0;
    const padB = p.paddingBottom ?? p.paddingVertical ?? p.padding ?? 0;

    const innerX = x + padL;
    const innerY = y + padT;
    const innerW = Math.max(0, w - padL - padR);
    const innerH = Math.max(0, h - padT - padB);

    const isRow = p.flexDirection === 'row';
    const mainSize = isRow ? innerW : innerH;
    const crossSize = isRow ? innerH : innerW;

    let fixedMain = 0;
    let totalGrow = 0;
    const childMeta = node.children.map((c) => {
      const cp = c.props;
      const ml = cp.marginLeft ?? cp.marginHorizontal ?? cp.margin ?? 0;
      const mr = cp.marginRight ?? cp.marginHorizontal ?? cp.margin ?? 0;
      const mt = cp.marginTop ?? cp.marginVertical ?? cp.margin ?? 0;
      const mb = cp.marginBottom ?? cp.marginVertical ?? cp.margin ?? 0;
      const mStart = isRow ? ml : mt;
      const mEnd = isRow ? mr : mb;
      const grow = cp.flexGrow ?? 0;
      const explicitMain = isRow ? this._resolveDim(cp.width, innerW) : this._resolveDim(cp.height, innerH);
      const basis = cp.flexBasis !== undefined ? cp.flexBasis : (explicitMain ?? (grow > 0 ? 0 : (c.tag === 'label' ? 28 : 0)));
      fixedMain += mStart + mEnd + basis;
      totalGrow += grow;
      return { c, ml, mr, mt, mb, mStart, mEnd, grow, basis };
    });

    const freeMain = Math.max(0, mainSize - fixedMain);
    let cursor = 0;
    if (totalGrow === 0 && p.justifyContent === 'flex-end') {
      cursor = freeMain;
    } else if (totalGrow === 0 && p.justifyContent === 'center') {
      cursor = freeMain * 0.5;
    }

    for (const cm of childMeta) {
      const cMain = cm.basis + (totalGrow > 0 ? (freeMain * cm.grow) / totalGrow : 0);
      const cp = cm.c.props;
      const explicitCross = isRow ? this._resolveDim(cp.height, innerH) : this._resolveDim(cp.width, innerW);
      const cCross = explicitCross ?? Math.max(0, crossSize - (isRow ? cm.mt + cm.mb : cm.ml + cm.mr));

      let crossOffset = isRow ? cm.mt : cm.ml;
      if (p.alignItems === 'center' && explicitCross !== undefined) {
        crossOffset = (crossSize - cCross) * 0.5;
      }

      const cx = isRow ? (innerX + cursor + cm.mStart) : (innerX + crossOffset);
      const cy = isRow ? (innerY + crossOffset) : (innerY + cursor + cm.mStart);
      const cw = isRow ? cMain : cCross;
      const ch = isRow ? cCross : cMain;

      this._layoutNode(cm.c, cx, cy, cw, ch);
      cursor += cm.mStart + cMain + cm.mEnd;
    }
  }

  // Reverse Z-order hit-testing for Valdi onTap events.
  dispatchTap(px, py) {
    if (!this.rootNode) return false;
    return this._hitTest(this.rootNode, px, py);
  }

  _hitTest(node, px, py) {
    const f = node.frame;
    if (px < f.x || py < f.y || px > f.x + f.width || py > f.y + f.height) {
      return false;
    }
    for (let i = node.children.length - 1; i >= 0; i--) {
      if (this._hitTest(node.children[i], px, py)) return true;
    }
    if (typeof node.props.onTap === 'function') {
      node.props.onTap();
      return true;
    }
    return false;
  }

  // Flatten laid-out Valdi Element Tree into Valdi-Glass GPU SceneBuilder!
  emitToScene(scene, atlas) {
    if (!this.rootNode) return;
    this._emitNode(this.rootNode, 0, scene, atlas);
  }

  _parseFont(fontStr) {
    if (!fontStr) return { size: 15, weight: 500 };
    const m = String(fontStr).match(/(\d+(?:\.\d+)?)/);
    const size = m ? parseFloat(m[1]) : 15;
    const weight = /bold/i.test(fontStr) ? 700 : /light/i.test(fontStr) ? 300 : size >= 40 ? 300 : 500;
    return { size, weight };
  }

  _emitNode(node, glassDepth, scene, atlas) {
    const p = node.props;
    const f = node.frame;
    const isGlass = node.tag === 'glass-view';
    let glassIdx = -1;

    if (p.hasShadow) {
      scene.pushShadow(
        f.x, f.y, f.width, f.height,
        p.borderRadius ?? 28,
        p.shadowBlur ?? 32,
        p.shadowOffsetY ?? 14,
        parseColorToLinear(p.shadowColor ?? 'rgba(0,0,0,0.42)'),
        p.squircleN ?? 4.0
      );
    }

    if (isGlass) {
      glassIdx = scene.pushGlassBg({
        x: f.x, y: f.y, w: f.width, h: f.height,
        radius: p.borderRadius ?? 34,
        bevel: p.bevelWidth ?? 24,
        innerBevel: p.innerBevelWidth ?? 5.5,
        refract: p.refractStrength ?? 20,
        blurLod: p.blurLod ?? 1.55,
        tint: parseColorToLinear(p.glassTint ?? 'rgba(18, 22, 34, 0.58)'),
        rim: p.rimIntensity ?? 0.92,
        sat: p.saturation ?? 1.40,
        lift: p.vibrancyLift ?? 0.018,
        edr: p.edrSpecularGain ?? 1.55,
        innerShadow: p.innerShadowStrength ?? 0.24,
        outerStroke: p.outerStrokeAlpha ?? 0.0,
        n: p.squircleN ?? 4.0,
        isNested: glassDepth > 0,
      });
    } else if (node.tag === 'view' && (p.backgroundColor || p.borderWidth)) {
      const bg = parseColorToLinear(p.backgroundColor);
      const border = parseColorToLinear(p.borderColor ?? 'rgba(255,255,255,0.16)');
      scene.pushQuad(
        f.x, f.y, f.width, f.height,
        p.borderRadius ?? 0,
        bg, bg, border, p.borderWidth ?? 0, p.squircleN ?? 2.0, 0
      );
    } else if (node.tag === 'label' && p.value) {
      const { size, weight } = this._parseFont(p.font);
      const align = p.textAlign === 'right' ? 2 : p.textAlign === 'center' ? 1 : 0;
      scene.pushText(atlas, String(p.value), f.x, f.y, f.width, f.height, size, weight, parseColorToLinear(p.color ?? '#ffffff'), align);
    }

    const nextDepth = glassDepth + (isGlass ? 1 : 0);
    for (const c of node.children) {
      this._emitNode(c, nextDepth, scene, atlas);
    }

    if (isGlass && glassIdx >= 0) {
      scene.pushGlassFg(glassIdx, 1);
    }
  }
}

export class Component {
  constructor(renderer, viewModel = {}, context = {}) {
    this.renderer = renderer;
    this.viewModel = viewModel;
    this.context = context;
  }
  onCreate() {}
  onRender() {}
  onDestroy() {}
}

export class StatefulComponent extends Component {
  setState(partial) {
    this.state = { ...this.state, ...partial };
    this.renderer.renderComponent(this);
  }
}
