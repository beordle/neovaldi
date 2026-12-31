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
//     being edited, whose focus the mirror never takes. An app of its own (page_native_app.mjs,
//     `mod.nativeApp`) says more of its elements than the engine's tree has words for, and does
//     things to them by name: a press, named actions, each a button after its element, and steps.

import { Notice } from './page_notice.mjs';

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

// An element that has nothing more to say.
const NOTHING = {};
const POINTER_DOWN = 0, POINTER_UP = 1, POINTER_CANCEL = 3;
// Far from all that is drawn, also from pages that lie beside the window.
const NOWHERE = -1e6;
const UNSEEN = { button: ROLE_BUTTON, link: ROLE_LINK, checkbox: ROLE_CHECKBOX, radio: ROLE_RADIO, slider: ROLE_SLIDER };

// Brings `el` to what `node` and `details` say, changing only what differs from what it last showed.
function updateElement(el, node, previous, details, previousDetails) {
  // What the app says is a control where the engine only has a view: no finger gets to it.
  const role = UNSEEN[details.role] ?? node[ROLE];
  const flags = node[FLAGS];
  for (const field of [X, Y, WIDTH, HEIGHT]) {
    if (!previous || previous[field] !== node[field]) {
      el.style.transform = `translate(${node[X]}px, ${node[Y]}px)`;
      el.style.width = `${Math.max(1, node[WIDTH])}px`;
      el.style.height = `${Math.max(1, node[HEIGHT])}px`;
      break;
    }
  }
  if (previous && previousDetails === details && previous[FLAGS] === flags && previous[LABEL] === node[LABEL] && previous[VALUE] === node[VALUE] &&
      previous[HINT] === node[HINT] && previous[IDENTIFIER] === node[IDENTIFIER] && previous[CONTAINER] === node[CONTAINER]) {
    return;
  }
  // For tests, which find an element by what the app calls it and read its value as the app gave it:
  // to a screen reader a value and a hint are one description.
  setAttribute(el, 'data-testid', node[IDENTIFIER]);
  setAttribute(el, 'data-value', node[VALUE]);
  setAttribute(el, 'data-container', node[CONTAINER] ? String(node[CONTAINER]) : null);
  setAttribute(el, 'data-hittable', (flags & FLAG_HITTABLE) !== 0 ? 'true' : null);
  const interactive = el.tagName === 'BUTTON' || el.tagName === 'INPUT' || role === ROLE_SLIDER || role !== node[ROLE];
  const selected = (flags & FLAG_SELECTED) !== 0;
  if (role === ROLE_TEXT || role === ROLE_HEADER) {
    if (el.textContent !== node[LABEL]) el.textContent = node[LABEL];
  } else {
    setAttribute(el, 'aria-label', node[LABEL]);
  }
  if (role === ROLE_HEADER) setAttribute(el, 'aria-level', String(details.level ?? 2));
  if (role === ROLE_SLIDER) setAttribute(el, 'role', details.hearsKeys && !details.adjusts ? 'application' : 'slider');
  else if (role !== node[ROLE]) setAttribute(el, 'role', details.role);
  // What the app holds important is read with the view.
  const important = (details.important ?? []).map(([label, value]) => `${label}: ${value}`);
  const description = (parts) => [...parts, ...important].filter((text) => text !== '').join('，');
  if (role === ROLE_INPUT) {
    // An <input> drops newlines, which would run the words around one together.
    const value = node[VALUE].replace(/\r\n|\r|\n/g, ' ');
    if (el.value !== value) el.value = value;
    setAttribute(el, 'aria-description', description([node[HINT]]));
  } else if (role === ROLE_SLIDER) {
    // What the control says its value is, and as a number where it says a percentage.
    const percent = /^(\d+(?:\.\d+)?)%$/.exec(node[VALUE]);
    setAttribute(el, 'aria-valuetext', node[VALUE]);
    setAttribute(el, 'aria-valuenow', percent ? percent[1] : null);
    setAttribute(el, 'aria-valuemin', percent ? '0' : null);
    setAttribute(el, 'aria-valuemax', percent ? '100' : null);
    setAttribute(el, 'aria-description', description([node[HINT]]));
  } else if (role !== ROLE_TEXT) {
    // What a control holds, then what it does: there is no better place for either on a button.
    setAttribute(el, 'aria-description', description([node[VALUE] === node[LABEL] ? '' : node[VALUE], node[HINT]]));
  } else {
    setAttribute(el, 'aria-description', description([]));
  }
  // Other names that a voice may call it by.
  setAttribute(el, 'title', (details.inputLabels ?? []).filter((label) => label !== node[LABEL]).join('，'));
  setAttribute(el, 'aria-keyshortcuts', details.shortcut);
  if (role === ROLE_CHECKBOX || role === ROLE_RADIO) {
    setAttribute(el, 'aria-checked', selected ? 'true' : 'false');
  } else if (isPressed(role)) {
    setAttribute(el, 'aria-pressed', selected ? 'true' : null);
  }
  setAttribute(el, 'aria-disabled', (flags & FLAG_DISABLED) !== 0 ? 'true' : null);
  setAttribute(el, 'aria-live', (flags & FLAG_LIVE) !== 0 ? 'polite' : null);
  if (interactive) {
    const tabIndex = (flags & FLAG_FOCUSABLE) !== 0 && details.responds !== false ? 0 : -1;
    if (el.tabIndex !== tabIndex) el.tabIndex = tabIndex;
  } else if (details.tellsFocus && !el.hasAttribute('tabindex')) {
    // A screen reader can take the focus here, and Tab goes past it.
    el.tabIndex = -1;
  }
}

// What stands after an element of the mirror: its actions, and what there is to know of it for who asks.
function makeExtras(el, details) {
  const extras = (details.actions ?? []).map((name, index) => {
    const button = document.createElement('button');
    button.textContent = name;
    button.tabIndex = -1;
    button.setAttribute('data-action', String(index));
    button.setAttribute('aria-describedby', el.id);
    return button;
  });
  if (details.notes) {
    const note = document.createElement('div');
    note.id = `${el.id}-notes`;
    note.setAttribute('role', 'note');
    note.textContent = details.notes.map(([label, value]) => `${label}: ${value}`).join('，');
    extras.push(note);
  }
  if (details.chart) extras.push(makeChartTable(`${el.id}-chart`, details.chart));
  setAttribute(el, 'aria-details', [details.notes && `${el.id}-notes`, details.chart && `${el.id}-chart`].filter(Boolean).join(' ') || null);
  return extras;
}

// The values of a chart, which is otherwise a picture: a row for each point, under what its axes are called.
function makeChartTable(id, { title, summary, columns, ranges, series }) {
  const table = document.createElement('table');
  table.id = id;
  if (title || summary) table.createCaption().textContent = [title, summary].filter(Boolean).join(': ');
  const add = (row, scope, text) => {
    const cell = document.createElement(scope ? 'th' : 'td');
    if (scope) cell.scope = scope;
    cell.textContent = text;
    row.append(cell);
    return cell;
  };
  const head = table.createTHead().insertRow();
  columns.forEach((name, index) => add(head, 'col', ranges[index].length ? `${name} (${ranges[index].join(' – ')})` : name));
  for (const { name, rows } of series) {
    const body = table.createTBody();
    if (name) add(body.insertRow(), 'rowgroup', name).colSpan = Math.max(columns.length, 1);
    for (const values of rows) {
      const row = body.insertRow();
      values.forEach((value, index) => add(row, index === 0 ? 'row' : null, value));
    }
  }
  return table;
}

export function createAccessibilityMirror({ mod, root, textInput }) {
  // Node id -> { el, node, details, extras }, for the nodes of the tree last read.
  const shown = new Map();
  let shownRevision = -1;
  let shownFocus = -1;
  let shownDetails = -1;
  // The element with the browser's focus that the engine cannot focus: a text that a screen reader is at.
  let ownFocus = null;
  // The element that the app last asked to have the focus.
  let wantedFocus = null;
  const app = mod.nativeApp;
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
    if ((shown.get(id)?.node[FLAGS] & FLAG_FOCUSABLE) === 0) ownFocus = target;
    // Once the browser is done moving its focus: focus on a text field begins editing, which
    // moves the browser's focus on to the <input> behind the field, and a focus moved from
    // inside the event that reports one is taken back.
    setTimeout(() => {
      if (document.activeElement !== target || id === mod._neovaldi_focused_node()) return;
      mod._neovaldi_accessibility_focus(id, 1);
    }, 0);
  });
  const activate = (id) => {
    const point = app?.details(id)?.point;
    const node = shown.get(id)?.node;
    if (app?.details(id)?.activates && app.activate(id)) return;
    if (point && node && (node[FLAGS] & FLAG_HITTABLE) !== 0) {
      const now = performance.now();
      mod._neovaldi_pointer_event(POINTER_DOWN, node[X] + point[0], node[Y] + point[1], now - 50);
      mod._neovaldi_pointer_event(POINTER_UP, node[X] + point[0], node[Y] + point[1], now);
      return;
    }
    mod._neovaldi_accessibility_activate(id);
  };
  root.addEventListener('click', (ev) => {
    if (!(ev.target instanceof Element)) return;
    const action = ev.target.getAttribute('data-action');
    const id = action === null ? idOf(ev.target) : Number(ev.target.getAttribute('data-of'));
    if (id === null) return;
    ev.preventDefault();
    app?.noticeClick(ev);
    if (action === null) activate(id);
    else app.act(id, Number(action));
  });

  // Tells the app where the focus is: on an element here, or on the field that is being edited.
  const tellFocus = () => {
    if (!app) return;
    const active = document.activeElement;
    const id = textInput.owns(active) ? mod._neovaldi_focused_node() : root.contains(active) ? idOf(active) : null;
    app.focus(id !== null && id > 0 ? id : 0);
  };
  root.addEventListener('focusin', () => setTimeout(tellFocus, 0));
  root.addEventListener('focusout', () => setTimeout(tellFocus, 0));

  // Takes the focus from an element that the app no longer wants it on. The engine gives it up when nothing is pressed.
  const dropFocus = (id) => {
    if (mod._neovaldi_focused_node() === id) {
      const now = performance.now();
      mod._neovaldi_pointer_event(POINTER_DOWN, NOWHERE, NOWHERE, now);
      mod._neovaldi_pointer_event(POINTER_CANCEL, NOWHERE, NOWHERE, now);
    }
    const { el } = shown.get(id);
    if (el !== document.activeElement) return;
    ownFocus = null;
    el.blur();
  };

  // Takes the focus to where the app wants it, once for each time that it says so. Whether the browser has it now and the engine not.
  const sendFocus = () => {
    const wanted = [...shown].find(([, entry]) => entry.details.focused && entry.el !== document.activeElement)?.[0] ?? null;
    if (wanted === wantedFocus) return false;
    wantedFocus = wanted;
    if (wanted === null) return false;
    const entry = shown.get(wanted);
    if ((entry.node[FLAGS] & FLAG_FOCUSABLE) !== 0) {
      mod._neovaldi_accessibility_focus(wanted, 1);
      return false;
    }
    ownFocus = entry.el;
    followingFocus = true;
    try { entry.el.focus({ preventScroll: true }); } finally { followingFocus = false; }
    return true;
  };

  const applyTree = (nodes) => {
    const seen = new Set();
    let position = 0;
    // What had the focus with the app's consent, and is to have it no more. Where the focus went on by itself, the app was told so.
    let dropped = null;
    for (const node of nodes) {
      const id = node[ID];
      // The engine hands each element out once; a repeat would be two elements for one node.
      if (seen.has(id)) continue;
      seen.add(id);
      let entry = shown.get(id);
      if (entry && entry.node[ROLE] !== node[ROLE]) {
        for (const el of [entry.el, ...entry.extras]) el.remove();
        entry = undefined;
      }
      if (!entry) {
        const el = createElement(node[ROLE]);
        el.setAttribute('data-node', String(id));
        el.id = `accessibility-${id}`;
        entry = { el, node: null, details: NOTHING, extras: [] };
        shown.set(id, entry);
      }
      const details = app?.details(id) ?? NOTHING;
      updateElement(entry.el, node, entry.node, details, entry.details);
      if (entry.details.focused && !details.focused && app.focusedElement() === id) dropped = id;
      if (details !== entry.details) {
        for (const el of entry.extras) el.remove();
        entry.extras = makeExtras(entry.el, details);
        for (const el of entry.extras) if (el.hasAttribute('data-action')) el.setAttribute('data-of', String(id));
      }
      [entry.node, entry.details] = [node, details];
      // Reading order is document order.
      for (const el of [entry.el, ...entry.extras]) {
        for (const side of ['transform', 'width', 'height']) if (el.style[side] !== entry.el.style[side]) el.style[side] = entry.el.style[side];
        if (root.children[position] !== el) root.insertBefore(el, root.children[position] || null);
        position++;
      }
    }
    // The mirror is flat; a container says which elements are in it.
    const inside = new Map();
    for (const node of nodes) {
      if (node[CONTAINER]) inside.set(node[CONTAINER], [...(inside.get(node[CONTAINER]) ?? []), `accessibility-${node[ID]}`]);
    }
    for (const [id, entry] of shown) setAttribute(entry.el, 'aria-owns', inside.get(id)?.join(' '));
    for (const [id, entry] of shown) {
      if (!seen.has(id)) {
        for (const el of [entry.el, ...entry.extras]) el.remove();
        shown.delete(id);
      }
    }
    if (dropped !== null) dropFocus(dropped);
  };

  const followFocus = (focused) => {
    const active = document.activeElement;
    // The field being edited keeps the browser's focus: it is the engine's focused element. So does what the page itself says (page_notice.mjs).
    if (textInput.owns(active) || Notice.has(active)) return;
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
      const detailsRevision = app?.detailsRevision() ?? 0;
      const treeChanged = revision !== shownRevision || detailsRevision !== shownDetails;
      if (treeChanged) {
        [shownRevision, shownDetails] = [revision, detailsRevision];
        applyTree(readTree());
        // The control that was pressed for it has the engine's focus since then, and does not take it back.
        if (sendFocus()) shownFocus = mod._neovaldi_focused_node();
      }
      const focused = mod._neovaldi_focused_node();
      // Also when the browser's focus fell back to the page, as it does when the field being
      // edited gives it up: the focused element is still the engine's.
      const dropped = focused >= 0 && document.activeElement === document.body && shown.has(focused);
      if (ownFocus !== document.activeElement) ownFocus = null;
      if (focused !== shownFocus || dropped || (treeChanged && focused >= 0 && ownFocus === null && document.activeElement !== shown.get(focused)?.el)) {
        shownFocus = focused;
        // That the engine has no focus does not take it from what only the browser can focus.
        if (focused >= 0 || ownFocus === null) followFocus(focused);
      }
      tellFocus();
    },
  };
}
