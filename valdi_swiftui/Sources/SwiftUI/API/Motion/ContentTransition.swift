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
    nonisolated public func contentTransition(_ transition: ContentTransition) -> some View { environment(\.contentTransition, transition) }
}

/// Watches what a text or a symbol draws. Where that becomes something else in an animated change, the old stays until it has gone.
@MainActor final class ContentChange {
    private unowned let graph: ViewGraph
    /// What was drawn last, and those elements, under the names that they have by now.
    private var last: (content: AnyHashable, elements: [Element])?
    private var ids: [UInt32: UInt32] = [:], used: Set<UInt32> = []
    /// What is on its way out. A layout may be drawn more than once before it is shown: all of these begin what it changed.
    private struct Going { var element: Element; let number: Int }
    private var going: [Going] = [], fadedIn: Int?
    /// A line of text, letter by letter, and those of its letters that are on their way out.
    private struct Letter { let character: Character; let id: UInt32; var element: Element; let cameIn: Int? }
    private var letters: [Letter] = [], goingLetters: [Going] = [], grown: (number: Int, by: Double)?
    private var lineID: UInt32?
    private var lastValue: Double?, isDown = false

    init(_ graph: ViewGraph) { self.graph = graph }

    /// Told what was drawn from an element of the pass on; `content` says what it is of, however large.
    func follow(_ transition: ContentTransition, _ content: AnyHashable, _ pass: inout RenderPass, from first: Int) {
        guard transition != .identity else {
            if last != nil { (last, ids, used, going, fadedIn, letters, goingLetters, lineID) = (nil, [:], [], [], nil, [], [], nil) }
            return
        }
        switch transition.kind {
        case .numbers(let countsDown): isDown = countsDown
        case .number(let value):
            if let lastValue, value != lastValue { isDown = value < lastValue }
            lastValue = value
        case .identity, .opacity, .interpolate: break
        }
        var elements = Array(pass.elements[first...]), content = content
        if transition != .opacity, elements.count == 1, elements[0].elementClass == "label", let line = spell(elements[0], transition) {
            // From one line to another its letters move, and not all of it.
            (elements, content) = ([line], AnyHashable(Letters()))
        } else { (letters, goingLetters) = ([], []) }
        fade(&elements, content)
        pass.elements.replaceSubrange(first..., with: elements)
    }
    private struct Letters: Hashable {}
    private func animated(_ transaction: Transaction?) -> Transaction? { transaction.flatMap { $0.animation == nil || $0.disablesAnimations ? nil : $0 } }

    /// The new under other names, and what was there before.
    private func fade(_ elements: inout [Element], _ content: AnyHashable) {
        if let last, last.content != content, let transaction = animated(elements.first?.transaction) {
            going += last.elements.map { leaving($0, transaction) }
            (ids, fadedIn) = ([:], graph.transactionNumber)
        }
        for index in elements.indices {
            let key = elements[index].id
            if ids[key] == nil { ids[key] = used.insert(key).inserted ? key : graph.makeElementID() }
            elements[index].id = ids[key]!
            if fadedIn == graph.transactionNumber { elements[index].entering["opacity"] = .number(0) }
        }
        last = (content, elements.map { element in
            var element = element
            element.entering = [:]
            return element
        })
        elements.insert(contentsOf: shown(going), at: 0)
    }
    private func shown(_ going: [Going]) -> [Element] {
        going.map { one in
            var element = one.element
            if one.number != graph.transactionNumber { element.transaction = nil }
            return element
        }
    }
    private func leaving(_ old: Element, _ transaction: Transaction, by: CGFloat = 0) -> Going {
        var old = old, transaction = transaction
        let id = old.id
        let end = AnimationCompletion(.removed) { [weak self] in
            guard let self else { return }
            going.removeAll { $0.element.id == id }
            goingLetters.removeAll { $0.element.id == id }
            graph.invalidateLayout()
            graph.backend.requestUpdate()
        }
        transaction.completions.append(end)
        graph.wait(for: [end])
        old.transaction = transaction
        old.attributes["opacity"] = .number(0)
        old.attributes["accessibilityNavigation"] = .string("ignored")
        if by != 0 { old.attributes["translationY"] = .number(Double(by)) }
        return Going(element: old, number: graph.transactionNumber)
    }

    /// A line of text, letter by letter.
    private func spell(_ label: Element, _ transition: ContentTransition) -> Element? {
        guard case .string(let text)? = label.attributes["value"], case .string(let font)? = label.attributes["font"],
              case .number(let width)? = label.attributes["width"], case .number(let height)? = label.attributes["height"] else { return nil }
        func measure(_ text: String) -> CGSize { graph.backend.measureText(text, font: font, maxWidth: nil, maxLines: 1, letterSpacing: 0).size }
        let whole = measure(text)
        guard whole.width <= width + 1, height < whole.height * 1.5 else { return nil }

        let characters = Array(text), old = letters
        let transaction = animated(label.transaction)
        // Which of the old letters each new one is: numbers count from their end, of a text the beginning and the end stay.
        var kept: [Int: Int] = [:]
        let shorter = min(characters.count, old.count)
        if transition == .interpolate {
            let start = (0..<shorter).first { characters[$0] != old[$0].character } ?? shorter
            let end = (0..<shorter - start).first { characters[characters.count - 1 - $0] != old[old.count - 1 - $0].character } ?? shorter - start
            for index in 0..<start { kept[index] = index }
            for index in 0..<end { kept[characters.count - 1 - index] = old.count - 1 - index }
        } else {
            for index in 0..<shorter where transaction == nil || characters[characters.count - 1 - index] == old[old.count - 1 - index].character {
                kept[characters.count - 1 - index] = old.count - 1 - index
            }
        }
        // A letter of another size grows into it. Between two fonts there is nothing: one fades into the other.
        if transaction != nil, case .string(let before)? = old.first?.element.attributes["font"], before != font {
            if let growth = Self.growth(from: before, to: font) { grown = (graph.transactionNumber, growth) } else { kept = [:] }
        }
        let way = transition == .interpolate ? 0 : whole.height / 2 * (isDown ? 1 : -1)
        let begins = switch label.attributes["textAlign"] {
        case .string("center"): (width - whole.width) / 2
        case .string("right"): width - whole.width
        default: CGFloat(0)
        }
        if let transaction {
            let stays = Set(kept.values)
            for index in old.indices where !stays.contains(index) { goingLetters.append(leaving(old[index].element, transaction, by: way)) }
        }
        let number = graph.transactionNumber, growth = grown?.number == number ? grown?.by : nil
        letters = []
        var elements: [Element] = []
        for (index, character) in characters.enumerated() {
            var element = label
            element.children = []
            element.id = kept[index].map { old[$0].id } ?? graph.makeElementID()
            element.attributes["value"] = .string(String(character))
            element.attributes["left"] = .number(begins + measure(String(characters[..<index])).width)
            element.attributes["top"] = .number(0)
            element.attributes["width"] = .number(measure(String(character)).width.rounded(.up) + 1)
            element.attributes["scaleX"] = .number(1)
            element.attributes["scaleY"] = .number(1)
            element.attributes["textAlign"] = nil
            element.attributes["accessibilityLabel"] = nil
            element.attributes["accessibilityNavigation"] = .string("ignored")
            let cameIn = kept[index].map { old[$0].cameIn } ?? (old.isEmpty ? nil : number)
            element.growth = cameIn == number ? nil : growth
            element.entering = cameIn == number ? ["opacity": .number(0), "translationY": .number(-way)] : [:]
            element.transaction = label.transaction
            elements.append(element)
            (element.growth, element.entering) = (nil, [:])
            letters.append(Letter(character: character, id: element.id, element: element, cameIn: cameIn))
        }
        var line = label
        if lineID == nil { lineID = graph.makeElementID() }
        line.id = lineID!
        line.elementClass = "view"
        line.attributes = line.attributes.filter { ["position", "left", "top", "width", "height"].contains($0.key) || $0.key.hasPrefix("accessibility") }
        line.attributes["accessibilityCategory"] = .string("text")
        line.attributes["accessibilityNavigation"] = .string("leaf")
        if line.attributes["accessibilityLabel"] == nil { line.attributes["accessibilityLabel"] = .string(text) }
        line.children = shown(goingLetters) + elements
        return line
    }
    /// How large letters of one font are, seen from another that only differs in size.
    private static func growth(from: String, to: String) -> Double? {
        func parts(_ font: String) -> (name: Substring, size: Double)? {
            guard let space = font.lastIndex(of: " "), let size = Double(font[font.index(after: space)...]) else { return nil }
            return (font[..<space], size)
        }
        guard let from = parts(from), let to = parts(to), from.name == to.name, from.size > 0, to.size > 0 else { return nil }
        return from.size / to.size
    }
}
