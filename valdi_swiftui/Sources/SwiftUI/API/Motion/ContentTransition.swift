import Foundation

/// How a view gets from what it showed to what it shows, while it stays the same view.
public struct ContentTransition: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case identity, opacity, interpolate, numbers(countsDown: Bool), number(Double) }
    let kind: Kind
    public static let identity = ContentTransition(kind: .identity), opacity = ContentTransition(kind: .opacity)
    /// The characters that stay move to their new places.
    public static let interpolate = ContentTransition(kind: .interpolate)
    public static func numericText(countsDown: Bool = false) -> ContentTransition { ContentTransition(kind: .numbers(countsDown: countsDown)) }
    /// The digits move up where the value has become larger, and down where it has become less.
    public static func numericText(value: Double) -> ContentTransition { ContentTransition(kind: .number(value)) }
}
private enum ContentTransitionKey: EnvironmentKey { static let defaultValue = ContentTransition.identity }
extension EnvironmentValues {
    public var contentTransition: ContentTransition { get { self[ContentTransitionKey.self] } set { self[ContentTransitionKey.self] = newValue } }
}
extension View {
    nonisolated public func contentTransition(_ transition: ContentTransition) -> some View { modifier(ContentTransitionModifier(transition: transition)) }
}

private struct ContentTransitionModifier: PrimitiveModifier, Equatable {
    let transition: ContentTransition
    func environment(_ outer: EnvironmentValues) -> EnvironmentValues {
        var values = outer
        values.contentTransition = transition
        return values
    }
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { ContentTransitionItem(self, inner, node) }
}

/// Watches what its content draws. Where that becomes something else in an animated change, the old stays until it has gone.
@MainActor private final class ContentTransitionItem: ModifierItem<ContentTransitionModifier> {
    private struct Shown {
        var id: UInt32
        var element: Element
        var going: [Element] = []
        var letters: [Letter] = []
        var isSeen = true
    }
    private struct Letter { let character: Character; let id: UInt32; var element: Element }
    private var shown: [UInt32: Shown] = [:]
    private var lastValue: Double?
    private var isDown = false

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let first = pass.elements.count
        inner.render(frame, proposal, &pass)
        // Not for what has a transition of its own within.
        defer { for index in first..<pass.elements.count { pass.elements[index].hasContentTransition = true } }
        switch modifier.transition.kind {
        case .numbers(let countsDown): isDown = countsDown
        case .number(let value):
            if let lastValue, value != lastValue { isDown = value < lastValue }
            lastValue = value
        case .identity: return
        case .opacity, .interpolate: break
        }
        for key in shown.keys { shown[key]!.isSeen = false }
        var elements = Array(pass.elements[first...])
        change(&elements)
        pass.elements.replaceSubrange(first..., with: elements)
        shown = shown.filter(\.value.isSeen)
    }

    private func change(_ elements: inout [Element]) {
        var index = 0
        while index < elements.count {
            guard !elements[index].hasContentTransition else {
                index += 1
                continue
            }
            change(&elements[index].children)
            guard let content = Self.content(elements[index]) else {
                index += 1
                continue
            }
            let key = elements[index].id, going: [Element]
            if modifier.transition.kind != .opacity, elements[index].elementClass == "label", let letters = spell(elements[index], key) {
                elements[index] = letters
                going = []
            } else { going = fade(&elements[index], content, key) }
            elements.insert(contentsOf: going, at: index)
            index += going.count + 1
        }
    }
    private static func content(_ element: Element) -> AttributeValue? {
        switch element.elementClass {
        case "label": element.attributes["value"]
        case "shape": element.attributes["path"]
        case "image": element.attributes["src"]
        default: nil
        }
    }

    /// The new one under another identity, and what was there before.
    private func fade(_ element: inout Element, _ content: AttributeValue, _ key: UInt32) -> [Element] {
        var there = shown[key] ?? Shown(id: key, element: element)
        there.isSeen = true
        if Self.content(there.element) != content, let transaction = element.transaction, transaction.animation != nil, !transaction.disablesAnimations {
            there.going.append(leaving(there.element, transaction, key))
            there.id = graph.makeElementID()
            element.entering["opacity"] = .number(0)
        }
        element.id = there.id
        there.element = element
        there.element.entering = [:]
        let going = there.going
        for index in there.going.indices { there.going[index].transaction = nil }
        shown[key] = there
        return going
    }
    private func leaving(_ old: Element, _ transaction: Transaction, _ key: UInt32, by: CGFloat = 0) -> Element {
        var old = old
        var transaction = transaction
        let id = old.id
        let end = AnimationCompletion(.removed) { [weak self] in
            guard let self, shown[key] != nil else { return }
            shown[key]!.going.removeAll { $0.id == id }
            graph.invalidateLayout()
            graph.backend.requestUpdate()
        }
        transaction.completions.append(end)
        graph.wait(for: [end])
        old.transaction = transaction
        old.attributes["opacity"] = .number(0)
        old.attributes["accessibilityNavigation"] = .string("ignored")
        if by != 0 { old.attributes["translationY"] = .number(Double(by)) }
        return old
    }

    /// A line of text, letter by letter.
    private func spell(_ label: Element, _ key: UInt32) -> Element? {
        guard case .string(let text)? = label.attributes["value"], case .string(let font)? = label.attributes["font"],
              case .number(let width)? = label.attributes["width"], case .number(let height)? = label.attributes["height"] else { return nil }
        func measure(_ text: String) -> CGSize { graph.backend.measureText(text, font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size }
        let whole = measure(text)
        guard whole.width <= width + 1, height < whole.height * 1.5 else { return nil }

        let characters = Array(text), old = shown[key]?.letters ?? []
        var there = shown[key] ?? Shown(id: key, element: label)
        if there.id == key { there.id = graph.makeElementID() }
        there.isSeen = true
        let transaction = label.transaction.flatMap { $0.animation == nil || $0.disablesAnimations ? nil : $0 }
        // Which of the old letters each new one is: numbers count from their end, of a text the beginning and the end stay.
        var kept: [Int: Int] = [:]
        let shorter = min(characters.count, old.count)
        if modifier.transition.kind == .interpolate {
            let start = (0..<shorter).first { characters[$0] != old[$0].character } ?? shorter
            let end = (0..<shorter - start).first { characters[characters.count - 1 - $0] != old[old.count - 1 - $0].character } ?? shorter - start
            for index in 0..<start { kept[index] = index }
            for index in 0..<end { kept[characters.count - 1 - index] = old.count - 1 - index }
        } else {
            for index in 0..<shorter where transaction == nil || characters[characters.count - 1 - index] == old[old.count - 1 - index].character {
                kept[characters.count - 1 - index] = old.count - 1 - index
            }
        }
        let way = modifier.transition.kind == .interpolate ? 0 : whole.height / 2 * (isDown ? 1 : -1)
        let begins = switch label.attributes["textAlign"] {
        case .string("center"): (width - whole.width) / 2
        case .string("right"): width - whole.width
        default: CGFloat(0)
        }
        var letters: [Letter] = [], elements: [Element] = []
        if let transaction {
            let stays = Set(kept.values)
            for index in old.indices where !stays.contains(index) { there.going.append(leaving(old[index].element, transaction, key, by: way)) }
        }
        for (index, character) in characters.enumerated() {
            var element = label
            element.children = []
            element.id = kept[index].map { old[$0].id } ?? graph.makeElementID()
            element.attributes["value"] = .string(String(character))
            element.attributes["left"] = .number(begins + measure(String(characters[..<index])).width)
            element.attributes["top"] = .number(0)
            element.attributes["width"] = .number(measure(String(character)).width.rounded(.up) + 1)
            element.attributes["textAlign"] = nil
            element.attributes["accessibilityLabel"] = nil
            element.attributes["accessibilityNavigation"] = .string("ignored")
            element.entering = kept[index] != nil || old.isEmpty ? [:] : ["opacity": .number(0), "translationY": .number(-way)]
            element.transaction = label.transaction
            elements.append(element)
            letters.append(Letter(character: character, id: element.id, element: element))
        }
        var line = label
        line.id = there.id
        line.elementClass = "view"
        line.attributes = line.attributes.filter { ["position", "left", "top", "width", "height"].contains($0.key) || $0.key.hasPrefix("accessibility") }
        line.attributes["accessibilityCategory"] = .string("text")
        line.attributes["accessibilityNavigation"] = .string("leaf")
        if line.attributes["accessibilityLabel"] == nil { line.attributes["accessibilityLabel"] = .string(text) }
        line.children = there.going + elements
        there.letters = letters
        for index in there.going.indices { there.going[index].transaction = nil }
        shown[key] = there
        return line
    }
}
