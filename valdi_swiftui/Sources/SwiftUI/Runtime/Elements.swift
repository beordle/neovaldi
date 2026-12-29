import Foundation

/// The engine as the runtime needs it. On a device it is NeoValdi; a test brings its own.
@MainActor public protocol ElementBackend: AnyObject {
    /// Applies a batch of edits: `valdi_glass_host/NativeTree.hpp` has its format.
    func submit(_ edits: [UInt8])
    /// The size of a text, laid out as a `label` with this font lays it out, and its first line's baseline.
    func measureText(_ text: String, font: String, maxWidth: CGFloat?, maxLines: Int, letterSpacing: CGFloat) -> TextMeasure
    /// Asks for `HostingSession.update()` before the next frame.
    func requestUpdate()
    /// Shows a page or a file outside the app.
    func openURL(_ url: URL)
    /// Lets the user choose files with one of the extensions, or any if there are none; `completion` gets none when they change their mind.
    func chooseFiles(extensions: [String], allowsMultiple: Bool, completion: @escaping ([URL]) -> Void)
    /// Gives the user a file of the app's, to hand on to another app or to keep.
    func handOver(_ file: URL, shares: Bool)
}

public struct TextMeasure: Equatable, Sendable {
    public var size: CGSize
    public var baseline: CGFloat
    public init(size: CGSize, baseline: CGFloat) {
        self.size = size
        self.baseline = baseline
    }
}

/// The value of an element's attribute.
public enum AttributeValue: Equatable, Sendable {
    case number(Double), string(String), bool(Bool), numbers([Double])
    /// Numbers one by one, where the engine takes a list and not their bytes.
    case list([Double])
    /// A callback; what it does stands in the element's handlers.
    case event
}

/// The first argument of a call of an element's callback.
public struct ElementEvent {
    let fields: [String: Any]
    /// How large the element is that the event came to.
    var size = CGSize.zero
    /// The one that a gesture is being told of.
    @MainActor static var handled: ElementEvent?
    init(json: String) {
        let arguments = (try? JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)) as? [Any]
        fields = arguments?.first as? [String: Any] ?? [:]
    }
    func number(_ name: String) -> Double { (fields[name] as? NSNumber)?.doubleValue ?? 0 }
    func string(_ name: String) -> String? { fields[name] as? String }
    var location: CGPoint { CGPoint(x: number("x"), y: number("y")) }
    /// Where that element lies in the window.
    var place: CGRect { CGRect(origin: CGPoint(x: number("absoluteX") - number("x"), y: number("absoluteY") - number("y")), size: size) }
    var state: Int { Int(number("state")) }
    /// Every finger that is down; the one that left last where there is none.
    var locations: [CGPoint] {
        let fingers = (fields["pointerLocations"] as? [[String: Any]] ?? []).map {
            CGPoint(x: ($0["x"] as? NSNumber)?.doubleValue ?? 0, y: ($0["y"] as? NSNumber)?.doubleValue ?? 0)
        }
        return fingers.isEmpty ? [location] : fingers
    }
}

/// An element that a layout wants to be there.
struct Element {
    typealias Handler = (ElementEvent) -> Void
    let id: UInt32
    let elementClass: String
    var attributes: [String: AttributeValue]
    var handlers: [String: Handler]
    /// Where it differs when it comes: from there it moves to its attributes, if the change is animated.
    var entering: [String: AttributeValue] = [:]
    var children: [Element]
    /// The symbol it draws, which names a control that shows nothing else.
    var symbolName: String?
    /// For the glass that a view stands on, which other glass may flow into.
    var glass: GlassTag?
    /// Set for what is itself a shadow, and casts none: that of what follows it, or one inside of what it follows.
    var shadow: ShadowPlace?
    enum ShadowPlace { case beneath, inside }

    /// What a control is called that was given no name.
    var controlName: String? { spokenText ?? firstSymbol }
    private var firstSymbol: String? { symbolName ?? children.lazy.compactMap(\.firstSymbol).first }

    /// What a screen reader says for it: its name, its text, or what is in it.
    var spokenText: String? {
        if isIgnored { return nil }
        if case .string(let name)? = attributes["accessibilityLabel"] { return name }
        if elementClass == "label", case .string(let text)? = attributes["value"] { return text }
        let inside = children.compactMap(\.spokenText)
        return inside.isEmpty ? nil : inside.joined(separator: ", ")
    }

    /// Says these attributes of the one thing in here that a screen reader stops at: the only control, or the only text where
    /// there is no control. Where there are several, they are said of this element, around them.
    mutating func describe(_ given: [String: AttributeValue]) {
        let isOne = controlCount == 1 ? \Element.controlCount : controlCount == 0 && textCount == 1 ? \Element.textCount : nil
        if let isOne, !isControl, elementClass != "label", let index = children.firstIndex(where: { $0[keyPath: isOne] == 1 }) {
            children[index].describe(given)
        } else if attributes["accessibilityId"] == nil, children.count == 1, children[0].isNamed {
            // What was said of the same view just before went to an element of its own.
            children[0].describe(given)
        } else { attributes.merge(given) { _, new in new } }
    }
    /// Takes the first identifier in it away from what has it, but not from another control.
    mutating func takeInnerIdentifier() -> AttributeValue? {
        for index in children.indices where !children[index].isControl {
            if let identifier = children[index].attributes.removeValue(forKey: "accessibilityId") ?? children[index].takeInnerIdentifier() { return identifier }
        }
        return nil
    }
    private var isNamed: Bool { attributes["accessibilityId"] != nil || children.count == 1 && children[0].isNamed }
    /// A screen reader does not know of it: a mask, a shadow, what the app hides.
    private var isIgnored: Bool { attributes["accessibilityNavigation"] == .string("ignored") }
    private var textCount: Int { isIgnored ? 0 : elementClass == "label" ? 1 : children.reduce(0) { $0 + $1.textCount } }
    /// Also what is read as one: `accessibilityElement(children:)`.
    private var isControl: Bool { attributes["accessibilityCategory"] != nil || attributes["accessibilityNavigation"] != nil || elementClass == "textfield" }
    private var controlCount: Int { isIgnored ? 0 : isControl ? 1 : children.reduce(0) { $0 + $1.controlCount } }

    /// Whether it is a box that shows: it fills or cuts to its outline, so a shadow is that outline's.
    var isBox: Bool { isGlass || attributes["background"] != nil || attributes["slowClipping"] == .bool(true) }
    private var isGlass: Bool { elementClass == "LiquidGlassView" }
    /// Whether it is drawn as one picture whose outline no box and no text is, or has the shadow that the engine can give it.
    var castsItsOutline: Bool {
        if isGlass { return false }
        if elementClass == "shape" || elementClass == "ExternalTextureView" || attributes["isolated"] == .bool(true) || attributes["colorMatrix"] != nil || attributes["blendMode"] != nil { return true }
        if case .number(let blur)? = attributes["contentBlur"], blur > 0 { return true }
        return attributes["boxShadow"] != nil || attributes["textShadow"] != nil
    }
    /// Has the engine draw a shadow under it, if it is something whose shadow the engine knows.
    mutating func take(_ shadow: Shadow) -> Bool {
        if isGlass {
            // Glass casts its own, and only straight down.
            attributes["hasShadow"] = .bool(true)
            attributes["shadowBlur"] = .number(Double(shadow.radius))
            attributes["shadowOffsetY"] = .number(Double(shadow.y))
            attributes["shadowColor"] = .string(shadow.color)
        } else if isBox { attributes["boxShadow"] = .string(shadow.css) } else if elementClass == "label" { attributes["textShadow"] = .string(shadow.css) } else { return false }
        return true
    }
    func covers(_ other: Element) -> Bool {
        guard case .number(let width)? = attributes["width"], case .number(let height)? = attributes["height"],
              case .number(let outerWidth)? = other.attributes["width"], case .number(let outerHeight)? = other.attributes["height"] else { return false }
        return width >= outerWidth - 0.5 && height >= outerHeight - 0.5
    }
}

struct Shadow {
    let x, y, radius: CGFloat
    let color: String
    var css: String { "\(Double(x)) \(Double(y)) \(Double(radius)) \(color)" }
}

/// The corners of a box: continuous, as the engine draws them unless told otherwise. Where they take
/// up all of a side, as those of a capsule do, the engine rounds that side and eases into the other.
func cornerAttributes(_ radius: CGFloat, style: RoundedCornerStyle = .continuous) -> [String: AttributeValue] {
    ["borderRadius": .number(Double(radius)), "squircleN": .number(style == .circular ? 2 : 4)]
}

/// Writes edits as `NativeTree.hpp` reads them.
struct EditWriter {
    private(set) var bytes: [UInt8] = []

    private mutating func integer<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
    }
    private mutating func double(_ value: Double) { integer(value.bitPattern) }
    private mutating func string(_ value: String) {
        var value = value
        value.withUTF8 { utf8 in
            integer(UInt32(utf8.count))
            bytes.append(contentsOf: utf8)
        }
    }

    mutating func create(_ id: UInt32, _ elementClass: String) { bytes.append(1); integer(id); string(elementClass) }
    mutating func destroy(_ id: UInt32) { bytes.append(2); integer(id) }
    mutating func setRoot(_ id: UInt32) { bytes.append(3); integer(id) }
    mutating func move(_ id: UInt32, to parent: UInt32, at index: Int) {
        bytes.append(4); integer(id); integer(parent); integer(UInt32(index))
    }
    mutating func attribute(_ id: UInt32, _ name: String, _ value: AttributeValue?) {
        bytes.append(5); integer(id); string(name)
        switch value {
        case nil: bytes.append(0)
        case .bool(let value): bytes.append(value ? 3 : 2)
        case .number(let value): bytes.append(4); double(value)
        case .string(let value): bytes.append(5); string(value)
        case .event: bytes.append(6)
        case .numbers(let values):
            bytes.append(9)
            integer(UInt32(values.count * 8))
            values.forEach { double($0) }
        case .list(let values):
            bytes.append(7)
            integer(UInt32(values.count))
            for value in values { bytes.append(4); double(value) }
        }
    }
    mutating func beginAnimation(_ animation: Animation) {
        bytes.append(6)
        double(animation.duration)
        bytes.append(animation.curve.rawValue)
        double(animation.stiffness)
        double(animation.damping)
        bytes.append(1)
        integer(UInt32(0))
    }
    mutating func endAnimation() { bytes.append(7) }
}

/// The elements that the engine has, and how to bring them to what a layout wants.
@MainActor final class ElementTree {
    private struct Live {
        var elementClass: String
        var attributes: [String: AttributeValue]
        var children: [UInt32] = []
        var parent: UInt32?
    }
    private var live: [UInt32: Live] = [:]
    private var handlers: [UInt32: [String: Element.Handler]] = [:]
    private var root: UInt32?

    func handler(_ element: UInt32, _ name: String) -> Element.Handler? { handlers[element]?[name] }

    /// The edits from what is there to `wanted`; empty when it is there already.
    func edits(to wanted: Element, animation: Animation?) -> [UInt8] {
        var writer = EditWriter()
        var wantedHandlers: [UInt32: [String: Element.Handler]] = [:]
        var changed: [(UInt32, String, AttributeValue?)] = []

        // New elements come whole, before anything moves: they have no old place to move from.
        func visit(_ element: Element) {
            assert(wantedHandlers[element.id] == nil, "Two elements of one identity")
            wantedHandlers[element.id] = element.handlers
            if let old = live[element.id] {
                precondition(old.elementClass == element.elementClass, "An element does not change its class")
                for (name, value) in element.attributes where old.attributes[name] != value { changed.append((element.id, name, value)) }
                for name in old.attributes.keys where element.attributes[name] == nil { changed.append((element.id, name, nil)) }
                live[element.id]!.attributes = element.attributes
            } else {
                writer.create(element.id, element.elementClass)
                var first = element.attributes
                if animation != nil {
                    first.merge(element.entering) { $1 }
                    for name in element.entering.keys { changed.append((element.id, name, element.attributes[name])) }
                }
                for (name, value) in first.sorted(by: { $0.key < $1.key }) { writer.attribute(element.id, name, value) }
                live[element.id] = Live(elementClass: element.elementClass, attributes: element.attributes)
            }
            element.children.forEach(visit)
        }
        visit(wanted)

        func arrange(_ element: Element) {
            for (index, child) in element.children.enumerated() {
                let there = live[element.id]!.children
                if index >= there.count || there[index] != child.id {
                    if let parent = live[child.id]!.parent { live[parent]!.children.removeAll { $0 == child.id } }
                    writer.move(child.id, to: element.id, at: index)
                    live[element.id]!.children.insert(child.id, at: index)
                    live[child.id]!.parent = element.id
                }
                arrange(child)
            }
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
        }
        handlers = wantedHandlers

        changed.sort { ($0.0, $0.1) < ($1.0, $1.1) }
        if let animation, !changed.isEmpty { writer.beginAnimation(animation) }
        for (id, name, value) in changed { writer.attribute(id, name, value) }
        if animation != nil, !changed.isEmpty { writer.endAnimation() }
        return writer.bytes
    }
}
