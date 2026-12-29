import Foundation
import UIKit

/// A symbol as it is drawn: an icon of the engine, and what its name says around it.
struct SymbolDrawing: Hashable {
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
        "ellipsis": "ellipsis", "paintpalette": "palette", "cube": "cube", "cube.transparent": "cubeOpen", "shippingbox": "cube", "folder": "folder",
        "square.and.arrow.up": "share", "square.and.arrow.down": "download", "arrow.uturn.backward": "undo", "arrow.uturn.forward": "redo",
        "slider.horizontal.3": "sliders", "printer": "printer", "terminal": "terminal", "lock": "lock", "house": "house", "eye": "eye",
        "fanblades": "fan", "doc": "document", "paperplane": "send", "cpu": "chip", "memorychip": "chip", "lock.shield": "shield", "bolt.shield": "shield", "globe": "globe",
        "arrow.right": "arrowRight", "arrow.up.arrow.down": "arrowsVertical", "arrow.down.to.line": "arrowToLine",
        "arrow.down.and.line.horizontal.and.arrow.up": "compress", "rectangle.compress.vertical": "compress",
        "arrow.up.and.line.horizontal.and.arrow.down": "spread", "arrow.up.left.and.arrow.down.right": "expand", "arrow.counterclockwise": "rewind",
        "clock.arrow.circlepath": "history", "clock": "clock", "archivebox": "archive", "banknote": "money", "book": "book", "building.2": "building",
        "cart": "cart", "chart.bar.doc.horizontal": "report", "doc.text": "text", "doc.plaintext": "page", "text.alignleft": "textLines", "doc.on.doc": "copy",
        "plus.square.on.square": "duplicate", "circle": "circle", "circle.dotted": "circleDotted", "circle.dotted.circle": "circleDotted", "oval": "oval",
        "circle.hexagongrid": "honeycomb", "dial.low": "dial", "dot.radiowaves.left.and.right": "antenna", "drop": "drop", "eraser": "eraser",
        "exclamationmark.octagon": "octagon", "xmark.octagon": "octagonClose", "externaldrive": "drive", "externaldrive.connected.to.line.below": "drive",
        "eyedropper": "eyedropper", "film": "film", "folder.badge.plus": "folderPlus", "humidity": "humidity", "icloud.and.arrow.down": "cloudDownload",
        "iphone": "phone", "iphone.gen3": "phone", "key": "key", "key.radiowaves.forward": "key", "lightbulb": "bulb", "light.spectrum.horizontal": "spectrum",
        "lock.open": "lockOpen", "nosign": "forbidden", "paintbrush": "brush", "paintbrush.pointed": "brush", "play.rectangle": "videoFrame",
        "point.topleft.down.to.point.bottomright.curvepath": "path", "ruler": "ruler", "safari": "compass", "scalemass": "scale", "sidebar.trailing": "sidebar",
        "snowflake": "snowflake", "square.grid.3x3": "gridSmall", "stop": "stop", "thermometer.medium": "thermometer", "tree": "tree", "viewfinder": "viewfinder",
        "wind": "wind", "wrench.and.screwdriver": "tools", "checkmark.seal": "seal", "checkmark.shield": "shieldCheck", "printer.filled.and.paper": "printer",
        "printer.dotmatrix.filled.and.paper": "printer", "square.2.layers.3d.top.filled": "layersTwo", "square.2.layers.3d": "layersTwo",
        "square.stack.3d.down.right": "layers", "square.and.arrow.up.on.square": "share", "square.and.arrow.down.on.square": "downloadStack",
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
        // Here it is part of the name, not a variant of it.
        (isFilled, isSlashed, self.plate) = (filled || name == "square.2.layers.3d.top.filled", slashed, plate)
    }

    /// What a filled symbol is made of: closed parts are filled, what lies inside of one is left out of it, and the rest are lines.
    /// `cut` is what is left out as a whole, `onTop` along its lines, whose width is that of the symbol's or `share` of it.
    struct Parts: Equatable { var filled = "", lines = "", onTop = "", cut = "", share: CGFloat = 1 }
    /// Those whose lines do not tell what is to be filled.
    private static let filledIcons = [
        "printer": Parts(filled: "R 6.5 3 11 0.8 0.3 M5 6.4 L19 6.4 Q 21 6.4 21 8.4 L21 15.2 Q 21 17.2 19.5 17.2 L19.5 12 Q 19.5 10.4 17.9 10.4 L6.1 10.4 Q 4.5 10.4 4.5 12 L4.5 17.2 Q 3 17.2 3 15.2 L3 8.4 Q 3 6.4 5 6.4 Z R 7 12.8 10 7.7 1", onTop: "M9.6 15 L14.4 15 M9.6 18.1 L14.4 18.1", cut: "O 17.2 8.4 1", share: 0.65),
        "compass": Parts(filled: "O 12 12 8.5", cut: "M16.5 7.5 L13.9 13.8 L7.5 16.5 L10.1 10.2 Z O 12 12 1.1"),
        "cubeOpen": Parts(filled: "M13.20 9.95 L13.20 3.67 L18.78 6.81 Z M14.45 12.00 L20.00 8.88 L20.00 15.12 Z M13.20 14.05 L18.78 17.19 L13.20 20.32 Z M10.80 14.05 L10.80 20.33 L5.22 17.19 Z M9.55 12.00 L4.00 15.12 L4.00 8.88 Z M10.80 9.95 L5.22 6.81 L10.80 3.68 Z", lines: "M11 5.1 L13 5.1 M11 8.4 L13 8.4 M5.9 14.3 L6.9 16 M8.8 12.65 L9.8 14.35 M18.1 14.3 L17.1 16 M15.2 12.65 L14.2 14.35"),
        "folder": Parts(filled: iconOutlines["folder"]!, onTop: "M5 9.9 L19 9.9"),
        "building": Parts(filled: "R 3.8 2.3 10 19.4 1.6 R 13.8 8.2 6.4 13.5 1.6", onTop: "M7.2 6.6 L7.3 6.6 M10.3 6.6 L10.4 6.6 M7.2 10.6 L7.3 10.6 M10.3 10.6 L10.4 10.6 M7.2 14.6 L7.3 14.6 M10.3 14.6 L10.4 14.6 M17.4 12.4 L17.5 12.4 M17.4 16.6 L17.5 16.6"),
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

    /// How much of the grid is an em of the font a symbol stands in.
    static let em: CGFloat = 18.4
    /// The shape around the icon, and how much smaller the icon is inside of it.
    static func outline(of plate: Plate) -> String { plate == .circle ? "O 12 12 8.2" : "R 4.1 4.1 15.8 15.8 3.8" }
    static let shareOfPlate: CGFloat = 0.6
    /// What of the grid is drawn on, without the width of the lines.
    var box: CGRect {
        let grid = CGRect(x: 0, y: 0, width: 24, height: 24)
        if let plate { return Self.path(Self.outline(of: plate), in: grid).boundingRect }
        let outline = iconOutlines[icon] ?? "", parts = isFilled ? Self.parts(of: icon, outline) : Parts(lines: outline)
        let box = [parts.filled, parts.lines].filter { !$0.isEmpty }.map { Self.path($0, in: grid).boundingRect }.reduce(CGRect.null) { $0.union($1) }
        return isSlashed ? box.union(CGRect(x: 4, y: 4, width: 16, height: 16)) : box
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
    var symbolStyle = SymbolStyle()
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
    nonisolated func isSameSymbol(as other: Image) -> Bool {
        if case .symbol(let name) = content, case .symbol(let otherName) = other.content { name == otherName && isResizable == other.isResizable } else { false }
    }
    /// What a screen reader calls it where it stands in a text. Only symbols have names.
    nonisolated func spokenName(in locale: Locale) -> String? {
        guard case .symbol(let name) = content, SymbolDrawing(systemName: name) != nil else { return nil }
        return SymbolNames.name(of: name, in: locale)
    }
    nonisolated public func resizable() -> Image {
        var copy = self
        copy.isResizable = true
        return copy
    }
    /// The picture, unless it is a symbol, and how large it is.
    var picture: (CGImage, CGSize)? {
        guard case .picture(let picture, let scale) = content else { return nil }
        return (picture, CGSize(width: CGFloat(picture.width) / scale, height: CGFloat(picture.height) / scale))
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
    private unowned let node: ImageNode
    private let shown: UIImageView
    let size: CGSize, isResizable: Bool
    init(_ node: ImageNode, _ shown: UIImageView, _ size: CGSize) {
        self.node = node
        (self.shown, self.size, isResizable) = (shown, size, node.view.isResizable)
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { isResizable ? proposal.replacingUnspecifiedDimensions(by: size) : size }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        if node.environment.isRedacted { return drawPlaceholder(nil, ForegroundStyle()._resolve(in: node.environment), frame, &pass) }
        pass.add(elementID("picture"), "ExternalTextureView", frame, ["externalTextureId": .number(Double(shown._picture!))])
    }
}

@MainActor private final class SymbolItem: LayoutItem {
    private static var missing: Set<String> = []
    private unowned let node: ImageNode
    private lazy var change = ContentChange(graph)
    var name: String
    init(_ node: ImageNode, _ name: String) {
        (self.node, self.name) = (node, name)
        super.init(node.graph)
    }
    /// The size of the font, as the scale of the image has it.
    private var em: CGFloat {
        let scale: CGFloat = switch node.environment.imageScale { case .small: 0.8; case .medium: 1; case .large: 1.28 }
        return (node.environment.font ?? .body).pointSize(in: node.environment.dynamicTypeSize) * scale
    }
    private var symbol: SymbolDrawing? {
        guard let symbol = SymbolDrawing(systemName: name)?.with(node.environment.symbolVariants), iconOutlines[symbol.icon] != nil else { return nil }
        return symbol
    }
    /// Signs, whose lines are as thick as those of the letters beside them. Those of a picture are finer.
    private static let signs: Set = ["plus", "minus", "close", "check", "search", "chevronDown", "chevronUp", "chevronLeft", "chevronRight", "chevronUpDown", "arrowDown", "arrowUp", "arrowLeft", "arrowRight", "swap"]
    /// The width of the lines, of an em.
    private var line: CGFloat {
        let width: CGFloat = switch (node.environment.fontWeight ?? node.environment.font?.weight ?? .regular).rawValue {
        case ..<Font.Weight.regular.rawValue: 0.07
        case ..<Font.Weight.medium.rawValue: 0.095
        case ..<Font.Weight.semibold.rawValue: 0.112
        case ..<Font.Weight.bold.rawValue: 0.129
        case ..<Font.Weight.heavy.rawValue: 0.142
        default: 0.158
        }
        return symbol.map { $0.plate == nil && Self.signs.contains($0.icon) } == true ? width : width * 0.8
    }
    /// Every layout asks for it, and the same few symbols are all over an app.
    private static var boxes: [SymbolDrawing: CGRect] = [:]
    private func box(of symbol: SymbolDrawing) -> CGRect {
        if let box = Self.boxes[symbol] { return box }
        let box = symbol.box
        Self.boxes[symbol] = box
        return box
    }
    /// What is drawn on, in ems: a symbol is as high as its drawing.
    private var ink: CGSize {
        guard let box = symbol.map(box(of:)) else { return .zero }
        return CGSize(width: box.width / SymbolDrawing.em + line, height: box.height / SymbolDrawing.em + line)
    }
    /// The room at either side of the drawing, in ems, as the letters of a font have it.
    private let bearing: CGFloat = 0.09
    /// That above and below it, which rows and tiles are the higher for.
    private var room: (above: CGFloat, below: CGFloat) {
        guard let symbol else { return (0, 0) }
        if symbol.plate != nil { return (0.09, 0.09) }
        return switch symbol.icon { case "folder": (0.05, 0.05); case "download", "downloadStack", "share": (0.18, 0.055); default: (0.075, 0.075) }
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let ink = ink, room = room, own = CGSize(width: (ink.width + 2 * bearing) * em, height: (ink.height + room.above + room.below) * em)
        return node.view.isResizable ? proposal.replacingUnspecifiedDimensions(by: own) : own
    }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        // Its middle is that of the capitals beside it, whatever its scale.
        guard key.id == ObjectIdentifier(FirstTextBaselineID.self) || key.id == ObjectIdentifier(LastTextBaselineID.self) else { return nil }
        let room = room, whole = ink.height + room.above + room.below
        let middle = whole > 0 ? dimensions.height * (room.above + ink.height / 2) / whole : dimensions.height / 2
        return middle + 0.352 * (node.environment.font ?? .body).pointSize(in: node.environment.dynamicTypeSize)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let first = pass.elements.count
        draw(frame, &pass)
        change.follow(node.environment.contentTransition, symbol, &pass, from: first)
    }
    private func draw(_ frame: CGRect, _ pass: inout RenderPass) {
        guard let symbol, let outline = iconOutlines[symbol.icon] else {
            // As on iOS: nothing is drawn, and the log says why.
            if Self.missing.insert(name).inserted { print("No symbol named '\(name)' found") }
            return
        }
        let ink = ink
        guard ink.width > 0, ink.height > 0 else { return }
        if node.environment.isRedacted { return drawPlaceholder(nil, ForegroundStyle()._resolve(in: node.environment), frame, &pass) }
        guard let pose = node.environment.symbolPose else { return draw(symbol, outline, nil, frame, &pass) }
        // An effect moves it in an element of its own.
        pass.add(elementID("posed"), "view", frame, [
            "opacity": .number(pose.opacity), "scaleX": .number(pose.scale), "scaleY": .number(pose.scale), "rotation": .number(pose.turn),
            "translationX": .number(pose.x * Double(frame.height)), "translationY": .number(pose.y * Double(frame.height)),
        ]) { draw(symbol, outline, pose, CGRect(origin: .zero, size: frame.size), &$0) }
    }
    private func draw(_ symbol: SymbolDrawing, _ outline: String, _ pose: SymbolPose?, _ frame: CGRect, _ pass: inout RenderPass) {
        let ink = ink, room = room, box = box(of: symbol)
        // Where an em is drawn as so many points, the drawing is as large as the frame lets it.
        let em = min(frame.width / (ink.width + 2 * bearing), frame.height / (ink.height + room.above + room.below)), unit = em / SymbolDrawing.em, line = line * em
        let grid = CGRect(x: frame.width / 2 - box.midX * unit, y: frame.height / 2 + (room.above - room.below) / 2 * em - box.midY * unit, width: 24 * unit, height: 24 * unit)
        let layers = SymbolLayers(symbol, node.view.symbolStyle, node.environment)
        func shape(_ purpose: String, _ path: Path, isStroked: Bool = true, isFilled: Bool = false, layer: Int = 0) {
            let style = layers[layer], first = pass.elements.count
            if case .color(let color) = style.paint, style.shadows.isEmpty, style.blend == .normal {
                var attributes: [String: AttributeValue] = ["path": .numbers(path.numbers(frame.size))]
                if isFilled {
                    attributes["fillColor"] = .string(color.opacity(pose?.drawn ?? 1).css)
                    attributes["fillRule"] = .string("evenodd")
                }
                if isStroked {
                    attributes["strokeColor"] = .string(color.css)
                    attributes["strokeWidth"] = .number(Double(line))
                    attributes["strokeCap"] = .string("round")
                    attributes["strokeJoin"] = .string("round")
                    if let pose { attributes["strokeStart"] = .number(0); attributes["strokeEnd"] = .number(pose.drawn) }
                }
                pass.add(elementID(purpose), "shape", frame, attributes)
            } else {
                if isFilled { draw(path, style, frame, &pass, purpose: purpose, isEvenOdd: true) }
                if isStroked { draw(path.strokedPath(StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round)), style, frame, &pass, purpose: "line " + purpose) }
            }
            for index in first..<pass.elements.count { pass.elements[index].symbolName = SymbolNames.name(of: name, in: node.environment.locale) }
        }
        /// What is left out is a hole, through which all that is behind is seen; or it is drawn over the body in a color of its own.
        func fill(_ body: Path, without cut: Path = Path(), and marks: Path = Path(), _ share: CGFloat = 1) {
            guard !cut.isEmpty || !marks.isEmpty else { return shape("icon", body, isFilled: true) }
            var over = cut
            over.addPath(marks.outline(ofLines: line * share))
            if layers.areApart {
                shape("icon", body, isFilled: true, layer: 1)
                return shape("sign", over, isStroked: false, isFilled: true)
            }
            var whole = body
            whole.addPath(over)
            shape("icon", whole, isStroked: false, isFilled: true)
            shape("edge", body)
        }
        guard let plate = symbol.plate else {
            if let value = pose?.value ?? node.view.symbolStyle.value, let steps = symbol.steps {
                let mode = node.view.symbolStyle.variableValue ?? node.environment.symbolVariableValueMode ?? .color
                for (index, step) in steps.enumerated() {
                    let path = SymbolDrawing.path(step, in: grid), part = CGFloat(value) * CGFloat(steps.count) - CGFloat(index), isOn = mode == .draw ? part >= 1 : part > 0
                    if !isOn { shape("off\(index)", path, layer: SymbolLayers.off) }
                    if isOn || mode == .draw && part > 0 { shape("step\(index)", isOn ? path : path.trimmedPath(from: 0, to: part)) }
                }
            } else if symbol.isFilled {
                let parts = SymbolDrawing.parts(of: symbol.icon, outline)
                fill(SymbolDrawing.path(parts.filled, in: grid), without: SymbolDrawing.path(parts.cut, in: grid), and: SymbolDrawing.path(parts.onTop, in: grid), parts.share)
                if !parts.lines.isEmpty { shape("lines", SymbolDrawing.path(parts.lines, in: grid)) }
            } else { shape("icon", SymbolDrawing.path(outline, in: grid), layer: symbol.isSlashed ? 1 : 0) }
            if symbol.isSlashed { shape("slash", SymbolDrawing.path("M4 4 L20 20", in: grid)) }
            return
        }
        let onPlate = SymbolDrawing.path(outline, in: grid.insetBy(dx: grid.width * (1 - SymbolDrawing.shareOfPlate) / 2, dy: grid.height * (1 - SymbolDrawing.shareOfPlate) / 2))
        let shapeOfPlate = SymbolDrawing.path(SymbolDrawing.outline(of: plate), in: grid)
        guard !symbol.isFilled else { return fill(shapeOfPlate, and: onPlate) }
        shape("plate", shapeOfPlate, layer: 1)
        shape("icon", onPlate)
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
        AnyView(style.makeBody(configuration: LabelStyleConfiguration(title: .init(view: AnyView(title)), icon: .init(view: AnyView(icon)))))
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
}
public struct DefaultLabelStyle: LabelStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { IconAndTitle(configuration: configuration) }
}
public struct IconOnlyLabelStyle: LabelStyle {
    nonisolated public init() {}
    /// The title is still what a screen reader says.
    public func makeBody(configuration: Configuration) -> some View {
        Named(configuration.title.view) { name in configuration.icon.accessibility(name.map { ["accessibilityLabel": .string($0)] } ?? [:]) }
    }
}
public struct TitleOnlyLabelStyle: LabelStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.title }
}
extension LabelStyle where Self == DefaultLabelStyle { nonisolated public static var automatic: DefaultLabelStyle { DefaultLabelStyle() } }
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
