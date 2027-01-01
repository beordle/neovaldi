import Foundation
import Testing
@testable import SwiftUI

/// The engine as a test needs it: it carries the edits out on a plain tree, and refuses what NeoValdi refuses.
@MainActor final class RecordingBackend: ElementBackend {
    final class Node {
        let id: UInt32, name: String
        var attributes: [String: Any] = [:]
        var children: [Node] = []
        /// What was said of it beside its attributes.
        var details: String?
        weak var parent: Node?
        init(_ id: UInt32, _ name: String) { self.id = id; self.name = name }
        /// What was set without an animation: where one began.
        var start: [String: Any] = [:]
        func number(_ name: String) -> CGFloat { CGFloat(attributes[name] as? Double ?? 0) }
        var frame: CGRect { CGRect(x: number("left"), y: number("top"), width: number("width"), height: number("height")) }
        /// Where it lies in the root.
        var place: CGRect {
            guard let parent else { return frame }
            // `left` counts from where a line begins.
            let around = parent.place, x = parent.isRightToLeft ? around.width - frame.maxX : frame.minX
            return CGRect(x: around.minX + x, y: around.minY + frame.minY, width: frame.width, height: frame.height)
        }
        /// Whether the engine tells a screen reader of it: not of what is ignored, and not of what is transparent unless its navigation is given.
        var isRead: Bool {
            var node = Optional(self)
            while let one = node {
                let navigation = one.attributes["accessibilityNavigation"] as? String
                if navigation == "ignored" || navigation == nil && (one.attributes["opacity"] as? Double).map({ $0 <= 0 }) ?? false { return false }
                // What is in one that is read as a whole is not read by itself.
                if one !== self, navigation == "leaf" { return false }
                node = one.parent
            }
            return true
        }
        var isRightToLeft: Bool { (attributes["direction"] as? String).map { $0 == "rtl" } ?? parent?.isRightToLeft ?? false }
        var all: [Node] { [self] + children.flatMap(\.all) }
    }
    private(set) var nodes: [UInt32: Node] = [:]
    private(set) var root: Node?
    private(set) var updatesAsked = 0
    /// The attributes changed within an animation by the last batch, and what the last batch made and took away.
    private(set) var animated: [String] = []
    /// The same of all updates since it was emptied.
    var allAnimated: [String] = []
    /// Where the elements were when their animations began.
    var firstFrames: [CGRect] {
        nodes.values.map { node in
            func number(_ name: String) -> CGFloat { CGFloat(node.start[name] as? Double ?? 0) }
            return CGRect(x: number("left"), y: number("top"), width: number("width"), height: number("height"))
        }
    }
    private(set) var created = 0, destroyed = 0, moved = 0, changed = 0
    private(set) var batches = 0, measures = 0

    func requestUpdate() { updatesAsked += 1 }
    private(set) var openedURLs: [URL] = []
    func openURL(_ url: URL) { openedURLs.append(url) }
    private(set) var describedFields: [String] = []
    func describeField(_ purpose: String) { describedFields.append(purpose) }
    /// What was asked for, and how the user answers.
    private(set) var asked: [(extensions: [String], allowsMultiple: Bool, answer: ([URL]) -> Void)] = []
    func chooseFiles(extensions: [String], allowsMultiple: Bool, place: [String: String], completion: @escaping ([URL]) -> Void) { asked.append((extensions, allowsMultiple, completion)); places.append(place) }
    private(set) var places: [[String: String]] = []
    private(set) var handedOver: [(name: String, content: String, shares: Bool)] = []
    func handOver(_ file: URL, shares: Bool) { handedOver.append((file.lastPathComponent, (try? String(contentsOf: file, encoding: .utf8)) ?? "", shares)) }

    /// What was said of an element beside its attributes.
    private(set) var details: [UInt32: String] = [:]
    func describe(_ element: UInt32, _ details: String?) {
        self.details[element] = details
        nodes[element]?.details = details
    }

    /// Every character is half as wide as the font is high, and wraps at any character.
    func measureText(_ text: String, font: String, maxWidth: CGFloat?, maxLines: Int, letterSpacing: CGFloat) -> TextMeasure {
        measures += 1
        let size = CGFloat(Double(font.split(separator: " ").last!)!)
        // A word that is not parted has one line, as wide as its place at the most.
        if text.contains("%"), let maxWidth { return TextMeasure(size: CGSize(width: min(CGFloat(text.count) * size / 2, maxWidth), height: size), baseline: size * 0.8) }
        let perLine = max(1, Int((maxWidth ?? 1e9) / (size / 2)))
        var lines = max(1, (text.count + perLine - 1) / perLine)
        if maxLines > 0 { lines = min(lines, maxLines) }
        return TextMeasure(size: CGSize(width: CGFloat(min(text.count, perLine)) * size / 2, height: CGFloat(lines) * size), baseline: size * 0.8)
    }

    func submit(_ edits: [UInt8]) {
        var at = 0
        func bytes(_ count: Int) -> ArraySlice<UInt8> { defer { at += count }; return edits[at..<at + count] }
        func u32() -> UInt32 { bytes(4).reversed().reduce(0) { $0 << 8 | UInt32($1) } }
        func double() -> Double { Double(bitPattern: bytes(8).reversed().reduce(0) { $0 << 8 | UInt64($1) }) }
        func string() -> String { String(decoding: bytes(Int(u32())), as: UTF8.self) }
        batches += 1
        (created, destroyed, moved, changed, animated) = (0, 0, 0, 0, [])
        var isAnimating = false
        while at < edits.count {
            switch bytes(1).first! {
            case 1:
                let id = u32()
                precondition(nodes[id] == nil, "Created twice")
                nodes[id] = Node(id, string())
                created += 1
            case 2:
                let node = nodes.removeValue(forKey: u32())!
                node.parent?.children.removeAll { $0 === node }
                destroyed += 1
            case 3: root = nodes[u32()]!
            case 4:
                let node = nodes[u32()]!, parent = nodes[u32()]!, index = Int(u32())
                node.parent?.children.removeAll { $0 === node }
                precondition(index <= parent.children.count, "Out of bounds")
                parent.children.insert(node, at: index)
                node.parent = parent
                moved += 1
            case 5:
                let node = nodes[u32()]!, name = string()
                switch bytes(1).first! {
                case 0: node.attributes[name] = nil
                case 2: node.attributes[name] = false
                case 3: node.attributes[name] = true
                case 4: node.attributes[name] = double()
                case 5: node.attributes[name] = string()
                case 6: node.attributes[name] = "event"
                case 7: node.attributes[name] = (0..<u32()).map { _ in precondition(bytes(1).first! == 4, "Not a number"); return double() }
                case 9: let count = Int(u32()) / 8; node.attributes[name] = (0..<count).map { _ in double() }
                default: preconditionFailure("Unknown value")
                }
                changed += 1
                if !isAnimating { node.start[name] = node.attributes[name] }
                if isAnimating { animated.append("\(node.name).\(name)"); allAnimated.append("\(node.name).\(name)") }
            case 6: _ = double(); _ = bytes(1); _ = double(); _ = double(); _ = bytes(1); _ = u32(); isAnimating = true
            case 7: isAnimating = false
            default: preconditionFailure("Unknown edit")
            }
        }
        precondition(root!.all.count == nodes.count, "Elements that hang nowhere")
    }
}

/// The time of a test. It stands still unless it is moved.
@MainActor final class TestClock {
    var time = 0.0
    /// Whether the test looks at what lies between two states. Else what moves has arrived when the test looks.
    var isWatched = false
}

/// Whatever is gone from a window, or went with it, is held by nothing any more.
@MainActor struct HeldViews {
    private var before: () -> [_ViewNode] = { [] }
    /// Asked after each step, when nothing is on its way.
    mutating func problem(_ screen: Screen) -> String? {
        defer { before = screen.watchedViews }
        let held = before().filter { !$0.isMounted }
        return held.first.map { "\(held.count) views are gone and still held, one a \(type(of: $0))" }
    }
    /// Closes a window.
    static func problem(closing screen: inout Screen?) -> String? {
        guard let views = screen?.watchedViews else { return nil }
        screen = nil
        return views().first.map { "The window is gone, and one of its views is held, a \(type(of: $0))" }
    }
}

/// A view on a recording engine.
@MainActor struct Screen {
    let backend = RecordingBackend()
    let clock = TestClock()
    let session: HostingSession
    init<V: View>(_ size: CGSize = CGSize(width: 200, height: 400), safeArea: EdgeInsets = EdgeInsets(), @ViewBuilder _ view: @escaping () -> V) {
        session = HostingSession(size: size, safeArea: safeArea, backend: backend, now: { [clock] in clock.time }) { view().environment(\.locale, Locale(identifier: "zh_CN")) }
        session.update()
    }
    /// Asks later which of the views that are there now still are.
    var watchedViews: () -> [_ViewNode] {
        func weak(_ node: _ViewNode) -> [() -> _ViewNode?] { [{ [weak node] in node }] + (node.children + node.sides.values).flatMap(weak) }
        let views = weak(session.root)
        return { views.compactMap { $0() } }
    }
    var all: [RecordingBackend.Node] {
        if !clock.isWatched { settle() }
        return backend.root!.all
    }
    /// What the engine is to animate for some changes, in the update that shows them.
    func animates(_ changes: () -> Void) -> [String] {
        backend.allAnimated = []
        changes()
        session.update()
        return backend.allAnimated
    }
    func settle() { for _ in 0..<400 where session.isMoving { pass(0.25) } }
    /// Lets time go by, with a frame at the end of it.
    func pass(_ seconds: Double) {
        clock.time += seconds
        session.update()
    }
    /// Lets time go by in frames as short as an engine's.
    func play(_ seconds: Double) { for _ in 0..<Int((seconds * 60).rounded()) { pass(1 / 60) } }
    var texts: [String] { all.compactMap { $0.attributes["value"] as? String } }
    /// What a screen reader calls the elements.
    var names: [String] { all.compactMap { $0.attributes["accessibilityLabel"] as? String } }
    func text(_ value: String) -> CGRect { all.first { $0.attributes["value"] as? String == value }!.place }
    /// What is filled with a color, the background of the window apart.
    func boxes(_ color: Color) -> [CGRect] {
        all.dropFirst().filter { $0.attributes["background"] as? String == color.resolved(in: EnvironmentValues()).css }.map(\.place)
    }
    /// The panes of glass.
    var panes: [CGRect] { all.filter { $0.attributes["glassMode"] != nil }.map(\.place) }
    /// Calls the callback of the innermost element around a text. A finger must reach that element
    /// where the text is: something over it takes the touch, as in the engine.
    func send(_ event: String, to text: String, _ arguments: String = "{}", sourceLocation: SourceLocation = #_sourceLocation) {
        let target = all.first { $0.attributes["value"] as? String == text }!
        var node = Optional(target)
        while let there = node, there.attributes[event] == nil { node = there.parent }
        #expect(touched(at: CGPoint(x: target.place.midX, y: target.place.midY)).contains { $0 === node }, "Something lies over \"\(text)\"", sourceLocation: sourceLocation)
        session.event(element: node!.id, name: event, arguments: "[\(arguments)]")
        session.update()
    }
    /// The elements that hear a touch, by the rules of the engine's touch dispatcher: of siblings
    /// only the front one is hit, and what has neither a callback nor a background lets it through.
    /// To the control that a screen reader calls so, the `index`th of them.
    func send(_ event: String, toNamed name: String, _ arguments: String = "{}", _ index: Int = 0) {
        func handler(_ node: RecordingBackend.Node) -> RecordingBackend.Node? { node.attributes[event] != nil ? node : node.children.lazy.compactMap(handler).first }
        let named = all.filter { $0.attributes["accessibilityLabel"] as? String == name }.compactMap(handler)
        session.event(element: named[index].id, name: event, arguments: "[\(arguments)]")
        session.update()
    }
    /// The user typed, so that a field holds this. As in the engine, it is there before anyone is told.
    func type(_ text: String, in field: RecordingBackend.Node) {
        field.attributes["value"] = text
        session.event(element: field.id, name: "onChange", arguments: String(decoding: try! JSONSerialization.data(withJSONObject: [["text": text]]), as: UTF8.self))
        session.update()
    }
    /// A finger scrolls the `index`th scroll view to there.
    func scroll(to offset: CGPoint, _ index: Int = 0) {
        let scroll = all.filter { $0.name == "scroll" }[index]
        session.event(element: scroll.id, name: "onScroll", arguments: "[{\"x\": \(Double(offset.x)), \"y\": \(Double(offset.y))}]")
        session.update()
    }
    /// A finger goes from the first of these places to the last.
    func drag(_ points: [CGPoint], ends: Bool = true) {
        let node = touched(at: points[0]).last { $0.attributes["onTouch"] != nil || $0.attributes["onDrag"] != nil }!, name = node.attributes["onTouch"] != nil ? "onTouch" : "onDrag"
        for (index, point) in (points + (ends ? [points.last!] : [])).enumerated() {
            clock.time += 0.05
            let state = index == 0 ? 0 : index < points.count ? 1 : 2
            session.event(element: node.id, name: name, arguments: """
            [{"state": \(state), "x": \(point.x - node.place.minX), "y": \(point.y - node.place.minY), "absoluteX": \(point.x), "absoluteY": \(point.y), "deltaX": \(point.x - points[0].x), "deltaY": \(point.y - points[0].y), "eventTime": \(clock.time), "pointerLocations": [{"x": \(point.x - node.place.minX), "y": \(point.y - node.place.minY)}]}]
            """)
            session.update()
        }
    }
    func touched(at point: CGPoint) -> [RecordingBackend.Node] {
        func hit(_ node: RecordingBackend.Node) -> [RecordingBackend.Node]? {
            guard node.attributes["touchEnabled"] as? Bool != false, node.place.contains(point) else { return nil }
            for child in node.children.reversed() { if let inside = hit(child) { return [node] + inside } }
            let hears = node.attributes.keys.contains { $0.hasPrefix("on") || $0 == "onTouch" } || node.name == "scroll" || node.name == "textfield"
            let paints = (node.attributes["background"] as? String).map { !$0.hasSuffix(", 0)") && !$0.hasSuffix(", 0.0)") } ?? false
            return hears || paints ? [node] : nil
        }
        return backend.root.flatMap(hit) ?? []
    }
}
