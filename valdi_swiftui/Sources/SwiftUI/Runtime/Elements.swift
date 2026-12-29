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
    /// A callback; what it does stands in the element's handlers.
    case event
}

/// The first argument of a call of an element's callback.
public struct ElementEvent {
    var fields: [String: Any]
    /// How large the element is that the event came to.
    var size = CGSize.zero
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
    var id: UInt32
    var elementClass: String
    var attributes: [String: AttributeValue]
    var handlers: [String: Handler]
    /// Where it differs when it comes: from there it moves to its attributes, if the change is animated.
    var entering: [String: AttributeValue] = [:]
    /// What goes along with the change that brings it here; none where that says nothing about how.
    var transaction: Transaction?
    /// How large it was before, if that is what changes about its content: it is drawn as large as that at first, about its middle.
    var growth: Double?
    var children: [Element]
    /// The symbol it draws, which names a control that shows nothing else.
    var symbolName: String?

    mutating func move(by way: CGPoint) {
        guard way != .zero, case .number(let left)? = attributes["left"], case .number(let top)? = attributes["top"] else { return }
        attributes["left"] = .number(left + way.x)
        attributes["top"] = .number(top + way.y)
    }

    /// What a control is called that was given no name.
    var controlName: String? { spokenText ?? firstSymbol }
    private var firstSymbol: String? { symbolName ?? children.lazy.compactMap(\.firstSymbol).first }

    /// What a screen reader says for it: its name, its text, or what is in it.
    var spokenText: String? {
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
    private var isIgnored: Bool { attributes["accessibilityNavigation"] == .string("ignored") }
    private var textCount: Int { isIgnored ? 0 : elementClass == "label" ? 1 : children.reduce(0) { $0 + $1.textCount } }
    /// Also what is read as one: `accessibilityElement(children:)`.
    private var isControl: Bool { attributes["accessibilityCategory"] != nil || attributes["accessibilityNavigation"] != nil || elementClass == "textfield" }
    private var controlCount: Int { isIgnored ? 0 : isControl ? 1 : children.reduce(0) { $0 + $1.controlCount } }

    /// Whether it is a box that shows: it fills or cuts to its outline, so a shadow is that outline's.
    private var isBox: Bool { isGlass || attributes["background"] != nil || attributes["slowClipping"] == .bool(true) }

    private var isGlass: Bool { elementClass == "LiquidGlassView" }

    /// Puts a shadow under what is drawn here. The engine knows shadows of boxes and of texts, so
    /// each of them gets its own; what stands on a box as large as this element casts none, as the
    /// box hides it.
    mutating func castShadow(_ shadow: Shadow) {
        if isGlass {
            // Glass casts its own, and only straight down.
            attributes["hasShadow"] = .bool(true)
            attributes["shadowBlur"] = .number(Double(shadow.radius))
            attributes["shadowOffsetY"] = .number(Double(shadow.y))
            attributes["shadowColor"] = .string(shadow.color)
        } else if isBox {
            attributes["boxShadow"] = attributes["boxShadow"] ?? .string(shadow.css)
        } else if elementClass == "label" {
            attributes["textShadow"] = attributes["textShadow"] ?? .string(shadow.css)
        } else {
            for index in children.indices {
                children[index].castShadow(shadow)
                if children[index].isBox, children[index].covers(self) { break }
            }
        }
    }
    private func covers(_ other: Element) -> Bool {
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
        }
    }
    mutating func beginAnimation(_ animation: EngineAnimation) {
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

