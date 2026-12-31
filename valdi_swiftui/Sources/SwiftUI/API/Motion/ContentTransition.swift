import Foundation

/// How a view gets from what it showed to what it shows, while it stays the same view.
public struct ContentTransition: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case identity, opacity, interpolate, numbers(countsDown: Bool), number(Double), symbols(Symbols) }
    /// How a symbol takes the place of another: in which way, how much later each layer, and how fast.
    struct Symbols: Equatable, Sendable { let way: SymbolEffectConfiguration.Replacement, stagger, rate: Double }
    let kind: Kind
    var isOfSymbols: Bool { if case .symbols = kind { true } else { false } }
    public static let identity = ContentTransition(kind: .identity), opacity = ContentTransition(kind: .opacity)
    /// The characters that stay move to their new places.
    public static let interpolate = ContentTransition(kind: .interpolate)
    public static func numericText(countsDown: Bool = false) -> ContentTransition { ContentTransition(kind: .numbers(countsDown: countsDown)) }
    /// The digits move up where the value has become larger, and down where it has become less.
    public static func numericText(value: Double) -> ContentTransition { ContentTransition(kind: .number(value)) }
    /// Only for symbols; what else there is changes at once.
    public static var symbolEffect: ContentTransition { symbolEffect(.automatic) }
    public static func symbolEffect<T: ContentTransitionSymbolEffect & SymbolEffect>(_ effect: T, options: SymbolEffectOptions = .default) -> ContentTransition {
        var configuration = effect.configuration
        if case .usual = configuration.kind { configuration = ReplaceSymbolEffect.replace.configuration }
        guard case .replacement(let way) = configuration.kind else { return .identity }
        return ContentTransition(kind: .symbols(Symbols(way: way, stagger: SymbolMotion.stagger(configuration.order), rate: options.pace)))
    }
}
private enum ContentTransitionKey: EnvironmentKey { static let defaultValue = ContentTransition.identity }
private enum DrawingGroupKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Whether what changes in this way is put together to one picture before that is drawn, as by `drawingGroup()`.
    public var contentTransitionAddsDrawingGroup: Bool { get { self[DrawingGroupKey.self] } set { self[DrawingGroupKey.self] = newValue } }
    public var contentTransition: ContentTransition { get { self[ContentTransitionKey.self] } set { self[ContentTransitionKey.self] = newValue } }
}
extension View {
    nonisolated public func contentTransition(_ transition: ContentTransition) -> some View { environment(\.contentTransition, transition) }
}

extension LayoutItem {
    /// Makes one picture of what was drawn from an element of the pass on, where the views around ask for that.
    final func group(_ transition: ContentTransition, _ environment: EnvironmentValues, _ frame: CGRect, _ pass: inout RenderPass, from first: Int) {
        guard environment.contentTransitionAddsDrawingGroup, transition != .identity, pass.elements.count > first else { return }
        var elements = Array(pass.elements[first...])
        pass.elements.removeSubrange(first...)
        for index in elements.indices { elements[index].move(by: CGPoint(x: -frame.minX, y: -frame.minY)) }
        pass.add(elementID("content"), "view", frame, ["isolated": .bool(true)]) { $0.elements = elements }
    }
}

/// Watches what a text or a symbol draws. Where that becomes something else in an animated change, the old stays until it has gone.
@MainActor final class ContentChange {
    private unowned let graph: ViewGraph
    /// What was drawn last, and those elements, under the names that they have by now.
    private var last: (content: AnyHashable, elements: [Element], layers: [SymbolLayer])?
    private var ids: [UInt32: UInt32] = [:], used: Set<UInt32> = []
    /// What is on its way out. A layout may be drawn more than once before it is shown: all of these begin what it changed.
    private struct Going { var element: Element; let number: Int }
    private var going: [Going] = []
    /// What comes with a change of this number, and how, by the names that the elements have.
    private var coming: (number: Int, ways: [UInt32: Way]) = (0, [:])
    /// How an element comes or goes.
    private struct Way {
        /// How large it is before it comes or when it is gone.
        var scale = 1.0
        /// Its lines are drawn, or taken away; else it fades.
        var isDrawn = false
        var transaction: Transaction
    }
    /// A line of text, letter by letter, and those of its letters that are on their way out.
    private struct Letter { let character: Character; let id: UInt32; var element: Element; let cameIn: Int? }
    private var letters: [Letter] = [], goingLetters: [Going] = [], grown: (number: Int, by: Double)?
    private var lineID: UInt32?
    private var lastValue: Double?, isDown = false

    init(_ graph: ViewGraph) { self.graph = graph }

    /// Told what was drawn from an element of the pass on; `content` says what it is of, however large. Of a symbol each element is one of
    /// its `layers`, where the transition is one of symbols.
    func follow(_ transition: ContentTransition, _ content: AnyHashable, _ pass: inout RenderPass, from first: Int, layers: [SymbolLayer]? = nil) {
        guard transition != .identity, !transition.isOfSymbols || layers != nil else {
            if last != nil { (last, ids, used, going, coming, letters, goingLetters, lineID) = (nil, [:], [], [], (0, [:]), [], [], nil) }
            return
        }
        switch transition.kind {
        case .numbers(let countsDown): isDown = countsDown
        case .number(let value):
            if let lastValue, value != lastValue { isDown = value < lastValue }
            lastValue = value
        case .symbols(let symbols):
            var elements = Array(pass.elements[first...])
            fade(&elements, content, layers ?? [], symbols)
            return pass.elements.replaceSubrange(first..., with: elements)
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

    /// What an element is called by now, which is its own name unless something else went by that.
    private func name(_ id: UInt32) -> UInt32 {
        if let known = ids[id] { return known }
        let name = used.insert(id).inserted ? id : graph.makeElementID()
        ids[id] = name
        return name
    }
    /// The new under other names, and what was there before.
    private func fade(_ elements: inout [Element], _ content: AnyHashable, _ layers: [SymbolLayer] = [], _ symbols: ContentTransition.Symbols? = nil) {
        if let last, last.content != content, let transaction = animated(elements.first?.transaction) {
            /// A layer begins a while after the one before.
            func way(_ index: Int, _ layers: [SymbolLayer], _ scale: Double?) -> Way {
                guard let symbols else { return Way(transaction: transaction) }
                var way = Way(scale: scale ?? 1, isDrawn: symbols.way.keepsShared && layers.indices.contains(index) && layers[index].role == .stroke, transaction: transaction)
                way.transaction.animation = transaction.animation.map { ($0.speed(symbols.rate)).delay(symbols.stagger * Double(index) / symbols.rate) }
                return way
            }
            // Which layer of the old symbol each new one is.
            var kept: [Int: Int] = [:]
            if symbols?.way.keepsShared == true {
                for (index, layer) in layers.enumerated() {
                    if let old = last.layers.indices.first(where: { last.layers[$0].name == layer.name && !kept.values.contains($0) }) { kept[index] = old }
                }
            }
            let stays = Set(kept.values)
            if symbols == nil || symbols!.way.goes != nil {
                for (index, element) in last.elements.enumerated() where !stays.contains(index) { going.append(leaving(element, way(index, last.layers, symbols?.way.goes))) }
            }
            let before = ids
            (ids, coming) = ([:], (graph.transactionNumber, [:]))
            for (index, element) in elements.enumerated() {
                if let old = kept[index] {
                    for inside in element.children { ids[inside.id] = before[inside.id] }
                    ids[element.id] = last.elements[old].id
                } else { coming.ways[name(element.id)] = way(index, layers, symbols?.way.comes) }
            }
        }
        func rename(_ element: inout Element) {
            element.id = name(element.id)
            for index in element.children.indices { rename(&element.children[index]) }
        }
        for index in elements.indices { rename(&elements[index]) }
        last = (content, elements, layers)
        if coming.number == graph.transactionNumber {
            for index in elements.indices { if let way = coming.ways[elements[index].id] { elements[index].come(way.scale, isDrawn: way.isDrawn, way.transaction) } }
        }
        elements.insert(contentsOf: shown(going), at: 0)
    }
    private func shown(_ going: [Going]) -> [Element] {
        going.map { one in
            var element = one.element
            if one.number != graph.transactionNumber { element.transaction = nil }
            return element
        }
    }
    private func leaving(_ old: Element, _ way: Way, by: CGFloat = 0) -> Going {
        var old = old, transaction = way.transaction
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
        old.go(way.scale, isDrawn: way.isDrawn, transaction)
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
            for index in old.indices where !stays.contains(index) { goingLetters.append(leaving(old[index].element, Way(transaction: transaction), by: way)) }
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
extension Element {
    private func times(_ name: String, _ scale: Double) -> AttributeValue { if case .number(let own)? = attributes[name] { .number(own * scale) } else { .number(scale) } }
    /// Comes smaller or larger than it is and fades in, or is drawn along its lines.
    fileprivate mutating func come(_ scale: Double, isDrawn: Bool, _ transaction: Transaction) {
        self.transaction = transaction
        if isDrawn { return draw(transaction) { $0.entering["strokeEnd"] = .number(0) } }
        entering["opacity"] = .number(0)
        if scale != 1 { for name in ["scaleX", "scaleY"] { entering[name] = times(name, scale) } }
    }
    fileprivate mutating func go(_ scale: Double, isDrawn: Bool, _ transaction: Transaction) {
        self.transaction = transaction
        if isDrawn { return draw(transaction) { $0.attributes["strokeEnd"] = .number(0) } }
        attributes["opacity"] = .number(0)
        if scale != 1 { for name in ["scaleX", "scaleY"] { attributes[name] = times(name, scale) } }
    }
    private mutating func draw(_ transaction: Transaction, _ change: (inout Element) -> Void) {
        for index in children.indices {
            children[index].transaction = transaction
            change(&children[index])
        }
    }
}
