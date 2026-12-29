import Foundation

/// What a label says, if anything.
struct PlainText {
    var text: String?
    /// Whether it says something else as time goes on.
    var isLive = false
}
/// The text of a label where the view itself tells it, without being shown. Nil: only its elements can say.
func plainText(of label: Any, in environment: EnvironmentValues) -> PlainText? {
    switch label {
    case let text as Text:
        let text = ResolvedText(text, environment)
        return PlainText(text: text.spoken, isLive: text.next != nil)
    case is EmptyView: return PlainText()
    case let known as any NamedLabel: return PlainText(text: known.name)
    case let erased as AnyView: return plainText(of: erased.view, in: environment)
    case let label as any ErasedLabel: return plainText(of: label.view, in: environment)
    // The symbol beside a title is not read.
    case let label as Label<Text, Image>: return plainText(of: label.title, in: environment)
    case let many as any ManyViews:
        var parts: [PlainText] = []
        for view in many.views {
            guard let part = plainText(of: view, in: environment) else { return nil }
            parts.append(part)
        }
        let texts = parts.compactMap(\.text)
        return PlainText(text: texts.isEmpty ? nil : texts.joined(separator: ", "), isLive: parts.contains(where: \.isLive))
    default: return nil
    }
}
/// A label that has been read already.
protocol NamedLabel { nonisolated var name: String { get } }

/// A control that is told what its label says, whether it shows the label or not.
///
/// A label may be a view of the app's own, whose text is only made in its body, or a text that goes on with the time. Such a one is
/// made here once more, out of sight, and what its elements say is the name.
struct Named<Content: View>: View {
    let label: any View
    let content: (String?) -> Content
    init(_ label: any View, @ViewBuilder _ content: @escaping (String?) -> Content) { (self.label, self.content) = (label, content) }
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { NamedNode(view, context) }
}
private final class NamedNode<Content: View>: _TypedNode<Named<Content>> {
    private var content: _TypedNode<Content>!
    private var label: _ViewNode?
    private var name: String?

    override init(_ view: Named<Content>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { content.items }
    override var children: [_ViewNode] { [content, label].compactMap { $0 } }

    override func evaluate() {
        name = read()
        let shown = reading { view.content(name) }
        if let content { content.update(shown, environment) } else {
            content = Content._makeNode(shown, _NodeContext(graph: graph, parent: self, environment: environment))
        }
    }
    private func read() -> String? {
        // A control in the label of another is not asked for its own name: its text is all the same, and each level would double the last.
        let known = plainText(of: view.label, in: environment)
        if known?.isLive == false || environment.isOnlyRead {
            label?.unmount()
            label = nil
            return known?.text
        }
        var inside = environment
        inside.isOnlyRead = true
        if label?.update(any: view.label, inside) != true {
            label?.unmount()
            label = makeNode(view.label, _NodeContext(graph: graph, parent: self, environment: inside))
        }
        return said()
    }
    private func said() -> String? {
        guard let label else { return nil }
        let item = OverlapItem(graph) { label.items }, ideal = ProposedViewSize(width: nil, height: nil)
        var pass = RenderPass()
        item.render(CGRect(origin: .zero, size: item.measure(ideal)), ideal, &pass)
        let texts = pass.elements.compactMap(\.spokenText)
        return texts.isEmpty ? pass.elements.lazy.compactMap(\.controlName).first : texts.joined(separator: ", ")
    }
    /// The label has changed by itself.
    override func childChanged(_ child: _ViewNode) {
        if child === label, said() != name { graph.evaluate(self) }
    }
}

private enum IsOnlyReadKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Whether a view is there only for its text: it neither appears nor does or presents anything.
    var isOnlyRead: Bool { get { self[IsOnlyReadKey.self] } set { self[IsOnlyReadKey.self] = newValue } }
}
extension _ViewNode {
    /// Runs what a view has the app do, once the views show what they were told. One that is only read has it do nothing.
    func afterUpdate(_ action: @escaping () -> Void) { if !environment.isOnlyRead { graph.afterUpdate(action) } }
}
