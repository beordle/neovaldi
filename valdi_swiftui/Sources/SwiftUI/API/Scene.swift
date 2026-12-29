import Combine
import Foundation

public enum ScenePhase: Comparable, Hashable, Sendable { case background, inactive, active }
public enum UserInterfaceSizeClass: Hashable, Sendable { case compact, regular }

@MainActor @preconcurrency public struct OpenURLAction {
    public struct Result: Sendable {
        fileprivate enum Kind { case handled, discarded, system(URL?) }
        fileprivate let kind: Kind
        public static let handled = Result(kind: .handled), discarded = Result(kind: .discarded)
        /// Has the system open the URL, or another one in its place.
        public static let systemAction = Result(kind: .system(nil))
        public static func systemAction(_ url: URL) -> Result { Result(kind: .system(url)) }
    }
    let handler: (URL) -> Result
    public init(handler: @escaping (URL) -> Result) { self.handler = handler }
    public func callAsFunction(_ url: URL) { callAsFunction(url) { _ in } }
    public func callAsFunction(_ url: URL, completion: @escaping (Bool) -> Void) {
        switch handler(url).kind {
        case .handled: completion(true)
        case .discarded: completion(false)
        case .system(let other):
            let url = other ?? url, isOpened = UIApplication.shared.canOpenURL(url)
            UIApplication.shared.open(url)
            completion(isOpened)
        }
    }
}

/// The URLs that the app is opened with, and who hears of them.
@MainActor final class OpenedURLs {
    final class Listener { var action: (URL) -> Void = { _ in } }
    var listeners: [Listener] = []
    func open(_ url: URL) { listeners.forEach { $0.action(url) } }
}

private enum ScenePhaseKey: EnvironmentKey { static let defaultValue = ScenePhase.active }
private enum SizeClassKey: EnvironmentKey { static let defaultValue: UserInterfaceSizeClass? = nil }
private enum DisplayScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
private enum OpenURLKey: EnvironmentKey { static var defaultValue: OpenURLAction { MainActor.assumeIsolated { UncheckedBox(OpenURLAction { _ in .discarded }) }.value } }
private enum OpenedURLsKey: EnvironmentKey { static var defaultValue: OpenedURLs? { nil } }
extension EnvironmentValues {
    public var scenePhase: ScenePhase { get { self[ScenePhaseKey.self] } set { self[ScenePhaseKey.self] = newValue } }
    public var horizontalSizeClass: UserInterfaceSizeClass? { get { self[SizeClassKey.self] } set { self[SizeClassKey.self] = newValue } }
    /// The pixels to a point, and the width of one.
    public var displayScale: CGFloat { get { self[DisplayScaleKey.self] } set { self[DisplayScaleKey.self] = newValue } }
    public var pixelLength: CGFloat { 1 / displayScale }
    public var openURL: OpenURLAction { get { self[OpenURLKey.self] } set { self[OpenURLKey.self] = newValue } }
    var openedURLs: OpenedURLs? { get { self[OpenedURLsKey.self] } set { self[OpenedURLsKey.self] = newValue } }
}

private struct OpenURLListener: ViewModifier {
    nonisolated(unsafe) let action: (URL) -> Void
    @State private var listener = OpenedURLs.Listener()
    @Environment(\.openedURLs) private var urls
    nonisolated init(action: @escaping (URL) -> Void) { self.action = action }
    func body(content: Content) -> some View {
        listener.action = action
        return content.onAppear { urls?.listeners.append(listener) }.onDisappear { urls?.listeners.removeAll { $0 === listener } }
    }
}
extension View { nonisolated public func onOpenURL(perform action: @escaping (URL) -> Void) -> some View { modifier(OpenURLListener(action: action)) } }

public struct Link<Label: View>: View {
    let destination: URL
    nonisolated(unsafe) let label: Label
    @Environment(\.openURL) private var openURL
    nonisolated public init(destination: URL, @ViewBuilder label: () -> Label) {
        self.destination = destination
        self.label = label()
    }
    public var body: some View { Button { openURL(destination) } label: { label }.accessibility(["accessibilityCategory": .string("link")]) }
}
extension Link where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, destination: URL) { self.init(destination: destination) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, destination: URL) { self.init(destination: destination) { Text(title) } }
}

/// Is not evaluated again while its view equals what it was.
public struct EquatableView<Content: View & Equatable>: View {
    public nonisolated(unsafe) var content: Content
    nonisolated public init(content: Content) { self.content = content }
    public var body: some View { content }
}
extension View where Self: Equatable { nonisolated public func equatable() -> EquatableView<Self> { EquatableView(content: self) } }
