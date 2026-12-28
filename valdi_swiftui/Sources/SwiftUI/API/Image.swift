import Foundation

/// A symbol as it is drawn: an icon of the engine, and what its name says around it.
struct SymbolDrawing: Equatable {
    enum Plate { case circle, square }
    var icon: String
    var isFilled = false
    /// The shape around the icon: `.circle` of `plus.circle`.
    var plate: Plate?
    var isSlashed = false

    /// The names of SF Symbols, whose drawings Apple allows on its systems only, and the engine's icon that means the same.
    fileprivate static let icons: [String: String] = [
        "plus": "plus", "minus": "minus", "xmark": "close", "checkmark": "check", "chevron.down": "chevronDown", "chevron.up": "chevronUp",
        "chevron.left": "chevronLeft", "chevron.right": "chevronRight", "chevron.backward": "chevronLeft", "chevron.forward": "chevronRight",
        "chevron.up.chevron.down": "chevronUpDown", "arrow.down": "arrowDown", "arrow.up": "arrowUp", "arrow.left": "arrowLeft",
        "arrow.left.arrow.right": "swap", "magnifyingglass": "search", "star": "star", "heart": "heart", "bolt": "bolt", "sparkles": "sparkle",
        "sun.max": "sun", "moon": "moon", "music.note": "music", "play": "play", "pause": "pause", "wifi": "wifi", "scope": "target",
        "square.stack.3d.up": "layers", "square.3.layers.3d": "layers", "arrow.clockwise": "refresh", "envelope": "mail", "shield": "shield",
        "circle.lefthalf.filled": "contrast", "face.smiling": "smile", "hand.thumbsup": "thumbsUp", "flame": "flame", "record.circle": "record",
        "square.grid.2x2": "grid", "bubble.left": "chat", "checklist": "checklist", "mic": "mic", "waveform": "waveform", "list.bullet": "list",
        "trash": "trash", "exclamationmark.triangle": "warning", "info": "info", "questionmark": "question", "exclamationmark": "exclamation",
        "ellipsis": "ellipsis", "paintpalette": "palette", "cube": "cube", "cube.transparent": "cube", "shippingbox": "cube", "folder": "folder",
        "square.and.arrow.up": "share", "square.and.arrow.down": "download", "arrow.uturn.backward": "undo", "arrow.uturn.forward": "redo",
        "slider.horizontal.3": "sliders", "printer": "printer", "terminal": "terminal", "lock": "lock", "house": "house", "eye": "eye",
        "fanblades": "fan", "doc": "document", "paperplane": "send", "cpu": "chip", "memorychip": "chip", "globe": "globe",
    ]

}
extension SymbolDrawing {
    init?(systemName name: String) {
        var parts = name.split(separator: ".").map(String.init)
        var filled = false, slashed = false
        var plate: Plate?
        // The whole name first: `circle` belongs to the name of `record.circle`.
        while Self.icons[parts.joined(separator: ".")] == nil {
            guard parts.count > 1, let last = parts.popLast() else { return nil }
            switch last {
            case "fill" where !filled: filled = true
            case "slash" where !slashed: slashed = true
            case "circle" where plate == nil: plate = .circle
            case "square" where plate == nil: plate = .square
            default: return nil
            }
        }
        icon = Self.icons[parts.joined(separator: ".")]!
        (isFilled, isSlashed, self.plate) = (filled, slashed, plate)
    }

    /// The path of an outline of the engine, whose grid is 24 by 24, in `rect`.
    static func path(_ outline: String, in rect: CGRect) -> Path {
        var path = Path()
        let scale = min(rect.width, rect.height) / 24
        let left = rect.midX - 12 * scale, top = rect.midY - 12 * scale
        var numbers: [CGFloat] = []
        var command: Character = " "
        func point(_ index: Int) -> CGPoint { CGPoint(x: left + numbers[index] * scale, y: top + numbers[index + 1] * scale) }
        func finish() {
            switch command {
            case "M": path.move(to: point(0))
            case "L": path.addLine(to: point(0))
            case "Q": path.addQuadCurve(to: point(2), control: point(0))
            case "C": path.addCurve(to: point(4), control1: point(0), control2: point(2))
            case "Z": path.closeSubpath()
            case "O":
                let center = point(0), radius = numbers[2] * scale
                path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            case "R":
                path.addRoundedRect(in: CGRect(origin: point(0), size: CGSize(width: numbers[2] * scale, height: numbers[3] * scale)),
                                    cornerSize: CGSize(width: numbers[4] * scale, height: numbers[4] * scale))
            default: break
            }
            numbers = []
        }
        for token in outline.split(separator: " ") {
            var token = token
            if let first = token.first, first.isLetter {
                finish()
                command = first
                token = token.dropFirst()
            }
            if let number = Double(token) { numbers.append(CGFloat(number)) }
        }
        finish()
        return path
    }
}

public struct Image: View, Equatable {
    public enum Scale: Hashable, Sendable { case small, medium, large }
    public enum ResizingMode: Hashable, Sendable { case tile, stretch }
    let systemName: String
    var isResizable = false
    nonisolated public init(systemName: String) { self.systemName = systemName }
    nonisolated public func resizable() -> Image {
        var copy = self
        copy.isResizable = true
        return copy
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { SymbolItem($0) } }
}

@MainActor private final class SymbolItem: LayoutItem {
    private static var missing: Set<String> = []
    private unowned let node: LeafNode<Image>
    init(_ node: LeafNode<Image>) {
        self.node = node
        super.init(node.graph)
    }
    /// A symbol is a little higher than the text it stands in.
    private var side: CGFloat {
        let scale: CGFloat = switch node.environment.imageScale { case .small: 0.8; case .medium: 1; case .large: 1.28 }
        return ((node.environment.font ?? .body).size * 1.2 * scale).rounded()
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let own = CGSize(width: side, height: side)
        return node.view.isResizable ? proposal.replacingUnspecifiedDimensions(by: own) : own
    }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        // It stands on the line with the text beside it.
        guard key.id == ObjectIdentifier(FirstTextBaselineID.self) || key.id == ObjectIdentifier(LastTextBaselineID.self) else { return nil }
        return dimensions.height * 0.82
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        guard let symbol = SymbolDrawing(systemName: node.view.systemName), let outline = iconOutlines[symbol.icon] else {
            // As on iOS: nothing is drawn, and the log says why.
            if Self.missing.insert(node.view.systemName).inserted { print("No symbol named '\(node.view.systemName)' found") }
            return
        }
        let bounds = CGRect(origin: .zero, size: frame.size), side = min(frame.width, frame.height)
        let color = ForegroundStyle()._resolve(in: node.environment).paint.color.css
        let weight = (node.environment.fontWeight ?? node.environment.font?.weight ?? .regular).rawValue
        let line = side * (weight > Font.Weight.medium.rawValue ? 0.1 : 0.075)
        func shape(_ purpose: String, _ path: Path, stroke: String?, fill: String? = nil, width: CGFloat) {
            var attributes: [String: AttributeValue] = ["path": .numbers(path.numbers(frame.size))]
            if let fill { attributes["fillColor"] = .string(fill) }
            if let stroke {
                attributes["strokeColor"] = .string(stroke)
                attributes["strokeWidth"] = .number(Double(width))
                attributes["strokeCap"] = .string("round")
                attributes["strokeJoin"] = .string("round")
            }
            pass.add(elementID(purpose), "shape", frame, attributes)
            pass.elements[pass.elements.count - 1].symbolName = node.view.systemName.replacingOccurrences(of: ".", with: " ")
        }
        guard let plate = symbol.plate else {
            shape("icon", SymbolDrawing.path(outline, in: bounds), stroke: color, fill: symbol.isFilled ? color : nil, width: line)
            if symbol.isSlashed { shape("slash", SymbolDrawing.path("M4 4 L20 20", in: bounds), stroke: color, width: line) }
            return
        }
        shape("plate", SymbolDrawing.path(plate == .circle ? "O 12 12 9.5" : "R 3 3 18 18 4", in: bounds), stroke: color, fill: symbol.isFilled ? color : nil, width: line)
        shape("icon", SymbolDrawing.path(outline, in: bounds.insetBy(dx: side * 0.22, dy: side * 0.22)), stroke: symbol.isFilled ? "white" : color, width: line)
    }
}

private enum ImageScaleKey: EnvironmentKey { static let defaultValue = Image.Scale.medium }
extension EnvironmentValues { public var imageScale: Image.Scale { get { self[ImageScaleKey.self] } set { self[ImageScaleKey.self] = newValue } } }
extension View { nonisolated public func imageScale(_ scale: Image.Scale) -> some View { environment(\.imageScale, scale) } }

public struct Label<Title: View, Icon: View>: View {
    nonisolated(unsafe) let title: Title
    nonisolated(unsafe) let icon: Icon
    nonisolated public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {
        self.title = title()
        self.icon = icon()
    }
    @Environment(\.labelStyle) private var style
    public var body: some View { styled(style) }
    private func styled<S: LabelStyle>(_ style: S) -> AnyView {
        AnyView(style.makeBody(configuration: LabelStyleConfiguration(title: .init(view: AnyView(title)), icon: .init(view: AnyView(icon)), name: spokenText(of: title))))
    }
}
@MainActor @preconcurrency public protocol LabelStyle {
    associatedtype Body: View
    typealias Configuration = LabelStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct LabelStyleConfiguration {
    public struct Title: View { let view: AnyView; public var body: some View { view } }
    public struct Icon: View { let view: AnyView; public var body: some View { view } }
    public let title: Title
    public let icon: Icon
    let name: String?
}
public struct DefaultLabelStyle: LabelStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { HStack(alignment: .firstTextBaseline, spacing: 8) { configuration.icon; configuration.title } }
}
public struct IconOnlyLabelStyle: LabelStyle {
    nonisolated public init() {}
    /// The title is still what a screen reader says.
    public func makeBody(configuration: Configuration) -> some View { configuration.icon.accessibility(configuration.name.map { ["accessibilityLabel": .string($0)] } ?? [:]) }
}
public struct TitleOnlyLabelStyle: LabelStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.title }
}
extension LabelStyle where Self == DefaultLabelStyle { nonisolated public static var automatic: DefaultLabelStyle { DefaultLabelStyle() } }
extension LabelStyle where Self == DefaultLabelStyle { nonisolated public static var titleAndIcon: DefaultLabelStyle { DefaultLabelStyle() } }
extension LabelStyle where Self == IconOnlyLabelStyle { nonisolated public static var iconOnly: IconOnlyLabelStyle { IconOnlyLabelStyle() } }
extension LabelStyle where Self == TitleOnlyLabelStyle { nonisolated public static var titleOnly: TitleOnlyLabelStyle { TitleOnlyLabelStyle() } }
private enum LabelStyleKey: EnvironmentKey { static var defaultValue: any LabelStyle { MainActor.assumeIsolated { UncheckedBox(DefaultLabelStyle()) }.value } }
extension EnvironmentValues { var labelStyle: any LabelStyle { get { self[LabelStyleKey.self] } set { self[LabelStyleKey.self] = newValue } } }
extension View { nonisolated public func labelStyle<S: LabelStyle>(_ style: S) -> some View { environment(\.labelStyle, style) } }
extension Label where Title == Text, Icon == Image {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage name: String) { self.init { Text(titleKey) } icon: { Image(systemName: name) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage name: String) { self.init { Text(title) } icon: { Image(systemName: name) } }
}
extension Button where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { SwiftUI.Label(title, systemImage: systemImage) }
    }
}
