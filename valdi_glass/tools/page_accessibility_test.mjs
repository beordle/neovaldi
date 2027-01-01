// What valdi_glass/web/page_accessibility.mjs keeps of the page while the app changes what it says: who is at a button stays there.
//   node --test valdi_glass/tools/page_accessibility_test.mjs
import assert from 'node:assert/strict';
import test from 'node:test';

// As much of a document as the mirror uses. As in a browser, an element that is taken out of it loses the focus.
class FakeElement extends EventTarget {
  constructor(name) {
    super();
    Object.assign(this, { localName: name, tagName: name.toUpperCase(), parentNode: null, nodes: [], said: new Map() });
    this.style = { setProperty() {}, removeProperty() {} };
  }
  get children() { return this.nodes.filter((node) => node instanceof FakeElement); }
  get childNodes() { return [...this.nodes]; }
  get childElementCount() { return this.children.length; }
  get attributes() { return [...this.said].map(([name, value]) => ({ name, value })); }
  getAttribute(name) { return this.said.get(name) ?? null; }
  hasAttribute(name) { return this.said.has(name); }
  setAttribute(name, value) { this.said.set(name, String(value)); }
  removeAttribute(name) { this.said.delete(name); }
  get id() { return this.getAttribute('id') ?? ''; }
  set id(value) { this.setAttribute('id', value); }
  get tabIndex() { return Number(this.getAttribute('tabindex') ?? (this.localName === 'button' ? 0 : -1)); }
  set tabIndex(value) { this.setAttribute('tabindex', value); }
  get textContent() { return this.nodes.map((node) => (typeof node === 'string' ? node : node.textContent)).join(''); }
  set textContent(text) { this.replaceChildren(...(text ? [text] : [])); }
  get innerHTML() { return this.nodes.map((node) => (typeof node === 'string' ? node : `<${node.localName} ${JSON.stringify(node.attributes)}>${node.innerHTML}</>`)).join(''); }
  /** By the attributes that it has: the mirror asks for nothing else. */
  closest(selector) {
    const isOne = selector.split(',').some((one) => { const [, name] = /^\s*\[([\w-]+)\]\s*$/.exec(one); return this.hasAttribute(name); });
    return isOne ? this : this.parentNode?.closest(selector) ?? null;
  }
  contains(node) { return node === this || this.children.some((child) => child.contains(node)); }
  drop(node) {
    if (typeof node === 'string' || !node.parentNode) return;
    if (node.contains(document.activeElement)) document.activeElement = document.body;
    node.parentNode.nodes.splice(node.parentNode.nodes.indexOf(node), 1);
    node.parentNode = null;
  }
  remove() { this.drop(this); }
  insertBefore(node, next) {
    this.drop(node);
    this.nodes.splice(next ? this.nodes.indexOf(next) : this.nodes.length, 0, node);
    if (typeof node !== 'string') node.parentNode = this;
  }
  get nextSibling() { return this.parentNode.nodes[this.parentNode.nodes.indexOf(this) + 1] ?? null; }
  after(...nodes) { nodes.forEach((node) => this.parentNode.insertBefore(node, this.nextSibling)); }
  append(...nodes) { nodes.forEach((node) => this.insertBefore(node, null)); }
  replaceChildren(...nodes) {
    this.childNodes.forEach((node) => this.drop(node));
    this.nodes = [];
    this.append(...nodes);
  }
  focus() {
    document.activeElement = this;
    for (let el = this; el; el = el.parentNode) el.dispatchEvent(Object.assign(new Event('focusin'), { on: this }));
  }
  blur() { if (document.activeElement === this) document.activeElement = document.body; }
}
Object.defineProperty(Event.prototype, 'target', { get() { return this.on; } });
Object.assign(globalThis, { Element: FakeElement, HTMLElement: FakeElement, NodeFilter: { SHOW_TEXT: 4 } });
globalThis.document = Object.assign(new EventTarget(), { createElement: (name) => new FakeElement(name), body: new FakeElement('body') });
document.activeElement = document.body;
const { createAccessibilityMirror } = await import('../web/page_accessibility.mjs');

const TEXT = 2, BUTTON = 3, FOCUSABLE = 8;
const node = (id, role = TEXT, label = `node ${id}`) => [id, role, role === BUTTON ? FOCUSABLE : 0, 0, id * 20, 100, 20, label, '', '', '', 0];

// A page whose app says `views` of its elements: a list of [node, details].
function page() {
  document.body.replaceChildren();
  document.activeElement = document.body;
  const root = new FakeElement('div');
  document.body.append(root);
  let views = [], revision = 0, focused = -1;
  const mod = {
    _neovaldi_accessibility_json() {
      mod.HEAPU8 = new TextEncoder().encode(`${JSON.stringify(views.map(([own]) => own))}\0`);
      return 0;
    },
    _neovaldi_accessibility_revision: () => revision, _neovaldi_focused_node: () => focused, _neovaldi_set_accessibility_observed() {},
    _neovaldi_accessibility_focus(id) { focused = id; },
    nativeApp: { details: (id) => views.find(([own]) => own[0] === id)?.[1], detailsRevision: () => revision, focus() {}, focusedElement: () => 0, noticeClick() {} },
  };
  const mirror = createAccessibilityMirror({ mod, root, textInput: { owns: () => false } });
  const all = (el) => [el, ...el.children.flatMap(all)];
  return {
    root,
    show(next) {
      [views, revision] = [next, revision + 1];
      mirror.sync();
    },
    engineFocus(id) { focused = id; },
    button: (name) => all(root).find((el) => el.localName === 'button' && el.textContent === name),
    buttons: () => all(root).filter((el) => el.hasAttribute('data-action')).map((el) => `${el.textContent} ${el.getAttribute('data-of')}.${el.getAttribute('data-action')}`),
  };
}

test('who presses a button that says something new stays at it', () => {
  // Each says the same button, before and after something about its element changed.
  const kinds = {
    'its status': [{ actions: ['Down'], status: { text: 'Page 1' } }, { actions: ['Down'], status: { text: 'Page 2' } }],
    'other actions before it': [{ actions: ['Down'] }, { actions: ['Up', 'Down'] }],
    'other actions gone': [{ actions: ['Up', 'Down', 'Left'] }, { actions: ['Down'] }],
    'their order': [{ actions: ['Up', 'Down', 'Left'] }, { actions: ['Left', 'Down', 'Up'] }],
    'in a group': [{ groups: [{ name: 'Edit', actions: ['Up', 'Down'] }] }, { groups: [{ name: 'Look', actions: ['Zoom'] }, { name: 'Edit', actions: ['Down'] }] }],
    'a note beside it': [{ actions: ['Down'], notes: [['Made', 'today']] }, { actions: ['Down'], notes: [['Made', 'before']] }],
  };
  for (const [kind, [before, after]] of Object.entries(kinds)) {
    const { show, button } = page();
    show([[node(1), before], [node(2), {}]]);
    const pressed = button('Down');
    pressed.focus();
    show([[node(1), after], [node(2), {}]]);
    assert.equal(document.activeElement, pressed, kind);
    assert.equal(pressed.textContent, 'Down', kind);
    assert.equal(pressed.parentNode !== null, true, kind);
  }
});

test('a button that is called otherwise after it was pressed is the same button', () => {
  const { show, button, buttons } = page();
  show([[node(1), { actions: ['Like', 'Share'] }]]);
  const pressed = button('Like');
  pressed.focus();
  show([[node(1), { actions: ['Unlike', 'Share'] }]]);
  assert.equal(document.activeElement, pressed);
  assert.deepEqual(buttons(), ['Unlike 1.0', 'Share 1.1']);
});

test('the focus stays where it is when other elements come and go before it', () => {
  const { show, button } = page();
  show([[node(1), {}], [node(2), {}], [node(3), { actions: ['Down'] }]]);
  button('Down').focus();
  for (const others of [[2], [], [4, 5], [5, 6]]) {
    show([...others.map((id) => [node(id), {}]), [node(3), { actions: ['Down'] }]]);
    assert.equal(document.activeElement.textContent, 'Down');
  }
});

test('the focus of the engine does not take it from a button beside an element', async () => {
  const { show, button, engineFocus } = page();
  engineFocus(2);
  show([[node(1), { actions: ['Down'], status: { text: '1' } }], [node(2, BUTTON), {}]]);
  button('Down').focus();
  show([[node(1), { actions: ['Down'], status: { text: '2' } }], [node(2, BUTTON), {}]]);
  assert.equal(document.activeElement, button('Down'));
});

test('what an element no longer has is gone, and the rest is in its order', () => {
  const { show, root, buttons } = page();
  show([[node(1), { actions: ['A', 'B'], groups: [{ name: 'G', actions: ['C'] }], next: { name: 'Next', element: 2 } }], [node(2), {}]]);
  assert.deepEqual(buttons(), ['A 1.0', 'B 1.1', 'C 1.2']);
  show([[node(2), { actions: ['D'] }], [node(1), { actions: ['B'] }]]);
  assert.deepEqual(buttons(), ['D 2.0', 'B 1.0']);
  assert.deepEqual(root.children.map((el) => el.getAttribute('data-node') ?? el.textContent).slice(0, 4), ['2', 'D', '1', 'B']);
  show([]);
  assert.deepEqual(buttons(), []);
});
