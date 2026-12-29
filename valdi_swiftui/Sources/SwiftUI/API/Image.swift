import Foundation
import UIKit

/// A symbol as it is drawn: an icon of the engine, and what its name says around it.
struct SymbolDrawing: Equatable {
    enum Plate { case circle, square }
    var icon: String
    var isFilled = false
    /// The shape around the icon: `.circle` of `plus.circle`.
    var plate: Plate?
    var isSlashed = false

    /// The names of SF Symbols, whose drawings Apple allows on its systems only, and the engine's icon that means the same.
    static let icons: [String: String] = [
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
        "fanblades": "fan", "doc": "document", "paperplane": "send", "cpu": "chip", "memorychip": "chip", "lock.shield": "shield", "bolt.shield": "shield", "globe": "globe",
        "arrow.right": "arrowRight", "arrow.up.arrow.down": "arrowsVertical", "arrow.down.to.line": "arrowToLine",
        "arrow.down.and.line.horizontal.and.arrow.up": "compress", "rectangle.compress.vertical": "compress",
        "arrow.up.and.line.horizontal.and.arrow.down": "spread", "arrow.up.left.and.arrow.down.right": "expand", "arrow.counterclockwise": "rewind",
        "clock.arrow.circlepath": "history", "clock": "clock", "archivebox": "archive", "banknote": "money", "book": "book", "building.2": "building",
        "cart": "cart", "chart.bar.doc.horizontal": "report", "doc.text": "text", "doc.plaintext": "text", "text.alignleft": "textLines", "doc.on.doc": "copy",
        "plus.square.on.square": "duplicate", "circle": "circle", "circle.dotted": "circleDotted", "circle.dotted.circle": "circleDotted", "oval": "oval",
        "circle.hexagongrid": "honeycomb", "dial.low": "dial", "dot.radiowaves.left.and.right": "antenna", "drop": "drop", "eraser": "eraser",
        "exclamationmark.octagon": "octagon", "xmark.octagon": "octagonClose", "externaldrive": "drive", "externaldrive.connected.to.line.below": "drive",
        "eyedropper": "eyedropper", "film": "film", "folder.badge.plus": "folderPlus", "humidity": "humidity", "icloud.and.arrow.down": "cloudDownload",
        "iphone": "phone", "iphone.gen3": "phone", "key": "key", "key.radiowaves.forward": "key", "lightbulb": "bulb", "light.spectrum.horizontal": "spectrum",
        "lock.open": "lockOpen", "nosign": "forbidden", "paintbrush": "brush", "paintbrush.pointed": "brush", "play.rectangle": "videoFrame",
        "point.topleft.down.to.point.bottomright.curvepath": "path", "ruler": "ruler", "safari": "compass", "scalemass": "scale", "sidebar.trailing": "sidebar",
        "snowflake": "snowflake", "square.grid.3x3": "gridSmall", "stop": "stop", "thermometer.medium": "thermometer", "tree": "tree", "viewfinder": "viewfinder",
        "wind": "wind", "wrench.and.screwdriver": "wrench", "checkmark.seal": "seal", "checkmark.shield": "shieldCheck", "printer.filled.and.paper": "printer",
        "printer.dotmatrix.filled.and.paper": "printer", "square.2.layers.3d.top.filled": "layers", "square.2.layers.3d": "layers",
        "square.stack.3d.down.right": "layers", "square.and.arrow.up.on.square": "share", "square.and.arrow.down.on.square": "download",
        "exclamationmark.bubble": "chat", "arrow.up.doc": "document", "doc.zipper": "archive",
        "cursorarrow": "cursor", "cursorarrow.and.square.on.square.dashed": "selection", "scissors": "scissors", "rotate.3d": "orbit",
        "exclamationmark.shield": "shieldAlert", "gauge.with.dots.needle.50percent": "gauge", "hare": "hare", "tortoise": "tortoise",
        "thermometer.sun": "thermometer", "arrow.down.to.line.compact": "arrowToLine", "square.on.square.intersection.dashed": "duplicate",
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
            default:
                // A badge is too small to be drawn here: `folder.badge.gearshape` is a folder.
                guard let badge = parts.firstIndex(where: { $0.hasSuffix("badge") }) else { return nil }
                parts.removeSubrange(badge...)
            }
        }
        icon = Self.icons[parts.joined(separator: ".")]!
        (isFilled, isSlashed, self.plate) = (filled, slashed, plate)
    }

    /// What a filled symbol is made of: closed parts are filled, what lies inside of one is drawn on it, and the rest are lines.
    struct Parts: Equatable { var filled = "", lines = "", onTop = "" }
    /// Those whose lines do not tell what is to be filled.
    private static let filledIcons = [
        "printer": Parts(filled: "R 7 3.5 10 2 0.5 R 3.5 8 17 8.5 2 R 7 12.5 10 8 1.5", onTop: "M6 16.8 L6 11.6 L18 11.6 L18 16.8 M9.5 15 L14.5 15 M9.5 18 L14.5 18"),
    ]
    /// Whether there is a filled one of an icon, which `symbolVariant(.fill)` has to know: a cross stays a cross.
    var hasFill: Bool {
        guard let outline = iconOutlines[icon], !["search", "sliders", "scissors", "checklist", "wifi", "antenna", "swap", "orbit"].contains(icon) else { return false }
        return icon == "house" || outline.contains { "ORZ".contains($0) }
    }
    static func parts(of icon: String, _ outline: String) -> Parts { filledIcons[icon] ?? parts(outline) }
    static func parts(_ outline: String) -> Parts {
        var single: [String] = []
        for token in outline.split(separator: " ") {
            if "MOR".contains(token.first!) || single.isEmpty { single.append(String(token)) } else { single[single.count - 1] += " " + token }
        }
        let grid = CGRect(x: 0, y: 0, width: 24, height: 24)
        var parts = Parts(), bodies: [CGRect] = []
        let closed = single.filter { !$0.hasPrefix("M") || $0.hasSuffix("Z") }
        // Lines alone, such as those of a house, stand for what is between them.
        guard !closed.isEmpty else { return Parts(filled: outline) }
        for piece in closed + single.filter({ !closed.contains($0) }) {
            let box = path(piece, in: grid).boundingRect
            if bodies.contains(where: { $0.insetBy(dx: -0.5, dy: -0.5).contains(box) }) { parts.onTop += piece + " " }
            else if closed.contains(piece) { parts.filled += piece + " "; bodies.append(box) }
            else { parts.lines += piece + " " }
        }
        return parts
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
    let content: Content
    var isResizable = false
    enum Content: Equatable {
        case symbol(String)
        case picture(CGImage, scale: CGFloat)
        static func == (a: Content, b: Content) -> Bool {
            switch (a, b) {
            case let (.symbol(a), .symbol(b)): a == b
            case let (.picture(a, scaleOfA), .picture(b, scaleOfB)): a === b && scaleOfA == scaleOfB
            default: false
            }
        }
    }
    nonisolated public init(systemName: String) { content = .symbol(systemName) }
    /// `scale` is the picture's pixels to a point. A screen reader does not say it.
    nonisolated public init(decorative cgImage: CGImage, scale: CGFloat) { content = .picture(cgImage, scale: scale) }
    nonisolated public func resizable() -> Image {
        var copy = self
        copy.isResizable = true
        return copy
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { ImageNode(view, context) }
}

@MainActor private final class ImageNode: _TypedNode<Image> {
    private var item: LayoutItem!
    /// What gives a picture to the renderer, for as long as it is here.
    private var shown: UIImageView?

    override init(_ view: Image, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { [item] }
    override func evaluate() {
        switch view.content {
        case .symbol(let name):
            show(nil)
            if let symbol = item as? SymbolItem { symbol.name = name } else { item = SymbolItem(self, name) }
            graph.invalidateLayout()
        case .picture(let image, let scale):
            let shown = show(UIImage(cgImage: image))!
            let size = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
            // The next picture of a camera takes the place of the last: nothing is laid out again for it.
            if let picture = item as? PictureItem, picture.size == size, picture.isResizable == view.isResizable { return }
            item = PictureItem(self, shown, size)
            graph.invalidateLayout()
        }
    }
    @discardableResult private func show(_ image: UIImage?) -> UIImageView? {
        if let shown, image != nil { shown.image = image } else {
            if let shown { UIDisplay._setShown(shown, false) }
            shown = image.map { UIImageView(image: $0) }
            if let shown { UIDisplay._setShown(shown, true) }
        }
        return shown
    }
    override func unmount() {
        super.unmount()
        show(nil)
    }
}

@MainActor private final class PictureItem: LayoutItem {
    private let shown: UIImageView
    let size: CGSize, isResizable: Bool
    init(_ node: ImageNode, _ shown: UIImageView, _ size: CGSize) {
        (self.shown, self.size, isResizable) = (shown, size, node.view.isResizable)
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { isResizable ? proposal.replacingUnspecifiedDimensions(by: size) : size }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        pass.add(elementID("picture"), "ExternalTextureView", frame, ["externalTextureId": .number(Double(shown._picture!))])
    }
}

@MainActor private final class SymbolItem: LayoutItem {
    private static var missing: Set<String> = []
    private unowned let node: ImageNode
    var name: String
    init(_ node: ImageNode, _ name: String) {
        (self.node, self.name) = (node, name)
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
        guard let symbol = SymbolDrawing(systemName: name)?.with(node.environment.symbolVariants), let outline = iconOutlines[symbol.icon] else {
            // As on iOS: nothing is drawn, and the log says why.
            if Self.missing.insert(name).inserted { print("No symbol named '\(name)' found") }
            return
        }
        let bounds = CGRect(origin: .zero, size: frame.size), side = min(frame.width, frame.height)
        let tint = ForegroundStyle()._resolve(in: node.environment).paint.color, color = tint.css
        // What is drawn on a filled part has to be seen on it.
        let onTop = tint.isLight || node.environment.colorScheme == .dark ? "rgba(0, 0, 0, 0.75)" : "white"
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
            pass.elements[pass.elements.count - 1].symbolName = SymbolNames.name(of: name, in: node.environment.locale)
        }
        guard let plate = symbol.plate else {
            if symbol.isFilled {
                let parts = SymbolDrawing.parts(of: symbol.icon, outline)
                shape("icon", SymbolDrawing.path(parts.filled, in: bounds), stroke: color, fill: color, width: line)
                if !parts.lines.isEmpty { shape("lines", SymbolDrawing.path(parts.lines, in: bounds), stroke: color, width: line) }
                if !parts.onTop.isEmpty { shape("onTop", SymbolDrawing.path(parts.onTop, in: bounds), stroke: onTop, width: line) }
            } else { shape("icon", SymbolDrawing.path(outline, in: bounds), stroke: color, width: line) }
            if symbol.isSlashed { shape("slash", SymbolDrawing.path("M4 4 L20 20", in: bounds), stroke: color, width: line) }
            return
        }
        shape("plate", SymbolDrawing.path(plate == .circle ? "O 12 12 9.5" : "R 3 3 18 18 4", in: bounds), stroke: color, fill: symbol.isFilled ? color : nil, width: line)
        shape("icon", SymbolDrawing.path(outline, in: bounds.insetBy(dx: side * 0.22, dy: side * 0.22)), stroke: symbol.isFilled ? onTop : color, width: line)
    }
}

/// What is made of a symbol whose name does not say it.
public struct SymbolVariants: Hashable, Sendable {
    var isFilled = false, isSlashed = false
    var plate: SymbolDrawing.Plate?
    public static let none = SymbolVariants(), fill = SymbolVariants(isFilled: true), slash = SymbolVariants(isSlashed: true)
    public static let circle = SymbolVariants(plate: .circle), square = SymbolVariants(plate: .square)
    public var fill: SymbolVariants { joined(with: .fill) }
    public var slash: SymbolVariants { joined(with: .slash) }
    public var circle: SymbolVariants { joined(with: .circle) }
    public var square: SymbolVariants { joined(with: .square) }
    func joined(with other: SymbolVariants) -> SymbolVariants {
        SymbolVariants(isFilled: isFilled || other.isFilled, isSlashed: isSlashed || other.isSlashed, plate: other.plate ?? plate)
    }
}
extension SymbolDrawing {
    func with(_ variants: SymbolVariants) -> SymbolDrawing {
        var symbol = self
        symbol.plate = plate ?? variants.plate
        symbol.isSlashed = isSlashed || variants.isSlashed
        symbol.isFilled = isFilled || variants.isFilled && (symbol.plate != nil || hasFill)
        return symbol
    }
}
private enum SymbolVariantsKey: EnvironmentKey { static let defaultValue = SymbolVariants.none }
extension EnvironmentValues { public var symbolVariants: SymbolVariants { get { self[SymbolVariantsKey.self] } set { self[SymbolVariantsKey.self] = newValue } } }
private struct SymbolVariantModifier: ViewModifier {
    let variant: SymbolVariants
    @Environment(\.symbolVariants) private var around
    func body(content: Content) -> some View { content.environment(\.symbolVariants, variant == .none ? .none : around.joined(with: variant)) }
}
extension View { nonisolated public func symbolVariant(_ variant: SymbolVariants) -> some View { modifier(SymbolVariantModifier(variant: variant)) } }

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
