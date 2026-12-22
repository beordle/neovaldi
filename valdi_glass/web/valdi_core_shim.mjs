// Valdi Core Runtime Shim for Valdi-Glass (Zero-DOM, Pure WebGPU).
// Imported by compiled Valdi TSX modules under web/design_system_dist/.

export const AnimationCurve = {
  Linear: 'linear',
  EaseIn: 'easeIn',
  EaseOut: 'easeOut',
  EaseInOut: 'easeInOut',
};

export const Device = {
  _darkMode: false,
  isAndroid() { return false; },
  isIOS() { return false; },
  isWeb() { return false; }, // Run native-style Apple 26 glass & drag gestures!
  isDarkMode() { return this._darkMode; },
  setDarkMode(v) { this._darkMode = !!v; },
};

export function systemFont(size) {
  return `system ${size} 400`;
}

export function systemSemiboldFont(size) {
  return `system ${size} 600`;
}

export function systemBoldFont(size) {
  return `system ${size} 700`;
}

let activeEngine = null;
export function setActiveValdiEngine(engine) {
  activeEngine = engine;
}

export function __v(tag, props, childrenFn) {
  if (!activeEngine) {
    throw new Error('Valdi __v() called outside an active ValdiDesignSystemEngine render pass.');
  }
  return activeEngine._emitElement(tag, props || {}, childrenFn || null);
}

export class Component {
  constructor(engine, viewModel = {}, context = {}) {
    this._engine = engine;
    this.viewModel = viewModel;
    this.context = context;
    this._destroyed = false;
  }
  onCreate() {}
  onViewModelUpdate(_prev) {}
  onDestroy() {}
  onRender() {}
  isDestroyed() { return this._destroyed; }
  animate(opts, fn) {
    if (this._engine && typeof this._engine.beginAnimationTransaction === 'function') {
      this._engine.beginAnimationTransaction(opts || { duration: 0.2 });
    }
    try {
      if (typeof fn === 'function') fn();
    } finally {
      if (this._engine && typeof this._engine.endAnimationTransaction === 'function') {
        this._engine.endAnimationTransaction();
      }
    }
  }
}

export class StatefulComponent extends Component {
  constructor(engine, viewModel = {}, context = {}) {
    super(engine, viewModel, context);
    this.state = {};
  }
  setState(patch) {
    if (this._destroyed) return;
    const next = typeof patch === 'function' ? patch(this.state) : patch;
    if (!next) return;
    this.state = { ...this.state, ...next };
    if (this._engine) this._engine.scheduleRender();
  }
}
