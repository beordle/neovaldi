import Foundation

/// What is said of an element that the engine's own tree has no words for. The page that shows the tree to a screen reader is given it
/// beside the tree, and hands back what the user has done.
struct SpokenDetails {
    struct Note { let id, label, value: String; let isImportant: Bool }
    typealias Action = (name: String, perform: () -> Void)
    /// Things to do that are found together: a category of actions, or places to go to, which a screen reader calls a rotor.
    struct Group { let name: String, isRotor: Bool; var actions: [Action] }
    var level: Int?
    /// What else a voice may call it, the best first.
    var inputLabels: [String] = []
    var notes: [Note] = []
    /// Whether the keys and a voice stop at it, if that is not as its kind says.
    var responds: Bool?
    /// Where it is pressed, from its corner, and the box that it is said to take up, if that is another than its own.
    var point: CGPoint?, frame: CGRect?
    var activate: (() -> Void)?, escape: (() -> Void)?
    var actions: [Action] = [], groups: [Group] = []
    var adjust: ((AccessibilityAdjustmentDirection) -> Void)?
    var zoom: SpokenZoom?, scroll: SpokenScroll?
    /// Told when the focus comes and goes, and whether it is wanted here.
    var focus: [FocusLink] = []
    /// Whether it takes the focus only to hear the keys.
    var isKeyTarget = false
    var shortcut: (keys: KeyboardShortcut, perform: () -> Void)?
    /// What it is on the page, where the engine does not know it for a control.
    var role: String?
    /// The values of the chart that it is.
    var chart: ChartTable?
    /// What is read out as the user scrolls in here, and whether that waits for what is being read.
    var status: (text: String, waits: Bool)?
    var speech: [SpeechRun] = []
    var contentType: AccessibilityTextContentType?
    /// Whether fingers and keys go through to it, and if so how.
    var directTouch: AccessibilityDirectTouchOptions?
    var marks: Marks = []
    /// Where it can be lifted and let go of without a finger, and what does that.
    var dragPoints: [NamedPoint] = [], dropPoints: [NamedPoint] = []
    var drag: SpokenDrag?, drop: SpokenDrag?
    /// Which others it belongs with, and which elements those are: known when all are there.
    var links: [SpokenLink] = [], labels: [UInt32] = [], next: (element: UInt32, name: String)?
    /// The place that a screen reader is to be taken to now, if this is it.
    var goal: SpokenGoal.Goal?

    /// What else it is, which changes how the page goes about it.
    struct Marks: OptionSet {
        let rawValue: Int
        /// Looks for what is typed; tells how things are, when the app comes; is not to be talked into once it was pressed; goes on to the next page once it was read.
        static let searches = Marks(rawValue: 1), sumsUp = Marks(rawValue: 2), isHeard = Marks(rawValue: 4), turnsPage = Marks(rawValue: 8)
    }

    var isEmpty: Bool {
        guard level == nil, inputLabels.isEmpty, notes.isEmpty, responds == nil, point == nil, frame == nil, focus.isEmpty, !isKeyTarget, role == nil, chart == nil, status == nil, speech.isEmpty else { return false }
        guard contentType == nil, directTouch == nil, marks.isEmpty, links.isEmpty, dragPoints.isEmpty, dropPoints.isEmpty, goal == nil else { return false }
        return activate == nil && escape == nil && actions.isEmpty && groups.isEmpty && adjust == nil && zoom == nil && scroll == nil && shortcut == nil && drag == nil && drop == nil
    }
    var isMoreThanDrag: Bool {
        var rest = self
        (rest.drag, rest.drop, rest.dragPoints, rest.dropPoints, rest.status) = (nil, nil, [], [], nil)
        return !rest.isEmpty
    }
    /// What cannot be used can still be read.
    mutating func goOutOfUse() {
        (activate, escape, adjust, shortcut, zoom, scroll, drag, drop) = (nil, nil, nil, nil, nil, nil, nil, nil)
        actions = []
        groups.removeAll { !$0.isRotor }
    }
    /// Goes on to an element in the one that it was said of.
    mutating func goInside(_ element: Element) {
        guard point != nil || frame != nil, case .number(let left)? = element.attributes["left"], case .number(let top)? = element.attributes["top"] else { return }
        point = point.map { CGPoint(x: $0.x - left, y: $0.y - top) }
        frame = frame?.offsetBy(dx: -left, dy: -top)
    }
    /// More of the same view, said farther out.
    mutating func add(_ other: SpokenDetails) {
        level = other.level ?? level
        if !other.inputLabels.isEmpty { inputLabels = other.inputLabels }
        notes = notes.filter { note in !other.notes.contains { $0.id == note.id } } + other.notes
        (responds, point, frame) = (other.responds ?? responds, other.point ?? point, other.frame ?? frame)
        (activate, escape, adjust) = (other.activate ?? activate, other.escape ?? escape, other.adjust ?? adjust)
        (zoom, scroll, status) = (other.zoom ?? zoom, other.scroll ?? scroll, other.status ?? status)
        actions += other.actions
        for group in other.groups {
            // Those of one category are one, and a rotor takes the place of one by its name.
            if let index = groups.firstIndex(where: { $0.name == group.name && $0.isRotor == group.isRotor }) {
                if group.isRotor { groups[index] = group } else { groups[index].actions += group.actions }
            } else { groups.append(group) }
        }
        focus += other.focus
        isKeyTarget = isKeyTarget || other.isKeyTarget
        (shortcut, role, chart) = (shortcut ?? other.shortcut, role ?? other.role, other.chart ?? chart)
        if !other.speech.isEmpty { speech = other.speech }
        (contentType, directTouch) = (other.contentType ?? contentType, other.directTouch ?? directTouch)
        marks.formUnion(other.marks)
        dragPoints.take(other.dragPoints)
        dropPoints.take(other.dropPoints)
        (drag, drop, goal) = (drag ?? other.drag, drop ?? other.drop, other.goal ?? goal)
        links += other.links
    }

    /// What it can have done to it by a name, in the order in which the page counts them: first those under no other name.
    var all: [Action] { loose + groups.flatMap(\.actions) }
    private var loose: [Action] {
        actions + (zoom?.actions ?? []) + (scroll?.actions ?? []) + (drag?.actions(at: dragPoints) ?? []) + (drop?.actions(at: dropPoints) ?? [])
    }

    /// As the page reads it (`valdi_glass/web/page_accessibility.mjs`); nil where there is nothing to say.
    var json: String? {
        guard !isEmpty || !labels.isEmpty || next != nil else { return nil }
        var parts: [String: Any] = [:]
        if let level { parts["level"] = level }
        if !inputLabels.isEmpty { parts["inputLabels"] = inputLabels }
        for (name, isImportant) in [("notes", false), ("important", true)] {
            let notes = notes.filter { $0.isImportant == isImportant }
            if !notes.isEmpty { parts[name] = notes.map { [$0.label, $0.value] } }
        }
        if let responds { parts["responds"] = responds }
        if let point { parts["point"] = [Double(point.x), Double(point.y)] }
        if let frame { parts["frame"] = [frame.minX, frame.minY, frame.width, frame.height].map { Double($0) } }
        let loose = loose
        if !loose.isEmpty { parts["actions"] = loose.map(\.name) }
        let groups = groups.filter { !$0.actions.isEmpty }
        if !groups.isEmpty { parts["groups"] = groups.map { ["name": $0.name, "isRotor": $0.isRotor, "actions": $0.actions.map(\.name)] as [String: Any] } }
        let facts = [
            ("activates", activate != nil), ("adjusts", adjust != nil), ("tellsFocus", focus.contains(where: \.isAskedFor)), ("focused", focus.contains(where: \.isFocused)), ("hearsKeys", isKeyTarget),
            ("zooms", zoom != nil), ("scrolls", scroll != nil), ("searches", marks.contains(.searches)), ("sumsUp", marks.contains(.sumsUp)), ("isHeard", marks.contains(.isHeard) || directTouch?.contains(.silentOnTouch) == true),
        ]
        for (name, isThere) in facts where isThere { parts[name] = true }
        // The number of the action that does that.
        if marks.contains(.turnsPage), let scroll { parts["turnsPage"] = actions.count + (zoom?.actions.count ?? 0) + scroll.actions.count - 1 }
        if let role { parts["role"] = role }
        if let shortcut { parts["shortcut"] = shortcut.keys.ariaName }
        if let status { parts["status"] = status.waits ? ["text": status.text, "waits": true] : ["text": status.text] as [String: Any] }
        if !speech.isEmpty { parts["speech"] = speech.map(\.parts) }
        if let contentType { parts["contentType"] = contentType.name }
        if let directTouch { parts["directTouch"] = directTouch.contains(.requiresActivation) ? "activated" : "always" }
        if !labels.isEmpty { parts["labels"] = labels.map { Int($0) } }
        if let next { parts["next"] = ["element": Int(next.element), "name": next.name] as [String: Any] }
        if let goal {
            parts["arrival"] = goal.number
            if let range = goal.range { parts["selects"] = [range.lowerBound, range.upperBound] }
        }
        // The points of a chart are written once, and not each time that something else about it is.
        guard !parts.isEmpty, let rest = Self.json(parts) else { return chart.map { "{\"chart\":\($0.json)}" } }
        return chart.map { "{\"chart\":\($0.json),\(rest.dropFirst())" } ?? rest
    }
    static func json(_ parts: [String: Any]) -> String? {
        (try? JSONSerialization.data(withJSONObject: parts, options: [.sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) }
    }
}

/// What is done to an element by its name, and not by a touch.
public enum AccessibilityRequest: Int32, Sendable { case activate, escape, increment, decrement, named, zoom, scroll }

extension Locale {
    /// A word of this library's own, for the reader's language.
    func word(_ chinese: String, _ english: String) -> String { identifier.hasPrefix("zh") ? chinese : english }
}

// MARK: Zoom and scroll

/// Makes something larger and smaller about a point.
struct SpokenZoom {
    let isChinese: Bool
    let perform: (AccessibilityZoomGestureAction.Direction) -> Void
    var actions: [SpokenDetails.Action] {
        [(isChinese ? "放大" : "Zoom In", { perform(.zoomIn) }), (isChinese ? "缩小" : "Zoom Out", { perform(.zoomOut) })]
    }
}
struct SpokenScroll {
    let isChinese: Bool
    let perform: (Edge) -> Void
    /// In the order of the numbers of the edges.
    var actions: [SpokenDetails.Action] {
        zip(Edge.allCases, isChinese ? ["向上滚动", "向前滚动", "向下滚动", "向后滚动"] : ["Scroll Up", "Scroll Back", "Scroll Down", "Scroll Forward"]).map { edge, name in (name, { perform(edge) }) }
    }
}

// MARK: Drag and drop

struct NamedPoint { let point: UnitPoint, name: String }
extension [NamedPoint] {
    /// The one said last of those by one name counts.
    mutating func take(_ others: [NamedPoint]) { self = filter { mine in !others.contains { $0.name == mine.name } } + others }
}
/// Lifts something without a finger, or lets go of it.
struct SpokenDrag {
    /// What that is called where the app gives no point a name.
    let name: String
    /// Whether there is one thing to do, wherever that is.
    var isOne = false
    let perform: (UnitPoint) -> Void
    func actions(at points: [NamedPoint]) -> [SpokenDetails.Action] {
        points.isEmpty || isOne ? [(name, { perform(.center) })] : points.map { point in (point.name, { perform(point.point) }) }
    }
}

// MARK: Other elements

/// Something that several elements share, by which they are found together.
struct SpokenLink {
    enum Kind: Hashable { case label, content, group }
    let kind: Kind
    let key: SpokenGoal.Place
}

/// Where a screen reader is being taken to.
@MainActor final class SpokenGoal {
    /// What an app names a view by: the identity it has among others, a name in a namespace, or the view that something is said of.
    enum Place: Hashable, @unchecked Sendable { case identity(AnyHashable), name(AnyHashable, Namespace.ID), view(ObjectIdentifier) }
    /// `range` is the part of its text that is meant, as a browser counts characters.
    struct Goal { let number: Int, place: Place; let range: Range<Int>? }
    private(set) var now: Goal?
    private var last = 0
    /// Whether the page was told where that is.
    private var isFound = false
    /// Whether all was done to bring it in sight. Whoever goes elsewhere from then on no longer waits for it.
    private var isAsked = false
    /// The scroll views of the window, as they were laid out last.
    var scrolls: [ScrollReader.Entry] = []

    /// Takes it there, once the views show what `prepare` changed. Of what is not made yet, a scroll view may know where it will be.
    func go(to place: Place, _ range: Range<Int>?, _ graph: ViewGraph) {
        last += 1
        (now, isFound, isAsked) = (Goal(number: last, place: place, range: range), false, false)
        graph.invalidateLayout()
        graph.afterUpdate { [weak self] in
            guard let self, now?.place == place else { return }
            let id: AnyHashable = if case .identity(let id) = place { id } else { AnyHashable(place) }
            isAsked = true
            _ = scrolls.contains { $0.scroll?.scroll(to: id, nil) == true }
        }
        graph.backend.requestUpdate()
    }
    func found() { isFound = true }
    /// The user is somewhere now: there, or where they went from there. What is heard before the page knew of the place is of the one before.
    func arrive() { if isFound || isAsked { now = nil } }
}
extension ModifierItem {
    /// Has the first thing in what was just drawn taken for the goal, if that is this place.
    func draw(_ place: SpokenGoal.Place, _ frame: CGRect, _ pass: inout RenderPass, _ draw: (inout RenderPass) -> Void) {
        let first = pass.elements.count
        draw(&pass)
        guard let goal = graph.spokenGoal.now, goal.place == place else { return }
        if case .identity = place {} else if let scroll = pass.scroll { scroll.places.places[AnyHashable(place)] = scroll.coordinates.outside(frame) }
        for index in pass.elements.indices[first...] where pass.elements[index].take(goal) { return graph.spokenGoal.found() }
    }
}
