import Foundation

/// Begins the renaming of what a view around it is about.
public struct RenameAction {
    let action: () -> Void
    public func callAsFunction() { action() }
}
private enum RenameKey: EnvironmentKey { static var defaultValue: RenameAction? { nil } }
extension EnvironmentValues { public internal(set) var rename: RenameAction? { get { self[RenameKey.self] } set { self[RenameKey.self] = newValue } } }
extension View {
    nonisolated public func renameAction(_ action: @escaping () -> Void) -> some View { environment(\.rename, RenameAction(action: action)) }
    /// Puts the caret into the field with the name.
    nonisolated public func renameAction(_ isFocused: FocusState<Bool>.Binding) -> some View { renameAction { isFocused.wrappedValue = true } }
}
public struct RenameButton<Label: View>: View {
    private nonisolated(unsafe) let label: Label
    @Environment(\.rename) private var rename
    nonisolated public init() where Label == SwiftUI.Label<Text, Image> {
        label = SwiftUI.Label(Locale.current.identifier.hasPrefix("zh") ? "重命名" : "Rename", systemImage: "pencil")
    }
    @MainActor @preconcurrency public var body: some View { Button { rename?() } label: { label }.disabled(rename == nil) }
}
