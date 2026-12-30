// OpenCombine has the interface of Apple's Combine.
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
