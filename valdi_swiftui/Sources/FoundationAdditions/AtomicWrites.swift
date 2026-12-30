import Foundation

// Files that are written whole or not at all. Foundation refuses that on WASI, for want of temporary files: there
// the new content is written beside the old, and takes its place by its name.
#if os(WASI)
import WASILibc

extension Data {
    /// `atomic` where it is said for a call of `write`: Foundation's own is not available here.
    public struct _AtomicWritingOptions: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let atomic = _AtomicWritingOptions(rawValue: 1), withoutOverwriting = _AtomicWritingOptions(rawValue: 2)
    }
    @_disfavoredOverload
    public func write(to url: URL, options: _AtomicWritingOptions) throws {
        guard options.contains(.atomic) else { return try write(to: url, options: (options.contains(.withoutOverwriting) ? .withoutOverwriting : []) as Data.WritingOptions) }
        if options.contains(.withoutOverwriting), FileManager.default.fileExists(atPath: url.path) { throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: url.path]) }
        let new = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        do {
            try write(to: new, options: [] as Data.WritingOptions)
            guard rename(new.path, url.path) == 0 else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path, NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)])
            }
        } catch {
            try? FileManager.default.removeItem(at: new)
            throw error
        }
    }
}
extension String {
    public func write(to url: URL, atomically useAuxiliaryFile: Bool, encoding enc: Encoding) throws {
        guard let data = data(using: enc) else { throw CocoaError(.fileWriteInapplicableStringEncoding, userInfo: [NSFilePathErrorKey: url.path, NSStringEncodingErrorKey: enc.rawValue]) }
        try data.write(to: url, options: (useAuxiliaryFile ? .atomic : []) as Data._AtomicWritingOptions)
    }
    public func write(toFile path: String, atomically useAuxiliaryFile: Bool, encoding enc: Encoding) throws {
        try write(to: URL(fileURLWithPath: path), atomically: useAuxiliaryFile, encoding: enc)
    }
}
#endif
