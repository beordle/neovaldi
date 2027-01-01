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
    /// `place` is where the dialog begins, by a browser's names: `id`, `startIn`.
    func chooseFiles(extensions: [String], allowsMultiple: Bool, place: [String: String], completion: @escaping ([URL]) -> Void)
    /// Gives the user a file of the app's, to hand on to another app or to keep.
    func handOver(_ file: URL, shares: Bool)
    /// What the text field that is typed in now is for, by a browser's names (`autocomplete`), so that it can offer to fill it in.
    func describeField(_ purpose: String)
    /// What else there is to say of an element to those who do not see it, as `SpokenDetails` writes it; nil for nothing.
    func describe(_ element: UInt32, _ details: String?)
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
    /// The numbers of a path of which the outline of its line is drawn. Its steps stay the same where those of the outline do not.
    case outline([Double], StrokeStyle)
    /// Numbers one by one, where the engine takes a list and not their bytes.
    case list([Double])
    /// A callback; what it does stands in the element's handlers.
    case event
}

/// The first argument of a call of an element's callback.
public struct ElementEvent {
    var fields: [String: Any]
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
    var id: UInt32
    var elementClass: String
    var attributes: [String: AttributeValue]
    var handlers: [String: Handler]
    /// Where it differs when it comes: from there it moves to its attributes, if the change is animated.
    var entering: [String: AttributeValue] = [:]
    /// How it goes, if it does not just go away.
    var leaving: Leaving?
    struct Leaving {
        /// Where it differs in the end.
        var attributes: [String: AttributeValue]
        /// What it goes with if the change that takes it away says nothing.
        var animation: Animation
        /// What it shows is kept for as long as it can be seen: its pictures are its owner's.
        var owner: AnyObject
        /// What is only known when it goes: where it differs, and where elements in it do and with what animation, if that is one of their own.
        var late: (() -> (attributes: [String: AttributeValue], inside: [UInt32: (attributes: [String: AttributeValue], animation: Animation?)]))?
    }
    /// What goes along with the change that brings it here; none where that says nothing about how.
    var transaction: Transaction?
    /// How large it was before, if that is what changes about its content: it is drawn as large as that at first, about its middle.
    var growth: Double?
    var children: [Element]
    /// What a screen reader is told of it that the engine has no words for, and what it can have done to it. Kept apart: of most elements nothing is.
    var details: SpokenDetails {
        get { said?.details ?? SpokenDetails() }
        set { said = newValue.isEmpty ? nil : Said(newValue) }
    }
    var hasDetails: Bool { said != nil }
    private var said: Said?
    private final class Said {
        let details: SpokenDetails
        init(_ details: SpokenDetails) { self.details = details }
    }
    /// Asked about each key while the focus is in here.
    var hearsKey: ((KeyPress) -> KeyPress.Result)?
    /// Told of a wheel that turns over it, by where in the window and how far.
    var hearsWheel: ((CGPoint, CGSize) -> Void)?
    /// Whether something lies over it that keeps everything from it.
    var isBehind = false
    /// The symbol it draws, which names a control that shows nothing else.
    var symbol: DrawnSymbol?
    /// For the glass that a view stands on, which other glass may flow into.
    var glass: GlassTag?
    /// Set for what is itself a shadow, and casts none: that of what follows it, or one inside of what it follows.
    var shadow: ShadowPlace?
    enum ShadowPlace { case beneath, inside }

    mutating func move(by way: CGPoint) {
        guard way != .zero, case .number(let left)? = attributes["left"], case .number(let top)? = attributes["top"] else { return }
        attributes["left"] = .number(left + way.x)
        attributes["top"] = .number(top + way.y)
    }

    private func number(_ name: String) -> CGFloat? { if case .number(let value)? = attributes[name] { CGFloat(value) } else { nil } }
    var size: CGSize { CGSize(width: number("width") ?? 0, height: number("height") ?? 0) }
    /// Where something in it is in the one around it, or at least what it is in there.
    func around(_ inside: CGRect) -> CGRect {
        var place = inside
        let scale = (x: number("scaleX") ?? 1, y: number("scaleY") ?? 1), turn = number("rotation") ?? 0
        if scale != (1, 1) || turn != 0 {
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            let xs = [(place.minX - middle.x) * scale.x, (place.maxX - middle.x) * scale.x], ys = [(place.minY - middle.y) * scale.y, (place.maxY - middle.y) * scale.y]
            if turn != 0 {
                let far = hypot(max(abs(xs[0]), abs(xs[1])), max(abs(ys[0]), abs(ys[1])))
                place = CGRect(x: middle.x - far, y: middle.y - far, width: far * 2, height: far * 2)
            } else { place = CGRect(x: middle.x + min(xs[0], xs[1]), y: middle.y + min(ys[0], ys[1]), width: abs(xs[1] - xs[0]), height: abs(ys[1] - ys[0])) }
        }
        return place.offsetBy(dx: (number("left") ?? 0) + (number("translationX") ?? 0), dy: (number("top") ?? 0) + (number("translationY") ?? 0))
    }

    /// What a control is called that was given no name.
    var controlName: String? { spokenText ?? firstSymbol?.name }
    var firstSymbol: DrawnSymbol? { symbol ?? children.lazy.compactMap(\.firstSymbol).first }

    /// What a screen reader says for it: its name, its text, or what is in it.
    var spokenText: String? {
        if isIgnored { return nil }
        if case .string(let name)? = attributes["accessibilityLabel"] { return name }
        if elementClass == "label", case .string(let text)? = attributes["value"] { return text }
        // What is hidden from it does not come back by what is around it.
        let inside = children.filter { $0.attributes["accessibilityNavigation"] != .string("ignored") }.compactMap(\.spokenText)
        return inside.isEmpty ? nil : inside.joined(separator: ", ")
    }

    /// Says these attributes of the one thing in here that a screen reader stops at: the only control, or the only text where
    /// there is no control. Where there are several, they are said of this element, around them.
    mutating func describe(_ given: [String: AttributeValue], removing: [(String, AttributeValue)] = [], _ details: SpokenDetails = SpokenDetails()) {
        var details = details
        if let activate = details.activate, let name = nameAroundControl {
            // The control does what it is for, and what the view around it does is one more thing to do with it.
            details.activate = nil
            details.actions.insert((name, activate), at: 0)
        }
        // A chart is all that is in it, however little that is.
        let isOne = details.chart != nil ? nil : controlCount == 1 ? \Element.controlCount : controlCount == 0 && textCount == 1 ? \Element.textCount : labeledCount == 1 && controlCount + textCount == 0 ? \Element.labeledCount : nil
        if let isOne, !isControl, !isText, !isLabeled, let index = children.firstIndex(where: { $0[keyPath: isOne] == 1 }) {
            details.goInside(children[index])
            children[index].describe(given, removing: removing, details)
        } else if attributes["accessibilityId"] == nil, children.count == 1, children[0].isNamed {
            // What was said of the same view just before went to an element of its own.
            details.goInside(children[0])
            children[0].describe(given, removing: removing, details)
        } else {
            for (name, value) in removing where attributes[name] == value { attributes[name] = nil }
            attributes.merge(given) { _, new in new }
            if details.drag == nil, details.drop == nil, !given.isEmpty || !details.isEmpty { takeDrags(into: &details) }
            guard !details.isEmpty else { return }
            self.details.add(details)
            takeRole()
        }
    }
    /// What the view says that is around its only control, if it says more than the control is called: a row with a button in it.
    private var nameAroundControl: String? {
        guard !isControl, controlCount == 1 else { return nil }
        let control = controlInside?.controlName ?? ""
        return textsAround.contains { !control.contains($0) } ? spokenText : nil
    }
    private var controlInside: Element? { isIgnored || isText ? nil : isControl ? self : children.lazy.compactMap(\.controlInside).first }
    /// What a row of these is called: what stands in it besides its controls, or else what the first of them is.
    static func nameOfRow(_ elements: ArraySlice<Element>) -> String? {
        let texts = elements.flatMap(\.textsOfRow).filter { !$0.isEmpty }
        return texts.isEmpty ? elements.lazy.compactMap { $0.controlInside?.controlName }.first : texts.joined(separator: ", ")
    }
    /// As `textsAround`, also where all of a row is read as one, or can be carried, with controls in it.
    private var textsOfRow: [String] {
        if isIgnored { return [] }
        if isText { return [spokenText ?? ""] }
        guard isControl else { return children.flatMap(\.textsOfRow) }
        guard children.contains(where: { $0.controlCount > 0 }) else { return [] }
        // What the app itself calls it goes first.
        var bare = self
        bare.attributes["accessibilityLabel"] = nil
        if let name = attributes["accessibilityLabel"], case .string(let words) = name, words != bare.controlName { return [words] }
        return children.flatMap(\.textsOfRow)
    }
    private var textsAround: [String] { isIgnored || isControl ? [] : isText ? [spokenText ?? ""] : children.flatMap(\.textsAround) }
    /// Takes over what is said of what is in it, and what can be done to that: it is read as one with it.
    mutating func combine() {
        if let text = spokenText { attributes["accessibilityLabel"] = .string(text) }
        let controls = children.flatMap(\.controls)
        for child in children { child.gather(into: &details) }
        if controls.count == 1, details.activate == nil { details.activate = controls[0].press } else if controls.count > 1 { details.actions += controls.map { ($0.name, $0.press) } }
        takeRole()
    }
    private func gather(into details: inout SpokenDetails) {
        if isIgnored { return }
        var own = self.details
        // What a control does is taken over apart from this, and where and what it is belongs to it alone.
        (own.activate, own.point, own.shortcut, own.role, own.isKeyTarget, own.responds, own.level) = (nil, nil, nil, nil, false, nil, nil)
        // The words are in another place, and some of them elsewhere.
        (own.frame, own.speech, own.contentType, own.directTouch, own.links, own.marks) = (nil, [], nil, nil, [], [])
        own.focus.removeAll { !$0.isAskedFor }
        own.inputLabels = details.inputLabels + own.inputLabels
        details.add(own)
        for child in children { child.gather(into: &details) }
    }
    /// Takes the focus as a whole, unless there is one control in it: then that does.
    mutating func takeKeys(_ details: SpokenDetails) {
        if controlCount == 1 { return describe([:], details) }
        self.details.add(details)
        takeRole()
    }
    /// Is something that a screen reader stops at, and does with it what can be done.
    mutating func takeRole(isDisabled: Bool = false) {
        // That it can be carried does not make a picture without a name something to stop at. With a name, it is.
        guard details.isMoreThanDrag || controlCount + textCount > 0 else { return }
        let category = attributes["accessibilityCategory"], isPlain = category == nil || category == .string("text") || category == .string("image")
        if details.adjust != nil || (details.isKeyTarget || details.directTouch != nil) && isPlain {
            // To the engine an input that edits no text is a slider. What can be used in it is still there by itself.
            if category == nil, !isControl, controlCount > 0 { attributes["accessibilityNavigation"] = .string("group") }
            if !isField { attributes["accessibilityCategory"] = .string("input") }
        } else if isPlain, !isField, details.activate != nil || details.responds == true || details.marks.contains(.searches) { attributes["accessibilityCategory"] = .string("button") } else if category == nil, !isText, !isControl {
            attributes["accessibilityNavigation"] = .string(controlCount + textCount > 1 ? "group" : "leaf")
        }
        let isNew = attributes["accessibilityCategory"] != category
        // The engine takes a control for one only where a touch gets to it, and a touch goes past what listens to nothing. What an app calls a button is one too.
        if handlers.isEmpty, isNew || details.activate != nil && handlerInside("onTap") == nil { (handlers["onHoverChange"], attributes["onHoverChange"]) = ({ _ in }, .event) }
        guard isNew else { return }
        if attributes["accessibilityLabel"] == nil, let name = controlName { attributes["accessibilityLabel"] = .string(name) }
        if isDisabled { attributes["accessibilityStateDisabled"] = .bool(true) }
    }
    /// Has the controls in here used by a screen reader without a touch, which does not reach them. The engine has no such
    /// controls: to it they are views, and the page is told what they are.
    mutating func actWithoutTouch() {
        if isIgnored { return }
        if isControl, case .string(let category)? = attributes["accessibilityCategory"], let role = Self.roles[category] {
            details.role = role
            if attributes["accessibilityStateDisabled"] != .bool(true), details.activate == nil, let tap = handlerInside("onTap") { details.activate = { tap(ElementEvent(json: "[{}]")) } }
            if attributes["accessibilityLabel"] == nil, let name = controlName { attributes["accessibilityLabel"] = .string(name) }
            attributes["accessibilityCategory"] = .string("view")
            attributes["accessibilityNavigation"] = attributes["accessibilityNavigation"] ?? .string("leaf")
        }
        for index in children.indices { children[index].actWithoutTouch() }
    }
    typealias Control = (name: String, press: () -> Void, shortcut: KeyboardShortcut?)
    /// What in here can be pressed.
    var controls: [Control] {
        if isControl, let press = details.activate ?? handlerInside("onTap").map({ tap in { tap(ElementEvent(json: "[{}]")) } }) {
            return isIgnored || attributes["accessibilityStateDisabled"] == .bool(true) ? [] : [(controlName ?? "", press, details.shortcut?.keys)]
        }
        return children.flatMap(\.controls)
    }
    private func handlerInside(_ name: String) -> Handler? { handlers[name] ?? children.lazy.compactMap { $0.handlerInside(name) }.first }
    /// Takes the first identifier in it away from what has it, but not from another control.
    mutating func takeInnerIdentifier() -> AttributeValue? {
        for index in children.indices where !children[index].isControl {
            if let identifier = children[index].attributes.removeValue(forKey: "accessibilityId") ?? children[index].takeInnerIdentifier() { return identifier }
        }
        return nil
    }
    /// Takes what is said of the one thing that is in it, away from it.
    mutating func takeDescription() -> [String: AttributeValue] {
        let names = ["accessibilityLabel", "accessibilityValue", "accessibilityHint", "accessibilityId"].filter { attributes[$0] != nil }
        guard names.isEmpty else { return names.reduce(into: [:]) { $0[$1] = attributes.removeValue(forKey: $1) } }
        return children.count == 1 ? children[0].takeDescription() : [:]
    }
    /// What was typed into the only field in here.
    var typedText: String? {
        if isField { if case .string(let text)? = attributes["value"] { return text } else { return "" } }
        return children.lazy.compactMap(\.typedText).first
    }
    /// Gives names to the places where this can be lifted and let go of: to what in here can be, or else to this, for what is around it.
    mutating func take(dragPoints: [NamedPoint], dropPoints: [NamedPoint]) {
        if !dragPoints.isEmpty, !give(to: \.drag, { $0.dragPoints.take(dragPoints) }) { details.dragPoints.take(dragPoints) }
        if !dropPoints.isEmpty, !give(to: \.drop, { $0.dropPoints.take(dropPoints) }) { details.dropPoints.take(dropPoints) }
    }
    private mutating func give(to kind: KeyPath<SpokenDetails, SpokenDrag?>, _ change: (inout SpokenDetails) -> Void) -> Bool {
        if hasDetails, details[keyPath: kind] != nil {
            change(&details)
            return true
        }
        for index in children.indices where children[index].give(to: kind, change) { return true }
        return false
    }
    /// What can be carried in here and is nothing to stop at by itself is carried by this.
    private func takesDrag(_ details: inout SpokenDetails) -> Bool {
        guard hasDetails, !self.details.isMoreThanDrag, self.details.drag != nil || self.details.drop != nil else { return false }
        let own = self.details
        (details.drag, details.drop, details.status) = (own.drag, own.drop, details.status ?? own.status)
        details.dragPoints = own.dragPoints + details.dragPoints
        details.dropPoints = own.dropPoints + details.dropPoints
        return true
    }
    private mutating func takeDrags(into details: inout SpokenDetails) {
        guard controlCount + textCount == 0 || isControl else { return }
        for index in children.indices {
            if children[index].takesDrag(&details) { children[index].details = SpokenDetails(); return }
            children[index].takeDrags(into: &details)
        }
    }
    /// The names that were given in here, for this.
    mutating func takePoints(_ kind: WritableKeyPath<SpokenDetails, [NamedPoint]>) -> [NamedPoint] {
        if hasDetails, !details[keyPath: kind].isEmpty {
            let points = details[keyPath: kind]
            details[keyPath: kind] = []
            return points
        }
        for index in children.indices {
            let points = children[index].takePoints(kind)
            if !points.isEmpty { return points }
        }
        return []
    }
    /// Something that is typed in.
    private var isField: Bool { elementClass == "textfield" || elementClass == "textview" }
    /// Has the first thing in here that a screen reader stops at be where it goes. Whether there is one.
    mutating func take(_ goal: SpokenGoal.Goal) -> Bool {
        guard !isIgnored else { return false }
        if isControl || isText {
            details.goal = goal
            return true
        }
        for index in children.indices where children[index].take(goal) { return true }
        return false
    }
    private var isNamed: Bool { attributes["accessibilityId"] != nil || children.count == 1 && children[0].isNamed }
    /// A screen reader does not know of it: a mask, a shadow, what the app hides.
    private var isIgnored: Bool { attributes["accessibilityNavigation"] == .string("ignored") }
    /// A text, whether the engine laid it out as one label or it is several.
    private var isText: Bool { attributes["accessibilityCategory"] == .string("text") || elementClass == "label" && !Self.used.contains(attributes["accessibilityCategory"]) }
    /// What the page calls each kind of control.
    private static let roles = ["button": "button", "link": "link", "checkbox": "checkbox", "radio": "radio", "input": "slider"]
    /// What can be done something with, which a text may be as well.
    private static let used: [AttributeValue?] = [.string("button"), .string("link"), .string("checkbox"), .string("input")]
    private var textCount: Int { isIgnored ? 0 : isText ? 1 : children.reduce(0) { $0 + $1.textCount } }
    /// Something else that the app gave a name: a picture, a color, a shape.
    private var isLabeled: Bool { attributes["accessibilityLabel"] != nil }
    private var labeledCount: Int { isIgnored ? 0 : isLabeled ? 1 : children.reduce(0) { $0 + $1.labeledCount } }
    /// Also what is read as one: `accessibilityElement(children:)`.
    private var isControl: Bool { !isText && (attributes["accessibilityCategory"] != nil || attributes["accessibilityNavigation"] != nil && attributes["accessibilityNavigation"] != .string("passthrough") || elementClass == "textfield") }
    fileprivate var controlCount: Int { isIgnored || isText ? 0 : isControl ? 1 : children.reduce(0) { $0 + $1.controlCount } }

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

extension ArraySlice<Element> {
    /// Says it of the only control in these.
    mutating func describeControl(_ details: SpokenDetails) {
        guard reduce(0, { $0 + $1.controlCount }) == 1, let index = firstIndex(where: { $0.controlCount == 1 }) else { return }
        self[index].describe([:], details)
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

/// What a control that shows nothing else is called by, and can be shown by elsewhere.
final class DrawnSymbol {
    let name: String?, image: Image
    init(_ name: String?, _ image: Image) { (self.name, self.image) = (name, image) }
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
        attribute(value: value)
    }
    private mutating func attribute(value: AttributeValue?) {
        switch value {
        case nil: bytes.append(0)
        case .bool(let value): bytes.append(value ? 3 : 2)
        case .number(let value): bytes.append(4); double(value)
        case .string(let value): bytes.append(5); string(value)
        case .event: bytes.append(6)
        case .outline(let path, let style): attribute(value: .numbers(Path(numbers: path).strokedPath(style).numbers(CGSize(width: path[0], height: path[1]))))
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

