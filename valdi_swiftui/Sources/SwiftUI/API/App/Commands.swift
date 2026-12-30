import Foundation

/// What the keys do in all of an app. An iPhone and a page have no menu that lists it: it is there by its shortcuts.
@MainActor @preconcurrency public protocol Commands {
    associatedtype Body: Commands
    @CommandsBuilder @MainActor @preconcurrency var body: Body { get }
    func _views() -> AnyView
}
extension Commands { public func _views() -> AnyView { AnyView(StyledControl.erased(self) { $0.body._views() }) } }
extension Never: Commands {}
nonisolated public struct EmptyCommands: Commands {
    public init() {}
    public var body: Never { fatalError() }
    public func _views() -> AnyView { AnyView(EmptyView()) }
}
/// Several commands, one after the other.
nonisolated struct TupleCommands: Commands {
    nonisolated(unsafe) let commands: [any Commands]
    var body: Never { fatalError() }
    func _views() -> AnyView { AnyView(ForEach(commands.indices, id: \.self) { commands[$0]._views() }) }
}
extension Optional: Commands where Wrapped: Commands {
    public var body: Never { fatalError() }
    public func _views() -> AnyView { AnyView(map { $0._views() }) }
}
extension Group: Commands where Content: Commands {
    nonisolated public init(@CommandsBuilder content: () -> Content) { self.content = content() }
    public var body: Content { content }
    public func _views() -> AnyView { content._views() }
}
@resultBuilder public struct CommandsBuilder {
    public static func buildExpression<Content: Commands>(_ content: Content) -> Content { content }
    public static func buildBlock() -> EmptyCommands { EmptyCommands() }
    public static func buildBlock<C: Commands>(_ content: C) -> C { content }
    @_disfavoredOverload
    public static func buildBlock<First: Commands, each Content: Commands>(_ first: First, _ content: repeat each Content) -> some Commands {
        var commands: [any Commands] = [first]
        repeat commands.append(each content)
        return TupleCommands(commands: commands)
    }
    public static func buildIf<C: Commands>(_ content: C?) -> C? { content }
    public static func buildEither<T: Commands, F: Commands>(first: T) -> _ConditionalContent<T, F> { _ConditionalContent(.yes(first)) }
    public static func buildEither<T: Commands, F: Commands>(second: F) -> _ConditionalContent<T, F> { _ConditionalContent(.no(second)) }
    public static func buildLimitedAvailability(_ content: any Commands) -> some Commands { TupleCommands(commands: [content]) }
}
extension _ConditionalContent: Commands where TrueContent: Commands, FalseContent: Commands {
    public var body: Never { fatalError() }
    public func _views() -> AnyView { switch storage { case .yes(let content): content._views(); case .no(let content): content._views() } }
}

/// The place of commands in the menus of a system that has a menu bar. By their shortcuts they are the same everywhere.
public struct CommandGroupPlacement: Sendable {
    private init() {}
    public static let appInfo = Self(), appSettings = Self(), appTermination = Self(), appVisibility = Self(), systemServices = Self(), importExport = Self(), newItem = Self(), printItem = Self(), saveItem = Self()
    public static let pasteboard = Self(), textEditing = Self(), textFormatting = Self(), undoRedo = Self(), sidebar = Self(), toolbar = Self(), windowArrangement = Self(), windowSize = Self(), help = Self()
}
/// A menu of the app's own.
nonisolated public struct CommandMenu<Content: View>: Commands {
    nonisolated(unsafe) let content: Content
    public init(_ name: Text, @ViewBuilder content: () -> Content) { self.content = content() }
    public init(_ nameKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.content = content() }
    @_disfavoredOverload
    public init(_ name: LocalizedStringResource, @ViewBuilder content: () -> Content) { self.content = content() }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ name: S, @ViewBuilder content: () -> Content) { self.content = content() }
    public var body: Never { fatalError() }
    public func _views() -> AnyView { AnyView(content) }
}
/// Commands beside those that every app has, or in their place.
nonisolated public struct CommandGroup<Content: View>: Commands {
    nonisolated(unsafe) let content: Content
    public init(before group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) { content = addition() }
    public init(after group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) { content = addition() }
    public init(replacing group: CommandGroupPlacement, @ViewBuilder addition: () -> Content) { content = addition() }
    public var body: Never { fatalError() }
    public func _views() -> AnyView { AnyView(content) }
}

/// Has the shortcuts of the commands as long as the window is there.
private struct CommandsModifier: PrimitiveModifier {
    let commands: AnyView
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { CommandsItem(self, inner, node) }
}
@MainActor private final class CommandsItem: ModifierItem<CommandsModifier> {
    private let side = SideView()
    override func bring() { _ = side.item(modifier.commands, .center, node) }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let own = side.item(modifier.commands, .center, node).controls(pass).compactMap { control in control.shortcut.map { (keys: $0, perform: control.press) } }
        graph.commands = []
        // The scene in here may have some as well.
        inner.render(frame, proposal, &pass)
        graph.commands += own
    }
    override func unmount() {
        super.unmount()
        side.unmount()
        graph.commands = []
    }
}
extension Scene {
    nonisolated public func commands<Content: Commands>(@CommandsBuilder content: () -> Content) -> some Scene {
        let content = UncheckedBox(content())
        return ChangedScene(scene: self) { root in AnyView(root.modifier(CommandsModifier(commands: MainActor.assumeIsolated { content.value._views() }))) }
    }
}
