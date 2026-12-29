import Foundation

/// Things that belong together, on a ground of their own.
public struct GroupBox<Label: View, Content: View>: View {
    private nonisolated(unsafe) let label: Label
    private nonisolated(unsafe) let content: Content
    @Environment(\.groupBoxStyle) private var styles
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { (self.label, self.content) = (label(), content()) }
    @MainActor @preconcurrency public var body: some View { styled(styles.style) }
    private func styled<S: GroupBoxStyle>(_ style: S) -> AnyView {
        let configuration = GroupBoxStyleConfiguration(label: .init(view: AnyView(label)), content: .init(view: AnyView(content.inside(GroupBoxStyleKey.self, styles))))
        return AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(GroupBoxStyleKey.self))
    }
}
extension GroupBox where Label == EmptyView {
    nonisolated public init(@ViewBuilder content: () -> Content) { self.init(content: content) { EmptyView() } }
}
extension GroupBox where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
}
extension GroupBox { nonisolated public init(label: Label, @ViewBuilder content: () -> Content) { self.init(content: content) { label } } }
extension GroupBox where Label == GroupBoxStyleConfiguration.Label, Content == GroupBoxStyleConfiguration.Content {
    nonisolated public init(_ configuration: GroupBoxStyleConfiguration) { self.init { configuration.content } label: { configuration.label } }
}

@MainActor @preconcurrency public protocol GroupBoxStyle {
    associatedtype Body: View
    typealias Configuration = GroupBoxStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct GroupBoxStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct Content: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    public let label: Label
    public let content: Content
}
private enum GroupBoxStyleKey: StyleKey { typealias Style = any GroupBoxStyle; static var defaultValue: StyleChain<any GroupBoxStyle> { StyleChain(DefaultGroupBoxStyle()) } }
private enum GroupBoxDepthKey: EnvironmentKey { static let defaultValue = 0 }
extension EnvironmentValues {
    fileprivate var groupBoxStyle: StyleChain<any GroupBoxStyle> { self[GroupBoxStyleKey.self] }
    fileprivate var groupBoxDepth: Int { get { self[GroupBoxDepthKey.self] } set { self[GroupBoxDepthKey.self] = newValue } }
}
extension View { nonisolated public func groupBoxStyle<S: GroupBoxStyle>(_ style: S) -> some View { styled(GroupBoxStyleKey.self, style) } }
@MainActor @preconcurrency public struct DefaultGroupBoxStyle: GroupBoxStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Box(configuration: configuration) }
    private struct Box: View {
        let configuration: Configuration
        @Environment(\.groupBoxDepth) private var depth
        @Environment(\.labelsAreHidden) private var labelsAreHidden
        var body: some View {
            let hasLabel = !(innermost(configuration.label) is EmptyView) && !labelsAreHidden
            VStack(alignment: .leading, spacing: 8) {
                if hasLabel { configuration.label.font(.headline) }
                configuration.content.frame(maxWidth: .infinity)
            }
            // A box in a box is seen by the other ground.
            .padding(16).environment(\.groupBoxDepth, depth + 1).background(depth.isMultiple(of: 2) ? Color.boxGround : Color.innerBoxGround, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
extension GroupBoxStyle where Self == DefaultGroupBoxStyle { @MainActor @preconcurrency public static var automatic: DefaultGroupBoxStyle { DefaultGroupBoxStyle() } }
