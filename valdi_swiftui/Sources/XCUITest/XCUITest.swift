import Foundation
import XCTest

// Apple's XCUITest as a UI test uses it, for an app that runs on a page. Declarations follow Apple's documentation. As with
// Apple's, a query is a description: what it stands for is looked up each time, in what is on the screen then.

@MainActor public protocol XCUIElementTypeQueryProvider {
    var buttons: XCUIElementQuery { get }
    var alerts: XCUIElementQuery { get }
    var sheets: XCUIElementQuery { get }
    var tabBars: XCUIElementQuery { get }
    var segmentedControls: XCUIElementQuery { get }
    var staticTexts: XCUIElementQuery { get }
    var images: XCUIElementQuery { get }
    var sliders: XCUIElementQuery { get }
    var switches: XCUIElementQuery { get }
    var textFields: XCUIElementQuery { get }
    var tables: XCUIElementQuery { get }
    var collectionViews: XCUIElementQuery { get }
    var scrollViews: XCUIElementQuery { get }
    var navigationBars: XCUIElementQuery { get }
    var keyboards: XCUIElementQuery { get }
    var firstMatch: XCUIElement { get }
}

@MainActor public class XCUIElement: NSObject, XCUIElementTypeQueryProvider {
    public enum ElementType: UInt, Sendable {
        case any = 0, other = 1, alert = 7, dialog = 8, button = 9, keyboard = 19, tabBar = 21, segmentedControl = 32, slider = 34, `switch` = 40
        case link = 39, image = 43, staticText = 48, textField = 49, sheet = 5
        case navigationBar = 22, table = 26, collectionView = 33, scrollView = 46
    }

    let what: String
    let find: @MainActor @Sendable () -> Page.Node?
    nonisolated init(_ what: String, _ find: @escaping @MainActor @Sendable () -> Page.Node?) {
        self.what = what
        self.find = find
        super.init()
    }
    public nonisolated override var description: String { what }
    public nonisolated override var debugDescription: String {
        MainActor.assumeIsolated { what + "\n" + Page.shared.tree.map { "\($0.role) \($0.id) \"\($0.name)\" \($0.value)" }.joined(separator: "\n") }
    }

    /// The element, or a failure of the test.
    private func there(_ file: StaticString = #filePath, _ line: UInt = #line) -> Page.Node? {
        for _ in 0..<20 {
            if let node = find() { return node }
            Thread.sleep(forTimeInterval: 0.15)
        }
        XCTFail("No matches found for \(what)")
        return nil
    }
    /// What the test does goes into its log, as Apple's says it.
    func note(_ action: String, _ detail: String = "") { print("    \(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(action) \(what)\(detail)") }
    func perform(_ name: String, _ given: [String: Any] = [:]) {
        do { try Page.shared.ask(name, given) } catch { XCTFail("\(what): \(error)") }
    }

    public var exists: Bool { find() != nil }
    public var isHittable: Bool { find()?.isHittableNow ?? false }
    public var isEnabled: Bool { find().map { !$0.disabled } ?? false }
    public var isSelected: Bool { find()?.selected ?? false }
    public var identifier: String { find()?.id ?? "" }
    public var label: String { find()?.name ?? "" }
    public var value: Any? { find()?.shownValue }
    public var placeholderValue: String? { find()?.name }
    public var frame: CGRect { find().map { CGRect(x: $0.x, y: $0.y, width: $0.w, height: $0.h) } ?? .zero }
    public var elementType: ElementType { find()?.type ?? .other }

    public func waitForExistence(timeout: TimeInterval) -> Bool { wait(timeout) { self.exists } }
    public func waitForNonExistence(withTimeout timeout: TimeInterval) -> Bool { wait(timeout) { !self.exists } }
    func wait(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        return condition()
    }

    public func descendants(matching type: ElementType) -> XCUIElementQuery {
        XCUIElementQuery("\(type) in \(what)") { [find] in
            guard let outer = find() else { return [] }
            return Page.shared.tree.inside(outer).filter { $0.matches(type) }
        }
    }

    /// Where to touch it. What a scroll has out of view is brought into view first, as Apple's does.
    private func reach() -> CGPoint? {
        guard there() != nil else { return nil }
        perform("rest")
        guard var node = there() else { return nil }
        guard let window = try? Page.shared.ask("size", as: Page.Size.self) else { return nil }
        let visible = CGRect(x: 0, y: 0, width: window.w, height: window.h)
        // Of one at the edge a touch reaches a part, but not the middle.
        for _ in 0..<12 where !node.isHittableNow || !visible.contains(node.middle) {
            let middle = node.middle
            if visible.minY..<visible.maxY ~= middle.y, !(visible.minX..<visible.maxX ~= middle.x) {
                perform("wheel", ["x": window.w / 2, "y": middle.y, "by": 0, "sideways": middle.x - window.w / 2])
            } else {
                // It is off the screen, or on it behind a bar.
                perform("wheel", ["x": window.w / 2, "y": window.h * 0.7, "by": max(-260, min(260, middle.y - window.h * 0.6)), "sideways": 0])
            }
            perform("rest")
            node = find() ?? node
            // Nothing scrolls it.
            if node.middle == middle { break }
        }
        return node.middle
    }
    public func tap() { press(forDuration: 0) }
    public func doubleTap() { tap(); tap() }
    public func press(forDuration duration: TimeInterval) {
        guard let point = reach() else { return }
        note(duration > 0 ? "Press" : "Tap", " at (\(Int(point.x)), \(Int(point.y)))")
        perform("press", ["x": point.x, "y": point.y, "seconds": duration])
        perform("rest")
    }
    /// What has the keyboard gets the text, whichever element it is.
    public func typeText(_ text: String) {
        guard wait(5, { (try? Page.shared.ask("isEditing", as: Bool.self)) ?? false }) else { return XCTFail("Neither \(what) nor any descendant has keyboard focus") }
        note("Type \"\(text.debugDescription.dropFirst().dropLast())\" into")
        perform("type", ["text": text])
        perform("rest")
    }
    public func adjust(toNormalizedSliderPosition position: CGFloat) {
        guard let node = there(), let now = Double(node.value.filter { "0123456789.".contains($0) }) else { return }
        let y = node.y + node.h / 2
        // The middle of the thumb goes from half its width to as far from the other end.
        func place(_ part: Double) -> Double { node.x + 19 + (node.w - 38) * min(max(part, 0), 1) }
        perform("drag", ["x": place(now / 100), "y": y, "toX": place(position), "toY": y, "seconds": 0.1])
    }
    public func swipeUp() { swipe(0, -1) }
    public func swipeDown() { swipe(0, 1) }
    public func swipeLeft() { swipe(-1, 0) }
    public func swipeRight() { swipe(1, 0) }
    private func swipe(_ x: Double, _ y: Double) {
        perform("rest")
        guard let node = there() else { return }
        let from = node.middle
        note("Swipe \(x == 0 ? y < 0 ? "up" : "down" : x < 0 ? "left" : "right")")
        perform("drag", ["x": from.x, "y": from.y, "toX": from.x + x * node.w * 0.4, "toY": from.y + y * node.h * 0.4, "seconds": 0.02])
        // It rolls on.
        perform("rest")
    }
    public func coordinate(withNormalizedOffset offset: CGVector) -> XCUICoordinate { XCUICoordinate(self, offset) }
    public func screenshot() -> XCUIScreenshot { XCUIScreen.main.screenshot() }
}

@MainActor public class XCUIElementQuery: NSObject, XCUIElementTypeQueryProvider {
    let what: String
    let find: @MainActor @Sendable () -> [Page.Node]
    nonisolated init(_ what: String, _ find: @escaping @MainActor @Sendable () -> [Page.Node]) {
        self.what = what
        self.find = find
        super.init()
    }
    public nonisolated override var description: String { what }

    public var count: Int { find().count }
    public var element: XCUIElement { firstMatch }
    public var firstMatch: XCUIElement { XCUIElement("the first \(what)") { [find] in find().first } }
    public func element(boundBy index: Int) -> XCUIElement { XCUIElement("number \(index) of \(what)") { [find] in find().dropFirst(index).first } }
    /// Those that are there now, each to be found again wherever it moves.
    public var allElementsBoundByIndex: [XCUIElement] {
        find().map { found in XCUIElement("\"\(found.name)\" of \(what)") { [find] in find().first { $0.node == found.node } } }
    }
    public func matching(identifier: String) -> XCUIElementQuery { XCUIElementQuery("\(what) called \(identifier)") { [find] in find().filter { $0.id == identifier } } }
    public func matching(_ predicate: FormatPredicate) -> XCUIElementQuery {
        XCUIElementQuery("\(what) where \(predicate.format)") { [find] in find().filter { node in predicate.holds(node.property) } }
    }
    /// By identifier, or by label.
    public subscript(key: String) -> XCUIElement {
        XCUIElement("\(what) called \"\(key)\"") { [find] in
            let all = find()
            return all.first { $0.id == key } ?? all.first { $0.name == key }
        }
    }
    public func descendants(matching type: XCUIElement.ElementType) -> XCUIElementQuery {
        XCUIElementQuery("\(type) in \(what)") { [find] in
            let tree = Page.shared.tree
            return find().flatMap { tree.inside($0) }.filter { $0.matches(type) }
        }
    }
}

extension XCUIElement {
    public var buttons: XCUIElementQuery { descendants(matching: .button) }
    public var alerts: XCUIElementQuery { descendants(matching: .alert) }
    public var sheets: XCUIElementQuery { descendants(matching: .sheet) }
    public var tabBars: XCUIElementQuery { descendants(matching: .tabBar) }
    public var segmentedControls: XCUIElementQuery { descendants(matching: .segmentedControl) }
    public var staticTexts: XCUIElementQuery { descendants(matching: .staticText) }
    public var images: XCUIElementQuery { descendants(matching: .image) }
    public var sliders: XCUIElementQuery { descendants(matching: .slider) }
    public var switches: XCUIElementQuery { descendants(matching: .switch) }
    public var textFields: XCUIElementQuery { descendants(matching: .textField) }
    public var tables: XCUIElementQuery { descendants(matching: .table) }
    public var collectionViews: XCUIElementQuery { descendants(matching: .collectionView) }
    public var scrollViews: XCUIElementQuery { descendants(matching: .scrollView) }
    public var navigationBars: XCUIElementQuery { descendants(matching: .navigationBar) }
    /// The page has the keyboard of its device, which a test cannot look at: only whether there is one.
    public var keyboards: XCUIElementQuery { descendants(matching: .keyboard) }
    public var firstMatch: XCUIElement { self }
}
extension XCUIElementQuery {
    public var buttons: XCUIElementQuery { descendants(matching: .button) }
    public var alerts: XCUIElementQuery { descendants(matching: .alert) }
    public var sheets: XCUIElementQuery { descendants(matching: .sheet) }
    public var tabBars: XCUIElementQuery { descendants(matching: .tabBar) }
    public var segmentedControls: XCUIElementQuery { descendants(matching: .segmentedControl) }
    public var staticTexts: XCUIElementQuery { descendants(matching: .staticText) }
    public var images: XCUIElementQuery { descendants(matching: .image) }
    public var sliders: XCUIElementQuery { descendants(matching: .slider) }
    public var switches: XCUIElementQuery { descendants(matching: .switch) }
    public var textFields: XCUIElementQuery { descendants(matching: .textField) }
    public var tables: XCUIElementQuery { descendants(matching: .table) }
    public var collectionViews: XCUIElementQuery { descendants(matching: .collectionView) }
    public var scrollViews: XCUIElementQuery { descendants(matching: .scrollView) }
    public var navigationBars: XCUIElementQuery { descendants(matching: .navigationBar) }
    public var keyboards: XCUIElementQuery { descendants(matching: .keyboard) }
}

@MainActor public final class XCUIApplication: XCUIElement {
    public enum State: UInt, Sendable { case unknown, notRunning, runningBackgroundSuspended, runningBackground, runningForeground }

    private static var isRunning = false
    private static var isShown = false
    public nonisolated init() {
        super.init("the app") {
            guard XCUIApplication.isRunning, let window = try? Page.shared.ask("size", as: Page.Size.self) else { return nil }
            return .window(window)
        }
    }
    public var launchArguments: [String] = []
    public var launchEnvironment: [String: String] = [:]
    public var state: State { !Self.isRunning ? .notRunning : Self.isShown ? .runningForeground : .runningBackground }

    /// Starts it afresh. Files that the arguments name are there for the app, under the same paths.
    public func launch() {
        perform("launch", ["options": launchArguments, "files": launchArguments.filter { $0.hasPrefix("/") && FileManager.default.fileExists(atPath: $0) }])
        (Self.isRunning, Self.isShown) = (true, true)
    }
    public func activate() {
        guard Self.isRunning else { return launch() }
        perform("show", ["isShown": true])
        Self.isShown = true
    }
    func leave() {
        perform("show", ["isShown": false])
        Self.isShown = false
    }
    public func terminate() {
        perform("terminate")
        Self.isRunning = false
    }
    public func wait(for state: State, timeout: TimeInterval) -> Bool { wait(timeout) { self.state == state } }

    /// What the page logged that means a failure.
    public var problems: [String] { (try? Page.shared.ask("logs", as: Page.Logs.self))?.bad ?? [] }
}

@MainActor public final class XCUICoordinate: NSObject {
    private let element: XCUIElement, offset: CGVector
    init(_ element: XCUIElement, _ offset: CGVector) { (self.element, self.offset) = (element, offset) }
    public var screenPoint: CGPoint {
        let frame = element.frame
        return CGPoint(x: frame.minX + frame.width * offset.dx, y: frame.minY + frame.height * offset.dy)
    }
    public func tap() { press(forDuration: 0) }
    public func press(forDuration duration: TimeInterval) {
        element.perform("rest")
        let point = screenPoint
        element.perform("press", ["x": point.x, "y": point.y, "seconds": duration])
    }
    public func press(forDuration duration: TimeInterval, thenDragTo other: XCUICoordinate) {
        element.perform("rest")
        let from = screenPoint, to = other.screenPoint
        element.perform("drag", ["x": from.x, "y": from.y, "toX": to.x, "toY": to.y, "seconds": duration])
        element.perform("rest")
    }
}

@MainActor public final class XCUIDevice: NSObject {
    public enum Button: Int, Sendable { case home = 1 }
    public static let shared = XCUIDevice()
    /// The page is hidden, as behind another tab, until the app is activated.
    public func press(_ button: Button) { XCUIApplication().leave() }
}

public final class XCUIScreen: NSObject, Sendable {
    public static let main = XCUIScreen()
    /// Also for a `tearDown` that is on no actor; XCTest runs those on the main thread too.
    public func screenshot() -> XCUIScreenshot {
        MainActor.assumeIsolated {
            XCUIScreenshot((try? Page.shared.ask("screenshot", as: String.self)).flatMap { Data(base64Encoded: $0) } ?? Data())
        }
    }
}
public final class XCUIScreenshot: NSObject, Sendable {
    public let pngRepresentation: Data
    init(_ png: Data) { pngRepresentation = png }
}

public struct XCUIKeyboardKey: RawRepresentable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let delete = XCUIKeyboardKey(rawValue: "\u{8}"), `return` = XCUIKeyboardKey(rawValue: "\n")
}

public struct CGVector: Sendable {
    public var dx: Double, dy: Double
    public init(dx: Double, dy: Double) { (self.dx, self.dy) = (dx, dy) }
}

/// Something a test leaves behind, in the folder `UI_TEST_OUTPUT`.
public final class XCTAttachment: NSObject {
    public enum Lifetime: Sendable { case keepAlways, deleteOnSuccess }
    public var name: String?
    public var lifetime = Lifetime.deleteOnSuccess
    let content: Data, kind: String
    public init(screenshot: XCUIScreenshot) { (content, kind) = (screenshot.pngRepresentation, "png") }
    public init(string: String) { (content, kind) = (Data(string.utf8), "txt") }
    public init(data: Data) { (content, kind) = (data, "bin") }
}
extension XCTestCase {
    public func add(_ attachment: XCTAttachment) {
        guard let folder = ProcessInfo.processInfo.environment["UI_TEST_OUTPUT"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? attachment.content.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(attachment.name ?? "attachment").\(attachment.kind)"))
    }
}

/// Stands for `XCTNSPredicateExpectation`, as `FormatPredicate` does for its predicate.
public final class ElementExpectation: XCTNSPredicateExpectation, @unchecked Sendable {
    public init(predicate: FormatPredicate, object: Any?) {
        let element = object as? XCUIElement
        super.init(predicate: NSPredicate { _, _ in MainActor.assumeIsolated { element?.find().map { predicate.holds($0.property) } ?? false } }, object: element)
    }
}
