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
//     Actions of one category are a group of buttons, and so are the places of a rotor: a
//     navigation, as ARIA calls a list of places to go to.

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
// What a kind of text is on a page (`AccessibilityTextContentType`), where there is a word for it, and whether it is in no language.
const TEXT_KINDS = { sourceCode: ['code', true], console: ['code', true], fileSystem: [null, true], wordProcessing: ['document', false], narrative: ['document', false] };
const UNSEEN = { button: ROLE_BUTTON, link: ROLE_LINK, checkbox: ROLE_CHECKBOX, radio: ROLE_RADIO, slider: ROLE_SLIDER };

const idOf = (node) => `accessibility-${node}`;

// How words are to be read out. Safari hears it from the style, and JAWS from the attribute.
function setSpeech(el, run) {
  const ways = [run?.spellsOut && 'spell-out', run?.punctuation && 'literal-punctuation'].filter(Boolean).join(' ');
  if (ways) el.style.setProperty('speak-as', ways); else el.style.removeProperty('speak-as');
  const said = {
    ...(run?.spellsOut && { 'say-as': { 'interpret-as': 'characters' } }),
    ...(run?.pitch && { prosody: { pitch: `${run.pitch > 0 ? '+' : ''}${Math.round(run.pitch * 100)}%` } }),
  };
  setAttribute(el, 'data-ssml', Object.keys(said).length > 0 ? JSON.stringify(said) : null);
  setAttribute(el, 'data-speak-as', ways);
}

// The words of a text, with those that are read in a way of their own each in an element.
function setWords(el, text, speech = []) {
  const parts = [];
  let done = 0;
  for (const run of speech) {
    const [start, end] = run.range;
    if (start > done) parts.push([text.slice(done, start)]);
    parts.push([text.slice(start, end), run]);
    done = end;
  }
  if (done < text.length) parts.push([text.slice(done)]);
  const isWhole = parts.length === 1;
  setSpeech(el, isWhole ? parts[0][1] : undefined);
  if (isWhole || parts.length === 0) {
    if (el.textContent !== text || el.childElementCount > 0) el.textContent = text;
    return;
  }
  el.replaceChildren(...parts.map(([words, run]) => {
    if (!run) return words;
    const span = document.createElement('span');
    span.textContent = words;
    setSpeech(span, run);
    return span;
  }));
}

// What `el` is called that hears fingers and keys itself, or that a value is in.
function roleOfInput(el, details) {
  if (details.directTouch === 'activated' && !el.hasAttribute('data-open')) return 'button';
  if (details.directTouch) return 'application';
  return details.hearsKeys && !details.adjusts ? 'application' : 'slider';
}

// Brings `el` to what `node` and `details` say, changing only what differs from what it last showed.
function updateElement(el, node, previous, details, previousDetails) {
  // What the app says is a control where the engine only has a view: no finger gets to it.
  const role = UNSEEN[details.role] ?? node[ROLE];
  const flags = node[FLAGS];
  if (!previous || previousDetails !== details || [X, Y, WIDTH, HEIGHT].some((field) => previous[field] !== node[field])) {
    const [left, top, width, height] = details.frame ?? [0, 0, node[WIDTH], node[HEIGHT]];
    const place = { transform: `translate(${node[X] + left}px, ${node[Y] + top}px)`, width: `${Math.max(1, width)}px`, height: `${Math.max(1, height)}px` };
    for (const [side, value] of Object.entries(place)) if (el.style[side] !== value) el.style[side] = value;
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
    if (!previous || previous[LABEL] !== node[LABEL] || previousDetails.speech !== details.speech) setWords(el, node[LABEL], details.speech);
  } else {
    setAttribute(el, 'aria-label', node[LABEL]);
    setSpeech(el, details.speech?.[0]);
  }
  if (role === ROLE_HEADER) setAttribute(el, 'aria-level', String(details.level ?? 2));
  const [kind, isInNoLanguage] = TEXT_KINDS[details.contentType] ?? [];
  if (role === ROLE_SLIDER) setAttribute(el, 'role', roleOfInput(el, details));
  else if (details.directTouch) setAttribute(el, 'role', roleOfInput(el, details));
  else if (details.searches) setAttribute(el, 'role', 'searchbox');
  else if (role !== node[ROLE]) setAttribute(el, 'role', details.role);
  // A text has a role only where it has more to it than words: a name of its own is not for one without.
  else if (role === ROLE_TEXT) setAttribute(el, 'role', kind ?? (details.labels ? 'group' : null));
  else if (previousDetails.directTouch || previousDetails.searches) setAttribute(el, 'role', createElement(role).getAttribute('role'));
  setAttribute(el, 'data-text-content', details.contentType);
  setAttribute(el, 'translate', isInNoLanguage ? 'no' : null);
  // By the label that is another element, and then by its own words.
  setAttribute(el, 'aria-labelledby', details.labels ? [...details.labels, ...(node[LABEL] ? [node[ID]] : [])].map(idOf).join(' ') : null);
  setAttribute(el, 'aria-flowto', details.next ? idOf(details.next.element) : null);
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
  } else if (details.zooms || details.scrolls) {
    // The keys do that to it.
    if (el.tabIndex !== 0) el.tabIndex = 0;
  } else if (details.tellsFocus && !el.hasAttribute('tabindex')) {
    // A screen reader can take the focus here, and Tab goes past it.
    el.tabIndex = -1;
  }
}

// What stands after an element of the mirror: its actions, and what there is to know of it for who asks.
function makeExtras(el, details) {
  const makeButton = (name, attribute, value) => {
    const button = document.createElement('button');
    button.textContent = name;
    button.tabIndex = -1;
    button.setAttribute(attribute, String(value));
    button.setAttribute('aria-describedby', el.id);
    return button;
  };
  const extras = (details.actions ?? []).map((name, index) => makeButton(name, 'data-action', index));
  // They are counted on from one group to the next.
  let count = extras.length;
  // The next page follows what is read of this one.
  if (details.turnsPage !== undefined) extras.unshift(...extras.splice(details.turnsPage, 1));
  for (const { name, isRotor, actions } of details.groups ?? []) {
    const group = document.createElement('div');
    group.setAttribute('role', isRotor ? 'navigation' : 'group');
    group.setAttribute('aria-label', name);
    group.append(...actions.map((action) => makeButton(action, 'data-action', count++)));
    extras.push(group);
  }
  // Not every screen reader follows `aria-flowto`.
  if (details.next) extras.push(makeButton(details.next.name, 'data-goto', details.next.element));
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

const keyOf = (el) => [el.localName, el.getAttribute('role'), el.hasAttribute('data-goto')].join();
const nameOf = (el) => (el.localName === 'button' ? el.textContent : el.getAttribute('aria-label') ?? el.id);
// Makes a list of elements the one that is wanted. Those that are there already stay the same elements, whatever else becomes of them: a button that
// somebody has just pressed keeps the focus, also where that gave it another name. First come those of the same name, then the others in their order.
function become(now, wanted) {
  const left = [...now];
  const take = (isIt) => {
    const index = left.findIndex(isIt);
    return index < 0 ? null : left.splice(index, 1)[0];
  };
  const kept = wanted.map((el) => take((old) => keyOf(old) === keyOf(el) && nameOf(old) === nameOf(el)));
  const next = wanted.map((el, index) => {
    const old = kept[index] ?? take((other) => keyOf(other) === keyOf(el));
    if (!old) return el;
    for (const { name } of [...old.attributes]) if (!el.hasAttribute(name)) old.removeAttribute(name);
    for (const { name, value } of el.attributes) setAttribute(old, name, value);
    if (el.localName === 'div' && el.children.length > 0) {
      place(old, become(old.children, [...el.children]));
    } else if (old.innerHTML !== el.innerHTML) old.replaceChildren(...el.childNodes);
    return old;
  });
  for (const old of left) old.remove();
  return next;
}
// Puts elements into another one, from a position on. One that is taken out of the document loses the focus: what stands before it makes way instead.
function place(root, elements, position = 0) {
  for (const el of elements) {
    if (el.parentNode === root && el.contains(document.activeElement)) {
      while (root.children[position] !== el) root.insertBefore(root.children[position], el.nextSibling);
    } else if (root.children[position] !== el) root.insertBefore(el, root.children[position] ?? null);
    position++;
  }
  return position;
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
  // What is read out without being gone to. It is there before there is something to read, which else is not noticed.
  const makeAnnouncer = (politeness) => {
    const el = document.createElement('div');
    el.setAttribute('role', politeness === 'polite' ? 'status' : 'alert');
    el.setAttribute('aria-live', politeness);
    el.setAttribute('aria-atomic', 'true');
    el.className = 'announcer';
    root.after(el);
    return el;
  };
  const announcers = { true: makeAnnouncer('polite'), false: makeAnnouncer('assertive') };
  // The element that is heard itself, since it was pressed or touched, and what waits until the user goes on from it.
  let heard = null;
  let held = null;
  const announce = (text, waits) => {
    if (heard !== null) held = [text, waits];
    else announcers[waits].textContent = text;
  };
  const hear = (id) => {
    heard = id;
    if (id !== null || held === null) return;
    const [text, waits] = held;
    held = null;
    announce(text, waits);
  };
  let hasBegun = false;
  // The last of the places that the app had a screen reader taken to.
  let lastArrival = 0;

  const readTree = () => {
    const start = mod._neovaldi_accessibility_json();
    const heap = mod.HEAPU8;
    let end = start;
    while (heap[end] !== 0) end++;
    return JSON.parse(decoder.decode(heap.subarray(start, end)));
  };

  const nodeOf = (target) => {
    const id = target instanceof Element ? target.getAttribute('data-node') : null;
    return id === null ? null : Number(id);
  };
  root.addEventListener('focusin', (ev) => {
    const target = ev.target;
    const id = nodeOf(target);
    if (followingFocus) return;
    if (id === null) {
      // One of the buttons beside an element, which the engine knows nothing of.
      if (target.hasAttribute('data-of') || target.hasAttribute('data-goto')) ownFocus = target;
      return;
    }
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
    const { el, details } = shown.get(id) ?? {};
    if (heard !== null && heard !== id) hear(null);
    if (details?.isHeard) hear(id);
    // From now on the keys and the fingers are the view's own.
    if (details?.directTouch === 'activated' && !el.hasAttribute('data-open')) {
      el.setAttribute('data-open', '');
      el.setAttribute('role', 'application');
      return;
    }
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
    const next = ev.target.getAttribute('data-goto');
    if (next !== null) {
      app?.noticeClick(ev);
      goTo(Number(next));
      return;
    }
    const action = ev.target.getAttribute('data-action');
    const id = action === null ? nodeOf(ev.target) : Number(ev.target.getAttribute('data-of'));
    if (id === null) return;
    ev.preventDefault();
    app?.noticeClick(ev);
    if (action === null) activate(id);
    else if (shown.get(id)?.details.turnsPage === Number(action)) turnPage(id);
    else app.act(id, Number(action));
  });
  // The page that the app was asked to turn, and what was read of it, for as long as the user stays where that was asked for.
  let turning = null;
  const wordsOf = (id) => {
    const { node, details } = shown.get(id);
    return JSON.stringify([node[LABEL], node[VALUE], node[HINT], details.important, details.notes, details.chart]);
  };
  function turnPage(id) {
    turning = { id, words: wordsOf(id) };
    // Only the browser can focus the button: the engine's focus, which may be on the text, does not take it back.
    if (root.contains(document.activeElement)) ownFocus = document.activeElement;
    app.act(id, shown.get(id).details.turnsPage);
  }
  // Goes back to the page once there is another to read in it. After the last one there is not, and the user goes on.
  const readTurnedPage = () => {
    if (turning === null) return;
    const { id, words } = turning;
    if (shown.has(id) && wordsOf(id) === words) return;
    turning = null;
    ownFocus = null;
    goTo(id);
  };
  document.addEventListener('focusin', () => { turning = null; });
  root.addEventListener('focusin', (ev) => {
    const id = Number(ev.target.getAttribute('data-of'));
    const { el, details } = shown.get(id) ?? {};
    // A screen reader that went on from the text is done with it.
    if (!el || ev.relatedTarget !== el || details.turnsPage === undefined || ev.target.getAttribute('data-action') !== String(details.turnsPage)) return;
    setTimeout(() => {
      if (document.activeElement === ev.target) turnPage(id);
    }, 0);
  });

  // Tells the app where the focus is: on an element here, or on the field that is being edited.
  const tellFocus = () => {
    if (!app) return;
    const active = document.activeElement;
    const id = textInput.owns(active) ? mod._neovaldi_focused_node() : root.contains(active) ? nodeOf(active) : null;
    app.focus(id !== null && id > 0 ? id : 0);
  };
  root.addEventListener('focusin', () => setTimeout(tellFocus, 0));
  root.addEventListener('focusout', (ev) => {
    setTimeout(tellFocus, 0);
    if (ev.target.hasAttribute('data-open')) {
      ev.target.removeAttribute('data-open');
      ev.target.setAttribute('role', 'button');
    }
    if (heard !== null) hear(null);
  });

  // Takes the browser's focus, and with it a screen reader, to an element.
  function goTo(id, range) {
    const entry = shown.get(id);
    if (!entry) return;
    if ((entry.node[FLAGS] & FLAG_FOCUSABLE) !== 0) mod._neovaldi_accessibility_focus(id, 1);
    else {
      if (!entry.el.hasAttribute('tabindex')) entry.el.tabIndex = -1;
      ownFocus = entry.el;
      entry.el.focus({ preventScroll: true });
    }
    // A field is typed into by a control of its own, which is there by then.
    if (range) setTimeout(() => select(entry.el, ...range), 0);
  }
  function select(el, start, end) {
    const field = textInput.owns(document.activeElement) ? document.activeElement : el;
    if (field.setSelectionRange) {
      field.setSelectionRange(start, end);
      return;
    }
    const range = document.createRange();
    let passed = 0;
    let hasStart = false;
    const texts = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
    for (let text = texts.nextNode(); text; text = texts.nextNode()) {
      const { length } = text.data;
      if (!hasStart && start <= passed + length) {
        range.setStart(text, start - passed);
        hasStart = true;
      }
      if (hasStart && end <= passed + length) {
        range.setEnd(text, end - passed);
        getSelection().removeAllRanges();
        getSelection().addRange(range);
        return;
      }
      passed += length;
    }
  }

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
    const arrival = [...shown].find(([, entry]) => entry.details.arrival > lastArrival);
    if (arrival) {
      const [id, { node, details }] = arrival;
      lastArrival = details.arrival;
      goTo(id, details.selects);
      return (node[FLAGS] & FLAG_FOCUSABLE) === 0;
    }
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
    // What has gone goes first: nothing that stays has to be moved for it.
    const there = new Set(nodes.map((node) => node[ID]));
    for (const [id, entry] of shown) {
      if (there.has(id)) continue;
      for (const el of [entry.el, ...entry.extras]) el.remove();
      shown.delete(id);
    }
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
        el.id = idOf(id);
        entry = { el, node: null, details: NOTHING, extras: [] };
        shown.set(id, entry);
      }
      const details = app?.details(id) ?? NOTHING;
      updateElement(entry.el, node, entry.node, details, entry.details);
      if (entry.details.focused && !details.focused && app.focusedElement() === id) dropped = id;
      if (details !== entry.details) {
        entry.extras = become(entry.extras, makeExtras(entry.el, details));
        for (const el of entry.extras) for (const button of [el, ...el.children]) if (button.hasAttribute('data-action')) button.setAttribute('data-of', String(id));
      }
      const { status } = details;
      if (entry.node !== null && status && status.text !== entry.details.status?.text) announce(status.text, status.waits === true);
      [entry.node, entry.details] = [node, details];
      // Reading order is document order.
      for (const el of [entry.el, ...entry.extras]) {
        for (const side of ['transform', 'width', 'height']) if (el.style[side] !== entry.el.style[side]) el.style[side] = entry.el.style[side];
      }
      position = place(root, [entry.el, ...entry.extras], position);
    }
    // The mirror is flat; a container says which elements are in it.
    const inside = new Map();
    for (const node of nodes) {
      if (node[CONTAINER]) inside.set(node[CONTAINER], [...(inside.get(node[CONTAINER]) ?? []), idOf(node[ID])]);
    }
    for (const [id, entry] of shown) setAttribute(entry.el, 'aria-owns', inside.get(id)?.join(' '));
    if (dropped !== null) dropFocus(dropped);
    if (!hasBegun && nodes.length > 0) {
      hasBegun = true;
      const summary = nodes.filter((node) => shown.get(node[ID])?.details.sumsUp).map((node) => [node[LABEL], node[VALUE]].filter((text, index, all) => text && all.indexOf(text) === index).join('，'));
      if (summary.length > 0) announce(summary.join('；'), true);
    }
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
        readTurnedPage();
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
