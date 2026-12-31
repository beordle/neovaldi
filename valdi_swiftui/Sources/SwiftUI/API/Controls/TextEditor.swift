import Foundation

/// A page of text that is typed.
public struct TextEditor: View {
    private let text: Binding<String>
    private nonisolated(unsafe) let selection: Binding<TextSelection?>?
    @Environment(\.textEditorStyle) private var style
    nonisolated public init(text: Binding<String>) { (self.text, selection) = (text, nil) }
    nonisolated public init(text: Binding<String>, selection: Binding<TextSelection?>) { (self.text, self.selection) = (text, selection) }
    @MainActor @preconcurrency public var body: some View { styled(style) }
    private func styled<S: TextEditorStyle>(_ style: S) -> AnyView {
        StyledControl.erased(style) { $0.makeBody(configuration: TextEditorStyleConfiguration(text: text, selection: selection)) }
    }
}
@MainActor @preconcurrency public protocol TextEditorStyle {
    associatedtype Body: View
    typealias Configuration = TextEditorStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct TextEditorStyleConfiguration {
    let text: Binding<String>
    let selection: Binding<TextSelection?>?
}
@MainActor @preconcurrency public struct AutomaticTextEditorStyle: TextEditorStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Page(configuration: configuration) }
}
public struct PlainTextEditorStyle: TextEditorStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Page(configuration: configuration) }
}
extension TextEditorStyle where Self == AutomaticTextEditorStyle { @MainActor @preconcurrency public static var automatic: AutomaticTextEditorStyle { AutomaticTextEditorStyle() } }
extension TextEditorStyle where Self == PlainTextEditorStyle { @MainActor @preconcurrency public static var plain: PlainTextEditorStyle { PlainTextEditorStyle() } }
private enum TextEditorStyleKey: EnvironmentKey { static var defaultValue: any TextEditorStyle { MainActor.assumeIsolated { UncheckedBox(AutomaticTextEditorStyle() as any TextEditorStyle) }.value } }
extension EnvironmentValues { fileprivate var textEditorStyle: any TextEditorStyle { get { self[TextEditorStyleKey.self] } set { self[TextEditorStyleKey.self] = newValue } } }
extension View { nonisolated public func textEditorStyle(_ style: some TextEditorStyle) -> some View { environment(\.textEditorStyle, style) } }

/// Text begins a little inside of it, as on the system.
private struct Page: View {
    let configuration: TextEditorStyleConfiguration
    @Environment(\.textCapitalization) private var capitalization
    var body: some View {
        TypedText(kind: .page, placeholder: "", name: "", value: configuration.text.wrappedValue,
                  type: { configuration.text.wrappedValue = capitalization == .characters ? $0.uppercased() : $0 }, selected: configuration.selection?.wrappedValue, select: configuration.selection.map { selection in { selection.wrappedValue = $0 } }).padding(.horizontal, 5).padding(.vertical, 8)
    }
}
