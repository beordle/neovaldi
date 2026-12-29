// The accessibility mirror. The engine draws everything on one canvas, which says nothing to a
// screen reader, so the page keeps a tree of real elements over the canvas, one for each node
// of the engine's accessibility tree (role, name, value, state, frame), in reading order. They
// paint nothing and take no pointer events: the canvas stays what is seen and touched.
//
// The tree and the focus are the engine's. The mirror shows them and passes back what the
// browser or a screen reader does to an element: focus on it is focus in the engine, a click on
// it (which is also what Enter, Space and a screen reader's activation give) presses it there.
// Both go through the same calls a key press ends up in.
//
//   createAccessibilityMirror({ mod, root, textInput }) -> { sync() }
//     asks the engine to keep its tree, and builds the mirror in `root`. sync() brings it up to
//     date; the frame loop calls it after each step. It costs two calls into the engine unless
//     the tree's revision or the focused element changed, and then touches only the elements
//     that differ. `textInput` (page_text_input.mjs) knows the control behind the text field
//     being edited, whose focus the mirror never takes.

// The values of host::AccessibilityRole.
const ROLE_VIEW = 1, ROLE_TEXT = 2, ROLE_BUTTON = 3, ROLE_IMAGE = 4, ROLE_IMAGE_BUTTON = 5, ROLE_INPUT = 6,
  ROLE_HEADER = 7, ROLE_LINK = 8, ROLE_CHECKBOX = 9, ROLE_RADIO = 10, ROLE_KEY = 11,
  ROLE_RADIO_GROUP = 12, ROLE_TAB_LIST = 13, ROLE_DIALOG = 14, ROLE_ALERT = 15,
  ROLE_NAVIGATION_BAR = 16, ROLE_LIST = 17, ROLE_SCROLL = 18, ROLE_SLIDER = 100;
// A tab list is one of buttons, which is what ARIA calls a navigation: its own `tablist` wants panels beside it.
const CONTAINERS = { [ROLE_VIEW]: 'group', [ROLE_RADIO_GROUP]: 'radiogroup', [ROLE_TAB_LIST]: 'navigation', [ROLE_DIALOG]: 'dialog', [ROLE_ALERT]: 'alertdialog',
  [ROLE_NAVIGATION_BAR]: 'banner', [ROLE_LIST]: 'list', [ROLE_SCROLL]: 'region' };
// The bits of a node's flags, and the positions of its fields; see writeAccessibilityJson in
// valdi_backend/wasm/neovaldi_wasm_host.cpp.
const FLAG_DISABLED = 1, FLAG_SELECTED = 2, FLAG_LIVE = 4, FLAG_FOCUSABLE = 8, FLAG_HITTABLE = 16;
const ID = 0, ROLE = 1, FLAGS = 2, X = 3, Y = 4, WIDTH = 5, HEIGHT = 6, LABEL = 7, VALUE = 8, HINT = 9, IDENTIFIER = 10, CONTAINER = 11;

const isPressed = (role) => role === ROLE_BUTTON || role === ROLE_IMAGE_BUTTON || role === ROLE_KEY || role === ROLE_LINK;

// The element that stands for a node of `role`. Everything that can be pressed is a <button>,
// so that the browser gives it focus, a place in the Tab order and a click on Enter and Space.
function createElement(role) {
  switch (role) {
    case ROLE_BUTTON:
    case ROLE_IMAGE_BUTTON:
    case ROLE_KEY:
      return document.createElement('button');
    case ROLE_LINK:
    case ROLE_CHECKBOX:
    case ROLE_RADIO: {
      const el = document.createElement('button');
      el.setAttribute('role', role === ROLE_LINK ? 'link' : role === ROLE_CHECKBOX ? 'checkbox' : 'radio');
      return el;
    }
    case ROLE_INPUT: {
      // Stands for the field until it is edited; the edit itself happens in a control of page_text_input.mjs.
      const el = document.createElement('input');
      el.type = 'text';
      el.readOnly = true;
      return el;
    }
    case ROLE_SLIDER: {
      // Not an <input type="range">: the value is the control's own to change, by the arrow
      // keys the engine passes on to it, and the browser's own stepping would go beside it.
      const el = document.createElement('div');
      el.setAttribute('role', 'slider');
      return el;
    }
    case ROLE_HEADER: {
      const el = document.createElement('div');
      el.setAttribute('role', 'heading');
      el.setAttribute('aria-level', '2');
      return el;
    }
    case ROLE_IMAGE: {
      const el = document.createElement('div');
      el.setAttribute('role', 'img');
      return el;
    }
    case ROLE_VIEW:
    case ROLE_RADIO_GROUP:
    case ROLE_TAB_LIST:
    case ROLE_DIALOG:
    case ROLE_ALERT:
    case ROLE_NAVIGATION_BAR:
    case ROLE_LIST:
    case ROLE_SCROLL: {
      const el = document.createElement('div');
      el.setAttribute('role', CONTAINERS[role]);
      return el;
    }
    default:
      return document.createElement('div');
  }
}

const setAttribute = (el, name, value) => {
  if (value === null || value === undefined || value === '') {
    if (el.hasAttribute(name)) el.removeAttribute(name);
  } else if (el.getAttribute(name) !== value) {
    el.setAttribute(name, value);
  }
};

// Brings `el` to what `node` says, changing only what differs from the node it last showed.
function updateElement(el, node, previous) {
  const role = node[ROLE];
  const flags = node[FLAGS];
  for (const field of [X, Y, WIDTH, HEIGHT]) {
    if (!previous || previous[field] !== node[field]) {
      el.style.transform = `translate(${node[X]}px, ${node[Y]}px)`;
      el.style.width = `${Math.max(1, node[WIDTH])}px`;
      el.style.height = `${Math.max(1, node[HEIGHT])}px`;
      break;
    }
  }
  if (previous && previous[FLAGS] === flags && previous[LABEL] === node[LABEL] && previous[VALUE] === node[VALUE] &&
      previous[HINT] === node[HINT] && previous[IDENTIFIER] === node[IDENTIFIER] && previous[CONTAINER] === node[CONTAINER]) {
    return;
  }
  // For tests, which find an element by what the app calls it and read its value as the app gave it:
  // to a screen reader a value and a hint are one description.
  setAttribute(el, 'data-testid', node[IDENTIFIER]);
  setAttribute(el, 'data-value', node[VALUE]);
  setAttribute(el, 'data-container', node[CONTAINER] ? String(node[CONTAINER]) : null);
  setAttribute(el, 'data-hittable', (flags & FLAG_HITTABLE) !== 0 ? 'true' : null);
  const interactive = el.tagName === 'BUTTON' || el.tagName === 'INPUT' || role === ROLE_SLIDER;
  const selected = (flags & FLAG_SELECTED) !== 0;
  if (role === ROLE_TEXT || role === ROLE_HEADER) {
    if (el.textContent !== node[LABEL]) el.textContent = node[LABEL];
  } else {
    setAttribute(el, 'aria-label', node[LABEL]);
  }
  if (role === ROLE_INPUT) {
    // An <input> drops newlines, which would run the words around one together.
    const value = node[VALUE].replace(/\r\n|\r|\n/g, ' ');
    if (el.value !== value) el.value = value;
    setAttribute(el, 'aria-description', node[HINT]);
  } else if (role === ROLE_SLIDER) {
    // What the control says its value is, and as a number where it says a percentage.
    const percent = /^(\d+(?:\.\d+)?)%$/.exec(node[VALUE]);
    setAttribute(el, 'aria-valuetext', node[VALUE]);
    setAttribute(el, 'aria-valuenow', percent ? percent[1] : null);
    setAttribute(el, 'aria-valuemin', percent ? '0' : null);
    setAttribute(el, 'aria-valuemax', percent ? '100' : null);
    setAttribute(el, 'aria-description', node[HINT]);
  } else if (role !== ROLE_TEXT) {
    // What a control holds, then what it does: there is no better place for either on a button.
    setAttribute(el, 'aria-description', [node[VALUE], node[HINT]].filter((text) => text !== '').join('，'));
  }
  if (role === ROLE_CHECKBOX || role === ROLE_RADIO) {
    setAttribute(el, 'aria-checked', selected ? 'true' : 'false');
  } else if (isPressed(role)) {
    setAttribute(el, 'aria-pressed', selected ? 'true' : null);
  }
  setAttribute(el, 'aria-disabled', (flags & FLAG_DISABLED) !== 0 ? 'true' : null);
  setAttribute(el, 'aria-live', (flags & FLAG_LIVE) !== 0 ? 'polite' : null);
  if (interactive) {
    const tabIndex = (flags & FLAG_FOCUSABLE) !== 0 ? 0 : -1;
    if (el.tabIndex !== tabIndex) el.tabIndex = tabIndex;
  }
}

export function createAccessibilityMirror({ mod, root, textInput }) {
  // Node id -> { el, node }, for the nodes of the tree last read.
  const shown = new Map();
  let shownRevision = -1;
  let shownFocus = -1;
  // Set while the mirror moves the browser's focus to follow the engine's, so that the focus
  // event this causes is not sent back as a request.
  let followingFocus = false;
  const decoder = new TextDecoder();

  const readTree = () => {
    const start = mod._neovaldi_accessibility_json();
    const heap = mod.HEAPU8;
    let end = start;
    while (heap[end] !== 0) end++;
    return JSON.parse(decoder.decode(heap.subarray(start, end)));
  };

  const idOf = (target) => {
    const id = target instanceof Element ? target.getAttribute('data-node') : null;
    return id === null ? null : Number(id);
  };
  root.addEventListener('focusin', (ev) => {
    const target = ev.target;
    const id = idOf(target);
    if (id === null || followingFocus) return;
    // Once the browser is done moving its focus: focus on a text field begins editing, which
    // moves the browser's focus on to the <input> behind the field, and a focus moved from
    // inside the event that reports one is taken back.
    setTimeout(() => {
      if (document.activeElement !== target || id === mod._neovaldi_focused_node()) return;
      mod._neovaldi_accessibility_focus(id, 1);
    }, 0);
  });
  root.addEventListener('click', (ev) => {
    const id = idOf(ev.target);
    if (id === null) return;
    ev.preventDefault();
    mod._neovaldi_accessibility_activate(id);
  });

  const applyTree = (nodes) => {
    const seen = new Set();
    let position = 0;
    for (const node of nodes) {
      const id = node[ID];
      // The engine hands each element out once; a repeat would be two elements for one node.
      if (seen.has(id)) continue;
      seen.add(id);
      let entry = shown.get(id);
      if (entry && entry.node[ROLE] !== node[ROLE]) {
        entry.el.remove();
        entry = undefined;
      }
      if (!entry) {
        const el = createElement(node[ROLE]);
        el.setAttribute('data-node', String(id));
        el.id = `accessibility-${id}`;
        entry = { el, node: null };
        shown.set(id, entry);
      }
      updateElement(entry.el, node, entry.node);
      entry.node = node;
      // Reading order is document order.
      if (root.children[position] !== entry.el) root.insertBefore(entry.el, root.children[position] || null);
      position++;
    }
    // The mirror is flat; a container says which elements are in it.
    const inside = new Map();
    for (const node of nodes) {
      if (node[CONTAINER]) inside.set(node[CONTAINER], [...(inside.get(node[CONTAINER]) ?? []), `accessibility-${node[ID]}`]);
    }
    for (const [id, entry] of shown) setAttribute(entry.el, 'aria-owns', inside.get(id)?.join(' '));
    for (const [id, entry] of shown) {
      if (!seen.has(id)) {
        entry.el.remove();
        shown.delete(id);
      }
    }
  };

  const followFocus = (focused) => {
    const active = document.activeElement;
    // The field being edited keeps the browser's focus: it is the engine's focused element.
    if (textInput.owns(active)) return;
    const entry = shown.get(focused);
    followingFocus = true;
    try {
      if (entry) {
        if (active !== entry.el) entry.el.focus({ preventScroll: true });
      } else if (active instanceof HTMLElement && root.contains(active)) {
        active.blur();
      }
    } finally {
      followingFocus = false;
    }
  };

  mod._neovaldi_set_accessibility_observed(1);
  return {
    sync() {
      const revision = mod._neovaldi_accessibility_revision();
      const treeChanged = revision !== shownRevision;
      if (treeChanged) {
        shownRevision = revision;
        applyTree(readTree());
      }
      const focused = mod._neovaldi_focused_node();
      // Also when the browser's focus fell back to the page, as it does when the field being
      // edited gives it up: the focused element is still the engine's.
      const dropped = focused >= 0 && document.activeElement === document.body && shown.has(focused);
      if (focused !== shownFocus || dropped || (treeChanged && focused >= 0 && document.activeElement !== shown.get(focused)?.el)) {
        shownFocus = focused;
        followFocus(focused);
      }
    },
  };
}
