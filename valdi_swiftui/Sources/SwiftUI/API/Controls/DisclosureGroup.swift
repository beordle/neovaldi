import Foundation

public struct DisclosureGroup<Label: View, Content: View>: View {
    private nonisolated(unsafe) let label: Label
    private nonisolated(unsafe) let content: () -> Content
    private let given: Binding<Bool>?
    @State private var own = false
    @Environment(\.disclosureGroupStyle) private var styles
    nonisolated public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) { (self.label, self.content, given) = (label(), content, nil) }
    nonisolated public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) { (self.label, self.content, given) = (label(), content, isExpanded) }
    @MainActor @preconcurrency public var body: some View { styled(styles.style) }
    private func styled<S: DisclosureGroupStyle>(_ style: S) -> AnyView {
        let inside = Disclosed(content: content).inside(DisclosureGroupStyleKey.self, styles)
        let configuration = DisclosureGroupStyleConfiguration(label: .init(view: AnyView(label)), content: .init(view: AnyView(inside)), isExpanded: given ?? $own)
        return AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(DisclosureGroupStyleKey.self))
    }
}
/// Made only when it shows.
private struct Disclosed<Content: View>: View {
    let content: () -> Content
    var body: some View { content() }
}
extension DisclosureGroup where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) { self.init(content: content) { Text(titleKey) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ label: S, @ViewBuilder content: @escaping () -> Content) { self.init(content: content) { Text(label) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ label: S, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) {
        self.init(isExpanded: isExpanded, content: content) { Text(label) }
    }
}

@MainActor @preconcurrency public protocol DisclosureGroupStyle {
    associatedtype Body: View
    typealias Configuration = DisclosureGroupStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct DisclosureGroupStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct Content: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    public let label: Label
    public let content: Content
    @Binding public var isExpanded: Bool
    init(label: Label, content: Content, isExpanded: Binding<Bool>) { (self.label, self.content, _isExpanded) = (label, content, isExpanded) }
}
private enum DisclosureGroupStyleKey: StyleKey {
    typealias Style = any DisclosureGroupStyle
    static var defaultValue: StyleChain<any DisclosureGroupStyle> { StyleChain(AutomaticDisclosureGroupStyle()) }
}
extension EnvironmentValues { fileprivate var disclosureGroupStyle: StyleChain<any DisclosureGroupStyle> { self[DisclosureGroupStyleKey.self] } }
extension View { nonisolated public func disclosureGroupStyle<S: DisclosureGroupStyle>(_ style: S) -> some View { styled(DisclosureGroupStyleKey.self, style) } }

/// A row with an arrow that turns down; what it opens are rows of the list that it is in.
@MainActor @preconcurrency public struct AutomaticDisclosureGroupStyle: DisclosureGroupStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Rows(configuration: configuration) }
    private struct Rows: View {
        let configuration: Configuration
        @Environment(\.isInForm) private var isInForm
        var body: some View { if isInForm { parts } else { VStack(alignment: .leading) { parts } } }
        @ViewBuilder private var parts: some View {
            let isExpanded = configuration.isExpanded
            Button { withAnimation(.snappy) { configuration.isExpanded.toggle() } } label: {
                HStack {
                    configuration.label
                    Spacer()
                    Image(systemName: "chevron.right").imageScale(.small).fontWeight(.semibold).foregroundStyle(.tint).rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
            }.buttonStyle(.plain)
            if isExpanded { configuration.content.modifier(RowModifier(part: .indent(isInForm ? 20 : 0))) }
        }
    }
}
extension DisclosureGroupStyle where Self == AutomaticDisclosureGroupStyle {
    @MainActor @preconcurrency public static var automatic: AutomaticDisclosureGroupStyle { AutomaticDisclosureGroupStyle() }
}
