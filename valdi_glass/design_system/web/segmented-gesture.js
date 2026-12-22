// The selected value remains in Valdi. Track a temporary thumb position
// while the browser owns a pointer, then invoke the same option as a tap.
const root = document.getElementById('root').shadowRoot;
let gesture;

function reset(active) {
  active.track.removeAttribute('data-oc-pressing');
  active.track.removeAttribute('data-oc-dragging');
  active.track.style.removeProperty('--oc-drag-index');
  gesture = undefined;
}

function position(active, x) {
  return Math.max(0, Math.min(active.options.length - 1, (x - active.left) / active.width - 0.5));
}

root.addEventListener('pointerdown', event => {
  const option = event.target.closest('.oc-segment-option');
  if (gesture || !event.isPrimary || event.button !== 0 || !option || option.getAttribute('aria-disabled') === 'true') return;
  const track = option.closest('.oc-segment-track');
  const row = track.querySelector('.oc-segment-options');
  const options = [...row.querySelectorAll('.oc-segment-option')];
  if (options.length < 2) return;
  const rect = row.getBoundingClientRect();
  if (rect.width === 0) return;
  gesture = { track, options, left: rect.left, width: rect.width / options.length,
    x: event.clientX, y: event.clientY, pointer: event.pointerId, dragging: false };
  track.setAttribute('data-oc-pressing', '');
});

root.addEventListener('pointermove', event => {
  const active = gesture;
  if (active?.pointer !== event.pointerId) return;
  if (!active.dragging) {
    const horizontal = Math.abs(event.clientX - active.x);
    const vertical = Math.abs(event.clientY - active.y);
    if (vertical > 8 && vertical > horizontal) {
      reset(active);
      return;
    }
    if (horizontal < 8 || horizontal < vertical) return;
    active.dragging = true;
    active.track.setPointerCapture(event.pointerId);
    active.track.setAttribute('data-oc-dragging', '');
  }
  active.track.style.setProperty('--oc-drag-index', position(active, event.clientX));
});

root.addEventListener('pointerup', event => {
  const active = gesture;
  if (active?.pointer !== event.pointerId) return;
  const chosen = active.dragging ? active.options[Math.round(position(active, event.clientX))] : undefined;
  reset(active);
  if (chosen && chosen.getAttribute('aria-disabled') !== 'true') chosen.click();
});

for (const name of ['pointercancel', 'lostpointercapture']) {
  root.addEventListener(name, event => {
    if (gesture?.pointer !== event.pointerId) return;
    // Transferring implicit touch capture from a child option to the track fires
    // lostpointercapture on the child; only abort when the track itself loses it.
    if (name === 'lostpointercapture' && event.target !== gesture.track) return;
    reset(gesture);
  });
}
