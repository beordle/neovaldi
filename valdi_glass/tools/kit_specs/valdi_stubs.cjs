// What the specs need of the Valdi runtime when they run in node, where there is no runtime.
//
// The specs test logic that renders nothing: stores, gestures as state machines, page
// bookkeeping, theme arithmetic. A Valdi module that such code imports is run from its own
// compiled source when that source needs nothing of the runtime (`valdi_core/src/Component` and
// `valdi_core/src/SystemFont` do). The ones that cannot run here are stood in for below, by
// name, with only the members that were needed. A module that is neither fails the run with its
// name, so a spec that starts to depend on more of the runtime says so instead of passing over
// a blank.
'use strict';

/**
 * A provider component as far as a store reader needs it: its key. The real module is a .tsx
 * file, which is compiled by the Valdi compiler and not by TypeScript alone.
 */
function createProviderComponentWithKeyName(keyName) {
  const key = { keyName };
  return { getProviderKey: () => key };
}

/** The members a runtime may leave out: with none of them it records no traces, and code that is traced runs as it is. */
const OPTIONAL_TRACING = ['trace', 'beginTrace', 'endTrace', 'instantTrace', 'makeTraceProxy'];

/**
 * The runtime the host installs, as far as Valdi's own renderer needs it to render components
 * that emit no elements: one that does not trace. Asking it for anything else fails with the
 * member's name, so that a spec does not pass over a runtime that is not there.
 */
const runtimeWithoutTracing = new Proxy(
  {},
  {
    get(_target, member) {
      if (OPTIONAL_TRACING.includes(member)) {
        return undefined;
      }
      throw new Error(`The Valdi runtime is not there in node: runtime.${String(member)} was asked for.`);
    },
  },
);

module.exports = {
  // The specs import it for its types. describe, it and expect are set up by run_specs.cjs from
  // the jasmine-core that this module vendors.
  'jasmine/src/jasmine': {},
  'valdi_core/src/provider/createProvider': { createProviderComponentWithKeyName },
  'valdi_core/src/ValdiRuntimeProvider': { getValdiRuntime: () => runtimeWithoutTracing },
  // The device reports nothing here: a spec that needs a system setting to change hands in its own store.
  'valdi_core/src/Device': { Device: { observeDarkMode: () => ({ cancel() {} }) } },
  // Nothing loads images here: what is made of an image's pixels is tested on pixels.
  'valdi_core/src/Asset': {},
  // The host's side of the kit: a native module, which node has none of. With neither function
  // there, the kit observes no keys and no focus, as on a host that provides neither.
  'glass_kit/src/GlassHostBridge': {},
};
