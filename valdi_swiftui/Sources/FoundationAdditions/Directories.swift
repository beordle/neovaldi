import Foundation

#if !canImport(Darwin)
/// Where an app keeps its files, by name.
extension URL {
    public static var documentsDirectory: URL { place(.documentDirectory, "Documents") }
    public static var cachesDirectory: URL { place(.cachesDirectory, "Library/Caches") }
    public static var libraryDirectory: URL { place(.libraryDirectory, "Library") }
    public static var applicationSupportDirectory: URL { place(.applicationSupportDirectory, "Library/Application Support") }
    /// Not every system has a place of its own for each: then it is where an app on a phone has it.
    private static func place(_ directory: FileManager.SearchPathDirectory, _ usual: String) -> URL {
        FileManager.default.urls(for: directory, in: .userDomainMask).first ?? homeDirectory.appendingPathComponent(usual, isDirectory: true)
    }

    public init(for directory: FileManager.SearchPathDirectory, in domain: FileManager.SearchPathDomainMask, appropriateFor url: URL? = nil, create shouldCreate: Bool = false) throws {
        self = try FileManager.default.url(for: directory, in: domain, appropriateFor: url, create: shouldCreate)
    }
}
#endif
