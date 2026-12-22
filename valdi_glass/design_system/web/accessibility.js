// Valdi Web exposes the component categories as aria-roledescription. Give
// the generated views standard browser button and dialog behavior.
const root = document.getElementById('root').shadowRoot;
const focusStyles = document.createElement('link');
const stylesUrl = new URL('./focus.css', document.currentScript.src);
stylesUrl.search = new URL(document.currentScript.src).search;
focusStyles.rel = 'stylesheet';
focusStyles.href = stylesUrl.href;
root.append(focusStyles);
let openDialog;
let returnFocus;

const actions = '[aria-roledescription="button"]';
const dialogId = 'remove-dialog';

function synchronize() {
  for (const button of root.querySelectorAll(actions)) {
    button.setAttribute('role', 'button');
    button.tabIndex = button.getAttribute('aria-disabled') === 'true' ? -1 : 0;
    if (button.hasAttribute('aria-selected')) {
      button.setAttribute('aria-pressed', button.getAttribute('aria-selected'));
      button.removeAttribute('aria-selected');
    }
  }
  for (const track of root.querySelectorAll('.oc-segment-track')) {
    const selected = [...track.querySelectorAll('.oc-segment-option')]
      .findIndex(option => option.getAttribute('aria-pressed') === 'true');
    if (selected >= 0) track.style.setProperty('--oc-segment-index', selected);
    else track.style.removeProperty('--oc-segment-index');
  }

  const field = root.getElementById('workspace-name');
  if (field) {
    const error = root.getElementById('workspace-name-error');
    const description = error ?? root.getElementById('workspace-name-hint');
    field.setAttribute('aria-invalid', String(!!error));
    if (description) field.setAttribute('aria-describedby', description.id);
    else field.removeAttribute('aria-describedby');
  }

  const dialog = root.getElementById(dialogId);
  if (dialog === openDialog) return;
  const content = root.getElementById('style-lab-content');
  const toolbar = root.getElementById('example-toolbar');
  if (toolbar) toolbar.inert = !!dialog;
  if (dialog) {
    returnFocus = root.activeElement;
    dialog.setAttribute('role', 'dialog');
    dialog.setAttribute('aria-modal', 'true');
    dialog.setAttribute('aria-describedby', `${dialogId}-message`);
    if (content) content.inert = true;
    root.getElementById(`${dialogId}-cancel`)?.focus({ preventScroll: true });
  } else {
    if (content) content.inert = false;
    const target = returnFocus?.isConnected ? returnFocus : root.getElementById('restore-project');
    target?.focus({ preventScroll: true });
    returnFocus = undefined;
  }
  openDialog = dialog;
}

new MutationObserver(synchronize).observe(root, {
  subtree: true,
  childList: true,
  attributes: true,
  attributeFilter: ['id', 'aria-selected', 'aria-disabled', 'aria-roledescription'],
});
synchronize();

root.addEventListener('click', event => {
  const clear = event.target.closest('[id$="-clear"]');
  if (clear) root.getElementById(clear.id.slice(0, -6))?.focus({ preventScroll: true });
}, { capture: true });

root.addEventListener('keydown', event => {
  // Enter accepts the active IME candidate before it can submit the field.
  if (event.key === 'Enter' && (event.isComposing || event.keyCode === 229)) {
    event.stopPropagation();
    return;
  }
  if (openDialog && event.key === 'Escape') {
    event.preventDefault();
    root.getElementById(`${dialogId}-cancel`)?.click();
    return;
  }
  if (openDialog && event.key === 'Tab') {
    const buttons = [...openDialog.querySelectorAll(actions)].filter(button => button.tabIndex === 0);
    const current = buttons.indexOf(root.activeElement);
    const next = (current + (event.shiftKey ? -1 : 1) + buttons.length) % buttons.length;
    if (buttons.length) {
      event.preventDefault();
      buttons[next].focus();
    }
    return;
  }
  if (event.key !== 'Enter' && event.key !== ' ') return;
  const button = event.target.closest(actions);
  if (button?.tabIndex !== 0 || event.repeat) return;
  event.preventDefault();
  button.click();
}, { capture: true });
