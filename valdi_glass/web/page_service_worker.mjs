// Offline launch for the installed app (see sw.js).
//
//   registerServiceWorker()
//     registers ./sw.js, looks for a new build each time the page comes back to the front, and
//     reloads the page into a new build when that interrupts nobody

export function registerServiceWorker() {
  // Service workers need a secure context.
  if (!('serviceWorker' in navigator) || !window.isSecureContext) return;
  navigator.serviceWorker
    .register('./sw.js')
    .then((registration) => {
      // A browser looks for a new build when the page is loaded. An installed app is rarely
      // loaded: it is left in the background and brought back, for days. So it also looks
      // each time it is brought back. Offline that fails, and the next time asks again.
      document.addEventListener('visibilitychange', () => {
        if (!document.hidden) registration.update().catch(() => {});
      });
    })
    .catch((err) => console.warn('Service worker registration failed', err));
  // The worker serves one whole build of the app, and a new build takes over as soon as it
  // has been fetched. This page still runs the build it was loaded from, so it reloads into
  // the new one when that interrupts nobody: at once if the page has not been touched yet,
  // otherwise the next time it goes to the background.
  // A page loaded before any worker was installed is taken over once by the build it was
  // loaded from; that is not a new build.
  let controlled = navigator.serviceWorker.controller !== null;
  let touched = false;
  window.addEventListener('pointerdown', () => { touched = true; }, { capture: true, once: true });
  navigator.serviceWorker.addEventListener('controllerchange', () => {
    if (!controlled) {
      controlled = true;
      return;
    }
    if (!touched || document.hidden) {
      location.reload();
    } else {
      document.addEventListener('visibilitychange', () => { if (document.hidden) location.reload(); });
    }
  });
}
