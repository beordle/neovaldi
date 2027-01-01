import Foundation

/// How the browser's own dialog for files begins, where it has one that a page may say that to.
struct FileDialogSettings {
    var id: String?, directory: URL?
    /// A browser knows the folders of the user by names. It keeps where the user last was with an `id`, and that counts for more.
    var place: [String: String] {
        var place: [String: String] = [:]
        if let id { place["id"] = id }
        let folders: [(FileManager.SearchPathDirectory, String)] = [(.documentDirectory, "documents"), (.downloadsDirectory, "downloads"), (.desktopDirectory, "desktop"), (.picturesDirectory, "pictures"), (.musicDirectory, "music"), (.moviesDirectory, "videos")]
        if let path = directory?.standardizedFileURL.path {
            place["startIn"] = folders.first { folder, _ in
                FileManager.default.urls(for: folder, in: .userDomainMask).contains { path == $0.standardizedFileURL.path || path.hasPrefix($0.standardizedFileURL.path + "/") }
            }?.1
        }
        return place
    }
}
private enum FileDialogKey: EnvironmentKey { static var defaultValue: FileDialogSettings { FileDialogSettings() } }
extension EnvironmentValues { var fileDialog: FileDialogSettings { get { self[FileDialogKey.self] } set { self[FileDialogKey.self] = newValue } } }

public struct FileDialogBrowserOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let enumeratePackages = Self(rawValue: 1), includeHiddenFiles = Self(rawValue: 2), displayFileExtensions = Self(rawValue: 4)
}

extension View {
    /// The dialogs with the same name begin where the user last was in one of them.
    nonisolated public func fileDialogCustomizationID(_ id: String) -> some View { environment(\.fileDialog.id, id) }
    nonisolated public func fileDialogDefaultDirectory(_ defaultDirectory: URL?) -> some View { environment(\.fileDialog.directory, defaultDirectory) }

    // What follows configures the dialogs of macOS. On a phone and a pad, as here, the system's dialog has none of these places, and stays as it is.

    nonisolated public func fileDialogMessage(_ message: Text?) -> some View { self }
    nonisolated public func fileDialogMessage(_ messageKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload nonisolated public func fileDialogMessage(_ messageResource: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload nonisolated public func fileDialogMessage<S: StringProtocol>(_ message: S) -> some View { self }
    nonisolated public func fileDialogConfirmationLabel(_ label: Text?) -> some View { self }
    nonisolated public func fileDialogConfirmationLabel(_ labelKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload nonisolated public func fileDialogConfirmationLabel(_ label: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload nonisolated public func fileDialogConfirmationLabel<S: StringProtocol>(_ label: S) -> some View { self }
    nonisolated public func fileExporterFilenameLabel(_ label: Text?) -> some View { self }
    nonisolated public func fileExporterFilenameLabel(_ labelKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload nonisolated public func fileExporterFilenameLabel(_ label: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload nonisolated public func fileExporterFilenameLabel<S: StringProtocol>(_ label: S) -> some View { self }
    nonisolated public func fileDialogBrowserOptions(_ options: FileDialogBrowserOptions) -> some View { self }
    nonisolated public func fileDialogURLEnabled(_ predicate: Predicate<URL>) -> some View { self }
    nonisolated public func fileDialogImportsUnresolvedAliases(_ imports: Bool) -> some View { self }
}
