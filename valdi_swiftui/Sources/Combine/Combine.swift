// OpenCombine has the interface of Apple's Combine.
@_exported import OpenCombine
#if !os(WASI)
@_exported import OpenCombineFoundation
#endif
#if os(WASI)
// Foundation brings it along on the systems that have it, and code that uses the two together counts on that.
@_exported import Dispatch
#endif
