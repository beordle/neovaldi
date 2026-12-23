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

module.exports = {
  // The specs import it for its types. describe, it and expect are set up by run_specs.cjs from
  // the jasmine-core that this module vendors.
  'jasmine/src/jasmine': {},
  'valdi_core/src/provider/createProvider': { createProviderComponentWithKeyName },
};
