/** Invokes the host-provided haptic feedback bridge when available (no-op on Web/unsupported hosts). */
export function triggerHaptic(style = 'selection') {
    const fn = globalThis.__ocHaptic;
    if (typeof fn === 'function')
        fn(style);
}
export function registerHapticHandler(handler) {
    globalThis.__ocHaptic = handler;
}
