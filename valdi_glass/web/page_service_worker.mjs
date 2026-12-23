// Offline launch for the installed app (see sw.js).
//
//   registerServiceWorker()
//     registers ./sw.js and reloads the page into a new build when that interrupts nobody

export function registerServiceWorker() {
  // Service workers need a secure context.
  if (!('serviceWorker' in navigator) || !window.isSecureContext) return;
  navigator.serviceWorker.register('./sw.js').catch((err) => console.warn('Service worker registration failed', err));
  // The worker serves one whole build of the app, and a new build takes over as soon as it
  // has been fetched. This page still runs the build it was loaded from, so it reloads into
  // the new one when that interrupts nobody: at once if the page has not been touched yet,
  // otherwise the next time it goes to the background.
  const hadWorker = navigator.serviceWorker.controller !== null;
  let touched = false;
  window.addEventListener('pointerdown', () => { touched = true; }, { capture: true, once: true });
  navigator.serviceWorker.addEventListener('controllerchange', () => {
    if (!hadWorker) return;
    if (!touched || document.hidden) {
      location.reload();
    } else {
      document.addEventListener('visibilitychange', () => { if (document.hidden) location.reload(); });
    }
  });
}
