import Foundation

/// Controls for one thing, shown as one.
public struct ControlGroup<Content: View>: View {
    private let configuration: ControlGroupStyleConfiguration
    @Environment(\.controlGroupStyle) private var styles
    @MainActor @preconcurrency public var body: some View { styled(styles.style) }
    private func styled<S: ControlGroupStyle>(_ style: S) -> AnyView {
        AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(ControlGroupStyleKey.self))
    }
}
extension ControlGroup {
    nonisolated public init(@ViewBuilder content: () -> Content) { configuration = ControlGroupStyleConfiguration(content: .init(view: AnyView(content())), label: .init(view: AnyView(EmptyView()))) }
    nonisolated public init<C: View, L: View>(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) where Content == LabeledControlGroupContent<C, L> {
        configuration = ControlGroupStyleConfiguration(content: .init(view: AnyView(content())), label: .init(view: AnyView(label())))
    }
    nonisolated public init<C: View>(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> C) where Content == LabeledControlGroupContent<C, Text> { self.init(content: content) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<C: View, S: StringProtocol>(_ title: S, @ViewBuilder content: () -> C) where Content == LabeledControlGroupContent<C, Text> { self.init(content: content) { Text(title) } }
    nonisolated public init<C: View>(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> C) where Content == LabeledControlGroupContent<C, Label<Text, Image>> {
        self.init(content: content) { Label(titleKey, systemImage: systemImage) }
    }
    @_disfavoredOverload
    nonisolated public init<C: View, S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> C) where Content == LabeledControlGroupContent<C, Label<Text, Image>> {
        self.init(content: content) { Label(title, systemImage: systemImage) }
    }
}
extension ControlGroup where Content == ControlGroupStyleConfiguration.Content {
    nonisolated public init(_ configuration: ControlGroupStyleConfiguration) { self.configuration = configuration }
}
/// What a group with a label is made of.
public struct LabeledControlGroupContent<Content: View, Label: View>: View {
    let content: Content
    public var body: some View { content }
}

@MainActor @preconcurrency public protocol ControlGroupStyle {
    associatedtype Body: View
    typealias Configuration = ControlGroupStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct ControlGroupStyleConfiguration: Sendable {
    @MainActor @preconcurrency public struct Content: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    public let content: Content
    public let label: Label
}
private enum ControlGroupStyleKey: StyleKey { typealias Style = any ControlGroupStyle; static var defaultValue: StyleChain<any ControlGroupStyle> { StyleChain(AutomaticControlGroupStyle()) } }
extension EnvironmentValues { fileprivate var controlGroupStyle: StyleChain<any ControlGroupStyle> { self[ControlGroupStyleKey.self] } }
extension View { nonisolated public func controlGroupStyle<S: ControlGroupStyle>(_ style: S) -> some View { styled(ControlGroupStyleKey.self, style) } }

/// One button with parts; in a menu a row of large buttons, in a bar the bar's own.
public struct AutomaticControlGroupStyle: ControlGroupStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Place(configuration: configuration) }
    private struct Place: View {
        let configuration: Configuration
        @Environment(\.isInMenu) private var isInMenu
        @Environment(\.isInBar) private var isInBar
        var body: some View {
            if isInMenu { MenuTiles(content: configuration.content, showsTitles: true) } else if isInBar { HStack(spacing: 16) { configuration.content } } else { JoinedControls(content: configuration.content) }
        }
    }
}
/// For going back and forward.
@MainActor @preconcurrency public struct NavigationControlGroupStyle: ControlGroupStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { HStack(spacing: 24) { configuration.content } }
}
/// A button that opens them as rows.
public struct MenuControlGroupStyle: ControlGroupStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Menu { configuration.content } label: { configuration.label } }
}
/// A button that opens them side by side.
public struct CompactMenuControlGroupStyle: ControlGroupStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Menu { MenuTiles(content: configuration.content, showsTitles: true) } label: { configuration.label } }
}
/// Only their symbols, side by side in a menu.
@MainActor @preconcurrency public struct PaletteControlGroupStyle: ControlGroupStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Place(configuration: configuration) }
    private struct Place: View {
        let configuration: Configuration
        @Environment(\.isInMenu) private var isInMenu
        var body: some View { if isInMenu { MenuTiles(content: configuration.content, showsTitles: false) } else { JoinedControls(content: configuration.content).labelStyle(.iconOnly) } }
    }
}
extension ControlGroupStyle where Self == AutomaticControlGroupStyle { @MainActor @preconcurrency public static var automatic: AutomaticControlGroupStyle { AutomaticControlGroupStyle() } }
extension ControlGroupStyle where Self == NavigationControlGroupStyle { @MainActor @preconcurrency public static var navigation: NavigationControlGroupStyle { NavigationControlGroupStyle() } }
extension ControlGroupStyle where Self == MenuControlGroupStyle { nonisolated public static var menu: MenuControlGroupStyle { MenuControlGroupStyle() } }
extension ControlGroupStyle where Self == CompactMenuControlGroupStyle { nonisolated public static var compactMenu: CompactMenuControlGroupStyle { CompactMenuControlGroupStyle() } }
extension ControlGroupStyle where Self == PaletteControlGroupStyle { @MainActor @preconcurrency public static var palette: PaletteControlGroupStyle { PaletteControlGroupStyle() } }

// MARK: Looks

private struct JoinedControls<Content: View>: View {
    let content: Content
    var body: some View { JoinedRow(content: content).buttonStyle(JoinedStyle()).background(Color.fill, in: Capsule()) }
}
private struct JoinedStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var size
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(!isEnabled ? Color.tertiary : configuration.role == .destructive ? .red : .primary)
            .padding(.horizontal, size.padding.width).padding(.vertical, size.padding.height).background(Color.fill.opacity(configuration.isPressed ? 1 : 0), in: Capsule())
    }
}
/// Side by side, with a line between two.
private struct JoinedRow<Content: View>: ContainerView {
    let content: Content
    var body: Never { fatalError() }
    static func makeItem(_ node: ContainerNode<Self>) -> LayoutItem { JoinedRowItem(node.graph) { [unowned node] in (node.content.items, node.environment) } }
}
@MainActor private final class JoinedRowItem: LayoutItem {
    private let read: () -> ([LayoutItem], EnvironmentValues)
    init(_ graph: ViewGraph, _ read: @escaping () -> ([LayoutItem], EnvironmentValues)) {
        self.read = read
        super.init(graph)
    }
    private let ideal = ProposedViewSize(width: nil, height: nil)
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let sizes = read().0.map { $0.measure(ideal) }
        return CGSize(width: sizes.reduce(0) { $0 + $1.width }, height: sizes.map(\.height).max() ?? 0)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let (items, environment) = read(), height = min(frame.height - 8, 18)
        var x = frame.minX
        for (index, item) in items.enumerated() {
            let size = item.measure(ideal)
            if index > 0 {
                pass.add(item.elementID("separator"), "view", CGRect(x: x - 0.5, y: frame.midY - height / 2, width: 1, height: height), ["background": .string(Color.separator.resolved(in: environment).css)])
            }
            item.render(CGRect(x: x, y: frame.midY - size.height / 2, width: size.width, height: size.height), ideal, &pass)
            x += size.width
        }
    }
}

/// The controls of a group in one row of a menu.
private struct MenuTiles<Content: View>: View {
    let content: Content
    let showsTitles: Bool
    var body: some View {
        HStack(spacing: 0) { content }.buttonStyle(TileStyle(showsTitles: showsTitles)).padding(.horizontal, MenuRows.margin).modifier(MenuGroupModifier())
    }
}
private struct TileStyle: ButtonStyle {
    let showsTitles: Bool
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(TileLabelStyle(showsTitle: showsTitles)).foregroundStyle(!isEnabled ? Color.tertiary : configuration.role == .destructive ? .red : .primary)
            .padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: showsTitles ? 60 : 44)
            .background(Color.fill.opacity(configuration.isPressed ? 1 : 0), in: RoundedRectangle(cornerRadius: 16))
    }
}
private struct TileLabelStyle: LabelStyle {
    let showsTitle: Bool
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 6) {
            configuration.icon.font(.system(size: 20)).frame(height: 24)
            if showsTitle { configuration.title.font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.7) }
        }
    }
}
