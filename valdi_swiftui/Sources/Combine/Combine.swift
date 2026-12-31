// OpenCombine has the interface of Apple's Combine. What this module declares itself, like `ObservableObject`, stands in place of what
// OpenCombine has by the same name: a name is looked for in a module before it is in those that the module brings along.
@_exported import OpenCombine
#if !os(WASI)
@_exported import OpenCombineFoundation
#endif
#if os(WASI)
// Foundation brings it along on the systems that have it, and code that uses the two together counts on that.
@_exported import Dispatch
@_exported import RunLoops
#endif

#if os(WASI)
import Foundation

// These come with the part of OpenCombine that needs a run loop.
extension JSONEncoder: @retroactive TopLevelEncoder {}
extension JSONDecoder: @retroactive TopLevelDecoder {}
extension PropertyListEncoder: @retroactive TopLevelEncoder {}
extension PropertyListDecoder: @retroactive TopLevelDecoder {}
#endif
