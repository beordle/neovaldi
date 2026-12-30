// Lets the user choose files of theirs, by the browser's own chooser.
//
//   chooseFiles({ accept, multiple }) -> Promise<File[]>    none if they change their mind

// Held while the chooser is open: some browsers drop an input that nothing refers to.
let input = null;

export function chooseFiles({ accept = '', multiple = false } = {}) {
  return new Promise((answer, fail) => {
    // The browser opens it only shortly after a touch, and else says nothing at all, not even later.
    if (navigator.userActivation && !navigator.userActivation.isActive) {
      fail(new DOMException('The browser lets the user choose files only when they have just touched the page', 'NotAllowedError'));
      return;
    }
    input = document.createElement('input');
    Object.assign(input, { type: 'file', accept, multiple });
    input.addEventListener('cancel', () => answer([]));
    input.addEventListener('change', () => answer([...input.files]));
    input.click();
  });
}
