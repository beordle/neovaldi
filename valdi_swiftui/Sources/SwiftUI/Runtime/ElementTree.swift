import Foundation

/// The elements that the engine has, and how to bring them to what a layout wants.
///
/// The engine runs most animations itself. Those that it knows nothing of (that repeat, wait, follow another curve, or move what it
/// does not) are run here, an attribute at a time.
@MainActor final class ElementTree: FrameFollower {
    private struct Live {
        var elementClass: String
        var attributes: [String: AttributeValue]
        var children: [UInt32] = []
        var parent: UInt32?
        /// Whether the engine knows that something in it goes beyond it.
        var isExceeded = false
    }
    private var live: [UInt32: Live] = [:]
    private var handlers: [UInt32: [String: Element.Handler]] = [:]
    private var root: UInt32?

    /// An attribute on its way.
    private struct Move {
        var motion: Motion<Numbers>
        /// Whether the engine moves it, and this only knows where it is by now.
        var isEngines: Bool
        /// What kind of value the numbers are.
        var form: AttributeValue
        /// The largest number that it comes from or goes to on its way.
        var most = 0.0
    }
    private var moves: [UInt32: [String: Move]] = [:]
    /// How fast attributes change under a finger, for the animation that follows.
    private struct Track { var numbers: Numbers, time: Double, velocity: Numbers }
    private var tracks: [UInt32: [String: Track]] = [:]

    /// What the elements were laid out from, and what of it a screen reader and the keys come to.
    private(set) var wanted: Element?
    private var details: [UInt32: SpokenDetails] = [:]
    private var keyHearers: [UInt32: (KeyPress) -> KeyPress.Result] = [:]
    private var wheelHearers: [UInt32: (CGPoint, CGSize) -> Void] = [:]
    private var told: [UInt32: String] = [:]
    func details(of element: UInt32) -> SpokenDetails? { details[element] }
    /// The element and those around it, from the inside out.
    private func around(_ element: UInt32) -> [UInt32] { Array(sequence(first: element) { [live] in live[$0]?.parent }) }
    func escape(from element: UInt32) -> (() -> Void)? { around(element).lazy.compactMap { self.details[$0]?.escape }.first }
    func hears(_ press: KeyPress, in element: UInt32) -> Bool { around(element).contains { keyHearers[$0]?(press) == .handled } }
    /// Those of them that hear of a pointer.
    func hoverers(around element: UInt32) -> [UInt32] { around(element).filter { handlers[$0]?["onHoverChange"] != nil } }
    /// The innermost of these that has a use for a wheel.
    func wheelHearer(among elements: Set<UInt32>) -> ((CGPoint, CGSize) -> Void)? {
        elements.filter { wheelHearers[$0] != nil }.max { around($0).count < around($1).count }.flatMap { wheelHearers[$0] }
    }
    func isPressed(_ element: UInt32) -> Bool {
        let category = live[element]?.attributes["accessibilityCategory"]
        return category == .string("button") || category == .string("link") || category == .string("checkbox")
    }
    /// Those that belong with others, and those whose words are to be read in a way of their own, as they are read.
    private var linked: [(element: UInt32, links: [SpokenLink], name: String)] = [], spokenFor: [UInt32] = []
    /// Has each know those that it belongs with. That can be said when all of them are there.
    private func relate(_ locale: Locale) {
        var shared: [SpokenGoal.Place: [(element: UInt32, kind: SpokenLink.Kind, name: String)]] = [:]
        for (element, links, name) in linked { for link in links { shared[link.key, default: []].append((element, link.kind, name)) } }
        for (element, links, _) in linked {
            for link in links {
                let others = shared[link.key]!
                switch link.kind {
                case .content: details[element]!.labels += others.filter { $0.kind == .label }.map(\.element)
                case .group:
                    // From one to the next, and from the last to the first.
                    let group = others.filter { $0.kind == .group }, index = group.firstIndex { $0.element == element }!
                    let next = group[(index + 1) % group.count]
                    if group.count > 1 { details[element]!.next = (next.element, locale.word("前往", "Go to") + (next.name.isEmpty ? "" : locale.word("“\(next.name)”", " \(next.name)"))) }
                case .label: break
                }
            }
        }
        // A control is read by the text in it.
        for text in spokenFor {
            guard let control = around(text).dropFirst().first(where: { live[$0]?.attributes["accessibilityCategory"] != nil }), details[control]?.speech.isEmpty ?? true else { continue }
            let words = live[text]?.attributes["accessibilityLabel"] ?? live[text]?.attributes["value"]
            if words == live[control]?.attributes["accessibilityLabel"] { details[control, default: SpokenDetails()].speech = details[text]!.speech }
        }
    }
    /// What there is newly to say of the elements beside their attributes.
    func newDetails(_ locale: Locale) -> [(element: UInt32, details: String?)] {
        relate(locale)
        let now = details.compactMapValues(\.json)
        defer { told = now }
        return Set(now.keys).union(told.keys).sorted().filter { now[$0] != told[$0] }.map { ($0, now[$0]) }
    }

    /// The user typed: that is what the engine has in the field, whatever it was given last.
    func typed(_ text: String, in element: UInt32) { if live[element]?.attributes["value"] != nil { live[element]!.attributes["value"] = .string(text) } }
    func handler(_ element: UInt32, _ name: String) -> Element.Handler? { handlers[element]?[name] }

    private struct Change { let id: UInt32, name: String, old, value: AttributeValue?, transaction: Transaction? }

    /// The edits from what is there to `wanted`; empty when it is there already.
    func edits(to wanted: Element, _ environment: EnvironmentValues, at now: Double) -> [UInt8] {
        var writer = EditWriter()
        var wantedHandlers: [UInt32: [String: Element.Handler]] = [:]
        var changed: [Change] = []
        (self.wanted, details, keyHearers, wheelHearers, linked, spokenFor) = (wanted, [:], [:], [:], [], [])

        // New elements come whole, before anything moves: they have no old place to move from.
        func visit(_ element: Element) {
            assert(wantedHandlers[element.id] == nil, "Two elements of one identity")
            wantedHandlers[element.id] = element.handlers
            if element.hasDetails {
                details[element.id] = element.details
                if !element.details.links.isEmpty { linked.append((element.id, element.details.links, element.controlName ?? "")) }
                if !element.details.speech.isEmpty { spokenFor.append(element.id) }
            }
            if let hears = element.hearsKey { keyHearers[element.id] = hears }
            if let hears = element.hearsWheel { wheelHearers[element.id] = hears }
            if let old = live[element.id] {
                precondition(old.elementClass == element.elementClass, "An element does not change its class")
                let before = grown(element, old.attributes, at: now, &writer)
                func change(_ name: String, _ value: AttributeValue?) {
                    changed.append(Change(id: element.id, name: name, old: before[name], value: value, transaction: element.transaction))
                }
                for (name, value) in element.attributes where before[name] != value { change(name, value) }
                for name in before.keys where element.attributes[name] == nil { change(name, nil) }
                live[element.id]!.attributes = element.attributes
            } else {
                writer.create(element.id, element.elementClass)
                var first = element.attributes
                if element.transaction?.animation != nil {
                    first.merge(element.entering) { $1 }
                    for (name, value) in element.entering {
                        changed.append(Change(id: element.id, name: name, old: value, value: element.attributes[name], transaction: element.transaction))
                    }
                }
                for (name, value) in first.sorted(by: { $0.key < $1.key }) { writer.attribute(element.id, name, value) }
                live[element.id] = Live(elementClass: element.elementClass, attributes: element.attributes)
            }
            element.children.forEach(visit)
        }
        visit(wanted)

        // The engine only draws of an element what is in sight, and takes it for as large as its frame. A view may go beyond the one that it is in.
        @discardableResult func arrange(_ element: Element) -> CGRect {
            let own = element.size
            var reach = CGRect(origin: .zero, size: own)
            for (index, child) in element.children.enumerated() {
                let there = live[element.id]!.children
                if index >= there.count || there[index] != child.id {
                    if let parent = live[child.id]!.parent { live[parent]!.children.removeAll { $0 == child.id } }
                    writer.move(child.id, to: element.id, at: index)
                    live[element.id]!.children.insert(child.id, at: index)
                    live[child.id]!.parent = element.id
                }
                reach = reach.union(arrange(child))
            }
            if element.elementClass == "scroll" || element.attributes["slowClipping"] == .bool(true) { reach = CGRect(origin: .zero, size: own) }
            let isExceeded = reach.minX < -0.5 || reach.minY < -0.5 || reach.maxX > own.width + 0.5 || reach.maxY > own.height + 0.5
            if live[element.id]!.isExceeded != isExceeded {
                live[element.id]!.isExceeded = isExceeded
                writer.attribute(element.id, "extendViewportWithChildren", isExceeded ? .bool(true) : nil)
            }
            return element.around(reach)
        }
        if root != wanted.id { writer.setRoot(wanted.id) }
        root = wanted.id
        arrange(wanted)

        let gone = live.keys.filter { wantedHandlers[$0] == nil }.sorted()
        for id in gone {
            if let parent = live[id]!.parent { live[parent]?.children.removeAll { $0 == id } }
        }
        for id in gone {
            writer.destroy(id)
            live[id] = nil
            tracks[id] = nil
            for name in moves[id]?.keys ?? [:].keys { moves[id]![name]!.motion.stop() }
            moves[id] = nil
        }
        handlers = wantedHandlers

        changed.sort { ($0.id, $0.name) < ($1.id, $1.name) }
        // Together what moves in the same way: the engine takes one animation at a time.
        let withPath = Set(changed.lazy.filter { $0.name == "path" }.map(\.id)).union(moves.lazy.filter { $1["path"] != nil }.map(\.key))
        var groups: [(animation: EngineAnimation, changes: [Change])] = []
        for change in changed {
            guard let form = move(change, environment, at: now, isWithPath: withPath.contains(change.id), &writer) else { continue }
            if let index = groups.firstIndex(where: { $0.animation == form }) { groups[index].changes.append(change) } else { groups.append((form, [change])) }
        }
        for (animation, changes) in groups {
            writer.beginAnimation(animation)
            for change in changes { writer.attribute(change.id, change.name, change.value) }
            writer.endAnimation()
        }
        return writer.bytes
    }

    /// Gives an element whose content is of another size its new size at once, but drawn as large as it was, where it was: a label
    /// cannot be anything between two fonts. Returns the attributes that it goes on from.
    private func grown(_ element: Element, _ old: [String: AttributeValue], at now: Double, _ writer: inout EditWriter) -> [String: AttributeValue] {
        guard let growth = element.growth else { return old }
        func there(_ name: String) -> Double {
            if var move = moves[element.id]?[name] { return move.motion.value(at: now).values[0] }
            if case .number(let value)? = old[name] { return value }
            return 0
        }
        var before = old
        for (place, size) in [("left", "width"), ("top", "height")] {
            guard case .number(let new)? = element.attributes[size] else { continue }
            before[place] = .number(there(place) + (there(size) - new) / 2)
            before[size] = .number(new)
        }
        for name in ["scaleX", "scaleY"] { before[name] = .number(there(name) * growth) }
        for name in ["left", "top", "width", "height", "scaleX", "scaleY"] {
            jump(element.id, name, to: before[name], &writer)
        }
        return before
    }
    /// Is there at once, and does not go on to where it was going.
    private func jump(_ id: UInt32, _ name: String, to value: AttributeValue?, _ writer: inout EditWriter) {
        if var there = moves[id]?[name] {
            moves[id]![name] = nil
            there.motion.stop()
        }
        writer.attribute(id, name, value)
    }

    /// Starts what a change asks for. Returns the animation that the engine is to run for it, if it is to.
    private func move(_ change: Change, _ environment: EnvironmentValues, at now: Double, isWithPath: Bool, _ writer: inout EditWriter) -> EngineAnimation? {
        let (id, name, value) = (change.id, change.name, change.value)
        guard let transaction = change.transaction, let animation = transaction.animation else {
            jump(id, name, to: value, &writer)
            if change.transaction?.tracksVelocity == true { track(change, at: now) } else { tracks[id]?[name] = nil }
            return nil
        }
        let form = animation.plan?.engineForm
        guard let ends = AttributeValue.ends(name, change.old, value) else {
            // Nothing lies between the two.
            jump(id, name, to: value, &writer)
            tracks[id]?[name] = nil
            return nil
        }
        let there = moves[id]?[name]
        var velocity: Numbers?
        if let track = tracks[id]?.removeValue(forKey: name), now - track.time < 0.1, track.velocity.magnitudeSquared > 1, animation.base is SpringAnimation { velocity = track.velocity }
        // The engine begins from where a value is, but from rest: what is already moving here goes on here, and with a path, which
        // always moves here, the place that it is drawn in.
        let isEngines = form != nil && !isWithPath && there?.isEngines != false && velocity == nil && AttributeValue.engines.contains(name)
        var move = there ?? Move(motion: Motion(ends.from), isEngines: true, form: ends.form)
        move.form = ends.form
        move.most = max(move.most, abs(ends.from.values.first ?? 0), abs(ends.to.values.first ?? 0))
        if !isEngines, there?.isEngines == true { writer.attribute(id, name, ends.form.with(move.motion.value(at: now))) }
        move.isEngines = isEngines
        move.motion.move(to: ends.to, transaction, animation, environment, at: now, velocity: velocity)
        moves[id, default: [:]][name] = move
        return isEngines ? form : nil
    }

    private func track(_ change: Change, at now: Double) {
        guard let ends = AttributeValue.ends(change.name, change.old, change.value), change.name != "path" else { return }
        let last = tracks[change.id]?[change.name]
        let passed = now - (last?.time ?? now)
        // Two moves within a frame are one.
        guard passed > 0.001 else {
            tracks[change.id, default: [:]][change.name] = Track(numbers: ends.to, time: now, velocity: last?.velocity ?? .zero)
            return
        }
        let speed = (ends.to - last!.numbers).scaled(by: 1 / passed)
        let velocity = passed > 0.1 ? speed : speed.scaled(by: 0.7) + last!.velocity.scaled(by: 0.3)
        tracks[change.id]![change.name] = Track(numbers: ends.to, time: now, velocity: velocity)
    }

    /// How many times larger than laid out each picture is seen, by its number, once `edits(to:)` brought `wanted` here: on its way to
    /// another size, as in the largest of the two. A picture that several elements show is as large as in the largest of them.
    func magnifications(in wanted: Element) -> [UInt32: Double] {
        var made: [UInt32: Double] = [:]
        func visit(_ element: Element, _ around: Double) {
            let times = around * (["scaleX", "scaleY"].map { name in
                if let move = moves[element.id]?[name] { return move.most }
                if case .number(let value)? = element.attributes[name] { return abs(value) }
                return 1
            }.max()!)
            if case .number(let picture)? = element.attributes["externalTextureId"] { made[UInt32(picture)] = max(made[UInt32(picture)] ?? 1, times) }
            element.children.forEach { visit($0, times) }
        }
        visit(wanted, 1)
        return made
    }

    // MARK: From frame to frame

    func frame(at time: Double) -> Bool { isMoving }
    var isMoving: Bool { moves.values.contains { $0.values.contains { !$0.isEngines } } }
    var isEndless: Bool { !moves.values.contains { $0.values.contains { !$0.isEngines && !$0.motion.isEndless } } }
    /// When an animation of the engine's is over that something waits for.
    var due: Double? { moves.values.compactMap { $0.values.compactMap { $0.isEngines ? $0.motion.due : nil }.min() }.min() }

    /// What is to be drawn at this moment of the animations that run here.
    func moves(at now: Double) -> [UInt8] {
        var writer = EditWriter()
        for id in moves.keys.sorted() {
            for name in moves[id]!.keys.sorted() {
                var move = moves[id]![name]!
                if move.isEngines {
                    guard now >= min(move.motion.end, move.motion.due ?? .infinity) else { continue }
                    _ = move.motion.value(at: now)
                    moves[id]![name] = move.motion.isMoving ? move : nil
                    continue
                }
                let numbers = move.motion.value(at: now)
                writer.attribute(id, name, move.motion.isMoving ? move.form.with(numbers) : live[id]!.attributes[name])
                moves[id]![name] = move.motion.isMoving ? move : nil
            }
            if moves[id]!.isEmpty { moves[id] = nil }
        }
        return writer.bytes
    }
}

extension AttributeValue {
    /// What an attribute is that is not there, for those where that is a number.
    private static let resting: [String: Double] = ["opacity": 1, "scaleX": 1, "scaleY": 1, "translationX": 0, "translationY": 0, "rotation": 0, "strokeStart": 0, "strokeEnd": 1, "borderRadius": 0, "contentBlur": 0]

    /// What the engine moves by itself.
    fileprivate static let engines: Set = ["left", "top", "width", "height", "opacity", "translationX", "translationY", "scaleX", "scaleY", "rotation", "background", "backgroundColor",
                                           "borderRadius", "borderWidth", "borderColor", "strokeWidth", "strokeColor", "fillColor", "strokeStart", "strokeEnd", "contentBlur"]

    /// Both ends of a change as numbers, where there is something in between, and how to make a value of such numbers.
    fileprivate static func ends(_ name: String, _ old: AttributeValue?, _ new: AttributeValue?) -> (from: Numbers, to: Numbers, form: AttributeValue)? {
        guard engines.contains(name) || name == "path" || name == "color" else { return nil }
        let rest = resting[name].map { AttributeValue.number($0) }
        guard let old = old ?? rest, let new = new ?? rest else { return nil }
        switch (old, new) {
        case (.number(let a), .number(let b)): return (Numbers(values: [a]), Numbers(values: [b]), new)
        case (.numbers(let a), .numbers(let b)): return name == "path" && Path.haveSameSteps(a, b) ? (Numbers(values: a), Numbers(values: b), new) : nil
        case (.outline(let a, let from), .outline(let b, let to)):
            return Path.haveSameSteps(a, b) ? (Numbers(values: a + [Double(from.lineWidth)]), Numbers(values: b + [Double(to.lineWidth)]), new) : nil
        case (.string(let a), .string(let b)):
            guard let from = color(a), let to = color(b) else { return nil }
            return (Numbers(values: from), Numbers(values: to), new)
        default: return nil
        }
    }
    private static func color(_ css: String) -> [Double]? {
        guard css.hasPrefix("rgba("), css.hasSuffix(")") else { return nil }
        let parts = css.dropFirst(5).dropLast().split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        return parts.count == 4 ? parts : nil
    }
    fileprivate func with(_ numbers: Numbers) -> AttributeValue {
        switch self {
        case .number: return .number(numbers.values[0])
        case .numbers: return .numbers(numbers.values)
        case .outline(_, var style):
            style.lineWidth = max(CGFloat(numbers.values.last!), 0)
            return .outline(Array(numbers.values.dropLast()), style)
        case .string:
            func byte(_ index: Int) -> Int { Int(min(max(numbers.values[index], 0), 255).rounded()) }
            return .string("rgba(\(byte(0)), \(byte(1)), \(byte(2)), \((min(max(numbers.values[3], 0), 1) * 1000).rounded() / 1000))")
        default: return self
        }
    }
}
extension Path {
    /// Whether two paths, as numbers, are made in the same way, so that what lies between them is a path as well.
    static func haveSameSteps(_ a: [Double], _ b: [Double]) -> Bool {
        guard a.count == b.count else { return false }
        let lengths = [0, 2, 2, 4, 6, 6, 5, 0]
        var at = 3
        while at < a.count {
            guard a[at] == b[at], lengths.indices.contains(Int(a[at])) else { return false }
            at += 1 + lengths[Int(a[at])]
        }
        return true
    }
}
